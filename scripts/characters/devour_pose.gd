extends SkeletonModifier3D

## A procedural pose laid over the Nutcracker's animation for the devour cutscene: the body
## leans forward, the left hand reaches for a point and the head turns towards another.
## All targets are world positions; weights blend from the animated pose.

var forward := Vector3.FORWARD
var bend := 0.0
var reach := Vector3.INF
var reach_weight := 0.0
var look := Vector3.INF
var look_weight := 0.0

var _spine := -1
var _chest := -1
var _upper := -1
var _fore := -1
var _hand := -1
var _head := -1
var _face := Vector3.ZERO

func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	if _head < 0:
		_spine = skeleton.find_bone("Spine")
		_chest = skeleton.find_bone("Chest")
		_upper = skeleton.find_bone("UpperArm.L")
		_fore = skeleton.find_bone("Forearm.L")
		_hand = skeleton.find_bone("Hand.L")
		_head = skeleton.find_bone("Head")
		if mini(mini(_spine, _chest), mini(mini(_upper, _fore), mini(_hand, _head))) < 0:
			_head = -1
			return
	var to_skeleton := skeleton.global_transform.affine_inverse()
	var ahead := (to_skeleton.basis * forward).normalized()
	var up := (to_skeleton.basis * Vector3.UP).normalized()
	if _face == Vector3.ZERO:
		# The direction the face points, in the head bone's own space.
		_face = (skeleton.get_bone_global_pose(_head).basis.inverse() * ahead).normalized()
	if absf(bend) > 0.0001:
		var lean := up.cross(ahead).normalized()
		_turn(skeleton, _spine, Quaternion(lean, bend * 0.55))
		_turn(skeleton, _chest, Quaternion(lean, bend * 0.45))
	if reach.is_finite() and reach_weight > 0.0:
		_reach_arm(skeleton, to_skeleton * reach, ahead, up)
	if look.is_finite() and look_weight > 0.0:
		var head := skeleton.get_bone_global_pose(_head)
		var facing := (head.basis * _face).normalized()
		var wanted := ((to_skeleton * look) - head.origin).normalized()
		_turn(skeleton, _head, Quaternion.IDENTITY.slerp(Quaternion(facing, wanted), look_weight))

# Two-bone IK in skeleton space; the elbow keeps bending the way it already does.
func _reach_arm(skeleton: Skeleton3D, target: Vector3, ahead: Vector3, up: Vector3) -> void:
	var shoulder := skeleton.get_bone_global_pose(_upper).origin
	var elbow := skeleton.get_bone_global_pose(_fore).origin
	var wrist := skeleton.get_bone_global_pose(_hand).origin
	var upper_length := shoulder.distance_to(elbow)
	var fore_length := elbow.distance_to(wrist)
	var offset := target - shoulder
	if offset.length() < 0.001:
		return
	var direction := offset.normalized()
	var span := clampf(offset.length(), absf(upper_length - fore_length) + 0.001, upper_length + fore_length - 0.001)
	var pole := (elbow - shoulder) - direction * (elbow - shoulder).dot(direction)
	if pole.length() < 0.001:
		pole = -up - ahead * 0.3
		pole -= direction * pole.dot(direction)
	pole = pole.normalized()
	var cosine := clampf((upper_length * upper_length + span * span - fore_length * fore_length) / (2.0 * upper_length * span), -1.0, 1.0)
	var bent := shoulder + direction * upper_length * cosine + pole * upper_length * sqrt(1.0 - cosine * cosine)
	_turn(skeleton, _upper, Quaternion.IDENTITY.slerp(Quaternion((elbow - shoulder).normalized(), (bent - shoulder).normalized()), reach_weight))
	var new_elbow := skeleton.get_bone_global_pose(_fore).origin
	var new_wrist := skeleton.get_bone_global_pose(_hand).origin
	var goal := shoulder + direction * span
	_turn(skeleton, _fore, Quaternion.IDENTITY.slerp(Quaternion((new_wrist - new_elbow).normalized(), (goal - new_elbow).normalized()), reach_weight))

# Rotates a bone by `spin` given in skeleton space, about the bone's own origin.
func _turn(skeleton: Skeleton3D, bone: int, spin: Quaternion) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var parent_basis := skeleton.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
	var turned := Basis(spin) * skeleton.get_bone_global_pose(bone).basis
	skeleton.set_bone_pose_rotation(bone, (parent_basis.inverse() * turned).get_rotation_quaternion())

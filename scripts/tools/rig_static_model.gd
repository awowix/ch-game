extends SceneTree
## Оснащает статичную (без скелета) гуманоидную glb-модель скелетом Щелкунчика
## и переносит на неё его анимации. Модель должна стоять лицом к +Z, руки опущены вдоль тела.
##
## Запуск из корня проекта:
##   godot --headless --path . -s res://scripts/tools/rig_static_model.gd -- <src.glb> <out.scn> [рост]
## Пример:
##   godot --headless --path . -s res://scripts/tools/rig_static_model.gd -- res://assets/models/basic_nutcracker.glb res://assets/models/basic_nutcracker_rig.scn

const TEMPLATE := "res://assets/models/nutcracker_king.glb"
const TEMPLATE_HIPS_HEIGHT := 0.96
const SLICES := 120
const BINS := 64

# Кость -> кость, на которую нацеливается её ось Y в позе привязки.
const AIM := {
	"Collar.L": "UpperArm.L", "UpperArm.L": "Forearm.L", "Forearm.L": "Hand.L", "Hand.L": "HandTip.L",
	"Collar.R": "UpperArm.R", "UpperArm.R": "Forearm.R", "Forearm.R": "Hand.R", "Hand.R": "HandTip.R",
	"Thigh.L": "Shin.L", "Shin.L": "Foot.L",
	"Thigh.R": "Shin.R", "Shin.R": "Foot.R",
}

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("usage: -- <src.glb> <out.scn> [height]")
		quit(2)
		return
	var height := float(args[2]) if args.size() > 2 else 2.15
	quit(rig(args[0], args[1], height))

func rig(source_path: String, out_path: String, height: float) -> int:
	var source := (load(source_path) as PackedScene).instantiate() as Node3D
	var piece := source.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var xf := _relative(piece, source)
	var arrays := piece.mesh.surface_get_arrays(0)
	var material := piece.get_active_material(0)
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var top := -INF
	for p in pos:
		top = maxf(top, (xf * p).y)
	var s := height / top
	var place := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), Vector3.ZERO) * xf
	for i in pos.size():
		pos[i] = place * pos[i]
	arrays[Mesh.ARRAY_VERTEX] = pos
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in normals.size():
		normals[i] = (xf.basis * normals[i]).normalized()
	arrays[Mesh.ARRAY_NORMAL] = normals
	if arrays[Mesh.ARRAY_TANGENT] != null:
		var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		for i in tangents.size() / 4:
			var t := (xf.basis * Vector3(tangents[i*4], tangents[i*4+1], tangents[i*4+2])).normalized()
			tangents[i*4] = t.x
			tangents[i*4+1] = t.y
			tangents[i*4+2] = t.z
		arrays[Mesh.ARRAY_TANGENT] = tangents

	var marks := _landmarks(pos, height)
	print("landmarks: ", marks)

	var template := (load(TEMPLATE) as PackedScene).instantiate() as Node3D
	var ref_skeleton := template.find_child("Skeleton3D", true, false) as Skeleton3D
	var ref_player := template.find_child("AnimationPlayer", true, false) as AnimationPlayer

	var bind := {}
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	for bone in ref_skeleton.get_bone_count():
		var bone_name := ref_skeleton.get_bone_name(bone)
		var parent := ref_skeleton.get_bone_parent(bone)
		var parent_bind: Transform3D = bind[parent] if parent >= 0 else Transform3D.IDENTITY
		var pose: Transform3D
		if marks.joints.has(bone_name):
			var basis := ref_skeleton.get_bone_global_rest(bone).basis.orthonormalized()
			var origin: Vector3 = marks.joints[bone_name]
			if AIM.has(bone_name):
				var aim: Vector3 = (marks.joints[AIM[bone_name]] - origin).normalized()
				basis = Basis(Quaternion(basis.y, aim)) * basis
			pose = Transform3D(basis, origin)
		else:
			pose = parent_bind * ref_skeleton.get_bone_rest(bone)
		bind[bone] = pose
		skeleton.add_bone(bone_name)
		skeleton.set_bone_parent(bone, parent)
		skeleton.set_bone_rest(bone, parent_bind.affine_inverse() * pose)
	skeleton.reset_bone_poses()

	var skin := Skin.new()
	for bone in skeleton.get_bone_count():
		skin.add_named_bind(skeleton.get_bone_name(bone), (bind[bone] as Transform3D).affine_inverse())

	var labels := _labels(pos, normals, arrays[Mesh.ARRAY_INDEX], marks)
	var armpit: float = marks.joints["UpperArm.L"].y - (marks.joints["UpperArm.L"].y - marks.hand_bottom) * 0.2
	labels = _split_torn(arrays, labels, armpit)
	pos = arrays[Mesh.ARRAY_VERTEX]
	var weights := _weights(pos, labels, marks, skeleton)
	arrays[Mesh.ARRAY_BONES] = weights[0]
	arrays[Mesh.ARRAY_WEIGHTS] = weights[1]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)

	var root := Node3D.new()
	root.name = out_path.get_file().get_basename()
	var holder := Node3D.new()
	holder.name = "WarriorSkeleton"
	root.add_child(holder)
	holder.add_child(skeleton)
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = mesh
	body.skin = skin
	skeleton.add_child(body)
	body.skeleton = NodePath("..")

	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	root.add_child(player)
	player.root_node = NodePath("..")
	var library := AnimationLibrary.new()
	var hips_rest: Vector3 = ref_skeleton.get_bone_global_rest(ref_skeleton.find_bone("Hips")).origin
	var hips_bind: Vector3 = marks.joints["Hips"]
	var stride: float = hips_bind.y / TEMPLATE_HIPS_HEIGHT
	for clip_name in ref_player.get_animation_list():
		var clip := ref_player.get_animation(clip_name).duplicate(true) as Animation
		for track in clip.get_track_count():
			if clip.track_get_type(track) != Animation.TYPE_POSITION_3D:
				continue
			for key in clip.track_get_key_count(track):
				var value: Vector3 = clip.track_get_key_value(track, key)
				clip.track_set_key_value(track, key, hips_bind + (value - hips_rest) * stride)
		library.add_animation(clip_name, clip)
	player.add_animation_library("", library)

	for node in [holder, skeleton, body, player]:
		node.owner = root
	var packed := PackedScene.new()
	var error := packed.pack(root)
	if error == OK:
		error = ResourceSaver.save(packed, out_path, ResourceSaver.FLAG_COMPRESS)
	print("saved ", out_path, " -> ", error_string(error), "  vertices=", pos.size(), " scale=", s)
	root.free()
	template.free()
	source.free()
	return OK if error == OK else 1

func _relative(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != ancestor and n is Node3D:
		xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf

func _landmarks(pos: PackedVector3Array, height: float) -> Dictionary:
	var dy := height / SLICES
	var span := 0.0
	for p in pos:
		span = maxf(span, absf(p.x))
	var bin := span * 2.0 / BINS
	var occupied: Array[PackedByteArray] = []
	var widest := PackedFloat32Array()
	for k in SLICES:
		var row := PackedByteArray()
		row.resize(BINS)
		occupied.append(row)
	widest.resize(SLICES)
	for p in pos:
		var k := clampi(int(p.y / dy), 0, SLICES - 1)
		occupied[k][clampi(int((p.x + span) / bin), 0, BINS - 1)] = 1
		widest[k] = maxf(widest[k], absf(p.x))

	# Пах: первый снизу срез, где центр (x≈0) заполнен.
	var crotch_slice := 0
	while crotch_slice < SLICES and not (occupied[crotch_slice][BINS/2 - 1] and occupied[crotch_slice][BINS/2]):
		crotch_slice += 1
	var crotch := crotch_slice * dy
	# Размах рук и их вертикальные границы.
	var arm_span := 0.0
	for k in range(crotch_slice, int(SLICES * 0.8)):
		arm_span = maxf(arm_span, widest[k])
	var hand_bottom := 0.0
	for k in SLICES:
		if widest[k] >= arm_span * 0.85:
			hand_bottom = k * dy
			break
	var shoulder_top := height * 0.75
	var reached := false
	for k in range(crotch_slice, SLICES):
		if widest[k] >= arm_span * 0.9:
			reached = true
		elif reached and widest[k] < arm_span * 0.75:
			shoulder_top = k * dy
			break
	# Зазор между рукой и корпусом.
	var gaps: Array[float] = []
	for k in range(int(hand_bottom / dy + (shoulder_top - hand_bottom) / dy * 0.15), int(hand_bottom / dy + (shoulder_top - hand_bottom) / dy * 0.75)):
		var b := BINS - 1
		while b > BINS / 2 and not occupied[k][b]:
			b -= 1
		while b > BINS / 2 and occupied[k][b]:
			b -= 1
		if b > BINS / 2:
			gaps.append((b + 0.5) * bin - span)
	gaps.sort()
	var gap: float = gaps[gaps.size() / 2] if gaps.size() > 3 else arm_span * 0.72
	var arm_radius := (arm_span - gap) * 0.5
	var shoulder_y := shoulder_top - arm_radius * 1.2
	var arm_length := shoulder_y - hand_bottom
	var hips_y := crotch * 1.05

	var torso_z := _mean(pos, func(p: Vector3) -> bool: return absf(p.x) < gap and p.y > crotch and p.y < shoulder_top).z
	var joints := {}
	joints["Root"] = Vector3.ZERO
	var neck_y := shoulder_y + (shoulder_top - shoulder_y) * 0.3
	var neck_z := _mean(pos, func(p: Vector3) -> bool: return absf(p.x) < gap and absf(p.y - neck_y) < dy * 3).z
	var head_y := neck_y + (height - neck_y) * 0.1
	var head_z := _mean(pos, func(p: Vector3) -> bool: return absf(p.y - head_y) < dy * 3).z
	joints["Hips"] = Vector3(0, hips_y, torso_z)
	joints["Spine"] = Vector3(0, lerpf(hips_y, neck_y, 0.2), torso_z)
	joints["Chest"] = Vector3(0, lerpf(hips_y, neck_y, 0.58), torso_z)
	joints["Neck"] = Vector3(0, neck_y, neck_z)
	joints["Head"] = Vector3(0, head_y, head_z)
	joints["HeadTop"] = Vector3(0, height, head_z)
	for side in [1.0, -1.0]:
		var tag := ".L" if side > 0 else ".R"
		var arm_at := func(y: float) -> Vector3:
			var c := _mean(pos, func(p: Vector3) -> bool: return p.x * side > gap and absf(p.y - y) < arm_length * 0.06)
			return Vector3(c.x, y, c.z)
		var shoulder: Vector3 = arm_at.call(shoulder_y - arm_length * 0.05)
		shoulder.y = shoulder_y
		joints["Collar" + tag] = Vector3(shoulder.x * 0.18, shoulder_y - arm_length * 0.02, torso_z)
		joints["UpperArm" + tag] = shoulder
		joints["Forearm" + tag] = arm_at.call(shoulder_y - arm_length * 0.40)
		joints["Hand" + tag] = arm_at.call(shoulder_y - arm_length * 0.81)
		joints["HandTip" + tag] = arm_at.call(hand_bottom + arm_length * 0.03)
		var leg_at := func(y: float) -> Vector3:
			var c := _mean(pos, func(p: Vector3) -> bool: return p.x * side > 0 and absf(p.x) < gap and absf(p.y - y) < hips_y * 0.06)
			return Vector3(c.x, y, c.z)
		var thigh: Vector3 = leg_at.call(crotch * 0.8)
		joints["Thigh" + tag] = Vector3(thigh.x, hips_y, thigh.z)
		joints["Shin" + tag] = leg_at.call(hips_y * 0.526)
		joints["Foot" + tag] = leg_at.call(hips_y * 0.152)
		var toe := -INF
		for p in pos:
			if p.x * side > 0 and p.y < hips_y * 0.1:
				toe = maxf(toe, p.z)
		joints["Toe" + tag] = Vector3(joints["Foot" + tag].x, height * 0.01, toe)
	return {"joints": joints, "gap": gap, "arm_span": arm_span, "crotch": crotch, "hips": hips_y,
		"hand_bottom": hand_bottom, "shoulder_top": shoulder_top, "height": height}

func _mean(pos: PackedVector3Array, keep: Callable) -> Vector3:
	var sum := Vector3.ZERO
	var count := 0
	for p in pos:
		if keep.call(p):
			sum += p
			count += 1
	return sum / count if count > 0 else Vector3.ZERO

enum Part { TORSO, ARM_L, ARM_R, LEG_L, LEG_R }

## Делит вершины на корпус, руки и ноги. Рядом с зазором рука-корпус решает нормаль:
## внутренняя сторона рукава смотрит на корпус. Затем метки сглаживаются по рёбрам меша,
## чтобы треугольники не связывали руку с корпусом и не растягивались в анимации.
func _labels(pos: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array, marks: Dictionary) -> PackedByteArray:
	var gap: float = marks.gap
	var arm_radius: float = (marks.arm_span - gap) * 0.5
	var labels := PackedByteArray()
	labels.resize(pos.size())
	for i in pos.size():
		var p := pos[i]
		var side := 1.0 if p.x > 0 else -1.0
		var in_band: bool = p.y > marks.hand_bottom - 0.02 and p.y < marks.shoulder_top + 0.03
		var outward := normals[i].x * side
		if in_band and (absf(p.x) > gap or (absf(p.x) > gap - arm_radius * 0.9 and outward < -0.25 and p.y < marks.shoulder_top - arm_radius)):
			labels[i] = Part.ARM_L if side > 0 else Part.ARM_R
		elif p.y < marks.crotch:
			labels[i] = Part.LEG_L if side > 0 else Part.LEG_R
		else:
			labels[i] = Part.TORSO
	var neighbours: Array[PackedInt32Array] = []
	neighbours.resize(pos.size())
	for t in indices.size() / 3:
		for e in 3:
			var a := indices[t*3 + e]
			var b := indices[t*3 + (e + 1) % 3]
			neighbours[a].append(b)
			neighbours[b].append(a)
	print("torn triangles before smoothing: ", _torn(labels, indices))
	for pass_index in 4:
		var next := labels.duplicate()
		for i in pos.size():
			var p := pos[i]
			if absf(p.x) < gap - arm_radius * 1.6 or p.y < marks.hand_bottom - 0.02 or p.y > marks.shoulder_top - arm_radius:
				continue
			var votes := {}
			for n in neighbours[i]:
				votes[labels[n]] = votes.get(labels[n], 0) + 1
			var best: int = labels[i]
			var best_votes: int = votes.get(best, 0)
			for part in votes:
				if votes[part] > best_votes and part in [Part.TORSO, Part.ARM_L, Part.ARM_R]:
					best = part
					best_votes = votes[part]
			next[i] = best
		labels = next
	print("torn triangles after smoothing: ", _torn(labels, indices))
	return labels

## Там, где рукав на меше касается мундира, треугольники связывают руку с корпусом.
## Ниже подмышки такие треугольники отдаём одной стороне, дублируя вершины, иначе они
## растягиваются в «перепонки» при взмахе. Подмышку оставляем связанной.
func _split_torn(arrays: Array, labels: PackedByteArray, below: float) -> PackedByteArray:
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var copies := {}
	var split := 0
	var is_arm := func(x: int) -> bool: return x == Part.ARM_L or x == Part.ARM_R
	for t in indices.size() / 3:
		var tri := [indices[t*3], indices[t*3+1], indices[t*3+2]]
		var arm_count := 0
		var arm_label := -1
		var other_label := -1
		for v in tri:
			if is_arm.call(labels[v]):
				arm_count += 1
				arm_label = labels[v]
			else:
				other_label = labels[v]
		if arm_count == 0 or arm_count == 3:
			continue
		if (pos[tri[0]].y + pos[tri[1]].y + pos[tri[2]].y) / 3.0 > below:
			continue
		var keep: int = arm_label if arm_count >= 2 else other_label
		for e in 3:
			var v: int = tri[e]
			if is_arm.call(labels[v]) == is_arm.call(keep):
				continue
			var key := Vector2i(v, keep)
			if not copies.has(key):
				copies[key] = labels.size()
				labels.append(keep)
				_duplicate_vertex(arrays, v)
			indices[t*3 + e] = copies[key]
		split += 1
	arrays[Mesh.ARRAY_INDEX] = indices
	print("split triangles: ", split, ", duplicated vertices: ", copies.size(), ", still torn: ", _torn(labels, indices))
	return labels

func _duplicate_vertex(arrays: Array, v: int) -> void:
	for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_COLOR]:
		if arrays[slot] != null:
			var data = arrays[slot]
			data.append(data[v])
			arrays[slot] = data
	if arrays[Mesh.ARRAY_TANGENT] != null:
		var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		for c in 4:
			tangents.append(tangents[v * 4 + c])
		arrays[Mesh.ARRAY_TANGENT] = tangents

func _torn(labels: PackedByteArray, indices: PackedInt32Array) -> int:
	var torn := 0
	for t in indices.size() / 3:
		var a := labels[indices[t*3]]
		var b := labels[indices[t*3+1]]
		var c := labels[indices[t*3+2]]
		var arm := func(x: int) -> bool: return x == Part.ARM_L or x == Part.ARM_R
		if (arm.call(a) != arm.call(b)) or (arm.call(b) != arm.call(c)):
			torn += 1
	return torn

func _weights(pos: PackedVector3Array, labels: PackedByteArray, marks: Dictionary, skeleton: Skeleton3D) -> Array:
	var j: Dictionary = marks.joints
	# Сегменты костей: имя -> [начало, конец, штраф].
	var torso := [
		["Hips", Vector3(0, marks.crotch * 0.85, j.Hips.z), j.Spine, 1.0],
		["Spine", j.Spine, j.Chest, 1.0],
		["Chest", j.Chest, j.Neck, 1.0],
		["Neck", j.Neck, j.Head, 1.0],
		["Head", j.Head, j.HeadTop, 1.0],
	]
	var groups := {}
	for tag in [".L", ".R"]:
		groups["arm" + tag] = [
			["Chest", j.Chest, j.Neck, 1.7],
			["Collar" + tag, j["Collar" + tag], j["UpperArm" + tag], 1.0],
			["UpperArm" + tag, j["UpperArm" + tag], j["Forearm" + tag], 1.0],
			["Forearm" + tag, j["Forearm" + tag], j["Hand" + tag], 1.0],
			["Hand" + tag, j["Hand" + tag], j["HandTip" + tag], 1.0],
		]
		groups["leg" + tag] = [
			["Hips", Vector3(0, marks.crotch * 0.85, j.Hips.z), j.Spine, 1.4],
			["Thigh" + tag, j["Thigh" + tag], j["Shin" + tag], 1.0],
			["Shin" + tag, j["Shin" + tag], j["Foot" + tag], 1.0],
			["Foot" + tag, j["Foot" + tag], j["Toe" + tag], 1.0],
		]
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	bones.resize(pos.size() * 4)
	weights.resize(pos.size() * 4)
	var by_part := {Part.TORSO: torso, Part.ARM_L: groups["arm.L"], Part.ARM_R: groups["arm.R"],
		Part.LEG_L: groups["leg.L"], Part.LEG_R: groups["leg.R"]}
	for i in pos.size():
		var p := pos[i]
		var group: Array = by_part[labels[i]]
		var best := [[-1, 0.0], [-1, 0.0]]
		for seg in group:
			var d := _segment_distance(p, seg[1], seg[2]) * float(seg[3]) + 0.002
			var w := 1.0 / (d * d * d * d)
			var bone := skeleton.find_bone(seg[0])
			if w > best[0][1]:
				best[1] = best[0]
				best[0] = [bone, w]
			elif w > best[1][1]:
				best[1] = [bone, w]
		var total: float = best[0][1] + best[1][1]
		var second: float = best[1][1] / total
		if second < 0.04:
			second = 0.0
		bones[i*4] = best[0][0]
		weights[i*4] = 1.0 - second
		bones[i*4+1] = best[1][0] if second > 0.0 else 0
		weights[i*4+1] = second
	return [bones, weights]

func _segment_distance(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-8), 0.0, 1.0)
	return p.distance_to(a + ab * t)

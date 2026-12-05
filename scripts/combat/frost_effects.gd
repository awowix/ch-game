extends RefCounted

const CRYSTAL_SHADER := preload("res://scripts/combat/ice_crystal.gdshader")
const FROST_COAT_SHADER := preload("res://scripts/combat/ice_skin.gdshader")
const ICE := Color("#57c8ff")
const CROWN := Color("#ffd084")

static var _shard: ArrayMesh
static var _ring: TorusMesh
static var _coat: ShaderMaterial
static var _hover_coat: StandardMaterial3D

static func coat() -> ShaderMaterial:
	if _coat == null:
		_coat = ShaderMaterial.new()
		_coat.shader = FROST_COAT_SHADER
	return _coat

static func hover_coat(base: Material = null) -> Material:
	if _hover_coat == null:
		_hover_coat = _glow_material(Color(1.0, 0.77, 0.44, 0.13))
	if base == null:
		return _hover_coat
	var combined := base.duplicate() as Material
	combined.next_pass = _hover_coat
	return combined

static func crystal(color: Color, charge: float) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = _shard_mesh()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = CRYSTAL_SHADER
	mat.set_shader_parameter("frost_color", color)
	mat.set_shader_parameter("charge", charge)
	instance.material_override = mat
	return instance

static func particles(amount: int, life: float, color: Color, speed: float, radius: float, size: float, additive := true) -> GPUParticles3D:
	var node := GPUParticles3D.new()
	node.amount = amount
	node.lifetime = life
	node.emitting = false
	node.local_coords = false
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_aabb = AABB(Vector3(-5, -5, -5), Vector3(10, 10, 10))
	node.draw_pass_1 = _shard_mesh()
	node.material_override = _glow_material(Color.WHITE, true)
	if not additive:
		(node.material_override as StandardMaterial3D).blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = radius
	m.direction = Vector3.UP
	m.spread = 115.0
	m.initial_velocity_min = speed * 0.34
	m.initial_velocity_max = speed
	m.angular_velocity_min = -170.0
	m.angular_velocity_max = 170.0
	m.gravity = Vector3(0, -2.0, 0)
	m.scale_min = size * 0.36
	m.scale_max = size
	var tint := Gradient.new()
	tint.offsets = PackedFloat32Array([0.0, 0.37, 1.0])
	tint.colors = PackedColorArray([Color.WHITE if additive else color.lightened(0.15), color, Color(color, 0.0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = tint
	m.color_ramp = ramp
	node.process_material = m
	return node

static func halo() -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	ring.mesh = _ring_mesh()
	ring.material_override = _glow_material(Color(ICE, 0.45))
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring

static func burst(parent: Node, point: Vector3, strength: float, color: Color = ICE, normal: Vector3 = Vector3.UP) -> void:
	var effect := Node3D.new()
	effect.name = "MagicBurst"
	parent.add_child(effect, true)
	effect.global_position = point
	var spray := particles(int(23 * strength), 0.53, color, 3.0 * strength, 0.055, 0.075 * strength)
	spray.one_shot = true
	spray.explosiveness = 0.94
	effect.add_child(spray)
	spray.emitting = true
	var flash := crystal(color, 1.6)
	flash.scale = Vector3.ONE * 0.11 * strength
	effect.add_child(flash)
	var ring := MeshInstance3D.new()
	ring.mesh = _ring_mesh()
	ring.scale = Vector3.ONE * 0.22
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if normal.length_squared() > 0.95:
		ring.quaternion = Quaternion(Vector3.UP, normal.normalized())
	var mist := _glow_material(Color(color, 0.58))
	ring.material_override = mist
	effect.add_child(ring)
	var fade := effect.create_tween().set_parallel(true)
	fade.tween_property(flash, "scale", Vector3.ZERO, 0.24)
	fade.tween_property(ring, "scale", Vector3.ONE * strength * 1.32, 0.42).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	fade.tween_property(mist, "albedo_color:a", 0.0, 0.42)
	fade.chain().tween_interval(0.27)
	fade.chain().tween_callback(effect.queue_free)

static func _glow_material(color: Color, vertices := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = vertices
	mat.albedo_color = color
	return mat

static func _ring_mesh() -> TorusMesh:
	if _ring == null:
		_ring = TorusMesh.new()
		_ring.inner_radius = 0.91
		_ring.outer_radius = 1.0
		_ring.rings = 28
		_ring.ring_segments = 6
	return _ring

static func _shard_mesh() -> ArrayMesh:
	if _shard != null:
		return _shard
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shape := PackedVector3Array()
	for i in 6:
		var angle := TAU * i / 6.0
		shape.append(Vector3(cos(angle) * 0.45, 0.02, sin(angle) * 0.45))
	shape.append(Vector3(0.07, 0.79, -0.06))
	shape.append(Vector3(-0.08, -0.57, 0.04))
	for i in 6:
		var other := (i + 1) % 6
		for n in [6, i, other, 7, other, i]:
			builder.add_vertex(shape[n])
	builder.generate_normals()
	_shard = builder.commit()
	return _shard

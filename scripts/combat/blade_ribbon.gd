extends MeshInstance3D

const MAX_SAMPLES := 11
const LENGTH := 0.25

var _edge_start: Marker3D
var _edge_tip: Marker3D
var _history: Array[PackedVector3Array] = []
var _geometry := ImmediateMesh.new()
var _remaining := 0.0

func _ready() -> void:
	mesh = _geometry
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.vertex_color_use_as_albedo = true
	material_override = material
	process_priority = 50
	set_process(false)

func begin(edge_start: Marker3D, edge_tip: Marker3D) -> void:
	clear()
	_edge_start = edge_start
	_edge_tip = edge_tip
	_remaining = LENGTH
	set_process(true)

func clear() -> void:
	_history.clear()
	_geometry.clear_surfaces()
	_remaining = 0.0
	set_process(false)

func _process(delta: float) -> void:
	_remaining -= delta
	if _remaining <= 0.0:
		clear()
		return
	_history.append(PackedVector3Array([_edge_start.global_position, _edge_tip.global_position]))
	if _history.size() > MAX_SAMPLES:
		_history.pop_front()
	if _history.size() < 2:
		return
	_geometry.clear_surfaces()
	_geometry.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in _history.size():
		var strength := float(i) / (_history.size() - 1) * minf(_remaining / 0.10, 1.0)
		_geometry.surface_set_color(Color(0.29, 0.62, 1.0, strength * 0.04))
		_geometry.surface_add_vertex(to_local(_history[i][0]))
		_geometry.surface_set_color(Color(0.88, 0.96, 1.0, strength * 0.64))
		_geometry.surface_add_vertex(to_local(_history[i][1]))
	_geometry.surface_end()

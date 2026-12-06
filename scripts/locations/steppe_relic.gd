extends Node3D

## A relic with a symbol of Kazakhstan or Karaganda, standing where a village keeps its reward.
## Taking it grants the village's artifact, saved like any other:
##   HEARTHSTONE — the golden shanyrak, the crown of a yurt from the national emblem: +12 max HP.
##   ICE_CHARM   — a silver tumar, the steppe's triangular amulet: +8 ice damage.
##   IRON_TOKEN  — a Karaganda miner's helmet with its lamp, on a heap of coal: 12% less damage.

const Interaction := preload("res://scripts/locations/interaction.gd")
const Effects := preload("res://scripts/combat/frost_effects.gd")
const GOLD := Color("#e3b23c")
const ICE := Color("#9fdcff")

var id := ""
var artifact := "HEARTHSTONE"
var player: CharacterBody3D
var hud: CanvasLayer
var _relic: Node3D
var _time := 0.0
var _taken := false
var _body: StaticBody3D

func _ready() -> void:
	_taken = Journey.progress.collections.has(id)
	_relic = Node3D.new()
	add_child(_relic)
	match artifact:
		"HEARTHSTONE":
			_build_shanyrak()
		"ICE_CHARM":
			_build_tumar()
		_:
			_build_miner_lamp()
	if _taken:
		# Already claimed: only the rug or the coal heap is left.
		_relic.queue_free()
	else:
		_sparkles()
	Interaction.register(self, "TAKE_RELIC", _take, func() -> bool: return not _taken, 2.4)
	_settle.call_deferred()

## Sits the relic on whatever surface is under it (snow drifts lie above the level's zero).
func _settle() -> void:
	await get_tree().physics_frame
	var from := global_position + Vector3.UP * 3.0
	var ray := PhysicsRayQueryParameters3D.create(from, global_position + Vector3.DOWN * 3.0, 1, [_body.get_rid()] if _body else [])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		global_position.y = hit.position.y

func _process(delta: float) -> void:
	_time += delta
	if artifact != "IRON_TOKEN" and is_instance_valid(_relic) and not _taken:
		_relic.rotation.y += delta * 0.45
		_relic.position.y = sin(_time * 1.6) * 0.05

func _take() -> void:
	if _taken or not Journey.progress.collect(id, artifact):
		return
	_taken = true
	Effects.burst(get_parent(), global_position + Vector3.UP * 0.9, 1.0, ICE if artifact == "ICE_CHARM" else GOLD)
	match artifact:
		"HEARTHSTONE":
			_play(_dombra())
		"ICE_CHARM":
			_play(_chime())
		_:
			_play(_clink())
	player.set_crown_rank(Journey.progress.shards.size())
	hud.show_power_notice(artifact)
	for motes in find_children("*", "CPUParticles3D", false, false):
		motes.emitting = false
	var fade := create_tween().set_parallel()
	fade.tween_property(_relic, "scale", Vector3.ONE * 0.05, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	fade.tween_property(_relic, "position:y", _relic.position.y + 1.2, 0.45)
	fade.chain().tween_callback(_relic.queue_free)

# --- The golden shanyrak -------------------------------------------------------------------

func _build_shanyrak() -> void:
	var gold := _material(GOLD, 0.85, 0.3, Color("#ffbf47"), 0.35)
	var felt := _material(Color("#8e1f24"), 0.0, 0.9)
	var trim := _material(Color("#d9a441"), 0.4, 0.5)
	# A round felt rug with a golden border, under the hovering crown.
	var rug := _mesh(self, _cylinder(1.05, 1.05, 0.12), felt, Vector3(0, 0.06, 0))
	rug.name = "Koshma"
	_mesh(self, _torus(1.0, 1.07), trim, Vector3(0, 0.12, 0))
	for i in 8:
		var angle := TAU * i / 8.0
		_mesh(self, _box(Vector3(0.16, 0.012, 0.16)), trim, Vector3(cos(angle) * 0.72, 0.126, sin(angle) * 0.72), Vector3(0, angle + PI * 0.25, 0))
	var crown := Node3D.new()
	crown.position.y = 0.95
	crown.rotation.x = 0.12
	_relic.add_child(crown)
	const RING := 0.42
	_mesh(crown, _torus(RING - 0.035, RING + 0.035), gold)
	# The crossed laths (kulyk) bowing upward into a dome.
	for offset in [-0.15, 0.0, 0.15]:
		var span := sqrt(RING * RING - offset * offset)
		for along_x in [true, false]:
			var points: Array[Vector3] = []
			for step in 9:
				var t := lerpf(-span, span, step / 8.0)
				var lift := 0.17 * (1.0 - (t * t) / (RING * RING))
				points.append(Vector3(t, lift, offset) if along_x else Vector3(offset, lift, t))
			for k in points.size() - 1:
				_rod(crown, points[k], points[k + 1], 0.017, gold)
	# The roof poles (uyk) fanning out like sun rays, as on the emblem.
	for i in 24:
		var angle := TAU * i / 24.0
		var out := Vector3(cos(angle), 0, sin(angle))
		_rod(crown, out * RING, out * (RING + 0.42) + Vector3.DOWN * 0.2, 0.012, gold)
	var light := OmniLight3D.new()
	light.light_color = Color("#ffcf6b")
	light.light_energy = 1.4
	light.omni_range = 3.2
	light.position.y = 1.0
	_relic.add_child(light)

# --- The silver tumar -----------------------------------------------------------------------

func _build_tumar() -> void:
	var felt := _material(Color("#1f5aa6"), 0.0, 0.9)
	var trim := _material(Color("#c9d3de"), 0.7, 0.35)
	_mesh(self, _cylinder(0.9, 0.9, 0.12), felt, Vector3(0, 0.06, 0))
	_mesh(self, _torus(0.86, 0.92), trim, Vector3(0, 0.12, 0))
	for i in 6:
		var angle := TAU * i / 6.0
		_mesh(self, _box(Vector3(0.13, 0.012, 0.13)), trim, Vector3(cos(angle) * 0.6, 0.126, sin(angle) * 0.6), Vector3(0, angle + PI * 0.25, 0))
	var silver := _material(Color("#d7dee6"), 0.9, 0.25, ICE, 0.25)
	var carnelian := _material(Color("#b3262a"), 0.1, 0.3, Color("#ff4030"), 0.3)
	var turquoise := _material(Color("#2fb7a8"), 0.1, 0.3, Color("#40ffe0"), 0.3)
	var charm := Node3D.new()
	charm.position.y = 1.05
	_relic.add_child(charm)
	# The triangle, point down, as it is worn (CylinderMesh will not go below four sides).
	var triangle := PrismMesh.new()
	triangle.size = Vector3(0.56, 0.4, 0.05)
	_mesh(charm, triangle, silver, Vector3.ZERO, Vector3(0, 0, PI))
	var inner := PrismMesh.new()
	inner.size = Vector3(0.38, 0.27, 0.056)
	_mesh(charm, inner, _material(Color("#8f9aa6"), 0.85, 0.4), Vector3(0, 0.025, 0), Vector3(0, 0, PI))
	# The tube along the top edge that holds the prayer scroll.
	var tube := _mesh(charm, _cylinder(0.05, 0.05, 0.6), silver, Vector3(0, 0.2, 0))
	tube.rotation.z = PI * 0.5
	for x in [-0.33, 0.33]:
		var cap := _mesh(charm, _cylinder(0.062, 0.062, 0.04), silver, Vector3(x, 0.2, 0))
		cap.rotation.z = PI * 0.5
	# Stones: a carnelian at the heart, turquoise in the corners.
	_mesh(charm, _sphere(0.045), carnelian, Vector3(0, 0.03, 0.035))
	for corner in [Vector3(-0.12, 0.12, 0.035), Vector3(0.12, 0.12, 0.035), Vector3(0, -0.13, 0.03)]:
		_mesh(charm, _sphere(0.026), turquoise, corner)
	# Short chains with little coins hanging from the two lower edges.
	for k in 5:
		var top := Vector3(lerpf(-0.2, 0.2, k / 4.0), 0.0, 0)
		top.y = absf(top.x) / 0.7 - 0.2
		var bottom := top + Vector3.DOWN * (0.14 + 0.04 * (2 - absi(k - 2)))
		_rod(charm, top, bottom, 0.006, silver)
		var coin := _mesh(charm, _cylinder(0.03, 0.03, 0.008), silver, bottom + Vector3.DOWN * 0.03)
		coin.rotation.x = PI * 0.5
	# The cord it hangs from.
	var cord := _mesh(charm, _torus(0.17, 0.19), _material(Color("#7a2d1f"), 0.0, 0.8), Vector3(0, 0.39, 0))
	cord.rotation.x = PI * 0.5
	cord.scale = Vector3(1.0, 1.0, 1.25)
	var light := OmniLight3D.new()
	light.light_color = ICE
	light.light_energy = 1.3
	light.omni_range = 3.0
	light.position.y = 1.0
	_relic.add_child(light)

# --- The Karaganda miner's helmet on black gold -------------------------------------------

func _build_miner_lamp() -> void:
	var coal := _material(Color("#141416"), 0.25, 0.28)
	var shine := _material(Color("#2b2b30"), 0.4, 0.2)
	var lumps := [
		[Vector3(0, 0.12, 0), Vector3(0.78, 0.46, 0.72)], [Vector3(0.34, 0.08, 0.2), Vector3(0.46, 0.32, 0.42)],
		[Vector3(-0.32, 0.09, 0.14), Vector3(0.5, 0.34, 0.44)], [Vector3(0.1, 0.07, -0.34), Vector3(0.52, 0.3, 0.42)],
		[Vector3(-0.18, 0.06, 0.36), Vector3(0.4, 0.26, 0.36)], [Vector3(0.4, 0.05, -0.24), Vector3(0.34, 0.22, 0.32)],
		[Vector3(-0.42, 0.05, -0.24), Vector3(0.36, 0.2, 0.32)], [Vector3(0.18, 0.2, 0.06), Vector3(0.36, 0.26, 0.34)],
		[Vector3(-0.12, 0.22, -0.1), Vector3(0.34, 0.24, 0.3)],
	]
	for i in lumps.size():
		var lump := SphereMesh.new()
		lump.radial_segments = 6
		lump.rings = 3
		var piece := _mesh(self, lump, coal if i % 2 == 0 else shine, lumps[i][0], Vector3(0.3 * i, 0.9 * i, 0.2 * i))
		piece.scale = lumps[i][1]
	_collider(Vector3(0, 0.2, 0), Vector3(1.0, 0.4, 0.9))
	# The helmet, tipped a little forward on top of the heap.
	var helmet := Node3D.new()
	helmet.position = Vector3(0.04, 0.38, 0.02)
	helmet.rotation = Vector3(0.18, 0.5, -0.08)
	_relic.add_child(helmet)
	var shell := _material(Color("#e2a422"), 0.15, 0.45)
	var dome := SphereMesh.new()
	dome.radius = 0.21
	dome.height = 0.21
	dome.is_hemisphere = true
	var cap := _mesh(helmet, dome, shell, Vector3(0, 0.02, 0))
	cap.scale = Vector3(1.0, 1.05, 1.15)
	var brim := _mesh(helmet, _cylinder(0.25, 0.25, 0.022), shell, Vector3(0, 0.02, 0.02))
	brim.scale = Vector3(1.0, 1.0, 1.18)
	_mesh(helmet, _box(Vector3(0.05, 0.05, 0.42)), shell, Vector3(0, 0.215, 0))
	# The lamp: a black housing on a bracket with a burning lens and a beam into the snow.
	var metal := _material(Color("#232326"), 0.7, 0.35)
	_mesh(helmet, _box(Vector3(0.09, 0.07, 0.03)), metal, Vector3(0, 0.12, -0.235))
	var housing := _mesh(helmet, _cylinder(0.05, 0.058, 0.08), metal, Vector3(0, 0.13, -0.28))
	housing.rotation.x = PI * 0.5
	var lens := _material(Color("#fff3c4"), 0.0, 0.1, Color("#ffe9a6"), 4.0)
	var glass := _mesh(helmet, _cylinder(0.044, 0.044, 0.012), lens, Vector3(0, 0.13, -0.322))
	glass.rotation.x = PI * 0.5
	var beam := SpotLight3D.new()
	beam.light_color = Color("#ffe7a8")
	beam.light_energy = 6.0
	beam.spot_range = 7.0
	beam.spot_angle = 24.0
	beam.position = Vector3(0, 0.13, -0.33)
	beam.rotation.x = -0.35
	helmet.add_child(beam)
	# A miner's pick lying in the snow beside the heap.
	var pick := Node3D.new()
	pick.position = Vector3(0.6, 0.05, -0.15)
	pick.rotation = Vector3(PI * 0.5, 0.35, 0.0)
	_relic.add_child(pick)
	var wood := _material(Color("#7a5636"), 0.0, 0.8)
	_rod(pick, Vector3.ZERO, Vector3(0, 0.78, 0), 0.028, wood)
	var steel := _material(Color("#8d9196"), 0.85, 0.35)
	_rod(pick, Vector3(-0.3, 0.72, 0), Vector3(0, 0.8, 0), 0.028, steel)
	_rod(pick, Vector3(0, 0.8, 0), Vector3(0.3, 0.72, 0), 0.028, steel)

# --- Shared pieces --------------------------------------------------------------------------

func _sparkles() -> void:
	var motes := CPUParticles3D.new()
	motes.amount = 14
	motes.lifetime = 2.4
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	motes.emission_sphere_radius = 0.6
	motes.direction = Vector3.UP
	motes.spread = 25.0
	motes.gravity = Vector3(0, 0.25, 0)
	motes.initial_velocity_min = 0.1
	motes.initial_velocity_max = 0.3
	motes.scale_amount_min = 0.5
	motes.scale_amount_max = 1.0
	var dot := QuadMesh.new()
	dot.size = Vector2.ONE * 0.05
	var glow := _material(GOLD, 0.0, 1.0, Color("#ffd36b"), 2.5)
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dot.material = glow
	motes.mesh = dot
	motes.position.y = 0.7
	add_child(motes)

func _collider(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	body.add_child(shape)
	add_child(body)
	_body = body

func _rod(host: Node3D, from: Vector3, to: Vector3, radius: float, material: Material) -> void:
	var length := from.distance_to(to)
	if length < 0.001:
		return
	var piece := _mesh(host, _cylinder(radius, radius, length), material, (from + to) * 0.5)
	piece.quaternion = Quaternion(Vector3.UP, (to - from) / length)

func _mesh(host: Node3D, mesh: Mesh, material: Material, at := Vector3.ZERO, turn := Vector3.ZERO) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = at
	part.rotation = turn
	host.add_child(part)
	return part

func _cylinder(top: float, bottom: float, height: float) -> CylinderMesh:
	var shape := CylinderMesh.new()
	shape.top_radius = top
	shape.bottom_radius = bottom
	shape.height = height
	shape.radial_segments = 20
	shape.rings = 1
	return shape

func _torus(inner: float, outer: float) -> TorusMesh:
	var shape := TorusMesh.new()
	shape.inner_radius = inner
	shape.outer_radius = outer
	shape.rings = 40
	shape.ring_segments = 10
	return shape

func _sphere(radius: float) -> SphereMesh:
	var shape := SphereMesh.new()
	shape.radius = radius
	shape.height = radius * 2.0
	return shape

func _box(size: Vector3) -> BoxMesh:
	var shape := BoxMesh.new()
	shape.size = size
	return shape

func _material(tone: Color, metal: float, rough: float, glow := Color.BLACK, energy := 0.0) -> StandardMaterial3D:
	var surface := StandardMaterial3D.new()
	surface.albedo_color = tone
	surface.metallic = metal
	surface.roughness = rough
	if energy > 0.0:
		surface.emission_enabled = true
		surface.emission = glow
		surface.emission_energy_multiplier = energy
	return surface

# --- Sounds ---------------------------------------------------------------------------------

func _play(stream: AudioStreamWAV) -> void:
	var voice := AudioStreamPlayer.new()
	voice.stream = stream
	voice.volume_db = -3.0
	get_parent().add_child(voice)
	voice.finished.connect(voice.queue_free)
	voice.play()

## A short dombra phrase: plucked two-string notes (Karplus–Strong), a fourth apart.
func _dombra() -> AudioStreamWAV:
	const RATE := 22050
	var notes := [[0.0, 220.0], [0.0, 293.7], [0.18, 329.6], [0.30, 293.7], [0.42, 329.6], [0.54, 392.0], [0.78, 440.0], [0.78, 329.6]]
	var length := 1.9
	var mix := PackedFloat32Array()
	mix.resize(int(length * RATE))
	var noise := RandomNumberGenerator.new()
	noise.seed = 7
	for note in notes:
		var start := int(float(note[0]) * RATE)
		var period := maxi(2, int(RATE / float(note[1])))
		var line := PackedFloat32Array()
		line.resize(period)
		for i in period:
			line[i] = noise.randf_range(-1.0, 1.0)
		var index := 0
		for i in range(start, mix.size()):
			var next := (index + 1) % period
			var sample := line[index]
			line[index] = (sample + line[next]) * 0.498
			mix[i] += sample * 0.32
			index = next
	return _wav(mix, RATE)

## A frosty chime: two bell partials ringing down.
func _chime() -> AudioStreamWAV:
	const RATE := 22050
	var mix := PackedFloat32Array()
	mix.resize(int(1.6 * RATE))
	for i in mix.size():
		var t := float(i) / RATE
		for strike in [[0.0, 1318.5], [0.16, 1760.0], [0.34, 2093.0]]:
			var u: float = t - float(strike[0])
			if u >= 0.0:
				var pitch: float = strike[1]
				mix[i] += (sin(TAU * pitch * u) + 0.4 * sin(TAU * pitch * 2.76 * u) * exp(-u * 6.0)) * exp(-u * 3.2) * 0.22
	return _wav(mix, RATE)

## A pick striking coal: a bright clink, a crumble and a low thud.
func _clink() -> AudioStreamWAV:
	const RATE := 22050
	var mix := PackedFloat32Array()
	mix.resize(int(0.9 * RATE))
	var noise := RandomNumberGenerator.new()
	noise.seed = 11
	for i in mix.size():
		var t := float(i) / RATE
		var ring := (sin(TAU * 1830.0 * t) + 0.6 * sin(TAU * 2710.0 * t)) * exp(-t * 9.0) * 0.35
		var thud := sin(TAU * 70.0 * t) * exp(-t * 12.0) * 0.6
		var crumble := 0.0
		for at in [0.05, 0.12, 0.21, 0.33]:
			var u: float = t - at
			if u >= 0.0:
				crumble += noise.randf_range(-1.0, 1.0) * exp(-u * 45.0) * 0.3
		mix[i] = ring + thud + crumble
	return _wav(mix, RATE)

func _wav(samples: PackedFloat32Array, rate: int) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 26000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	return stream

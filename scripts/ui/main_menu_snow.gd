extends Control

const FLAKE_COUNT := 90

var _flakes: Array[Vector4] = []
var _elapsed := 0.0

func _ready() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 18273
	for index in FLAKE_COUNT:
		_flakes.append(Vector4(random.randf(), random.randf(), random.randf_range(0.034, 0.103), random.randf_range(0.55, 1.9)))

func _process(delta: float) -> void:
	_elapsed += delta
	queue_redraw()

func _draw() -> void:
	var flake_scale := clampf(size.y / 720.0, 0.5, 1.6)
	for flake in _flakes:
		var sway := sin(_elapsed * (0.62 + flake.z) + flake.x * TAU) * 0.012
		var x := fposmod(flake.x + _elapsed * flake.z * 0.22 + sway, 1.0)
		var y := fposmod(flake.y + _elapsed * flake.z, 1.0)
		var point := Vector2(x, y) * size
		var opacity := smoothstep(0.0, 0.07, y) * smoothstep(0.0, 0.08, 1.0 - y)
		draw_circle(point, flake.w * flake_scale, Color(0.91, 0.95, 1.0, opacity * (0.20 + flake.w * 0.21)), true, -1.0, true)

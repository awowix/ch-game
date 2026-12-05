extends Control
## Falling snow for the intro. Tween amount, speed and wind to change the weather.

const COUNT := 180

var amount := 0.3 ## Share of flakes on screen, 0..1.
var speed := 0.6 ## Fall speed multiplier.
var wind := 0.0 ## Sideways drift, screen widths per second.

var _flakes: Array[Vector4] = []
var _fall := 0.0
var _drift := 0.0
var _time := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var random := RandomNumberGenerator.new()
	random.seed = 61207
	for index in COUNT:
		_flakes.append(Vector4(random.randf(), random.randf(), random.randf_range(0.04, 0.11), random.randf_range(0.6, 2.2)))

func _process(delta: float) -> void:
	_time += delta
	_fall += delta * speed
	_drift += delta * wind
	queue_redraw()

func _draw() -> void:
	var flake_scale := clampf(size.y / 720.0, 0.5, 1.6)
	var shown := int(COUNT * clampf(amount, 0.0, 1.0))
	for index in shown:
		var flake := _flakes[index]
		var sway := sin(_time * (0.6 + flake.z * 4.0) + flake.x * TAU) * 0.012
		var x := fposmod(flake.x + _drift * (0.5 + flake.w * 0.35) + _fall * flake.z * 0.2 + sway, 1.0)
		var y := fposmod(flake.y + _fall * flake.z, 1.0)
		var opacity := smoothstep(0.0, 0.06, y) * smoothstep(0.0, 0.06, 1.0 - y)
		draw_circle(Vector2(x, y) * size, flake.w * flake_scale, Color(0.92, 0.96, 1.0, opacity * (0.25 + flake.w * 0.2)), true, -1.0, true)

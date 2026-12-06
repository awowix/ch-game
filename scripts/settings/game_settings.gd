extends Node

signal save_finished(success: bool)
signal difficulty_changed

const CONFIG_PATH := "user://settings.cfg"
const MIN_SENSITIVITY := 0.25
const MAX_SENSITIVITY := 2.0
const MSAA_LEVELS := [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X]
const SHADOW_SIZES := [1024, 2048, 4096]

var volume := 0.85
var mouse_sensitivity: float = 1.0
var fullscreen := false
var quality := 1
const LANGUAGES := ["en", "ru", "kk"]
var language := "en"

enum Difficulty { EASY, NORMAL, HARD }
const DIFFICULTY_NAMES := ["DIFFICULTY_EASY", "DIFFICULTY_NORMAL", "DIFFICULTY_HARD"]
## Per level (easy, normal, hard): damage the hero takes, enemy health, how long enemies
## wind up a strike (time to dodge), how long they rest between strikes, how fast they run.
const DAMAGE_TAKEN := [0.6, 1.0, 1.5]
const ENEMY_HEALTH := [0.7, 1.0, 1.4]
const ENEMY_WINDUP := [1.2, 1.0, 0.85]
const ENEMY_REST := [1.45, 1.0, 0.7]
const ENEMY_SPEED := [0.88, 1.0, 1.12]
var difficulty: int = Difficulty.NORMAL

var _save_timer := Timer.new()
var _dirty := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.25
	_save_timer.timeout.connect(flush)
	add_child(_save_timer)
	_load()
	TranslationServer.set_locale(language)
	_apply_volume()
	_apply_graphics()
	_apply_window_mode()

func set_language(locale: String) -> void:
	if not LANGUAGES.has(locale):
		return
	language = locale
	TranslationServer.set_locale(locale)
	_dirty = true
	flush()

func set_volume(value: float) -> void:
	volume = clampf(value, 0.0, 1.0)
	_apply_volume()
	_schedule_save()

func set_mouse_sensitivity(value: float) -> void:
	mouse_sensitivity = clampf(value, MIN_SENSITIVITY, MAX_SENSITIVITY)
	_schedule_save()

func set_fullscreen(value: bool) -> void:
	fullscreen = value
	_apply_window_mode()
	_dirty = true
	flush()

func set_quality(value: int) -> void:
	quality = clampi(value, 0, MSAA_LEVELS.size() - 1)
	_apply_graphics()
	_schedule_save()

func set_difficulty(value: int) -> void:
	value = clampi(value, Difficulty.EASY, Difficulty.HARD)
	if value == difficulty:
		return
	difficulty = value
	_dirty = true
	flush()
	difficulty_changed.emit()

func damage_taken(amount: int) -> int:
	return maxi(1, roundi(amount * DAMAGE_TAKEN[difficulty])) if amount > 0 else amount

func enemy_health(base: int) -> int:
	return maxi(1, roundi(base * ENEMY_HEALTH[difficulty]))

func enemy_windup() -> float:
	return ENEMY_WINDUP[difficulty]

func enemy_rest() -> float:
	return ENEMY_REST[difficulty]

func enemy_speed() -> float:
	return ENEMY_SPEED[difficulty]

func flush() -> bool:
	if not _dirty:
		return true
	_save_timer.stop()
	var config := ConfigFile.new()
	config.set_value("interface", "language", language)
	config.set_value("audio", "volume", volume)
	config.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	config.set_value("display", "fullscreen", fullscreen)
	config.set_value("display", "quality", quality)
	config.set_value("gameplay", "difficulty", difficulty)
	var result := config.save(CONFIG_PATH)
	_dirty = result != OK
	save_finished.emit(not _dirty)
	if _dirty:
		push_warning("Unable to save RAT KING settings: %s" % error_string(result))
	return not _dirty

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		flush()

func _load() -> void:
	var config := ConfigFile.new()
	var result := config.load(CONFIG_PATH)
	if result != OK:
		if result != ERR_FILE_NOT_FOUND:
			push_warning("Unable to read RAT KING settings: %s" % error_string(result))
		return
	var saved_language: Variant = config.get_value("interface", "language", "en")
	if saved_language is String and LANGUAGES.has(saved_language):
		language = saved_language
	volume = _read_number(config.get_value("audio", "volume", volume), volume, 0.0, 1.0)
	mouse_sensitivity = _read_number(config.get_value("controls", "mouse_sensitivity", mouse_sensitivity), mouse_sensitivity, MIN_SENSITIVITY, MAX_SENSITIVITY)
	var saved_mode: Variant = config.get_value("display", "fullscreen", fullscreen)
	if saved_mode is bool:
		fullscreen = saved_mode
	quality = int(_read_number(config.get_value("display", "quality", quality), quality, 0.0, float(MSAA_LEVELS.size() - 1)))
	difficulty = int(_read_number(config.get_value("gameplay", "difficulty", difficulty), difficulty, Difficulty.EASY, Difficulty.HARD))

func _read_number(value: Variant, fallback: float, minimum: float, maximum: float) -> float:
	if (value is float or value is int) and is_finite(float(value)):
		return clampf(float(value), minimum, maximum)
	return fallback

func _apply_volume() -> void:
	var master := AudioServer.get_bus_index(&"Master")
	AudioServer.set_bus_mute(master, is_zero_approx(volume))
	AudioServer.set_bus_volume_db(master, linear_to_db(maxf(volume, 0.001)))

func _apply_window_mode() -> void:
	get_tree().root.mode = Window.MODE_FULLSCREEN if fullscreen else Window.MODE_WINDOWED

func _apply_graphics() -> void:
	var root := get_tree().root
	root.msaa_3d = MSAA_LEVELS[quality]
	root.scaling_3d_scale = [0.72, 0.88, 1.0][quality]
	root.positional_shadow_atlas_size = SHADOW_SIZES[quality]
	RenderingServer.directional_shadow_atlas_set_size(SHADOW_SIZES[quality], true)

func _schedule_save() -> void:
	_dirty = true
	_save_timer.start()

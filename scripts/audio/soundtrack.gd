extends Node

const MUSIC_ROOT := "res://assets/audio/music/"
const SCENE_TRACKS := {
	"res://scenes/ui/main_menu.tscn": &"menu",
	"res://scenes/ui/intro.tscn": &"menu",
	"res://scenes/locations/camp.tscn": &"tutorial",
	"res://scenes/locations/warrior_village.tscn": &"village",
	"res://scenes/locations/mage_village.tscn": &"dungeon",
	"res://scenes/locations/watch_village.tscn": &"forest",
	"res://scenes/locations/kingdom.tscn": &"castle",
}
const CROSSFADE_SECONDS := 0.85
const SILENCE_DB := -80.0

var _decks: Array[AudioStreamPlayer] = []
var _track: StringName
var _transition: Tween

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 2:
		var deck := AudioStreamPlayer.new()
		deck.name = "MusicDeck%d" % i
		deck.bus = &"Music"
		add_child(deck)
		_decks.append(deck)
	get_tree().scene_changed.connect(_sync_scene)
	# Initial startup installs the main scene without a SceneTree change request.
	await get_tree().process_frame
	_sync_scene()

func _sync_scene() -> void:
	var scene := get_tree().current_scene
	_play_track(SCENE_TRACKS.get(scene.scene_file_path, &"") if scene != null else &"")

func set_berserk(enabled: bool) -> void:
	var scene := get_tree().current_scene
	if is_instance_valid(scene) and SCENE_TRACKS.get(scene.scene_file_path) == &"castle":
		_play_track(&"boss_phase2" if enabled else &"castle")

func _play_track(track: StringName) -> void:
	if _track == track:
		return
	var resource: AudioStreamMP3
	if not track.is_empty():
		resource = load("%s%s.mp3" % [MUSIC_ROOT, track]) as AudioStreamMP3
		if resource == null:
			return
	if _transition != null:
		_transition.kill()
	_track = track
	var incoming: AudioStreamPlayer
	if resource != null:
		resource.loop = true
		for deck in _decks:
			if deck.playing and deck.stream == resource:
				incoming = deck
				break
		if incoming == null:
			incoming = _decks[0]
			var alternate := _decks[1]
			if not alternate.playing or (incoming.playing and alternate.volume_db < incoming.volume_db):
				incoming = alternate
			incoming.stop()
			incoming.stream = resource
			incoming.volume_db = SILENCE_DB
			incoming.play()
	_transition = create_tween().set_parallel()
	for deck in _decks:
		if not deck.playing:
			continue
		var gain := 0.0
		if deck == incoming:
			gain = db_to_linear(3.0) if track == &"dungeon" else 1.0
		_transition.tween_method(_set_gain.bind(deck), db_to_linear(deck.volume_db), gain, CROSSFADE_SECONDS)
	_transition.finished.connect(_stop_outgoing.bind(incoming), CONNECT_ONE_SHOT)

func _set_gain(gain: float, deck: AudioStreamPlayer) -> void:
	deck.volume_db = linear_to_db(maxf(0.0001, gain))

func _stop_outgoing(incoming: AudioStreamPlayer) -> void:
	for deck in _decks:
		if deck != incoming:
			deck.stop()
			deck.stream = null

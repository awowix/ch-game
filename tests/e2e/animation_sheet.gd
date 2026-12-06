extends Node3D
## Contact sheets of every character animation, seen from the side on a plain background.
## One row per clip, one column per moment of the clip. Look at them after touching
## warrior_animation.gd: a bad pose is much easier to spot here than in play.
##
##   godot --path . res://tests/e2e/animation_sheet.tscn -- --out=C:/some/folder

const Animator := preload("res://scripts/characters/warrior_animation.gd")
const CELL := Vector2i(220, 300)
const PHASES := [0.0, 0.2, 0.4, 0.6, 0.8]
const CAST := [
	{"name": "hero", "model": "res://assets/models/warrior_rat_archer.glb", "scale": 0.87, "staff": true, "sword": false,
		"clips": [&"Idle", &"Walk", &"Run", &"StaffWalk", &"StaffRun", &"Jump", &"Dodge", &"SwordAttack", &"SwordSlash", &"StaffCast", &"StaffWave", &"Hit"]},
	{"name": "guard", "model": "res://assets/models/snow_guard.glb", "scale": 1.0, "staff": false, "sword": true,
		"clips": [&"Idle", &"Walk", &"Run", &"GuardStrike", &"Hit"]},
	{"name": "villager", "model": "res://assets/models/snow_guard.glb", "scale": 1.0, "staff": false, "sword": false,
		"clips": [&"Idle", &"Walk", &"Run", &"SwordSlash", &"FrostCast"]},
]

var out_dir := "user://e2e"

func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out_dir = argument.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	_sheets.call_deferred()

func _sheets() -> void:
	for entry: Dictionary in CAST:
		await _sheet(entry)
	get_tree().quit()

func _sheet(entry: Dictionary) -> void:
	var stage := SubViewport.new()
	stage.size = CELL
	stage.own_world_3d = true
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(stage)
	var sky := Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color("#9fb3c8")
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("#c9d6e3")
	sky.ambient_light_energy = 0.7
	var world := WorldEnvironment.new()
	world.environment = sky
	stage.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.6, 0)
	stage.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(6, 6)
	floor_mesh.mesh = plane
	stage.add_child(floor_mesh)
	var camera := Camera3D.new()
	camera.fov = 34.0
	camera.position = Vector3(4.6, 1.05, 0)
	camera.rotation.y = PI * 0.5
	stage.add_child(camera)
	camera.current = true

	var pose := Animator.new()
	pose.uses_staff = entry.staff
	pose.carries_sword = entry.sword
	var model := (load(entry.model) as PackedScene).instantiate() as Node3D
	model.rotation.y = PI
	model.scale = Vector3.ONE * float(entry.scale)
	pose.add_child(model)
	stage.add_child(pose)
	await get_tree().process_frame
	pose.set_equipment(entry.sword, false)
	pose.animation_tree.active = false

	var clips: Array = entry.clips
	var sheet := Image.create(CELL.x * PHASES.size(), CELL.y * clips.size(), false, Image.FORMAT_RGBA8)
	for row in clips.size():
		var clip: StringName = clips[row]
		var animation_name := pose._animation_name(clip)
		if not pose.animation.has_animation(animation_name):
			continue
		if is_instance_valid(pose.staff):
			pose.staff.visible = String(clip).begins_with("Staff")
		if pose.weapon != null:
			pose.weapon.visible = entry.sword or clip == &"SwordSlash"
		var length := pose.animation.get_animation(animation_name).length
		for column in PHASES.size():
			pose.animation.play(animation_name)
			pose.animation.seek(length * PHASES[column], true)
			pose.animation.pause()
			if is_instance_valid(pose.staff) and pose.staff.visible:
				pose._pose_staff(1.0, 4.0 if clip == &"StaffRun" else 0.0)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var frame := stage.get_texture().get_image()
			frame.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(frame, Rect2i(Vector2i.ZERO, CELL), Vector2i(column * CELL.x, row * CELL.y))
		print("%s %s %.2fs" % [entry.name, clip, length])
	sheet.save_png(out_dir.path_join("anim_%s.png" % entry.name))
	stage.queue_free()

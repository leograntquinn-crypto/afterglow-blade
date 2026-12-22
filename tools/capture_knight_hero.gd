extends SceneTree
## CC0 Knight 测试主角近景截帧：待机/跑/三连斩/格挡。
const OUT_DIR := "res://captures_knight/"
var _play: Node3D
var _cam: Camera3D
func _init() -> void:
	call_deferred("_run")
func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + n + ".png"))
	print("CAPTURE ", n)
func _place_cam(f: Node3D, offset: Vector3) -> void:
	_cam.global_position = f.global_position + offset
	_cam.look_at(f.global_position + Vector3.UP * 0.85, Vector3.UP)
func _run() -> void:
	_play = (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(_play)
	for i in 30: await physics_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var f: Node3D = _play.fighter
	for e in _play.enemies:
		e.global_position = f.global_position + Vector3(60, 5, 60)
		e.set_physics_process(false)
	_cam = Camera3D.new()
	_cam.fov = 38.0
	root.add_child(_cam)
	_cam.current = true
	f.set_physics_process(false)
	f.weapon_blend = 1.0
	f.weapon_target = 1.0
	var poses := [
		["idle", "idle", 1.0], ["run", "run", 0.35],
		["combo_a", "attack1", 0.75], ["combo_b", "attack1", 1.35],
		["combo_c", "attack1", 2.6], ["block", "block", 0.9],
	]
	for p in poses:
		f.anim_player.play(p[1])
		f.anim_player.speed_scale = 0.0
		f.anim_player.seek(p[2], true)
		_place_cam(f, Vector3(-2.6, 1.5, -2.6))
		await process_frame
		await process_frame
		await _shot(p[0])
	print("CAPTURE DONE")
	quit()

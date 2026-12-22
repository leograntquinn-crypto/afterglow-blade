extends SceneTree
## 武器挂载截帧：收刀跑步 / 拔刀瞬间 / 手腕下压打击帧。
## 近景侧面镜头（标准 16m 镜头看不清腰挂细节，截帧验证用 3.5m 近景）。
## 用法：DISPLAY=:99 godot --path . --rendering-driver opengl3 --script res://tools/capture_weapon.gd

const OUT_DIR := "res://captures_weapon/"

var _play: Node3D
var _cam: Camera3D

func _init() -> void:
	call_deferred("_run")

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT_DIR + name + ".png"))
	print("CAPTURE ", name)

func _place_cam(fighter: Node3D, offset: Vector3, look_h := 0.9) -> void:
	_cam.global_position = fighter.global_position + offset
	_cam.look_at(fighter.global_position + Vector3.UP * look_h, Vector3.UP)

func _run() -> void:
	_play = (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(_play)
	for i in 30:
		await physics_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var fighter: Node3D = _play.fighter
	for e in _play.enemies:
		e.global_position = fighter.global_position + Vector3(60, 5, 60)
		e.set_physics_process(false)
	_cam = Camera3D.new()
	_cam.fov = 38.0
	root.add_child(_cam)
	_cam.current = true
	# 1) 收刀跑步：朝北跑，左侧面镜头看腰挂剑与大腿间距
	fighter.direction = Vector3(0, 0, -1)
	for i in 50:
		await physics_frame
	_place_cam(fighter, Vector3(-3.4, 1.5, 0.8))
	await process_frame
	await process_frame
	await _shot("sheathed_run")
	# 2) 拔刀瞬间：手动定格攻击第 3 帧（软件渲染墙钟漂移，定格保证帧准确）
	fighter.direction = Vector3.ZERO
	fighter.velocity = Vector3.ZERO
	fighter.set_physics_process(false)
	fighter.state = "attack"
	fighter.state_t = 3
	fighter.atk_idx = 0
	fighter.weapon_blend = 0.5
	fighter.weapon_target = 1.0
	fighter.anim_player.play("attack1")
	fighter.anim_player.speed_scale = 0.0
	fighter.anim_player.seek(3.0 / 60.0 * 2.71, true)
	_place_cam(fighter, Vector3(-2.8, 1.6, -2.2))
	await process_frame
	await process_frame
	await _shot("draw_moment")
	# 3) 手腕下压打击帧：定格接触帧 6，手腕叠加 -38°
	fighter.state_t = 6
	fighter.weapon_blend = 1.0
	fighter.anim_player.seek(6.0 / 60.0 * 2.71, true)
	_place_cam(fighter, Vector3(-2.8, 1.6, -2.2))
	await process_frame
	await process_frame
	await _shot("wrist_snap_contact")
	print("CAPTURE DONE blend=", fighter.weapon_blend,
		" wrist=", fighter._wrist_modifier.angle_deg)
	quit(0)

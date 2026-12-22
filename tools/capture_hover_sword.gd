extends SceneTree
## 截帧：悬浮剑 待机/跑/攻击/格挡。Xvfb + opengl3 跑。
func _shot(cam: Camera3D, path: String) -> void:
	cam.current = true
	for j in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("CAP ", path)

func _init() -> void:
	var scene = (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	await physics_frame
	var fighter = scene.get("fighter")
	scene.set_physics_process(false) # 防 play3d 输入覆盖 direction
	for e in scene.get("enemies"):
		e.global_position = fighter.global_position + Vector3(60, 5, 60)
		e.set_physics_process(false)
	for i in 30:
		await physics_frame
	var cam := Camera3D.new()
	scene.add_child(cam)
	DirAccess.make_dir_recursive_absolute("res://captures_hover_sword")
	# 待机悬浮（等电弧周期）
	for i in 40:
		await physics_frame
	cam.global_position = fighter.global_position + Vector3(2.6, 1.9, 3.4)
	cam.look_at(fighter.global_position + Vector3(0, 0.9, 0), Vector3.UP)
	await _shot(cam, "res://captures_hover_sword/idle_hover.png")
	# 跑步跟随
	fighter.set("direction", Vector3(0.7, 0, -0.7).normalized())
	for i in 90:
		await physics_frame
	cam.global_position = fighter.global_position + Vector3(2.6, 1.9, 3.4)
	cam.look_at(fighter.global_position + Vector3(0, 0.9, 0), Vector3.UP)
	await _shot(cam, "res://captures_hover_sword/run_hover.png")
	fighter.set("direction", Vector3.ZERO)
	for i in 30:
		await physics_frame
	# 攻击飞入手中
	fighter.call("start_attack", 0)
	for i in 14:
		await physics_frame
	cam.global_position = fighter.global_position + Vector3(2.6, 1.9, 3.4)
	cam.look_at(fighter.global_position + Vector3(0, 0.9, 0), Vector3.UP)
	await _shot(cam, "res://captures_hover_sword/attack_in_hand.png")
	for i in 80:
		await physics_frame
	# 格挡手持
	fighter.call("start_guard")
	for i in 16:
		await physics_frame
	cam.global_position = fighter.global_position + Vector3(2.6, 1.9, 3.4)
	cam.look_at(fighter.global_position + Vector3(0, 0.9, 0), Vector3.UP)
	await _shot(cam, "res://captures_hover_sword/block_in_hand.png")
	print("CAP DONE blend=", fighter.get("weapon_blend"))
	quit(0)

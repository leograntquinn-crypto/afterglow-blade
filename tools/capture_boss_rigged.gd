extends SceneTree
## 骸骨统领绑骨版截帧+探针：出场/idle/横扫打击帧/砸地打击帧
## 用法: DISPLAY=:99 godot --path . --rendering-driver opengl3 -s res://tools/capture_boss_rigged.gd

func _init() -> void:
	var scene = (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	await physics_frame
	scene.call("_start_wave", 3)
	await physics_frame
	var boss = scene.get("enemies")[0]
	var fighter = scene.get("fighter")
	print("BOSS model=", boss.get("model_path"), " rank=", boss.get("rank"),
		" anim=", boss.get("_boss_anim"))
	fighter.global_position = boss.global_position + Vector3(0, 0.2, 6.0)
	DirAccess.make_dir_recursive_absolute("res://captures_boss_rigged")
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.current = true
	cam.global_position = boss.global_position + Vector3(2.6, 2.4, 6.4)
	cam.look_at(boss.global_position + Vector3(0, 1.5, 0), Vector3.UP)
	scene.call("_activate_wave")
	if "--quick" in OS.get_cmdline_user_args():
		boss.set("_boss_started", true)
		boss.set("state", "idle")
		boss.set("cd", 9999)
	else:
		# 出场中段
		for i in 90:
			await physics_frame
		await _shot("entrance")
		# 跳过出场剩余
		for i in 120:
			await physics_frame
	print("BOSS state after entrance=", boss.get("state"))
	fighter.global_position = boss.global_position + Vector3(0, 0.2, 5.0)
	for i in 30:
		await physics_frame
	await _shot("idle")
	# 强制横扫，截打击帧附近
	fighter.global_position = boss.global_position + Vector3(0, 0.2, 2.6)
	boss.set("cd", 0)
	boss.call("_boss_start_move", "horizontal")
	for i in 47:
		await physics_frame
	print("BOSS horizontal state=", boss.get("state"), " t=", boss.get("state_t"),
		" cur=", boss.get("cur_anim"))
	await _shot("horizontal")
	for i in 70:
		await physics_frame
	boss.call("_boss_start_move", "downward")
	for i in 54:
		await physics_frame
	print("BOSS downward state=", boss.get("state"), " t=", boss.get("state_t"),
		" cur=", boss.get("cur_anim"))
	await _shot("downward")
	print("BOSS CAPTURE DONE")
	quit(0)

func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://captures_boss_rigged/" + name + ".png")
	print("SHOT ", name)

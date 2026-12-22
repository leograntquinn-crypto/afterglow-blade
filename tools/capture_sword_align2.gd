extends SceneTree
## 精简截帧：游戏镜头 + 近景侧面/背面，攻击三段 f3/f6/f10
## 用法: godot --path . -s tools/capture_sword_align2.gd -- <outdir>

func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("CAPTURE ", path)

func _init() -> void:
	var outdir := "captures_sword_align"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		outdir = args[0]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + outdir))
	var scene = (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	await physics_frame
	var fighter = scene.get("fighter")
	for i in 20:
		await physics_frame
	await _shot("res://" + outdir + "/game_idle.png")
	for idx in 3:
		fighter.call("start_attack", idx)
		for f in 22:
			await physics_frame
			if f in [3, 6, 10]:
				await _shot("res://%s/game_atk%d_f%d.png" % [outdir, idx, f])
		for i in 4:
			await physics_frame
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.fov = 40.0
	cam.current = true
	for view in ["side", "back"]:
		for idx in 3:
			fighter.call("start_attack", idx)
			for f in 22:
				if view == "side":
					cam.global_position = fighter.global_position + Vector3(4.2, 1.4, 0.0)
					cam.look_at(fighter.global_position + Vector3(0, 0.9, 0), Vector3.UP)
				else:
					cam.global_position = fighter.global_position + Vector3(0.0, 2.2, 5.0)
					cam.look_at(fighter.global_position + Vector3(0, 0.9, -0.5), Vector3.UP)
				await physics_frame
				if f in [3, 6, 10]:
					await _shot("res://%s/%s_atk%d_f%d.png" % [outdir, view, idx, f])
			for i in 4:
				await physics_frame
	print("CAPTURE DONE")
	quit(0)

extends SceneTree
## 骸骨统领（4090 本地生成）入场截帧：Boss 波游戏镜头 + 近景

func _init() -> void:
	var scene = (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	await physics_frame
	scene.call("_start_wave", 3)
	await physics_frame
	var enemies: Array = scene.get("enemies")
	var boss = enemies[0]
	var fighter = scene.get("fighter")
	print("BOSS model=", boss.get("model_path"), " rank=", boss.get("rank"),
		" pos=", boss.global_position)
	fighter.global_position = boss.global_position + Vector3(0, 0.2, 7.0)
	DirAccess.make_dir_recursive_absolute("res://captures_boss_skeleton")
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.current = true
	# 游戏镜头（约 16m 斜俯视）
	cam.global_position = boss.global_position + Vector3(0, 11.0, 11.5)
	cam.look_at(boss.global_position + Vector3(0, 1.2, 0), Vector3.UP)
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://captures_boss_skeleton/game_view.png")
	# 近景正面
	cam.global_position = boss.global_position + Vector3(2.2, 2.2, 5.2)
	cam.look_at(boss.global_position + Vector3(0, 1.4, 0), Vector3.UP)
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://captures_boss_skeleton/closeup.png")
	print("BOSS CAPTURE DONE")
	quit(0)

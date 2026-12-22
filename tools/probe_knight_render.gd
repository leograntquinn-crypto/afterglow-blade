extends SceneTree
## 渲染截帧：普攻近景存 captures_slow_attack/（Quinn令调慢后 f0/6/11/12/18/30）

func _init() -> void:
	var scene = (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	await physics_frame
	var fighter = scene.get("fighter")
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.global_position = fighter.global_position + Vector3(2.6, 1.9, 3.4)
	cam.look_at(fighter.global_position + Vector3(0, 0.9, 0), Vector3.UP)
	cam.current = true
	for i in 30:
		await process_frame
	fighter.call("start_attack", 0)
	for f in 36:
		await physics_frame
		await RenderingServer.frame_post_draw
		if f in [0, 6, 11, 12, 18, 30]:
			var img := root.get_texture().get_image()
			DirAccess.make_dir_recursive_absolute("res://captures_slow_attack")
			img.save_png("res://captures_slow_attack/knight_f%d.png" % f)
			print("RENDER saved f", f, " size=", img.get_size(),
				" cur=", fighter.anim_player.current_animation,
				" pos=", fighter.anim_player.current_animation_position)
	print("RENDER DONE")
	quit(0)

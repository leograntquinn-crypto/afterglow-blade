extends SceneTree
## Mac 真窗口渲染截帧：普攻 f0/f3/f6/f10/f16 近景存 /tmp/knight_f*.png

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
	for f in 20:
		await physics_frame
		await RenderingServer.frame_post_draw
		if f in [0, 3, 6, 10, 16]:
			var img := root.get_texture().get_image()
			img.save_png("/tmp/knight_f%d.png" % f)
			print("RENDER saved f", f, " size=", img.get_size(),
				" cur=", fighter.anim_player.current_animation,
				" pos=", fighter.anim_player.current_animation_position)
	print("RENDER DONE")
	quit(0)

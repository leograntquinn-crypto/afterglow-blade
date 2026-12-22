extends SceneTree
func _init() -> void:
	var scene = (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	await physics_frame
	var fighter = scene.get("fighter")
	for i in 20:
		await physics_frame
	fighter.call("start_attack", 0)
	await physics_frame
	fighter.set_physics_process(false)
	scene.set_physics_process(false)
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.global_position = fighter.global_position + Vector3(2.4, 1.7, 3.2)
	cam.look_at(fighter.global_position + Vector3(0, 0.8, 0), Vector3.UP)
	cam.current = true
	DirAccess.make_dir_recursive_absolute("res://captures_slow_attack")
	var times := [0.70, 0.80, 0.90, 1.00, 1.15, 1.35]
	for i in times.size():
		fighter.anim_player.seek(times[i], true)
		fighter.anim_player.speed_scale = 0.0
		cam.current = true
		for j in 3:
			await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_png("res://captures_slow_attack/phase%d_t%.2f.png" % [i, times[i]])
		print("CAP phase", i, " t=", times[i])
	print("CAP DONE")
	quit(0)

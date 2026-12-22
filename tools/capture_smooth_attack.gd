extends SceneTree
## 流畅度截帧条：攻击全程+收招每 3 帧一张（fixed-fps 60 + Xvfb）。
func _init() -> void:
	var scene = (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	await physics_frame
	var fighter = scene.get("fighter")
	for i in 30:
		await physics_frame
		await process_frame
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.global_position = fighter.global_position + Vector3(2.2, 1.6, 3.0)
	cam.look_at(fighter.global_position + Vector3(0, 0.8, 0), Vector3.UP)
	cam.current = true
	DirAccess.make_dir_recursive_absolute("res://captures_smooth_attack")
	fighter.call("start_attack", 0)
	for f in 54:
		await physics_frame
		await process_frame
		if f % 3 == 0:
			cam.current = true
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			img.save_png("res://captures_smooth_attack/f%02d.png" % f)
			print("CAP f", f)
	print("CAP DONE")
	quit(0)

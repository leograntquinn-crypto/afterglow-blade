extends SceneTree
## 近景录制骑士动作：待机→跑→三连斩→格挡→待机。配合 --write-movie 使用。

func shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(path)
	print("SHOT ", path)

func wait_frames(n: int) -> void:
	for i in n:
		await physics_frame

func _init() -> void:
	var scene := (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	scene.set("manual_input_override", true)
	root.add_child(scene)
	await process_frame
	await physics_frame
	var rig = scene.get("_camera_rig")
	rig.set("distance_scale", 0.30)
	scene.set("_yaw", deg_to_rad(55.0))
	scene.set("_pitch", -deg_to_rad(18.0))
	rig.set("input_enabled", false)
	var fighter = scene.get("fighter")
	fighter.hp = 100
	await wait_frames(45) # 待机 0.75s
	await shot("/tmp/hero2_idle.png")
	fighter.direction = Vector3(1, 0, 0.35).normalized()
	await wait_frames(50)
	await shot("/tmp/hero2_run.png")
	await wait_frames(40) # 跑共 1.5s
	fighter.direction = Vector3.ZERO
	await wait_frames(25)
	# 三连斩：输入缓冲连段
	fighter.attack = true
	await wait_frames(3)
	fighter.attack = false
	await wait_frames(9)
	await shot("/tmp/hero2_atk1.png")
	fighter.attack = true
	await wait_frames(3)
	fighter.attack = false
	await wait_frames(19)
	await shot("/tmp/hero2_atk2.png")
	fighter.attack = true
	await wait_frames(3)
	fighter.attack = false
	await wait_frames(16)
	await shot("/tmp/hero2_atk3.png")
	await wait_frames(35)
	fighter.guard = true
	await wait_frames(45)
	await shot("/tmp/hero2_block.png")
	fighter.guard = false
	await wait_frames(60)
	print("CAPTURE DONE state=", fighter.state, " cur=", fighter.cur_anim)
	quit()

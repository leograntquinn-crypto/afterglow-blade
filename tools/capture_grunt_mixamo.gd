extends SceneTree
## 截帧：腐骨兵 Mixamo 攻击（Zombie 过头劈 / Mutant 横扫）+ 骑士收刀剑尖离地。
## 用法: DISPLAY=:99 godot --path . --rendering-driver opengl3 -s tools/capture_grunt_mixamo.gd

func _shot(path: String) -> void:
	for j in 3:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(path)
	print("CAP ", path)

func _init() -> void:
	DirAccess.make_dir_recursive_absolute("res://captures_grunt_mixamo")
	# ---- 骑士收刀（play3d 实机场景，侧面近景看剑尖离地）----
	var scene = (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	await physics_frame
	var fighter = scene.get("fighter")
	for i in 90:
		await physics_frame
	fighter.set_physics_process(false)
	scene.set_physics_process(false)
	var cam := Camera3D.new()
	scene.add_child(cam)
	var fp: Vector3 = fighter.global_position
	cam.global_position = fp + Vector3(2.6, 1.1, 0.6)
	cam.look_at(fp + Vector3(0, 0.45, 0), Vector3.UP)
	cam.current = true
	await _shot("res://captures_grunt_mixamo/knight_sheath_idle.png")
	# 跑步收刀：切 run 片段定格
	if fighter.anim_player.has_animation("run"):
		fighter.anim_player.play("run")
		fighter.anim_player.seek(0.35, true)
		fighter.anim_player.speed_scale = 0.0
		fighter.call("_apply_weapon_transform", 0.016)
		await _shot("res://captures_grunt_mixamo/knight_sheath_run.png")
	scene.queue_free()
	await process_frame
	await process_frame
	# ---- 腐骨兵 Mixamo 攻击（独立场景，1.7m 缩放同游戏）----
	var world := Node3D.new()
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	world.add_child(sun)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.08, 0.09, 0.12)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.5, 0.55, 0.65)
	env.environment = e
	world.add_child(env)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(12, 12)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.75, 0.78, 0.85)
	ground.material_override = gm
	world.add_child(ground)
	var model := (load("res://art/models/enemy_grunt.glb") as PackedScene).instantiate() as Node3D
	world.add_child(model)
	await process_frame
	model.scale = Vector3.ONE * 1.7
	var skel := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	skel.unique_name_in_owner = true
	var ap := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var baked = load("res://art/anims/grunt_mixamo_lib.res") as AnimationLibrary
	var lib := AnimationLibrary.new()
	for n in baked.get_animation_list():
		lib.add_animation(n, baked.get_animation(n).duplicate())
	var existing := ap.get_animation_library("")
	for n in lib.get_animation_list():
		existing.add_animation(n, lib.get_animation(n))
	var cam2 := Camera3D.new()
	world.add_child(cam2)
	cam2.global_position = Vector3(1.7, 1.35, 2.1)
	cam2.look_at(Vector3(0, 0.85, 0), Vector3.UP)
	cam2.current = true
	var shots := {
		"atk_zombie": [1.05, 1.30, 1.52, 1.75],
		"atk_mutant": [0.85, 1.05, 1.23, 1.50],
	}
	for clip in shots:
		ap.play(clip)
		for i in shots[clip].size():
			ap.seek(shots[clip][i], true)
			ap.speed_scale = 0.0
			cam2.current = true
			await _shot("res://captures_grunt_mixamo/%s_%d_t%.2f.png" % [clip, i, shots[clip][i]])
		ap.speed_scale = 1.0
	print("CAP DONE")
	quit(0)

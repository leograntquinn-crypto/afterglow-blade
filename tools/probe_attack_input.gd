extends SceneTree
## 普攻输入探针：模拟真实按键（单按/连按/间隔按），逐帧记录状态/动画/剑blend，
## 统计按键次数 vs 出刀次数（state 进入 attack 且 state_t==0 的次数）。
## 用法: godot --path . --fixed-fps 60 -s tools/probe_attack_input.gd -- [capture_dir]
var presses := 0
var swings := 0
var prev_state := ""
var prev_state_t := -1

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var cap_dir := args[0] if args.size() > 0 else ""
	if cap_dir != "":
		# 软件渲染加速：关阴影/MSAA（仅录制探针，不影响游戏设置）
		ProjectSettings.set_setting("rendering/lights_and_shadows/positional_shadow/atlas_size", 256)
		ProjectSettings.set_setting("rendering/anti_aliasing/quality/msaa_3d", 0)
		ProjectSettings.set_setting("rendering/scaling_3d/scale", 0.5)
	var scene_path := "res://scenes/play3d.tscn"
	var scene = (load(scene_path) as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	await physics_frame
	var fighter = scene.get("fighter")
	scene.set("manual_input_override", true)
	for i in 40:
		await physics_frame
		await process_frame
	var ap = fighter.anim_player
	print("ANIMS ", ap.get_animation_list())
	for n in ["attack1", "attack2", "attack3", "idle"]:
		if ap.has_animation(n):
			var a = ap.get_animation(n)
			print("CLIP ", n, " len=", a.length, " loop=", a.loop_mode, " tracks=", a.get_track_count())
	print("knight_mode=", fighter.knight_mode, " atk_from=", fighter.knight_atk_from)
	if cap_dir != "":
		# 软件渲染加速：隐藏雪原道具与敌人，只录主角+剑（游戏逻辑不变）
		var field = scene.get("_field")
		if field is Node3D:
			(field as Node3D).visible = false
		for e in scene.get("enemies"):
			if e is Node3D:
				(e as Node3D).visible = false
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.global_position = fighter.global_position + Vector3(2.4, 1.7, 3.2)
	cam.look_at(fighter.global_position + Vector3(0, 0.8, 0), Vector3.UP)
	cam.current = true
	if cap_dir != "":
		DirAccess.make_dir_recursive_absolute(cap_dir)
	# 按键计划: [起始帧, 持续帧] 单按@10, 连按@140/165/190, 间隔按@300/380
	var plan := [[10, 3], [140, 3], [165, 3], [190, 3], [300, 3], [380, 3]]
	var total := 480
	var frame_idx := 0
	for f in total:
		var down := false
		for p in plan:
			if f >= p[0] and f < p[0] + p[1]:
				down = true
			if f == p[0]:
				presses += 1
				print("PRESS f=", f)
		fighter.attack = down
		await physics_frame
		await process_frame
		var st: String = fighter.state
		var st_t: int = fighter.state_t
		if st == "attack" and (prev_state != "attack" or st_t < prev_state_t):
			swings += 1
			print("SWING #", swings, " f=", f, " atk_idx=", fighter.atk_idx,
				" blend=", snappedf(fighter.weapon_blend, 0.01))
		prev_state = st
		prev_state_t = st_t
		if f % 6 == 0:
			print("f=", f, " state=", st, "/", st_t, " anim=", fighter.cur_anim,
				" blend=", snappedf(fighter.weapon_blend, 0.01),
				" buf=", fighter.buf_attack_age, " buffered=", fighter.buffered)
		if cap_dir != "" and f % 6 == 0:
			cam.current = true
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			img.save_png("%s/f%04d.png" % [cap_dir, frame_idx])
			frame_idx += 1
	print("RESULT presses=", presses, " swings=", swings,
		" ", "PASS" if swings >= presses else "FAIL 每按未必出刀")
	quit(0 if swings >= presses else 1)

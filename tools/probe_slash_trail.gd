extends SceneTree
## 刀光脱节探针（Quinn 2026-12-22 判：刀挥刀的、刀光展示自己的）。
## 三段普攻逐帧记录：剑刃方向 vs 刀光扇面中心方向夹角、握柄到扇面中心距离、
## 扇面半径 vs 刃长；修复后改为量拖尾历史带与剑刃的贴合（最新采样点=当前刃根/刃尖）。
## 用法: godot --path . --fixed-fps 60 --rendering-driver opengl3 -s tools/probe_slash_trail.gd -- [capture_dir]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var cap_dir := args[0] if args.size() > 0 else ""
	if cap_dir != "":
		ProjectSettings.set_setting("rendering/lights_and_shadows/positional_shadow/atlas_size", 256)
		ProjectSettings.set_setting("rendering/anti_aliasing/quality/msaa_3d", 0)
	var scene = (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	await physics_frame
	var fighter = scene.get("fighter")
	scene.set("manual_input_override", true)
	for i in 40:
		await physics_frame
		await process_frame
	if cap_dir != "":
		var field = scene.get("_field")
		if field is Node3D:
			(field as Node3D).visible = false
		for e in scene.get("enemies"):
			if e is Node3D:
				(e as Node3D).visible = false
		DirAccess.make_dir_recursive_absolute(cap_dir)
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.global_position = fighter.global_position + Vector3(2.6, 1.9, 3.4)
	cam.look_at(fighter.global_position + Vector3(0, 0.8, 0), Vector3.UP)
	cam.current = true
	var fx = scene.get("fx")
	var max_angle := 0.0
	var max_center_dist := 0.0
	var fan_frames := 0
	var trail_frames := 0
	var max_trail_err := 0.0
	var max_pts := 0
	var cap_idx := 0
	# 三段连招：t=0/30/60 按 J（cancel 24f 后衔接）
	var plan := [0, 30, 60]
	for f in 150:
		fighter.attack = f in plan or (f - 1) in plan
		await physics_frame
		# 物理帧末采样点与剑刃同帧测量（_process 会推进动画，不能混测）
		var sword: Node3D = fighter.get("_sword")
		if sword == null:
			continue
		var blade: Vector3 = fighter.call("_sword_blade_dir")
		var grip: Vector3 = sword.global_position
		var tip: Vector3 = fighter.call("_sword_tip")
		# 旧扇面刀光
		if fx != null:
			for e in fx.get("_active"):
				if e.get("kind") == "slash":
					var root_node: Node3D = e.slot.root
					if not root_node.visible:
						continue
					var fan_dir: Vector3 = root_node.global_transform.basis.z.normalized()
					var ang := rad_to_deg(blade.angle_to(fan_dir))
					var cd := grip.distance_to(root_node.global_position)
					var radius: float = root_node.global_transform.basis.z.length()
					fan_frames += 1
					max_angle = maxf(max_angle, ang)
					max_center_dist = maxf(max_center_dist, cd)
					if f % 2 == 0:
						print("f=", f, " state=", fighter.state, "/", fighter.state_t,
							" atk=", fighter.atk_idx, " FAN angle_deg=", snappedf(ang, 0.1),
							" center_dist=", snappedf(cd, 0.01), " fan_radius=", snappedf(radius, 0.01),
							" blade_len=", snappedf(grip.distance_to(tip), 0.01),
							" blade_dir=", blade.snappedf(0.01), " fan_dir=", fan_dir.snappedf(0.01))
		# 新拖尾刀光
		var hist: Array = fighter.get("_trail_hist") if fighter.get("_trail_hist") != null else []
		if hist.size() >= 2:
			trail_frames += 1
			var newest: Array = hist[0]
			# 带宽=刃根到刃尖距离，应≈tip_dist-base_dist=1.32m（贴剑身全长）
			var band_len := (newest[0] as Vector3).distance_to(newest[1])
			var err := absf(band_len - 1.32)
			if fighter.state == "attack" and fighter.state_t >= 4 and fighter.state_t <= 24:
				max_trail_err = maxf(max_trail_err, err)
				max_pts = maxi(max_pts, hist.size())
			if f % 6 == 0:
				print("f=", f, " state=", fighter.state, "/", fighter.state_t,
					" atk=", fighter.atk_idx, " TRAIL pts=", hist.size(),
					" band_len=", snappedf(band_len, 0.001))
		await process_frame
		if cap_dir != "" and f % 2 == 0 and f >= 4 and f <= 104:
			cam.current = true
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			img.save_png("%s/f%03d.png" % [cap_dir, cap_idx])
			cap_idx += 1
	print("RESULT fan_frames=", fan_frames, " max_angle_deg=", snappedf(max_angle, 0.1),
		" max_center_dist=", snappedf(max_center_dist, 0.01),
		" trail_frames=", trail_frames, " max_band_err=", snappedf(max_trail_err, 0.001), " max_pts=", max_pts)
	if trail_frames > 0 and fan_frames == 0:
		var ok := max_trail_err < 0.02 and max_pts >= 10
		print("TRAIL ", "PASS" if ok else "FAIL 拖尾带宽/点数异常")
		quit(0 if ok else 1)
	else:
		print("FAN-REPRO max_angle_deg=", snappedf(max_angle, 0.1),
			" 脱节" if max_angle > 25.0 else " 未复现")
		quit(0)

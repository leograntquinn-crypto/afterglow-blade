extends SceneTree
## 武器挂载探针：收刀挂腰/拔刀过渡/自动收刀/走跑防穿模间距/手腕叠加角。
## 用法：godot --headless --path . --script res://tools/probe_weapon_mount.gd
## 末行：WEAPONMOUNT PASS / WEAPONMOUNT FAIL n

var fails: Array[String] = []

func ok(cond: bool, msg: String) -> void:
	print("WEAPONMOUNT ", "ok " if cond else "FAIL ", msg)
	if not cond:
		fails.append(msg)

func _init() -> void:
	call_deferred("_run")

func _seg_seg_dist(p1: Vector3, p2: Vector3, p3: Vector3, p4: Vector3) -> float:
	# 线段-线段最短距离（Ericson ClosestPtSegmentSegment）
	var d1 := p2 - p1
	var d2 := p4 - p3
	var r := p1 - p3
	var a := d1.dot(d1)
	var e := d2.dot(d2)
	var f := d2.dot(r)
	var s := 0.0
	var t := 0.0
	if a <= 0.000001 and e <= 0.000001:
		return r.length()
	if a <= 0.000001:
		t = clampf(f / e, 0.0, 1.0)
	else:
		var c := d1.dot(r)
		if e <= 0.000001:
			s = clampf(-c / a, 0.0, 1.0)
		else:
			var b := d1.dot(d2)
			var denom := a * e - b * b
			s = clampf((b * f - c * e) / denom, 0.0, 1.0) if denom > 0.000001 else 0.0
			t = (b * s + f) / e
			if t < 0.0:
				t = 0.0
				s = clampf(-c / a, 0.0, 1.0)
			elif t > 1.0:
				t = 1.0
				s = clampf((b - c) / a, 0.0, 1.0)
	return (p1 + d1 * s).distance_to(p3 + d2 * t)

func _bone_global(fighter: Node3D, bone_name: String) -> Vector3:
	var skel: Skeleton3D = fighter._skel
	var bi := skel.find_bone(bone_name)
	return skel.global_transform * skel.get_bone_global_pose(bi).origin

func _sword_segment(fighter: Node3D) -> Array:
	var sword: Node3D = fighter._sword
	var origin := sword.global_transform.origin
	var tip := sword.global_transform * Vector3(0, 0, -0.725)
	return [origin, tip]

func _min_clearance(fighter: Node3D) -> float:
	var seg := _sword_segment(fighter)
	var limbs := [["L_Thigh", "L_Calf"], ["R_Thigh", "R_Calf"],
		["L_Forearm", "L_Hand"], ["R_Forearm", "R_Hand"],
		["L_Calf", "L_Foot"], ["R_Calf", "R_Foot"]]
	var best := 999.0
	for pair in limbs:
		var d := _seg_seg_dist(seg[0], seg[1],
			_bone_global(fighter, pair[0]), _bone_global(fighter, pair[1]))
		best = minf(best, d)
	return best

func _run() -> void:
	var play = (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(play)
	for i in 30:
		await physics_frame
	var fighter: Node3D = play.fighter
	for e in play.enemies:
		e.global_position = fighter.global_position + Vector3(60, 5, 60)
		e.set_physics_process(false)
	ok(fighter._sword != null, "sword attached")
	# 初始悬浮：blend=0，剑在右后侧、刃尖朝上（Quinn 2026-12-22 选定悬浮剑）
	ok(fighter.weapon_blend == 0.0 and fighter.weapon_target == 0.0, "initial hovering")
	await process_frame
	var seg := _sword_segment(fighter)
	var to_sword: Vector3 = seg[0] - fighter.global_position
	var left: Vector3 = fighter.visual.global_transform.basis.x.normalized()
	ok(to_sword.dot(left) < -0.30, "hover right side=%.3f" % to_sword.dot(left))
	ok(to_sword.dot(fighter.forward()) < -0.20, "hover rear=%.3f" % to_sword.dot(fighter.forward()))
	var blade_dir: Vector3 = (seg[1] - seg[0]).normalized()
	ok(blade_dir.dot(Vector3.UP) > 0.85,
		"hover blade points up dot=%.3f" % blade_dir.dot(Vector3.UP))
	# 走/跑全程采样间距（收刀状态）
	var min_walk := 999.0
	var min_run := 999.0
	for anim_name in ["walk", "run"]:
		var anim: Animation = fighter.anim_player.get_animation(anim_name)
		var steps := 24
		for s in steps:
			fighter.anim_player.play(anim_name)
			fighter.anim_player.seek(anim.length * float(s) / float(steps), true)
			await process_frame
			await process_frame
			var d := _min_clearance(fighter)
			if anim_name == "walk":
				min_walk = minf(min_walk, d)
			else:
				min_run = minf(min_run, d)
	print("WEAPONMOUNT clearance walk=%.4f run=%.4f" % [min_walk, min_run])
	ok(min_walk > 0.02, "walk clearance>2cm got=%.4f" % min_walk)
	ok(min_run > 0.02, "run clearance>2cm got=%.4f" % min_run)
	fighter.anim_player.play("idle")
	# 拔刀：攻击开始 6 帧内 blend 到 1
	fighter.start_attack(0)
	var frames_to_draw := -1
	for i in 12:
		await physics_frame
		if fighter.weapon_blend >= 0.999 and frames_to_draw < 0:
			frames_to_draw = i + 1
	ok(frames_to_draw > 0 and frames_to_draw <= 7,
		"draw within 6 frames got=%d" % frames_to_draw)
	# 手腕叠加：蓄力帧后仰为正、接触帧下压为负
	fighter.state = "attack"
	fighter.state_t = fighter.contact_frame - 3
	var windup_angle: float = fighter._wrist_angle_deg()
	fighter.state_t = fighter.contact_frame
	var snap_angle: float = fighter._wrist_angle_deg()
	fighter.state_t = fighter.contact_frame + 6
	var recover_angle: float = fighter._wrist_angle_deg()
	print("WEAPONMOUNT wrist windup=%.1f snap=%.1f recover=%.1f" %
		[windup_angle, snap_angle, recover_angle])
	ok(windup_angle > 15.0, "wrist windup back angle=%.1f" % windup_angle)
	ok(snap_angle < -20.0, "wrist snap down angle=%.1f" % snap_angle)
	ok(absf(recover_angle) < 1.0, "wrist recovered angle=%.1f" % recover_angle)
	# 攻击结束 +0.8s 无输入自动收刀
	fighter.state = "idle"
	fighter.state_t = 0
	fighter.direction = Vector3.ZERO
	for i in 90:
		await physics_frame
	ok(fighter.weapon_target == 0.0 and fighter.weapon_blend <= 0.001,
		"auto hover after 0.8s blend=%.3f" % fighter.weapon_blend)
	# 格挡保持手持
	fighter.start_guard()
	for i in 10:
		await physics_frame
	ok(fighter.weapon_blend >= 0.999, "guard keeps drawn blend=%.3f" % fighter.weapon_blend)
	fighter.guard = false
	# 大招保持手持（收刀计时被推迟）
	fighter.state = "idle"
	fighter.state_t = 0
	fighter.notify_ult()
	for i in 60:
		await physics_frame
	ok(fighter.weapon_target == 1.0, "ult keeps drawn during cast")
	if fails.is_empty():
		print("WEAPONMOUNT PASS")
		quit(0)
	else:
		print("WEAPONMOUNT FAIL ", fails.size())
		quit(1)

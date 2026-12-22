extends SceneTree
## 诊断探针：Quinn Mac 实机普攻无动作 vs VM 正常。
## 用法: godot --headless --path . -s tools/probe_knight_attack.gd

func _init() -> void:
	print("PROBE engine=", Engine.get_version_info())
	var baked = load("res://art/anims/knight_mixamo_lib.res")
	print("PROBE baked_res=", baked, " type=", typeof(baked),
		" is_lib=", baked is AnimationLibrary)
	if baked is AnimationLibrary:
		print("PROBE baked_anims=", baked.get_animation_list())
		for n in baked.get_animation_list():
			var a: Animation = baked.get_animation(n)
			print("PROBE baked ", n, " tracks=", a.get_track_count(),
				" len=", a.length,
				" path0=", a.track_get_path(0) if a.get_track_count() > 0 else "NONE")
	var scene = (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	await physics_frame
	var fighter = scene.get("fighter")
	print("PROBE fighter=", fighter, " knight_mode=", fighter.get("knight_mode"),
		" model=", fighter.get("model_path"))
	var ap: AnimationPlayer = fighter.get("anim_player")
	print("PROBE anim_player=", ap, " root_node=", ap.root_node if ap else "NONE",
		" owner=", ap.owner if ap else "NONE")
	if ap:
		print("PROBE libs=", ap.get_animation_library_list())
		var names := ap.get_animation_list()
		print("PROBE anim_count=", names.size(), " has_attack1=", ap.has_animation("attack1"),
			" has_idle=", ap.has_animation("idle"), " has_run=", ap.has_animation("run"))
		for want in ["attack1", "attack2", "attack3", "idle", "run"]:
			if ap.has_animation(want):
				var a := ap.get_animation(want)
				var paths: Array = []
				for t in mini(5, a.get_track_count()):
					paths.append(str(a.track_get_path(t)))
				print("PROBE anim ", want, " tracks=", a.get_track_count(),
					" len=", a.length, " paths=", paths)
	var skels: Array = fighter.find_children("*", "Skeleton3D", true, false)
	print("PROBE skeleton_count=", skels.size())
	var skel: Skeleton3D = skels[0] if not skels.is_empty() else null
	if skel:
		var bones: Array = []
		for i in mini(20, skel.get_bone_count()):
			bones.append(skel.get_bone_name(i))
		print("PROBE skel name=", skel.name, " unique=", skel.unique_name_in_owner,
			" owner=", skel.owner, " path=", skel.get_path())
		print("PROBE bones20=", bones)
		print("PROBE bone_total=", skel.get_bone_count(),
			" RightHand=", skel.find_bone("RightHand"),
			" hand.r=", skel.find_bone("hand.r"),
			" Hips=", skel.find_bone("Hips"), " hips=", skel.find_bone("hips"))
	# 模拟普攻，采样右手骨骼全局位置
	var hand_idx := -1
	if skel:
		hand_idx = skel.find_bone("RightHand")
		if hand_idx < 0:
			hand_idx = skel.find_bone("hand.r")
	var p0 := Vector3.ZERO
	if skel and hand_idx >= 0:
		p0 = (skel.global_transform * skel.get_bone_global_pose(hand_idx)).origin
	print("PROBE hand_idx=", hand_idx, " p0=", p0)
	var rel0: Vector3 = p0 - fighter.global_position
	fighter.call("start_attack", 0)
	var samples := {}
	var max_disp := 0.0
	for f in 24:
		await physics_frame
		await process_frame
		if skel and hand_idx >= 0:
			var p: Vector3 = (skel.global_transform * skel.get_bone_global_pose(hand_idx)).origin
			max_disp = maxf(max_disp, (p - fighter.global_position).distance_to(rel0))
			if f + 1 in [6, 12, 18, 24]:
				samples[f + 1] = [p, (p - fighter.global_position).distance_to(rel0)]
		if f + 1 in [6, 12, 18, 24]:
			print("PROBE f", f + 1, " cur=", ap.current_animation if ap else "NONE",
				" playing=", ap.is_playing() if ap else false,
				" pos=", ap.current_animation_position if ap else -1,
				" speed=", ap.speed_scale if ap else -1,
				" sample=", samples.get(f + 1, "NONE"))
	print("PROBE max_hand_disp=", max_disp)
	print("PROBE RESULT ", "PASS" if max_disp > 0.15 else "FAIL_NO_MOTION")
	quit(0 if max_disp > 0.15 else 1)

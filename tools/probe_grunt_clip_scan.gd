extends SceneTree
## 探针：Zombie/Mutant 片段套腐骨兵骨架，扫右手速度峰值与剑尖轨迹。
## 用法: godot --headless --path . -s tools/probe_grunt_clip_scan.gd

func _init() -> void:
	var model := (load("res://art/models/enemy_grunt.glb") as PackedScene).instantiate() as Node3D
	root.add_child(model)
	await process_frame
	var skel := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	skel.unique_name_in_owner = true
	var ap := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	print("SCAN skel=", skel.name, " owner=", skel.owner, " ap_root=", ap.root_node)
	for src_name in ["zombie", "mutant"]:
		var src = load("res://art/anims/mixamo_%s.fbx" % src_name)
		print("SCAN src ", src_name, " type=", src, " is_lib=", src is AnimationLibrary)
		if src is AnimationLibrary and src.has_animation("mixamo_com"):
			var a: Animation = src.get_animation("mixamo_com").duplicate()
			print("SCAN ", src_name, " len=", a.length, " tracks=", a.get_track_count(),
				" path0=", a.track_get_path(0))
			var lib := AnimationLibrary.new()
			lib.add_animation(src_name, a)
			ap.add_animation_library("scan_" + src_name, lib)
			var hand := skel.find_bone("RightHand")
			var sock := skel.find_bone("socket_weapon.R")
			ap.play("scan_%s/%s" % [src_name, src_name])
			var prev := Vector3.ZERO
			var peak := 0.0
			var peak_t := 0.0
			var steps := int(a.length * 60.0)
			for i in steps + 1:
				var t := float(i) / 60.0
				ap.seek(t, true)
				await process_frame
				var hp: Vector3 = skel.global_transform * skel.get_bone_global_pose(hand).origin
				var sp: Vector3 = skel.global_transform * skel.get_bone_global_pose(sock).origin
				if i > 0:
					var v := hp.distance_to(prev) * 60.0
					if v > peak:
						peak = v
						peak_t = t
					if i % 10 == 0:
						print("SCAN ", src_name, " t=", snappedf(t, 0.01),
							" hand=", hp, " sock=", sp, " v=", snappedf(v, 0.01))
				prev = hp
			print("SCAN ", src_name, " PEAK v=", snappedf(peak, 0.01), " at t=", snappedf(peak_t, 0.001),
				" len=", snappedf(a.length, 0.001))
	quit()

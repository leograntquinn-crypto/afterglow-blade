extends SceneTree
## 诊断：剑刃世界方向 / 挂载位置 / weapon_blend（骑士主角）

func _fmt(v: Vector3) -> String:
	return "(%.2f,%.2f,%.2f)" % [v.x, v.y, v.z]

func _sample(fighter: Node, tag: String) -> void:
	var sword: Node3D = fighter.get("_sword")
	var attach: Node3D = fighter.get("_hand_attach")
	if sword == null:
		print("ORIENT ", tag, " sword=null")
		return
	var blade: Vector3 = sword.global_transform.basis.z.normalized() * -1.0
	var fwd: Vector3 = fighter.call("forward")
	var rel: Vector3 = sword.global_position - fighter.global_position
	var hand_rel := Vector3.ZERO
	if attach != null:
		hand_rel = attach.global_position - fighter.global_position
	print("ORIENT ", tag,
		" blend=%.2f" % float(fighter.get("weapon_blend")),
		" state=", fighter.get("state"), " t=", fighter.get("state_t"),
		" sword_rel=", _fmt(rel), " hand_rel=", _fmt(hand_rel),
		" blade=", _fmt(blade),
		" dot_fwd=%.2f" % blade.dot(fwd),
		" dot_up=%.2f" % blade.dot(Vector3.UP),
		" tip_rel=", _fmt(rel + blade * 1.7))

func _init() -> void:
	var scene = (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	await physics_frame
	var fighter = scene.get("fighter")
	# 剑几何包围盒（本地）
	var sword: Node3D = fighter.get("_sword")
	if sword != null:
		for mi in sword.find_children("*", "MeshInstance3D", true, false):
			var aabb: AABB = (mi as MeshInstance3D).get_aabb()
			print("ORIENT mesh ", mi.name, " aabb_pos=", _fmt(aabb.position),
				" aabb_size=", _fmt(aabb.size), " mi_xf=", (mi as Node3D).transform)
	var skel: Skeleton3D = fighter.get("_skel")
	if skel != null:
		for bn in ["handslot.r", "RightHand", "Hips"]:
			var bi := skel.find_bone(bn)
			if bi >= 0:
				var bp := skel.get_bone_global_pose(bi)
				print("ORIENT bone ", bn, " idx=", bi, " rest_origin=", _fmt(bp.origin),
					" basis_x=", _fmt(bp.basis.x.normalized()),
					" basis_y=", _fmt(bp.basis.z.normalized() * -1.0),
					" basis_z=", _fmt(bp.basis.z.normalized()))
	for i in 10:
		await physics_frame
	_sample(fighter, "idle_sheathed")
	for idx in 3:
		fighter.call("start_attack", idx)
		for f in 40:
			await physics_frame
			if f in [0, 4, 8, 11, 12, 18, 24, 35]:
				_sample(fighter, "atk%d_f%d" % [idx, f])
			if f == 11:
				var basis: Basis = fighter.call("_slash_basis")
				var blade: Vector3 = fighter.call("_sword_blade_dir")
				var vel: Vector3 = fighter.get("_sword_tip_vel")
				print("ORIENT atk%d slash_basis z_dot_blade=%.3f x_dot_vel=%.3f vel_len=%.2f" % [
					idx, basis.z.dot(blade),
					basis.x.dot(vel.normalized()) if vel.length() > 0.01 else 0.0,
					vel.length()])
		for i in 5:
			await physics_frame
	_sample(fighter, "after")
	print("ORIENT DONE")
	quit(0)

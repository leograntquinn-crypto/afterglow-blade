extends SceneTree
## 流畅度探针：逐帧采样右手/剑尖位置差分，定位跳变帧。
## 用法: godot --headless --path . -s tools/probe_smooth_attack.gd

var fighter: Node
var skel: Skeleton3D
var hand_idx := -1

func _sample() -> Array:
	var p: Vector3 = (skel.global_transform * skel.get_bone_global_pose(hand_idx)).origin
	var tip: Vector3 = fighter.call("_sword_tip")
	var base: Vector3 = fighter.global_position
	return [p - base, tip - base]

func _run(label: String, frames: int, schedule: Dictionary) -> void:
	var prev := _sample()
	var diffs: Array = []
	for f in frames:
		if schedule.has(f):
			fighter.call("start_attack", schedule[f])
		await physics_frame
		await process_frame
		var cur := _sample()
		var dh: float = cur[0].distance_to(prev[0])
		var dt: float = cur[1].distance_to(prev[1])
		diffs.append([f, dh, dt, str(fighter.get("state")), int(fighter.get("state_t")), str(fighter.get("cur_anim"))])
		prev = cur
	var sorted_h: Array = diffs.map(func(d): return d[1])
	sorted_h.sort()
	var med: float = sorted_h[sorted_h.size() / 2]
	print("SMOOTH ", label, " hand_diff median=", snappedf(med, 0.0001))
	var top := diffs.duplicate()
	top.sort_custom(func(a, b): return a[1] > b[1])
	for i in mini(8, top.size()):
		var d = top[i]
		print("SMOOTH ", label, " top f=", d[0], " hand=", snappedf(d[1], 0.0001),
			" tip=", snappedf(d[2], 0.0001), " state=", d[3], " state_t=", d[4], " anim=", d[5])
	# 末段逐帧
	for d in diffs:
		if d[0] >= frames - 16:
			print("SMOOTH ", label, " tail f=", d[0], " hand=", snappedf(d[1], 0.0001),
				" tip=", snappedf(d[2], 0.0001), " state=", d[3], " state_t=", d[4], " anim=", d[5])

func _init() -> void:
	var scene = (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	await physics_frame
	fighter = scene.get("fighter")
	var skels: Array = fighter.find_children("*", "Skeleton3D", true, false)
	skel = skels[0]
	hand_idx = skel.find_bone("RightHand")
	var ap: AnimationPlayer = fighter.get("anim_player")
	for n in ["attack1", "attack2", "attack3", "idle"]:
		if ap.has_animation(n):
			print("SMOOTH clip ", n, " len=", ap.get_animation(n).length,
				" loop=", ap.get_animation(n).loop_mode)
	# 待机稳定
	for f in 30:
		await physics_frame
		await process_frame
	# 单刀全程+收招回待机
	await _run("single", 70, {0: 0})
	for f in 30:
		await physics_frame
		await process_frame
	# 三连取消链（24f 取消点衔接，与实机 buffered 一致手动触发）
	await _run("combo", 110, {0: 0, 24: 1, 48: 2})
	quit()

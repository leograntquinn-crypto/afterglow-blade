extends SceneTree
## 探针：悬浮剑全程剑身最低点离地>20cm、与身体胶囊不相交、浮动幅度。
## 用法: godot --headless --path . -s tools/probe_hover_sword.gd

func _seg_point_dist(a: Vector3, b: Vector3, p: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return (a + ab * t).distance_to(p)

func _init() -> void:
	var scene = (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	await physics_frame
	var fighter = scene.get("fighter")
	scene.set_physics_process(false) # 防 play3d 输入覆盖 direction
	var sword: Node3D = fighter.get("_sword")
	print("HOVER fighter=", fighter, " knight=", fighter.get("knight_mode"), " sword=", sword)
	var min_low := 999.0
	var min_body := 999.0
	var y_min := 999.0
	var y_max := -999.0
	var samples := 0
	# 待机采样 + 模拟跑动（给方向输入让角色移动转身）
	for i in 900:
		await physics_frame
		if i == 300:
			fighter.set("direction", Vector3(0.7, 0, -0.7).normalized())
		if i == 600:
			fighter.set("direction", Vector3(-0.8, 0, 0.6).normalized())
		if sword == null or not is_instance_valid(sword):
			break
		if float(fighter.get("weapon_blend")) > 0.05:
			continue
		var tip: Vector3 = sword.global_transform * Vector3(0, 0, -0.725)
		var pommel: Vector3 = sword.global_transform * Vector3(0, 0, 0.18)
		var ground_y: float = fighter.global_position.y
		min_low = minf(min_low, minf(tip.y, pommel.y) - ground_y)
		# 身体胶囊轴 r=0.3 h=1.7：剑段到轴线最近距离
		var axis_a: Vector3 = fighter.global_position + Vector3.UP * 0.3
		var axis_b: Vector3 = fighter.global_position + Vector3.UP * 1.4
		var best := 999.0
		for s in 21:
			var p: Vector3 = pommel.lerp(tip, float(s) / 20.0)
			best = minf(best, _seg_point_dist(axis_a, axis_b, p))
		min_body = minf(min_body, best)
		y_min = minf(y_min, sword.global_position.y - ground_y)
		y_max = maxf(y_max, sword.global_position.y - ground_y)
		samples += 1
	print("HOVER samples=", samples, " min_low_rel=", snappedf(min_low, 0.003),
		" min_body_dist=", snappedf(min_body, 0.003),
		" bob_range=", snappedf(y_max - y_min, 0.003))
	var pass_all: bool = min_low > 0.20 and min_body > 0.30 and (y_max - y_min) > 0.03
	print("HOVER PASS=", pass_all)
	quit(0 if pass_all else 1)

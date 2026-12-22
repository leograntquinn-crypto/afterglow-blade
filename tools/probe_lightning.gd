extends SceneTree
## 雷击大招探针：SPEC_ULT 三段数值/峰值、落雷伤害结算、池回收、电弧缠绕。
## 用法：godot --headless --path . --script res://tools/probe_lightning.gd
## 末行：LIGHTNING PASS / LIGHTNING FAIL n

var fails: Array[String] = []

func ok(cond: bool, msg: String) -> void:
	print("LIGHTNING ", "ok " if cond else "FAIL ", msg)
	if not cond:
		fails.append(msg)

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var play = (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(play)
	for i in 30:
		await physics_frame
	var fx: Node3D = play.fx
	ok(fx != null, "fx pool present")
	if fx == null:
		print("LIGHTNING FAIL ", fails.size())
		quit(1)
		return
	# A4.1 大招三段 + A4.6 峰值
	ok(fx.SPEC_ULT.charge == 0.4 and fx.SPEC_ULT.burst == 0.12
		and fx.SPEC_ULT.residual == 0.8, "spec ult 0.40/0.12/0.80")
	ok(fx.SPEC_ULT.peak <= 3.0, "A4.6 ult peak<=3.0 got=%s" % fx.SPEC_ULT.peak)
	ok(fx._lightning_pool.size() == 2 and fx._arc_pool.size() == 4,
		"pool capacities lightning2 arc4")
	# 摆台：敌人摆到主角前方 3m，激活
	var fighter: Node3D = play.fighter
	var enemy: Node3D = play.enemies[0]
	enemy.global_position = fighter.global_position + Vector3(0, 0.1, -3.0)
	enemy.set_physics_process(true)
	enemy.cd = 9999
	for other in play.enemies.slice(1):
		other.global_position = fighter.global_position + Vector3(60, 5, 60)
	for i in 10:
		await physics_frame
	var hp0: int = enemy.hp
	ok(play.cast_lightning(), "cast_lightning accepted")
	var slot_busy := false
	for s in fx._lightning_pool:
		if s.busy:
			slot_busy = true
	ok(slot_busy, "lightning slot busy during charge")
	# 前摇 0.40s 内不应结算伤害
	for i in 18:
		await physics_frame
	ok(enemy.hp == hp0, "no damage during charge hp=%d" % enemy.hp)
	# 爆发帧后伤害结算（ult damage=40，敌人 60 血应剩 20 或已死于后续）
	for i in 20:
		await physics_frame
	ok(enemy.hp <= hp0 - 40, "strike damage applied hp %d->%d" % [hp0, enemy.hp])
	# 主干网格存在且峰值参数正确
	var mesh_ok := false
	var peak_ok := false
	for s in fx._lightning_pool:
		if s.busy and s.main_mi.mesh != null:
			mesh_ok = true
			peak_ok = float(s.main_mat.get_shader_parameter("peak")) <= 3.0
	ok(mesh_ok, "main bolt mesh generated")
	ok(peak_ok, "main bolt peak<=3.0")
	# 冷却中不可连发
	ok(not play.cast_lightning(), "cooldown blocks recast")
	# 小电弧缠绕可放出
	fx.spawn_arc_wrap(enemy.global_position + Vector3.UP, 0.9, 0.4)
	var arc_busy := false
	for s in fx._arc_pool:
		if s.busy:
			arc_busy = true
	ok(arc_busy, "arc wrap active")
	# 全程结束（0.40+0.12+0.80=1.32s）后池回收
	for i in 110:
		await physics_frame
	var all_free := true
	for s in fx._lightning_pool:
		if s.busy:
			all_free = false
	for s in fx._arc_pool:
		if s.busy:
			all_free = false
	ok(all_free, "pools recycled after residual")
	print("LIGHTNING ", "PASS" if fails.is_empty() else "FAIL %d" % fails.size())
	quit(0 if fails.is_empty() else 1)

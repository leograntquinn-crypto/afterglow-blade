extends SceneTree
## FX v1 探针：特效池/VfxSpec/预警/闪白/死亡消散/篝火火焰断言。
## 用法：godot --headless --path . --script res://tools/probe_fx.gd
## 末行：FX PASS / FX FAIL n

var fails: Array[String] = []

func ok(cond: bool, msg: String) -> void:
	print("FX ", "ok " if cond else "FAIL ", msg)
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
		print("FX FAIL ", fails.size())
		quit(1)
		return
	# A4.1 VfxSpec 三段数值
	ok(fx.SPEC_NORMAL.charge == 0.0 and fx.SPEC_NORMAL.burst == 0.06
		and fx.SPEC_NORMAL.residual == 0.20, "spec normal 0/0.06/0.20")
	ok(fx.SPEC_HEAVY.charge == 0.10 and fx.SPEC_HEAVY.burst == 0.08
		and fx.SPEC_HEAVY.residual == 0.35, "spec heavy 0.10/0.08/0.35")
	ok(fx.SPEC_NORMAL.peak <= 2.0 and fx.SPEC_HEAVY.peak <= 3.0,
		"A4.6 peak caps normal<=2 heavy<=3")
	# 池容量（A4.9 固定容量复用）
	ok(fx._slash_pool.size() == 8 and fx._spark_pool.size() == 12
		and fx._telegraph_pool.size() == 6, "pool capacities slash8 spark12 telegraph6")
	# 篝火火焰面片存在（2 篝火 × 2 火焰 + 2 灯笼 × 1 = 6）
	var flames := 0
	var stack: Array = [fx]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and n.material_override is ShaderMaterial:
			var sh: Shader = n.material_override.shader
			if sh != null and sh.resource_path.ends_with("fx_flame.gdshader"):
				flames += 1
		for c in n.get_children():
			stack.append(c)
	ok(flames == 6, "campfire+lantern flame quads=6 got=%d" % flames)
	# 刀光/火花/预警可放出并进入 active
	var fighter: Node3D = play.fighter
	var enemy: Node3D = play.enemies[0]
	fx.spawn_slash_spec(fighter.global_position + Vector3.UP, PI, fx.SPEC_NORMAL)
	fx.spawn_hit(fighter.global_position + Vector3.UP, Vector3.RIGHT, false)
	fx.spawn_telegraph(enemy, 2.0, Color(1.0, 0.55, 0.2, 1.0), 0.33)
	ok(fx._active.size() >= 2, "slash+telegraph active=%d" % fx._active.size())
	# 受击闪白 overlay
	enemy.set_physics_process(true)
	enemy.take_hit(1, Vector3.FORWARD, false)
	var flashed := false
	for m in enemy._meshes:
		if m.material_overlay != null:
			flashed = true
	ok(flashed and enemy.flash_t > 0, "enemy hit flash overlay on")
	# 死亡消散：触发 + 身体淡出 + DEATH_FRAMES 内移除
	enemy.take_hit(999, Vector3.FORWARD, true)
	ok(enemy._dissolved, "death dissolve started")
	var ref: WeakRef = weakref(enemy)
	for i in 45:
		await physics_frame
	var faded := false
	if is_instance_valid(ref.get_ref()):
		for m in ref.get_ref()._meshes:
			if m.transparency > 0.3:
				faded = true
	ok(faded, "corpse transparency fading mid-dissolve")
	for i in 40:
		await physics_frame
	ok(not is_instance_valid(ref.get_ref()), "corpse removed within death frames")
	print("FX PASS" if fails.is_empty() else "FX FAIL %d" % fails.size())
	quit(0 if fails.is_empty() else 1)

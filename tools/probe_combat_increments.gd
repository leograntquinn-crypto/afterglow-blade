extends SceneTree
## 战斗增量探针：格挡/弹反/反击/处决/闪避/令牌/韧性/Boss 破势断言（规格 D4/D6/D8/D10）。
## 用法：godot --headless --path . --script res://tools/probe_combat_increments.gd
## 末行：COMBATINC PASS / COMBATINC FAIL n

var fails: Array[String] = []
var stage: Node3D
var fighter: CharacterBody3D
var enemy: CharacterBody3D
var enemy2: CharacterBody3D
var enemy3: CharacterBody3D

func ok(cond: bool, msg: String) -> void:
	print("COMBATINC ", "ok " if cond else "FAIL ", msg)
	if not cond:
		fails.append(msg)

func _init() -> void:
	call_deferred("_run")

func _wait(n: int) -> void:
	for i in n:
		await physics_frame

func _reset_fighter() -> void:
	Engine.time_scale = 1.0
	fighter.hp = 100
	fighter.stamina = 100.0
	fighter.state = "idle"
	fighter.state_t = 0
	fighter.freeze_t = 0
	fighter.velocity = Vector3.ZERO
	fighter.position = Vector3(0, 0.05, 3)
	fighter.visual.rotation = Vector3(0, PI, 0) # 朝北 (-Z)
	fighter.direction = Vector3.ZERO
	fighter.attack = false
	fighter.jump = false
	fighter.guard = false
	fighter.dodge = false
	fighter.previous_attack = false
	fighter.previous_guard = false
	fighter.previous_dodge = false
	fighter.buf_attack_age = 999
	fighter.buf_counter_age = 999
	fighter.buf_guard_age = 999
	fighter.buf_dodge_age = 999
	fighter.empty_raise_count = 0
	fighter.last_empty_raise_frame = -9999
	fighter.last_guard_press_frame = -9999
	fighter.dodge_chain_count = 0
	fighter.dodge_chain_cooldown_t = 0
	fighter.close_counter_window()
	fighter.collision_mask = 1 | 4

func _reset_enemy(e: CharacterBody3D, pos: Vector3, rank_name := "normal", hp_value := 60) -> void:
	e.set_physics_process(false)
	e.configure_rank(rank_name, hp_value)
	e.hp = hp_value
	e.state = "idle"
	e.state_t = 0
	e.stun_t = 0
	e.break_t = 0
	e.freeze_t = 0
	e.cd = 9999
	e.chain_n = 0
	e.chain_age = 999
	e.break_gauge = 0.0
	e.boss_broken = false
	e.token_held = false
	e.token_hold_t = 0
	e.velocity = Vector3.ZERO
	e.position = pos
	e.visual.rotation = Vector3.ZERO # 朝南 (+Z)，面向主角
	e._update_hp_bar()

func _reset_all() -> void:
	stage._token_holders = {"melee": null, "ranged": null}
	stage._token_cooldowns = {"melee": 0, "ranged": 0}
	_reset_fighter()
	_reset_enemy(enemy, Vector3(0, 0.05, 1.4))
	_reset_enemy(enemy2, Vector3(-8, 0.05, -8))
	_reset_enemy(enemy3, Vector3(8, 0.05, -8))

func _raise_guard_to(frame: int) -> void:
	fighter.guard = true
	var guard := 0
	while guard < 60 and not (fighter.state == "guard_raise" and fighter.state_t >= frame):
		await physics_frame
		guard += 1

func _hold_guard_to_block() -> void:
	fighter.guard = true
	var guard := 0
	while guard < 80 and not (fighter.state == "block" and fighter.state_t >= 7):
		await physics_frame
		guard += 1

func _run() -> void:
	stage = (load("res://scenes/combat3d.tscn") as PackedScene).instantiate()
	root.add_child(stage)
	await _wait(5)
	stage.manual_input_override = true
	fighter = stage.fighter
	enemy = stage.enemies[0]
	enemy2 = stage.enemies[1]
	enemy3 = stage.enemies[2]

	# 1) D10 断言 1+7：举剑第 10 帧判定 -> 弹反；30 帧后攻击 -> 处决 48 伤 + 剑气。
	_reset_all()
	_reset_enemy(enemy2, Vector3(0, 0.05, -1.0))
	await _raise_guard_to(10)
	var result: String = fighter.take_hit(Vector3(0, 0, 1), 8, enemy)
	ok(result == "parry", "parry at raise frame10 result=%s" % result)
	ok(enemy.stun_t == 70, "parry enemy stun=70 got=%d" % enemy.stun_t)
	ok(fighter.stamina == 100.0 and fighter.hp == 100, "parry stamina/hp unchanged")
	ok(fighter.counter_window_t == 72 and fighter.counter_kind == "execute",
		"parry opens execute window72 got=%d/%s" % [fighter.counter_window_t, fighter.counter_kind])
	fighter.guard = false
	await _wait(30)
	fighter.attack = true
	await _wait(2)
	fighter.attack = false
	var guard := 0
	while guard < 60 and not (fighter.state == "execute" and fighter.state_t >= 3):
		await physics_frame
		guard += 1
	var dist: float = Vector2(enemy.position.x - fighter.position.x,
		enemy.position.z - fighter.position.z).length()
	ok(fighter.state == "execute" and absf(dist - 1.2) <= 0.08,
		"execute dash dist=1.2 got state=%s dist=%.3f" % [fighter.state, dist])
	guard = 0
	while guard < 80 and not (fighter.state == "execute" and fighter.state_t >= 10):
		await physics_frame
		guard += 1
	ok(absf(Engine.time_scale - 0.3) < 0.01,
		"execute slowmo at frame10 scale=%.3f" % Engine.time_scale)
	guard = 0
	while guard < 180 and enemy.hp > 12:
		await physics_frame
		guard += 1
	ok(enemy.hp == 12, "execute total damage48 hp=%d" % enemy.hp)
	guard = 0
	while guard < 120 and enemy2.hp > 48:
		await physics_frame
		guard += 1
	ok(enemy2.hp == 48, "sword wave damage12 hp=%d" % enemy2.hp)
	Engine.time_scale = 1.0

	# 2) D10 断言 2：举剑第 20 帧判定（按住）-> 格挡，体力 92，僵直 10；反击斩 24。
	_reset_all()
	await _hold_guard_to_block()
	result = fighter.take_hit(Vector3(0, 0, 1), 8, enemy)
	ok(result == "block", "block at raise frame20 result=%s" % result)
	ok(fighter.stamina == 92.0, "block stamina=92 got=%.1f" % fighter.stamina)
	ok(fighter.block_stagger_t == 10, "block stagger=10 got=%d" % fighter.block_stagger_t)
	ok(fighter.hp == 100 and fighter.counter_window_t == 51,
		"block no chip + counter window51 hp=%d window=%d" % [fighter.hp, fighter.counter_window_t])
	fighter.guard = false
	guard = 0
	while guard < 60 and not (fighter.state == "block_stagger" and fighter.state_t >= 4):
		await physics_frame
		guard += 1
	fighter.attack = true
	await _wait(2)
	fighter.attack = false
	ok(fighter.state == "counter", "counter slash triggered state=%s" % fighter.state)
	guard = 0
	while guard < 60 and enemy.hp > 36:
		await physics_frame
		guard += 1
	ok(enemy.hp == 36, "counter damage24 hp=%d" % enemy.hp)

	# 2b) D10 断言 8：反击窗口耗尽后按攻击 -> 普通第一段。
	_reset_all()
	await _hold_guard_to_block()
	fighter.take_hit(Vector3(0, 0, 1), 8, enemy)
	fighter.guard = false
	guard = 0
	while guard < 140 and fighter.counter_window_t > 0:
		await physics_frame
		guard += 1
	fighter.attack = true
	await _wait(2)
	fighter.attack = false
	ok(fighter.state == "attack" and fighter.atk_idx == 0,
		"expired counter window -> normal attack state=%s idx=%d" % [fighter.state, fighter.atk_idx])

	# 3) D10 断言 3：空举后 40 帧内再举，判定落第 8 帧 -> 格挡不是弹反。
	_reset_all()
	fighter.guard = true
	await _wait(2)
	fighter.guard = false
	guard = 0
	while guard < 80 and fighter.state != "idle":
		await physics_frame
		guard += 1
	ok(fighter.empty_raise_count == 1, "empty raise counted=%d" % fighter.empty_raise_count)
	await _raise_guard_to(8)
	result = fighter.take_hit(Vector3(0, 0, 1), 8, enemy)
	ok(result == "block" and fighter.parry_window_frames == 7,
		"empty-raise penalty window7 result=%s" % result)

	# 4) D10 断言 4：背后 90° 攻击 -> 普通受击，体力不变。
	_reset_all()
	_reset_enemy(enemy, Vector3(0, 0.05, 4.6))
	await _raise_guard_to(5)
	result = fighter.take_hit(Vector3(0, 0, -1), 8, enemy)
	ok(result == "hit" and fighter.hp == 92 and fighter.stamina == 100.0,
		"back attack hits hp=%d stamina=%.1f" % [fighter.hp, fighter.stamina])

	# 5) D10 断言 5：unblockable 落弹反窗 -> 普通受击。
	_reset_all()
	await _raise_guard_to(5)
	result = fighter.take_hit(Vector3(0, 0, 1), 8, enemy, {"unblockable": true})
	ok(result == "hit" and fighter.hp == 92 and fighter.stamina == 100.0,
		"unblockable hits hp=%d stamina=%.1f" % [fighter.hp, fighter.stamina])

	# 6) D10 断言 6：体力 5 格挡 8 -> 破防 60 帧，HP 少 4，破防中闪避无效。
	_reset_all()
	await _hold_guard_to_block()
	fighter.stamina = 5.0 # 规格断言的判定瞬间体力（格挡中回复已在上方场景覆盖）
	result = fighter.take_hit(Vector3(0, 0, 1), 8, enemy)
	ok(result == "guard_broken" and fighter.guard_broken_t == 60 and fighter.hp == 96,
		"guard broken result=%s t=%d hp=%d" % [result, fighter.guard_broken_t, fighter.hp])
	fighter.guard = false
	fighter.dodge = true
	await _wait(3)
	fighter.dodge = false
	await _wait(4)
	ok(fighter.state == "guard_broken", "dodge invalid while guard broken state=%s" % fighter.state)

	# 7) D10 断言 9 + D8：举剑第 5 帧闪避 -> 当帧进闪避；无敌帧内判定闪空。
	_reset_all()
	await _raise_guard_to(5)
	fighter.guard = false
	fighter.dodge = true
	await _wait(2)
	fighter.dodge = false
	ok(fighter.state == "dodge", "dodge cancels guard raise state=%s" % fighter.state)
	guard = 0
	while guard < 30 and fighter.state_t < 5:
		await physics_frame
		guard += 1
	result = fighter.take_hit(Vector3(0, 0, 1), 8, enemy)
	ok(result == "dodged" and fighter.hp == 100, "dodge iframes result=%s hp=%d" % [result, fighter.hp])

	# 8) D4 令牌：3 只腐骨兵在 2m 内，600 帧任意时刻 atk 近战数 <= 1。
	_reset_all()
	fighter.hp = 100
	var spots := [Vector3(0, 0.05, 1.2), Vector3(-1.56, 0.05, 3.9), Vector3(1.56, 0.05, 3.9)]
	for i in 3:
		var e: CharacterBody3D = stage.enemies[i]
		_reset_enemy(e, spots[i])
		e.cd = 0
		e.set_physics_process(true)
	var max_atk := 0
	var saw_atk := false
	var saw_circle := false
	for frame in 600:
		await physics_frame
		var atk_n := 0
		for e in stage.enemies:
			if is_instance_valid(e) and e.state == "atk":
				atk_n += 1
			if is_instance_valid(e) and e.state == "circle":
				saw_circle = true
		max_atk = maxi(max_atk, atk_n)
		saw_atk = saw_atk or atk_n > 0
	ok(saw_atk and max_atk <= 1, "token melee cap1 max_atk=%d saw_atk=%s" % [max_atk, saw_atk])
	ok(saw_circle, "token-denied enemies circle")

	# 9) D6 韧性：精英 30，轻击 10x2 只晃不硬直，第 3 下打空硬直 40。
	_reset_all()
	_reset_enemy(enemy, Vector3(0, 0.05, 1.4), "elite", 60)
	enemy.take_hit(12, Vector3(0, 0, -1), false, {"kind": "normal"})
	ok(enemy.poise == 20.0 and enemy.state != "hurt",
		"elite poise20 sway state=%s poise=%.1f" % [enemy.state, enemy.poise])
	enemy.take_hit(12, Vector3(0, 0, -1), false, {"kind": "normal"})
	ok(enemy.poise == 10.0 and enemy.state != "hurt",
		"elite poise10 sway state=%s poise=%.1f" % [enemy.state, enemy.poise])
	enemy.take_hit(12, Vector3(0, 0, -1), false, {"kind": "normal"})
	ok(enemy.poise == 0.0 and enemy.stun_t == 40 and enemy.state == "hurt",
		"elite poise broken stun40 poise=%.1f stun=%d" % [enemy.poise, enemy.stun_t])
	ok(enemy.poise_bar.visible, "elite poise bar visible")

	# 10) D10 断言 10：Boss 弹反破势 +18；打满 -> 硬直 150 + 处决窗口 150 + Boss HUD。
	_reset_all()
	_reset_enemy(enemy, Vector3(0, 0.05, 1.4), "boss", 500)
	await _raise_guard_to(5)
	result = fighter.take_hit(Vector3(0, 0, 1), 8, enemy)
	ok(result == "parry" and enemy.break_gauge == 18.0,
		"boss parry break=18 result=%s gauge=%.1f" % [result, enemy.break_gauge])
	fighter.guard = false
	enemy.add_break(82.0, "probe")
	ok(enemy.boss_broken and enemy.stun_t == 150,
		"boss broken stun150 stun=%d" % enemy.stun_t)
	ok(fighter.counter_window_t == 150 and fighter.counter_kind == "boss_execute",
		"boss execute window150 got=%d/%s" % [fighter.counter_window_t, fighter.counter_kind])
	stage._update_combat_hud()
	ok(stage._boss_layer.visible, "boss HUD visible")

	print("COMBATINC PASS" if fails.is_empty() else "COMBATINC FAIL %d" % fails.size())
	quit(0 if fails.is_empty() else 1)

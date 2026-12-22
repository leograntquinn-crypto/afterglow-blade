extends "res://scripts/arena3d.gd"
## 复用竞技场环境、相机与模型边界算法；不改原场景或主场景。
const Player3D := preload("res://scripts/player3d.gd")
const Enemy3D := preload("res://scripts/enemy3d.gd")
const Fx := preload("res://scripts/fx.gd")
const CombatConfig := preload("res://scripts/combat_config.gd")

signal combat_event(event_name: String, payload: Dictionary)
const CAPTURE_TIMES := [1.5, 3.5, 5.5, 8.0]
const TRAUMA_MAX := 0.6
const TRAUMA_DECAY := 1.8
const PLAYER_RADIUS := 0.3
const ENEMY_RADIUS := 0.32
const SEP_MAX := 0.08
var enemies: Array = []
var fx: Node3D # FX v1 特效池（scripts/fx.gd），player/enemy 经 stage.fx 调用
var fighter: CharacterBody3D
var verify_mode := false
var _trauma := 0.0
var _pulse := 0
var _health: ColorRect
var _result: Label
var _victory_t := -1.0
var _hits: Array = []
var _verify_tick := 0
var _verify_phase := 0
var _verify_victim: WeakRef
var _initialized := false
var _failures: Array[String] = []
var manual_input_override := false
var _stamina_bar: ColorRect
var _boss_layer: CanvasLayer
var _boss_name: Label
var _boss_hp_bar: ColorRect
var _boss_break_bar: ColorRect
var _token_holders: Dictionary = {"melee": null, "ranged": null}
var _token_cooldowns: Dictionary = {"melee": 0, "ranged": 0}
var _token_rng := RandomNumberGenerator.new()
var last_combat_event := ""
var last_combat_payload: Dictionary = {}

func _ready() -> void:
	Engine.time_scale = 1.0
	_token_rng.seed = 20261222
	var args := OS.get_cmdline_user_args()
	_demo = "--demo" in args
	_capture = "--capture" in args
	verify_mode = "--verify" in args
	_build_hud()
	fx = Fx.new()
	add_child(fx)
	_build_arena()
	fighter = Player3D.new()
	fighter.position = Vector3(0, 0.05, 3)
	add_child(fighter)
	fighter.setup(self)
	_hero = fighter
	_build_camera()
	for at in [Vector3(0, 0.05, -0.5), Vector3(-2, 0.05, -3), Vector3(2, 0.05, -4)]:
		var enemy := Enemy3D.new()
		enemy.position = at
		add_child(enemy)
		enemy.setup(self, fighter)
		enemies.append(enemy)
	_initialized = true
	if verify_mode:
		_verify_victim = weakref(enemies[0])
		enemies[0].position = fighter.position + Vector3.FORWARD * 1.6
		enemies[1].position.x = -20
		enemies[2].position.x = 20

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var bg := ColorRect.new()
	bg.position = Vector2(24, 24)
	bg.size = Vector2(204, 20)
	bg.color = Color(0.08, 0.04, 0.07)
	layer.add_child(bg)
	_health = ColorRect.new()
	_health.position = Vector2(26, 26)
	_health.size = Vector2(200, 16)
	_health.color = Color(0.8, 0.12, 0.2)
	layer.add_child(_health)
	var stamina_bg := ColorRect.new()
	stamina_bg.position = Vector2(24, 46)
	stamina_bg.size = Vector2(204, 10)
	stamina_bg.color = Color(0.05, 0.08, 0.06)
	layer.add_child(stamina_bg)
	_stamina_bar = ColorRect.new()
	_stamina_bar.position = Vector2(26, 48)
	_stamina_bar.size = Vector2(200, 6)
	_stamina_bar.color = Color(0.25, 0.85, 0.45)
	layer.add_child(_stamina_bar)
	var hint := Label.new()
	hint.text = "WASD 移动 | J 攻击/反击 | Q 格挡/弹反 | Shift 闪避 | Space 跳 | 拖动镜头"
	hint.position = Vector2(24, 60)
	layer.add_child(hint)
	_build_boss_hud()
	_result = Label.new()
	_result.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_result.add_theme_font_size_override("font_size", 52)
	layer.add_child(_result)


func _build_boss_hud() -> void:
	_boss_layer = CanvasLayer.new()
	_boss_layer.visible = false
	add_child(_boss_layer)
	_boss_name = Label.new()
	_boss_name.text = "BOSS"
	_boss_name.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_boss_name.offset_left = -220
	_boss_name.offset_right = 220
	_boss_name.offset_top = 42
	_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_name.add_theme_font_size_override("font_size", 20)
	_boss_layer.add_child(_boss_name)
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	bg.offset_left = -222
	bg.offset_right = 222
	bg.offset_top = 70
	bg.offset_bottom = 88
	bg.color = Color(0.08, 0.04, 0.07)
	_boss_layer.add_child(bg)
	_boss_hp_bar = ColorRect.new()
	_boss_hp_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_boss_hp_bar.offset_left = -220
	_boss_hp_bar.offset_right = 220
	_boss_hp_bar.offset_top = 72
	_boss_hp_bar.offset_bottom = 86
	_boss_hp_bar.color = Color(0.75, 0.08, 0.12)
	_boss_layer.add_child(_boss_hp_bar)
	var break_bg := ColorRect.new()
	break_bg.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	break_bg.offset_left = -222
	break_bg.offset_right = 222
	break_bg.offset_top = 90
	break_bg.offset_bottom = 100
	break_bg.color = Color(0.10, 0.08, 0.04)
	_boss_layer.add_child(break_bg)
	_boss_break_bar = ColorRect.new()
	_boss_break_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_boss_break_bar.offset_left = 0
	_boss_break_bar.offset_right = 0
	_boss_break_bar.offset_top = 91
	_boss_break_bar.offset_bottom = 99
	_boss_break_bar.color = Color(1.0, 0.68, 0.12)
	_boss_layer.add_child(_boss_break_bar)

func emit_combat_event(event_name: String, payload: Dictionary = {}) -> void:
	last_combat_event = event_name
	last_combat_payload = payload
	combat_event.emit(event_name, payload)

func set_execute_camera_scale(scale: float) -> void:
	if _camera_rig != null:
		_camera_rig.distance_scale = scale

func notify_boss_broken(boss: Node3D) -> void:
	emit_combat_event("boss_broken", {"boss": boss})
	if is_instance_valid(fighter) and fighter.has_method("open_counter_window"):
		fighter.open_counter_window("boss_execute", boss,
			CombatConfig.integer("guard", "counter_window_boss_break_frames", 150))

func _boss_enemy() -> Node3D:
	for enemy in enemies:
		if is_instance_valid(enemy) and enemy.hp > 0 and String(enemy.get("rank")) == "boss":
			return enemy
	return null

func _update_combat_hud() -> void:
	if is_instance_valid(fighter) and is_instance_valid(_stamina_bar):
		_stamina_bar.size.x = 200.0 * clampf(fighter.stamina / maxf(1.0, fighter.stamina_max), 0.0, 1.0)
		_stamina_bar.color = Color(0.95, 0.25, 0.18) if fighter.stamina <= 20.0 else Color(0.25, 0.85, 0.45)
	var boss := _boss_enemy()
	if _boss_layer != null:
		_boss_layer.visible = boss != null
	if boss != null:
		_boss_hp_bar.offset_right = -220.0 + 440.0 * clampf(float(boss.hp) / float(maxi(1, boss.max_hp)), 0.0, 1.0)
		var ratio := clampf(boss.break_gauge / maxf(1.0, boss.break_max), 0.0, 1.0)
		_boss_break_bar.offset_left = -220.0 * ratio
		_boss_break_bar.offset_right = 220.0 * ratio
		_boss_break_bar.color = Color(1.0, 0.86, 0.25) if boss.break_gauge >= CombatConfig.num("boss_break", "glow_threshold", 80.0) else Color(1.0, 0.68, 0.12)

func _read_fighter_input() -> void:
	if manual_input_override:
		return
	var input := Vector2(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)), float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
	fighter.direction = (Basis(Vector3.UP, _camera_rig.move_yaw()) * Vector3(input.x, 0, input.y)).normalized()
	fighter.attack = Input.is_key_pressed(KEY_J)
	fighter.jump = Input.is_key_pressed(KEY_SPACE)
	fighter.guard = Input.is_key_pressed(KEY_Q) \
		or Input.is_mouse_button_pressed(MOUSE_BUTTON_XBUTTON1) \
		or Input.is_joy_button_pressed(0, JOY_BUTTON_LEFT_SHOULDER)
	fighter.dodge = Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_K) \
		or Input.is_joy_button_pressed(0, JOY_BUTTON_B)

# D4 攻击令牌池：近战/远程各 1；精英无视令牌但压制小怪，Boss 独立并冻结小怪令牌。
func _token_kind(enemy: Node3D) -> String:
	return String(enemy.get("attack_kind")) if enemy != null else "melee"

func _active_elite_or_boss_attacking() -> bool:
	for enemy in enemies:
		if is_instance_valid(enemy) and enemy.hp > 0 and enemy.state == "atk" \
				and String(enemy.get("rank")) in ["elite", "boss"]:
			return true
	return false

func attack_token_available(enemy: Node3D) -> bool:
	if enemy == null or not is_instance_valid(enemy) or enemy.hp <= 0:
		return false
	if String(enemy.get("rank")) in ["elite", "boss"]:
		return true
	if is_instance_valid(fighter) and fighter.state == "execute":
		return false
	if _active_elite_or_boss_attacking():
		return false
	var kind := _token_kind(enemy)
	var holder: Variant = _token_holders.get(kind)
	if holder != null and is_instance_valid(holder) and holder != enemy and holder.hp > 0:
		return false
	return int(_token_cooldowns.get(kind, 0)) <= 0

func request_attack_token(enemy: Node3D) -> bool:
	if not attack_token_available(enemy):
		return false
	if String(enemy.get("rank")) in ["elite", "boss"]:
		return true
	_token_holders[_token_kind(enemy)] = enemy
	return true

func release_attack_token(enemy: Node3D, immediate := true) -> void:
	var kind := _token_kind(enemy)
	if _token_holders.get(kind) == enemy:
		_token_holders[kind] = null
		if immediate:
			_token_cooldowns[kind] = _token_rng.randi_range(
				CombatConfig.integer("attack_tokens", "next_applicant_delay_min_frames", 30),
				CombatConfig.integer("attack_tokens", "next_applicant_delay_max_frames", 60))

func _update_attack_tokens() -> void:
	for kind in _token_cooldowns.keys():
		_token_cooldowns[kind] = maxi(0, int(_token_cooldowns[kind]) - 1)
	for kind in _token_holders.keys():
		var holder: Variant = _token_holders[kind]
		if holder != null and (not is_instance_valid(holder) or holder.hp <= 0):
			_token_holders[kind] = null

func apply_hitstop(attacker: CharacterBody3D, victim: CharacterBody3D, heavy: bool) -> void:
	apply_hitstop_custom(attacker, victim, 6 if heavy else 4, 8 if heavy else 5)

func apply_hitstop_custom(attacker: CharacterBody3D, victim: CharacterBody3D,
		atk_freeze: int, vic_freeze: int) -> void:
	if attacker != null:
		attacker.freeze_t = maxi(attacker.freeze_t, atk_freeze)
	if victim != null:
		victim.freeze_t = maxi(victim.freeze_t, vic_freeze)

func _resolve_body_collisions() -> void:
	var bodies: Array = []
	if is_instance_valid(fighter):
		bodies.append(fighter)
	for e in enemies:
		if is_instance_valid(e) and e.hp > 0:
			bodies.append(e)
	for i in range(bodies.size()):
		var a: Node3D = bodies[i]
		var ar := float(a.get("body_radius"))
		for j in range(i + 1, bodies.size()):
			var b: Node3D = bodies[j]
			var br := float(b.get("body_radius"))
			var offset := b.global_position - a.global_position
			offset.y = 0.0
			var d := offset.length()
			var sum := ar + br
			if d > 0.001 and d < sum - 0.001:
				var push := minf(sum - d + 0.01, SEP_MAX)
				var n := offset / d
				a.global_position -= n * (push * 0.5)
				b.global_position += n * (push * 0.5)

func add_trauma(amount: float) -> void:
	_trauma = minf(_trauma + amount, TRAUMA_MAX)

func record_hit(index: int, before: int, after: int) -> void:
	if verify_mode:
		_hits.append([index, before - after])
		print("VERIFY combo ", index + 1, " hit: HP ", before, " -> ", after, " damage=", before - after)

func _physics_process(delta: float) -> void:
	if not _initialized or not is_instance_valid(fighter):
		return
	_time += delta
	if verify_mode:
		_drive_verify()
	elif _demo:
		_drive_combat_demo()
	elif not manual_input_override:
		_read_fighter_input()
	_update_attack_tokens()
	_update_combat_hud()
	if _demo:
		_yaw += delta * 0.16
	_update_camera()
	if is_instance_valid(_health):
		_health.size.x = 200.0 * fighter.hp / 100
	_resolve_body_collisions()
	var alive := false
	for enemy in enemies:
		if is_instance_valid(enemy) and enemy.hp > 0:
			alive = true
	if not alive and _victory_t < 0:
		_victory_t = _time
	if is_instance_valid(_result):
		_result.text = "肃清" if _victory_t >= 0 and _time - _victory_t <= 2 else ("败北" if fighter.hp <= 0 else "")

func _drive_combat_demo() -> void:
	var target: CharacterBody3D
	var nearest := INF
	for enemy in enemies:
		if is_instance_valid(enemy) and enemy.hp > 0:
			var distance: float = fighter.position.distance_to(enemy.position)
			if distance < nearest:
				nearest = distance
				target = enemy
	fighter.direction = Vector3.ZERO
	fighter.attack = false
	fighter.guard = false
	fighter.dodge = false
	if target:
		var offset: Vector3 = target.position - fighter.position
		offset.y = 0
		if nearest > 1.9:
			fighter.direction = offset.normalized()
		else:
			if fighter.state == "idle":
				fighter.visual.rotation.y = atan2(offset.x, offset.z)
			_pulse += 1
			fighter.attack = _pulse % 16 == 1

func _process(delta: float) -> void:
	if not _initialized or not is_instance_valid(_arm):
		return
	_trauma = maxf(_trauma - TRAUMA_DECAY * delta, 0)
	var camera := _camera_rig.get_child(0) as Camera3D
	var amplitude := _trauma * _trauma * 0.35
	camera.h_offset = sin(_time * 111) * amplitude
	camera.v_offset = sin(_time * 137 + 1.7) * amplitude
	if _capture and not _capturing and _shots < CAPTURE_TIMES.size() and _time >= CAPTURE_TIMES[_shots]:
		_capturing = true
		await RenderingServer.frame_post_draw
		var path := ProjectSettings.globalize_path("res://shotc_%d.png" % (_shots + 1))
		var error := get_viewport().get_texture().get_image().save_png(path)
		if error != OK:
			push_error("截帧失败：%s" % path)
			get_tree().quit(1)
			return
		print("combat3d: saved ", path)
		_shots += 1
		_capturing = false
		if _shots == CAPTURE_TIMES.size():
			get_tree().quit()

func _drive_verify() -> void:
	_verify_tick += 1
	fighter.attack = _verify_tick in [1, 12, 34]
	fighter.guard = false
	fighter.dodge = false
	if _verify_phase == 0 and _verify_tick >= 75:
		var victim = _verify_victim.get_ref() if _verify_victim != null else null
		var targets := enemies.filter(func(candidate): return is_instance_valid(candidate) and candidate != victim and candidate.hp > 0)
		if not is_instance_valid(victim) or targets.is_empty():
			print("VERIFY FAIL: missing verification enemies")
			get_tree().quit(1)
			return
		if _hits != [[0, 12], [1, 12], [2, 16]] or victim.hp != 20:
			_failures.append("三连段命中或伤害错误: %s" % str(_hits))
		# 独立重置链窗，用真实受击入口测试四次非重击。
		var enemy = targets[0]
		for i in range(4):
			enemy.take_hit(1, Vector3.FORWARD, false)
			print("VERIFY light ", i + 1, " stun=", enemy.stun_t, " break=", enemy.break_t)
		if enemy.break_t != 80 or enemy.chain_n != 0:
			_failures.append("四连击未触发80帧挣脱")
		var old_stun: int = enemy.stun_t
		enemy.take_hit(1, Vector3.FORWARD, false)
		if enemy.stun_t != old_stun:
			_failures.append("霸体轻击硬直错误")
		enemy.take_hit(1, Vector3.FORWARD, true)
		if enemy.state != "hurt" or enemy.stun_t != 20:
			_failures.append("重击未打断霸体")
		victim.take_hit(20, Vector3.FORWARD, true)
		print("VERIFY death HP=", victim.hp, " state=", victim.state)
		if victim.state != "down":
			_failures.append("敌人无法死亡")
		_verify_phase = 1
	if _verify_phase == 1 and _verify_tick >= 170:
		if _verify_victim != null and is_instance_valid(_verify_victim.get_ref()):
			_failures.append("死亡后未移除")
		print("VERIFY PASS" if _failures.is_empty() else "VERIFY FAIL: " + "; ".join(_failures))
		get_tree().quit(0 if _failures.is_empty() else 1)

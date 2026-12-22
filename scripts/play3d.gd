extends "res://scripts/combat3d.gd"
## 可玩 v1：三波波次制（3/4/5）+ 胜负结算 + R 重开 + 新镜头默认。
## 复用 combat3d 的 HUD、相机、顿帧与自动战斗驱动，只重写流程层。
## 场景集成包（2026-12-22）：灰盒竞技场换成 field_v5 雪原——出生点对齐
## layout 的 spawn 区，三波刷怪对齐 mob1 → mob2 → boss 战斗区，敌人
## 在玩家进入战斗区范围前休眠待命（不跨图追人），进入后激活。
## --demo 自动战斗；--god 玩家不受伤害（自动跑通全程用）；--capture 预定时刻截帧存 play_%d.png。

# Quinn 2026-12-22 测试替换：开源 CC0 Knight（KayKit）+ Mixamo 动捕验证管线；回滚改回 feisun_s2.glb
const HERO_MODEL := "res://art/models/knight_cc0.glb"
const FIELD_SCENE := "res://scenes/field_v5.tscn"
const LAYOUT_PATH := "res://data/field_v5_layout.json"
const WAVE_COUNTS := [3, 4, 5]
# 波次构成（2026-12-22 接入变体）：精英/弓手/祭司模型暂腐骨兵换色缩放占位
const WAVE_KINDS := [
	["grunt", "grunt", "grunt"],
	["grunt", "grunt", "archer", "priest"],
	["boss", "elite", "archer", "grunt", "grunt"],
]
const WAVE_ZONE_IDS := ["mob1", "mob2", "boss"]
const ZONE_NAMES := {
	"spawn": "出生点",
	"mob1": "雪原营地",
	"mob2": "冻溪营地",
	"boss": "Boss 场",
}
## 玩家距战斗区中心多近时激活该波敌人（米）。战斗区半径 13–22m，
## 取 26m 让玩家在区外缘就能看到敌人起身迎战，而不是贴脸才动。
const AGGRO_RANGE := 26.0
## 可活动区半宽（layout walkable core |x|,|z| <= 110），空气墙与玩家钳制共用。
const WALKABLE_HALF := 110.0
const INTERMISSION := 2.0
const PLAY_CAPTURE_TIMES := [2.0, 6.0, 12.0, 20.0]
## 道具遮挡淡出半径（米），按 field_v5.gd 的实例命名前缀匹配。
const OCCLUDER_RADII := {
	"torii_broken": 2.6,
	"torii": 3.4,
	"dead_trees": 1.3,
	"stone_groups": 2.0,
	"stone_lanterns": 0.8,
}

var god_mode := false
var jinyi_enabled := false
var wave := 0
var phase := "fighting"
var phase_t := 0.0
var clear_time := -1.0
var _wave_label: Label
var _field: Node3D
var _zones: Dictionary = {}
var _wave_zone_center := Vector2.ZERO
var _wave_active := false
var _ult_cd := 0.0
var _f_prev := false

func _ready() -> void:
	Engine.time_scale = 1.0
	_token_rng.seed = 20261222
	var args := OS.get_cmdline_user_args()
	_demo = "--demo" in args
	_capture = "--capture" in args
	god_mode = "--god" in args
	fx = Fx.new()
	add_child(fx)
	jinyi_enabled = "--jinyi" in args
	_load_zones()
	_build_hud()
	_build_play_hud()
	_build_field()
	fighter = Player3D.new()
	var spawn := _zone_center("spawn")
	fighter.position = Vector3(spawn.x, _ground_y(spawn.x, spawn.y) + 0.05, spawn.y)
	add_child(fighter)
	if ResourceLoader.exists(HERO_MODEL):
		fighter.model_path = HERO_MODEL
	fighter.bounds_half = WALKABLE_HALF - 0.75
	fighter.setup(self)
	_hero = fighter
	var weather := _field.get_node_or_null("Weather")
	if weather != null and weather.has_method("set_follow"):
		weather.set_follow(fighter)
	_build_camera()
	_pitch = -deg_to_rad(45.0)
	_distance = 16.0
	(_camera_rig.get_child(0) as Camera3D).fov = 38.0
	_update_camera()
	_initialized = true
	if fighter.anim_player:
		print("PLAY hero model=", fighter.model_path, " anims=", fighter.anim_player.get_animation_list())
	else:
		print("PLAY hero model=", fighter.model_path, " anims=NONE")
	_start_wave(1)

# ---------------------------------------------------------------------------
# 雪原接线：field_v5 场景实例 + 规格 C6.1 月光 + 篝火/石灯笼暖光 +
# 边界空气墙 + 道具遮挡淡出半径。地形/道具/雾团/Decal/飘雪全部来自
# field_v5.tscn 本身（装配见 docs/FIELD_V5_INTEGRATION_REPORT.md）。
# ---------------------------------------------------------------------------

func _load_zones() -> void:
	var f := FileAccess.open(LAYOUT_PATH, FileAccess.READ)
	if f == null:
		push_warning("play3d: layout missing: %s" % LAYOUT_PATH)
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("play3d: layout JSON invalid")
		return
	for zone in parsed.get("zones", []):
		var center: Array = zone["center"]
		_zones[String(zone["id"])] = {
			"center": Vector2(float(center[0]), float(center[1])),
			"radius": float(zone.get("radius", 12.0)),
		}

func _zone_center(id: String) -> Vector2:
	var zone: Dictionary = _zones.get(id, {})
	return zone.get("center", Vector2.ZERO)

func _zone_radius(id: String) -> float:
	var zone: Dictionary = _zones.get(id, {})
	return float(zone.get("radius", 12.0))

func _ground_y(x: float, z: float) -> float:
	if _field != null and _field.has_method("height_at"):
		return _field.height_at(x, z)
	return 0.0

func _build_field() -> void:
	var packed := load(FIELD_SCENE) as PackedScene
	_field = packed.instantiate() as Node3D
	_field.name = "FieldV5"
	add_child(_field)
	# PreviewCamera 是 field 场景的预览镜头，可玩场景用 CameraRig3D。
	var preview := _field.get_node_or_null("PreviewCamera")
	if preview != null:
		preview.queue_free()
	_build_moonlight()
	_build_warm_lights()
	_build_air_walls()
	_tag_occluder_radii()

func _build_moonlight() -> void:
	# 规格 C6.1：冷月光 (0.70,0.78,1.0) 能量 1.0、仰角 35°、PSSM 4 级、
	# 阴影距离 70m、体积雾能量 1.0。方位取侧逆光（默认镜头朝北时从西北来）。
	var moon := DirectionalLight3D.new()
	moon.name = "Moonlight"
	moon.light_color = Color(0.70, 0.78, 1.0)
	moon.light_energy = 1.0
	moon.light_volumetric_fog_energy = 1.0
	moon.shadow_enabled = true
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	moon.directional_shadow_max_distance = 70.0
	moon.directional_shadow_blend_splits = true
	moon.rotation_degrees = Vector3(-35.0, -35.0, 0.0)
	add_child(moon)

func _build_warm_lights() -> void:
	# 规格 A1.3：暖色点光挂在篝火/石灯笼点缀物上，体积雾能量 2.0（A1.2）。
	# 点位读 layout 单一事实源，与 field_v5.gd 的道具摆位同源。
	var f := FileAccess.open(LAYOUT_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var props: Dictionary = parsed.get("props", {})
	var holder := Node3D.new()
	holder.name = "WarmLights"
	add_child(holder)
	for entry in props.get("campfires", []):
		var pos: Array = entry["pos"]
		var at := Vector3(float(pos[0]), _ground_y(float(pos[0]), float(pos[1])) + 0.9, float(pos[1]))
		_add_warm_light(holder, at, Color(1.0, 0.45, 0.15), 2.5, 10.0, true)
	for entry in props.get("stone_lanterns", []):
		var pos: Array = entry["pos"]
		var at := Vector3(float(pos[0]), _ground_y(float(pos[0]), float(pos[1])) + 1.3, float(pos[1]))
		_add_warm_light(holder, at, Color(1.0, 0.6, 0.3), 1.6, 7.0, false)

func _add_warm_light(holder: Node3D, at: Vector3, color: Color, energy: float, range_m: float, flame: bool) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = color
	light.light_energy = energy
	light.omni_range = range_m
	light.light_volumetric_fog_energy = 2.0
	holder.add_child(light)
	# FX v1：篝火 = 火焰面片+光晕+余烬，石灯笼 = 小火焰+光晕
	#（此前只有发光球体）。at 为光源点：篝火地面在 at 下方 0.9m，
	# 灯笼 at 即灯室中心。
	if flame:
		fx.make_campfire(at - Vector3.UP * 0.78)
	else:
		fx.make_lantern(at)

func _build_air_walls() -> void:
	# 可活动区外围空气墙：山环在视觉上收口，碰撞上用四面隐形墙兜底，
	# 防玩家翻过缓坡跑出地图。墙高 24m 覆盖边缘地形起伏。
	var holder := Node3D.new()
	holder.name = "AirWalls"
	add_child(holder)
	var span := WALKABLE_HALF * 2.0 + 2.0
	var walls := [
		[Vector3(0.0, 8.0, -WALKABLE_HALF - 0.5), Vector3(span, 24.0, 1.0)],
		[Vector3(0.0, 8.0, WALKABLE_HALF + 0.5), Vector3(span, 24.0, 1.0)],
		[Vector3(-WALKABLE_HALF - 0.5, 8.0, 0.0), Vector3(1.0, 24.0, span)],
		[Vector3(WALKABLE_HALF + 0.5, 8.0, 0.0), Vector3(1.0, 24.0, span)],
	]
	for i in walls.size():
		var body := StaticBody3D.new()
		body.name = "AirWall_%d" % i
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = walls[i][0]
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = walls[i][1]
		collision.shape = shape
		body.add_child(collision)
		holder.add_child(body)

func _tag_occluder_radii() -> void:
	# field_v5.gd 已把 46 个道具注册进 occluder 组；这里按类别给淡出半径，
	# _build_camera 标记时会读 fade_radius meta。torii_broken 必须先于 torii 匹配。
	for node in get_tree().get_nodes_in_group("occluder"):
		for prefix in OCCLUDER_RADII.keys():
			if String(node.name).begins_with(prefix):
				node.set_meta("fade_radius", OCCLUDER_RADII[prefix])
				break

func _build_play_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_wave_label = Label.new()
	_wave_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_wave_label.offset_top = 14
	_wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wave_label.add_theme_font_size_override("font_size", 22)
	layer.add_child(_wave_label)
	var hint2 := Label.new()
	hint2.text = "R 重新开始 | Q 格挡/弹反 | Shift 闪避 | 弹反后按 J 处决 | F 雷击大招"
	hint2.position = Vector2(24, 82)
	layer.add_child(hint2)

func _start_wave(n: int) -> void:
	wave = n
	enemies.clear()
	var count: int = WAVE_COUNTS[n - 1]
	var zone_id: String = WAVE_ZONE_IDS[n - 1]
	_wave_zone_center = _zone_center(zone_id)
	_wave_active = false
	var ring := minf(_zone_radius(zone_id) * 0.55, 9.0)
	for i in count:
		var a := TAU * float(i) / float(count) + float(n) * 0.7
		var ex := _wave_zone_center.x + sin(a) * ring
		var ez := _wave_zone_center.y + cos(a) * ring
		var enemy := Enemy3D.new()
		enemy.position = Vector3(ex, _ground_y(ex, ez) + 0.05, ez)
		add_child(enemy)
		var ekind: String = WAVE_KINDS[n - 1][i]
		enemy.setup(self, fighter, false, ekind == "boss", ekind)
		# 休眠待命：玩家进入战斗区范围前不追人（动画仍播 idle）。
		enemy.set_physics_process(false)
		enemies.append(enemy)
	if jinyi_enabled and n == 2:
		var jinyi := Enemy3D.new()
		var jx := _wave_zone_center.x + 4.0
		var jz := _wave_zone_center.y + 4.0
		jinyi.position = Vector3(jx, _ground_y(jx, jz) + 3.0, jz)
		add_child(jinyi)
		jinyi.setup(self, fighter, true)
		jinyi.set_physics_process(false)
		enemies.append(jinyi)
	phase = "fighting"
	phase_t = 0.0
	_result.text = ""
	print("PLAY wave ", n, " start count=", count, " zone=", zone_id, " kinds=", WAVE_KINDS[n - 1])

func _activate_wave() -> void:
	_wave_active = true
	for e in enemies:
		if is_instance_valid(e):
			e.set_physics_process(true)
	print("PLAY wave ", wave, " active zone=", WAVE_ZONE_IDS[wave - 1])

func _alive_count() -> int:
	var alive := 0
	for e in enemies:
		if is_instance_valid(e) and e.hp > 0:
			alive += 1
	return alive

func _physics_process(delta: float) -> void:
	if not _initialized or not is_instance_valid(fighter):
		return
	_time += delta
	if _demo:
		_drive_combat_demo()
	elif (phase == "fighting" or phase == "intermission") and not manual_input_override:
		_read_fighter_input()
	_update_attack_tokens()
	_update_combat_hud()
	if _demo:
		_yaw += delta * 0.16
	if god_mode and is_instance_valid(fighter):
		fighter.hp = 100 # player3d MAX_HP
	if phase == "won" or phase == "lost":
		fighter.direction = Vector3.ZERO
		fighter.attack = false
		fighter.jump = false
		fighter.guard = false
		fighter.dodge = false
	if phase == "fighting" and not _wave_active:
		var flat := Vector2(fighter.position.x, fighter.position.z)
		if flat.distance_to(_wave_zone_center) <= AGGRO_RANGE:
			_activate_wave()
	_update_camera()
	if is_instance_valid(_health):
		_health.size.x = 200.0 * float(fighter.hp) / 100.0
	_ult_cd = maxf(_ult_cd - delta, 0.0)
	var f_now := Input.is_key_pressed(KEY_F)
	if f_now and not _f_prev and not _demo and phase == "fighting":
		cast_lightning()
	_f_prev = f_now
	if Input.is_key_pressed(KEY_R):
		get_tree().reload_current_scene()
		return
	_flow(delta)
	if is_instance_valid(_wave_label):
		var zone_name: String = ZONE_NAMES.get(WAVE_ZONE_IDS[wave - 1], "")
		if phase == "fighting" and not _wave_active:
			var flat := Vector2(fighter.position.x, fighter.position.z)
			_wave_label.text = "第 %d / %d 波 · 前往%s（%d 米）" % [wave, WAVE_COUNTS.size(), zone_name, int(flat.distance_to(_wave_zone_center))]
		else:
			_wave_label.text = "第 %d / %d 波 · %s · 余敌 %d" % [wave, WAVE_COUNTS.size(), zone_name, _alive_count()]


# ---------------------------------------------------------------------------
# 觉醒大招（F 键，Quinn 令去雷电视觉后为冲击波）：锁定最近敌人落点，无目标时打主角前方。
# 节奏/数值读 data/combat_frames.json 的 ult 段（A4.1 大招 0.40/0.12/0.80），
# 伤害在爆发帧由 fx 回调结算；冻结帧数据不动。
# ---------------------------------------------------------------------------

func cast_lightning() -> bool:
	if _ult_cd > 0.0 or fx == null:
		return false
	var range_m := CombatConfig.num("ult", "target_range_m", 12.0)
	var best: Node3D = null
	var best_d := range_m
	for e in enemies:
		if is_instance_valid(e) and e.hp > 0:
			var d := fighter.global_position.distance_to(e.global_position)
			if d < best_d:
				best_d = d
				best = e
	var pos: Vector3
	if best != null:
		pos = best.global_position
	else:
		pos = fighter.global_position + fighter.forward() * 4.0
	pos.y = _ground_y(pos.x, pos.z) + 0.05
	if fx.spawn_lightning(pos, _lightning_strike):
		if fighter.has_method("notify_ult"):
			fighter.notify_ult() # 大招期间保持拔刀手持
		_ult_cd = CombatConfig.num("ult", "cooldown_sec", 6.0)
		print("ULT lightning cast at ", pos)
		return true
	return false

func _lightning_strike(pos: Vector3) -> void:
	var radius := CombatConfig.num("ult", "radius_m", 3.2)
	var dmg := CombatConfig.integer("ult", "damage", 40)
	for e in enemies:
		if not is_instance_valid(e) or e.hp <= 0:
			continue
		var offset: Vector3 = e.global_position - pos
		offset.y = 0.0
		if offset.length() <= radius + 0.4:
			var dir := offset.normalized() if offset.length() > 0.05 else Vector3.FORWARD
			e.take_hit(dmg, dir, true, {
				"kind": "ult",
				"force_stun_frames": CombatConfig.integer("ult", "stun_frames", 40),
				"knockback_m": CombatConfig.num("ult", "knockback_m", 2.2),
				"knockback_frames": CombatConfig.integer("ult", "knockback_frames", 16),
			})
	if has_method("add_trauma"):
		add_trauma(0.45)

func _flow(delta: float) -> void:
	if phase == "fighting":
		if fighter.hp <= 0:
			phase = "lost"
			phase_t = 0.0
			_result.text = "败北\n按 R 重新开始"
			print("PLAY defeat wave=", wave, " time=", _time)
			return
		if _alive_count() == 0:
			if wave >= WAVE_COUNTS.size():
				phase = "won"
				phase_t = 0.0
				clear_time = _time
				_result.text = "肃清\n用时 %d 秒 · 按 R 再来一局" % int(clear_time)
				print("PLAY VICTORY time=", clear_time)
			else:
				phase = "intermission"
				phase_t = 0.0
				_result.text = "第 %d 波 · 肃清" % wave
				print("PLAY wave ", wave, " cleared")
	elif phase == "intermission":
		phase_t += delta
		if phase_t >= INTERMISSION:
			_start_wave(wave + 1)
	elif _demo and (phase == "won" or phase == "lost"):
		phase_t += delta
		if phase_t >= 1.5:
			get_tree().quit(0 if phase == "won" else 1)

func _process(delta: float) -> void:
	if not _initialized or not is_instance_valid(_camera_rig):
		return
	_trauma = maxf(_trauma - TRAUMA_DECAY * delta, 0.0)
	var camera := _camera_rig.get_child(0) as Camera3D
	var amplitude := _trauma * _trauma * 0.35
	camera.h_offset = sin(_time * 111) * amplitude
	camera.v_offset = sin(_time * 137 + 1.7) * amplitude
	if _capture and not _capturing and _shots < PLAY_CAPTURE_TIMES.size() and _time >= PLAY_CAPTURE_TIMES[_shots]:
		_capturing = true
		await RenderingServer.frame_post_draw
		var path := ProjectSettings.globalize_path("res://play_%d.png" % (_shots + 1))
		var error := get_viewport().get_texture().get_image().save_png(path)
		if error != OK:
			push_error("截帧失败：%s" % path)
			get_tree().quit(1)
			return
		print("play3d: saved ", path)
		_shots += 1
		_capturing = false
		if _shots == PLAY_CAPTURE_TIMES.size() and not _demo:
			get_tree().quit()

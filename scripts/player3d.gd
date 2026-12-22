extends CharacterBody3D
## 3D 玩家；所有帧计数以 60Hz 物理帧运行。
const CombatConfig := preload("res://scripts/combat_config.gd")
const MOVE_SPEED := 4.2
const RUN_CLIP_SPEED := 4.2 # S2 run 按 A 路线重做后自然速度实测 4.20 m/s（4b），播放倍率 = 4.2/4.2 = 1.0，第 1 轮临时补丁就此恢复
const ATTACK1_PLAY_SPEED := 2.71 # attack1 片段 0.875s、接触帧 6.5@24fps=0.271s；对齐代码 CONTACT_FRAME 6/60=0.1s → 0.271/0.1=2.71，从 0 起播第一刀完整可见
const ATTACK2_PLAY_SPEED := 6.70
const ATTACK2_PLAY_FROM := 1.42 # 蓄力返工 2026-12-22：1.42+6.70*0.1=2.09s=片段 f50.2 接触对齐 CONTACT_FRAME 6；旧 1.30/7.42 手速峰值落在接触帧之后（游戏帧增量 g6=0.309<g7=0.331），新参数蓄力减速停顿→爆发峰值在接触帧（g5=0.147→g6=0.379，资产侧量测）
const ACCEL := 28.0 # 起步/停步加速度（Fable 指导 ②.1：25–30 m/s²，约 0.15s 到满速/停稳）
const JUMP_SPEED := 5.2
const GRAVITY := 15.68
const TURN_SPEED := 10.0
const MAX_HP := 100
const ATTACK_FRAMES := 22
const CANCEL_FRAME := 10
const CONTACT_FRAME := 6
const REACH := 2.1
const HALF_ANGLE := 70.0
const DAMAGE := [12, 12, 16]
const HURT_FRAMES := 12
const KNOCKBACK := 1.2
const BODY_RADIUS := 0.3
const ATTACK_BUFFER := 16
const JUMP_BUFFER := 8
const MAGNET_RADIUS := 4.0
const MAGNET_HALF_ANGLE := 60.0
const MAGNET_STANDOFF := 1.52
const MAGNET_SEG := [2.0, 2.0, 2.6]
const MAGNET_NO_TARGET := 0.28
var stage: Node
var model_path := "res://art/models/feisun_gen4.glb"
var visual: Node3D
var hp := MAX_HP
var state := "idle"
var state_t := 0
var atk_idx := 0
var buffered := false
var direction := Vector3.ZERO
var attack := false
var jump := false
var guard := false
var dodge := false
var previous_attack := false
var previous_jump := false
var previous_guard := false
var previous_dodge := false
var freeze_t := 0
var buf_attack_age := 999
var buf_jump_age := 999
var buf_guard_age := 999
var buf_dodge_age := 999
var buf_counter_age := 999
var frame_t := 0
var stamina := 100.0
var stamina_max := 100.0
var stamina_regen_delay_t := 0
var block_stagger_t := 0
var block_stagger_duration := 10
var _raise_counted := false
var active_counter_kind := ""
var counter_open_frame := -9999
var dodge_idle_t := 0
var guard_broken_t := 0
var parry_window_frames := 13
var parry_connected := false
var empty_raise_count := 0
var last_empty_raise_frame := -9999
var last_guard_press_frame := -9999
var counter_window_t := 0
var counter_kind := ""
var counter_target: Node3D
var last_guard_result := ""
var guard_slide_dir := Vector3.ZERO
var guard_slide_dist := 0.0
var guard_slide_t := 0
var dodge_dir := Vector3.FORWARD
var dodge_chain_count := 0
var dodge_chain_cooldown_t := 0
var counter_move_from := Vector3.ZERO
var counter_move_to := Vector3.ZERO
var counter_move_total := 0.0
var counter_downgraded := false
var _execute_frame_acc := 0.0
var _execute_slow_start_msec := 0
var _sword_waves: Array = []
var _counter_ring: MeshInstance3D
var _counter_prompt: Label3D
var anim_speed := 1.0
var atk1_speed := ATTACK1_PLAY_SPEED
var atk1_from := 0.0
var atk2_speed := ATTACK2_PLAY_SPEED
var atk2_from := ATTACK2_PLAY_FROM
# Knight CC0 测试主角（Mixamo 动捕）：三段单劈片段起播点（手速峰值-0.22s，
# 峰值对齐接触帧 6）与前摇慢/打击快/收招慢速度曲线。Quinn 2026-12-22 判
# 「没有动作」后修复：旧版 combo 4.6 倍速 + 同名片段不重启 + 0.12s 混合。
var knight_mode := false
# Quinn 2026-12-22 令调慢普攻「没必要那么快，正常一些」：接近 Mixamo 原速，
# 总时长 36f=0.60s/刀，接触帧 12，24f 起可提前取消衔接下一段（连招约 0.40s/段）。
# 参数 data/combat_frames.json knight_attack 段；S2 冻结帧 22/6/10 不变。
var attack_frames := ATTACK_FRAMES
var contact_frame := CONTACT_FRAME
var cancel_frame := CANCEL_FRAME
# 起播相位按刃向扫描对齐（tools/probe_clip_scan.gd）：刃向朝前峰值
# downward t≈0.90 / horizontal t≈1.00 / backhand t≈1.10，
# 前摇 12f×1.0 倍速推进 0.20s，起播点=峰值-0.20。
var knight_atk_from := [0.70, 0.80, 0.90]
var knight_atk_speeds := [1.0, 1.3, 0.9] # f0-11 前摇 / f12-23 打击 / f24-35 收招
# Quinn 2026-12-22 判「最后一帧割裂、动作不流畅」：探针实测起手帧右手跳
# 0.73m、取消衔接跳 0.67m、收招回待机 0.16m/帧（中段正常最大 0.067m），
# 主因混合 0.03s 太短。修法：起手/取消混合 0.12s、收招提前 8f 以 0.35s
# 混合回待机、速度曲线分段边界 smoothstep 过渡。参数 json knight_attack。
var knight_blend_start := 0.12
var knight_blend_recover := 0.35
var knight_recover_blend_frame := 28
var knight_speed_smooth_frames := 4.0
var magnet_target: Node3D
var magnet_remaining := 0.0
var magnet_dir := Vector3.FORWARD
var shake_t := 0
var shake_amp := 0.0
var shake_dir := Vector3.FORWARD
var spring_runtime: Node
var spring_count := 0
var body_radius := BODY_RADIUS
var flash_t := 0
var flash: StandardMaterial3D
var snow_emitter: CPUParticles3D
var _sword_mats: Array = [] # A4.8 出招剑身发光
var anim_player: AnimationPlayer
var cur_anim := ""
# 武器挂载状态机（业界常规收刀/拔刀）：blend 0=收刀挂左腰，1=手持。
# 剑节点不换父级，每帧在腰挂/手挂全局变换间插值（_apply_weapon_transform）。
var weapon_blend := 0.0
var weapon_target := 0.0
var _weapon_idle_frames := 0
var _sword: Node3D
var _sword_scale := 1.0
var _sword_scale_vec := Vector3.ONE
var _sword_rot_deg := Vector3.ZERO
var _hover_pos := Vector3.ZERO # 悬浮剑平滑跟随位置（滞后防穿身）
var _hover_init := false
var _hover_arc_t := 0.0
var _prev_sword_tip := Vector3.ZERO
var _sword_tip_vel := Vector3.ZERO
# 剑刃拖尾刀光（Quinn 2026-12-22 判扇面刀光与刀脱节）：每帧记录刃根/刃尖
# 世界坐标生成 ribbon 历史带，刀光就是剑实际扫过的轨迹（同 Boss 历史带法）。
var _trail: MeshInstance3D
var _trail_hist: Array = [] # [刃根 Vector3, 刃尖 Vector3, 年龄 sec]，最新在前
var _trail_arc_t := 0.0
var _hand_attach: BoneAttachment3D
var _skel: Skeleton3D
var _pelvis_bone := -1
var _wrist_modifier: SkeletonModifier3D
var bounds_half := 29.25 # 活动边界半宽：竞技场默认 29.25，雪原 play3d 设为 109.25

func setup(owner_stage: Node) -> void:
	stage = owner_stage
	# 武器变换要在 AnimationPlayer 与骨骼修饰栈之后应用，_process 排最后。
	process_priority = 1000
	collision_layer = 2
	collision_mask = 1 | 4
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.7
	shape.shape = capsule
	shape.position.y = 0.85
	add_child(shape)
	visual = Node3D.new()
	visual.rotation.y = PI
	add_child(visual)
	var model := (load(model_path) as PackedScene).instantiate() as Node3D
	var bounds: Array = []
	_model_bounds(model, Transform3D.IDENTITY, bounds)
	var box: AABB = bounds[0]
	var factor := 1.7 / box.size.y
	# XZ 按髋骨对齐原点：AABB 居中会把披风/武器算进去，整模型后移约 0.5m，
	# 握柄落在屁股后面（Quinn 判刀在屁股后面晃的另一半根因）。
	var center_xz := Vector2(box.get_center().x, box.get_center().z)
	var model_skels := model.find_children("*", "Skeleton3D", true, false)
	if not model_skels.is_empty():
		var mskel := model_skels[0] as Skeleton3D
		for hip_name in ["Hips", "Hip", "Pelvis"]:
			var hip_idx := mskel.find_bone(hip_name)
			if hip_idx >= 0:
				var hip_origin := mskel.get_bone_global_rest(hip_idx).origin
				center_xz = Vector2(hip_origin.x, hip_origin.z)
				break
	var normalized := Node3D.new()
	normalized.scale = Vector3.ONE * factor
	normalized.position = Vector3(-center_xz.x, -box.position.y, -center_xz.y) * factor
	visual.add_child(normalized)
	normalized.add_child(model)
	_setup_animation(model)
	_attach_sword(model)
	_build_trail()
	var spring_script := load("res://scripts/spring_bone_runtime.gd") as Script
	spring_runtime = spring_script.new()
	add_child(spring_runtime)
	spring_count = spring_runtime.setup(model)
	flash = StandardMaterial3D.new()
	flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash.albedo_color = Color(1, 0.08, 0.03, 0.65)
	flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	stamina_max = CombatConfig.num("guard", "stamina_max", 100.0)
	stamina = stamina_max
	_build_counter_prompt()
	var fx = stage.get("fx") if stage != null else null
	if fx != null:
		snow_emitter = fx.make_snow_emitter()
		snow_emitter.position = Vector3(0, 0.10, 0)
		add_child(snow_emitter)


func _cfg_i(key: String, fallback: int) -> int:
	return CombatConfig.integer("guard", key, fallback)

func _cfg_f(key: String, fallback: float) -> float:
	return CombatConfig.num("guard", key, fallback)

func _build_counter_prompt() -> void:
	# D10.3 提示：脚下金色亮环（半径 1.2m）+ 目标头顶攻击键图标。
	_counter_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.08
	torus.outer_radius = 1.2
	torus.rings = 48
	torus.ring_segments = 8
	_counter_ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.72, 0.18, 0.9)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.62, 0.10)
	mat.emission_energy_multiplier = 1.6
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_counter_ring.material_override = mat
	_counter_ring.position.y = 0.08
	_counter_ring.visible = false
	add_child(_counter_ring)
	_counter_prompt = Label3D.new()
	_counter_prompt.text = "J"
	_counter_prompt.font_size = 128
	_counter_prompt.pixel_size = 0.0035
	_counter_prompt.modulate = Color(1.0, 0.78, 0.20)
	_counter_prompt.outline_size = 16
	_counter_prompt.outline_modulate = Color(0.08, 0.04, 0.0)
	_counter_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_counter_prompt.no_depth_test = true
	_counter_prompt.visible = false
	add_child(_counter_prompt)

func _emit_combat_event(event_name: String, payload: Dictionary = {}) -> void:
	if stage != null and stage.has_method("emit_combat_event"):
		stage.emit_combat_event(event_name, payload)

func is_guard_state() -> bool:
	return state in ["guard_raise", "block", "block_stagger", "guard_lower"]

func is_parry_window_open() -> bool:
	return state == "guard_raise" and state_t < parry_window_frames

func is_invulnerable() -> bool:
	if state == "dodge":
		return state_t >= CombatConfig.integer("dodge", "iframe_start", 2) \
			and state_t <= CombatConfig.integer("dodge", "iframe_end", 13)
	if state == "execute":
		return true
	if state == "counter":
		return state_t <= _cfg_i("counter_iframe_end", 10)
	return false

func open_counter_window(kind: String, target: Node3D, frames: int) -> void:
	if target == null or not is_instance_valid(target) or target.hp <= 0:
		return
	counter_kind = kind
	counter_target = target
	counter_window_t = frames
	counter_open_frame = frame_t
	_update_counter_prompt()

func close_counter_window() -> void:
	counter_window_t = 0
	counter_kind = ""
	counter_target = null
	_update_counter_prompt()

func _update_counter_prompt() -> void:
	var active: bool = counter_window_t > 0 and counter_target != null \
		and is_instance_valid(counter_target) and counter_target.hp > 0
	if _counter_ring != null:
		_counter_ring.visible = active and (counter_window_t > 15 or frame_t % 6 < 3)
	if _counter_prompt != null:
		_counter_prompt.visible = active
		if active:
			_counter_prompt.global_position = counter_target.global_position + Vector3.UP * 2.35

## S2 素体无武器网格：单刃长剑独立资产挂 socket_weapon.R（攻击可读性返工 2026-12-22）。
## 剑本地空间：原点在护手、刃沿 -Z（Blade AABB z -0.73..-0.02 实测）、握柄沿 +Z。
const SWORD_MODEL := "res://art/models/hero_sword.glb"
const SWORD_ROT_DEG := Vector3(0.0, 0.0, 0.0)
const SWORD_POS := Vector3(0.0, 0.0, 0.0)

## 模型包围盒（排除自带武器/盾网格，避免居中/身高被武器撑大）。
func _model_bounds(node: Node, transform_from_root: Transform3D, bounds: Array) -> void:
	var local := transform_from_root
	if node is Node3D:
		local = transform_from_root * (node as Node3D).transform
	if node is MeshInstance3D and not ("Sword" in node.name or "Shield" in node.name):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh:
			var aabb := mesh_node.get_aabb()
			for i in range(8):
				var point := local * aabb.get_endpoint(i)
				if bounds.is_empty():
					bounds.append(AABB(point, Vector3.ZERO))
				else:
					bounds[0] = (bounds[0] as AABB).expand(point)
	for child in node.get_children():
		_model_bounds(child, local, bounds)

func _attach_sword(model: Node) -> void:
	# Quinn 2026-12-22: 角色暂不带武器，武器之后额外生成；weapon_mount.enabled=true 恢复
	if not bool(CombatConfig.section("weapon_mount").get("enabled", true)):
		return
	if not ResourceLoader.exists(SWORD_MODEL):
		return
	var skels := model.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	var skel := skels[0] as Skeleton3D
	var socket_bone := "socket_weapon.R"
	if skel.find_bone(socket_bone) < 0:
		socket_bone = "handslot.r" # KayKit Knight CC0 测试主角自带武器槽
	if skel.find_bone(socket_bone) < 0:
		socket_bone = "RightHand"
	if skel.find_bone(socket_bone) < 0:
		return
	var attach := BoneAttachment3D.new()
	attach.bone_name = socket_bone
	skel.add_child(attach)
	var sword := (load(SWORD_MODEL) as PackedScene).instantiate() as Node3D
	if socket_bone == "handslot.r":
		# KayKit handslot 约定刃沿 +Y（自带 1H_Sword AABB y -0.37..1.41 实测），
		# hero_sword 刃沿 -Z：绕 X 转 +90° 把 -Z 映射到 +Y，否则剑刃指向错误轴
		# （Quinn 判「刀在屁股后面晃、刀光在前面」根因）。
		# 非均匀缩放加宽剑身（本地 X 宽/Y 厚/Z 长），16m 镜头下可读。
		_sword_scale = 2.4
		_sword_scale_vec = Vector3(6.0, 3.0, 2.4)
		_sword_rot_deg = Vector3(90.0, 0.0, 0.0)
	sword.scale = _sword_scale_vec
	sword.rotation_degrees = _sword_rot_deg
	sword.position = SWORD_POS
	attach.add_child(sword)
	_sword = sword
	_hand_attach = attach
	_skel = skel
	_pelvis_bone = skel.find_bone("Pelvis")
	if _pelvis_bone < 0:
		_pelvis_bone = skel.find_bone("Hip")
	if _pelvis_bone < 0:
		_pelvis_bone = skel.find_bone("Hips")
	# 手腕叠加层修饰器（攻击期间甩腕，见 scripts/wrist_overlay.gd）
	var wrist_script := load("res://scripts/wrist_overlay.gd") as Script
	_wrist_modifier = wrist_script.new()
	if socket_bone == "handslot.r":
		_wrist_modifier.bone_name = "RightHand" # Knight 骨名（默认 R_Hand 是 S2 的）
	var axis_arr: Array = CombatConfig.section("wrist_overlay").get("axis_local", [1.0, 0.0, 0.0])
	_wrist_modifier.axis_local = Vector3(float(axis_arr[0]), float(axis_arr[1]), float(axis_arr[2]))
	skel.add_child(_wrist_modifier)
	# A4.8：剑身材质复制一份开 emission（出招发光），持剑上飘光点 6 粒/秒
	for mi in sword.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := mi as MeshInstance3D
		for surf in mesh_inst.mesh.get_surface_count():
			var base_mat := mesh_inst.get_surface_override_material(surf)
			if base_mat == null:
				base_mat = mesh_inst.mesh.surface_get_material(surf)
			if base_mat is StandardMaterial3D:
				var dup := (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				dup.emission_enabled = true
				dup.emission = Color(0.55, 0.85, 1.0)
				dup.emission_energy_multiplier = 0.0
				mesh_inst.set_surface_override_material(surf, dup)
				_sword_mats.append(dup)
	var fx = stage.get("fx") if stage != null else null
	if fx != null:
		var motes := CPUParticles3D.new()
		motes.amount = 6
		motes.lifetime = 0.8
		motes.local_coords = false
		motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		motes.emission_sphere_radius = 0.35
		motes.direction = Vector3.UP
		motes.spread = 40.0
		motes.gravity = Vector3(0, 0.35, 0)
		motes.initial_velocity_min = 0.12
		motes.initial_velocity_max = 0.3
		motes.scale_amount_min = 0.4
		motes.scale_amount_max = 0.9
		motes.color_ramp = fx._fade_ramp(Color(1, 1, 1, 0.8), Color(0.6, 0.85, 1, 0))
		var mq := QuadMesh.new()
		mq.size = Vector2(0.05, 0.05)
		mq.material = fx._particle_material(fx.EMBER_TEX, true, Color(1.1, 1.6, 2.0, 1))
		motes.mesh = mq
		attach.add_child(motes)

## ---- 武器挂载：悬浮剑 / 飞入手持（参数 data/combat_frames.json weapon_mount 段）----
## Quinn 2026-12-22 选定：腰挂无论如何穿地/穿身，改剑平时悬浮右后侧肩高、
## 刃尖朝上微倾、缓慢浮动微旋+残光电弧；攻击/格挡/反击/处决/大招飞入手中，
## 0.8s 无输入飞回悬浮位。剑节点不换父级，全局变换插值（blend 0=悬浮 1=手持）。

func _weapon_cfg_f(key: String, fallback: float) -> float:
	return CombatConfig.num("weapon_mount", key, fallback)

func draw_weapon() -> void:
	weapon_target = 1.0
	_weapon_idle_frames = 0

func notify_ult() -> void:
	# 大招期间保持手持：拔刀并把收刀计时推迟到大招三段（0.40+0.12+0.80s）之后。
	draw_weapon()
	_weapon_idle_frames = -int(CombatConfig.num("ult", "charge_sec", 0.4) * 60.0) - 48

func _update_weapon_mount() -> void:
	if _sword == null:
		return
	var combat_state: bool = state in ["attack", "guard_raise", "block", "block_stagger",
		"guard_lower", "guard_broken", "counter", "execute", "hurt"]
	if combat_state:
		weapon_target = 1.0
		_weapon_idle_frames = 0
	elif weapon_target > 0.5:
		_weapon_idle_frames += 1
		if _weapon_idle_frames > int(_weapon_cfg_f("sheath_delay_frames", 48.0)):
			weapon_target = 0.0
	var frames := _weapon_cfg_f("draw_frames", 6.0) if weapon_target > weapon_blend \
		else _weapon_cfg_f("sheath_frames", 12.0)
	weapon_blend = move_toward(weapon_blend, weapon_target, 1.0 / maxf(frames, 1.0))

func _hover_transform(delta: float) -> Transform3D:
	# 悬浮目标：右后侧肩高，刃尖朝上微倾；位置平滑滞后跟随（转身/跑动不扫身），
	# 上下浮动 + 微旋转，朝向跟随角色朝向。
	var wm := CombatConfig.section("weapon_mount")
	var offset_arr: Array = wm.get("hover_offset_local_m", [-0.62, 0.9, -0.45])
	var dir_arr: Array = wm.get("hover_blade_dir_local", [-0.18, 1.0, -0.28])
	# 角色本地：+X 左、+Y 上、+Z 前（forward() = visual.basis.z）；右后 = -X/-Z
	var offset_local := Vector3(float(offset_arr[0]), float(offset_arr[1]), float(offset_arr[2]))
	var blade_local := Vector3(float(dir_arr[0]), float(dir_arr[1]), float(dir_arr[2])).normalized()
	var facing := visual.global_transform.basis.orthonormalized()
	var t := Time.get_ticks_msec() / 1000.0
	var bob := sin(t * TAU / maxf(_weapon_cfg_f("hover_bob_period_sec", 2.4), 0.1)) \
		* _weapon_cfg_f("hover_bob_amp_m", 0.05)
	var target := global_position + facing * offset_local + Vector3.UP * bob
	if not _hover_init:
		_hover_pos = target
		_hover_init = true
	else:
		var k := 1.0 - exp(-_weapon_cfg_f("hover_follow_per_sec", 6.0) * maxf(delta, 0.0))
		_hover_pos = _hover_pos.lerp(target, clampf(k, 0.0, 1.0))
	# 微旋转：绕角色前轴缓慢摆动
	var sway := deg_to_rad(_weapon_cfg_f("hover_sway_deg", 3.0)) * sin(t * TAU / 3.7)
	var blade_world := (facing * blade_local).normalized().rotated(facing.z, sway)
	var scale := 1.0
	if _hand_attach != null:
		scale = _hand_attach.global_transform.basis.get_scale().x
	# 剑本地 -Z=刃向：z 轴取 -blade_world；各轴带剑自身缩放，防插值涨缩。
	var z_axis := -blade_world
	var x_axis := facing.z.cross(z_axis).normalized()
	if x_axis.length_squared() < 0.5:
		x_axis = Vector3.RIGHT
	var y_axis := z_axis.cross(x_axis).normalized()
	return Transform3D(Basis(x_axis * _sword_scale_vec.x * scale,
		y_axis * _sword_scale_vec.y * scale,
		z_axis * _sword_scale_vec.z * scale), _hover_pos)

func _apply_weapon_transform(delta: float) -> void:
	if _sword == null or _hand_attach == null:
		return
	var hover_xf := _hover_transform(delta)
	# 悬浮时残光电弧小特效：周期性在剑身缠绕一圈小电弧
	if weapon_blend < 0.05:
		_hover_arc_t -= delta
		if _hover_arc_t <= 0.0:
			_hover_arc_t = _weapon_cfg_f("hover_arc_interval_sec", 0.9)
			var fx = stage.get("fx") if stage != null else null
			if fx != null and fx.has_method("spawn_arc_wrap"):
				fx.spawn_arc_wrap(_hover_pos + Vector3.UP * 0.55,
					_weapon_cfg_f("hover_arc_radius_m", 0.55), 0.35)
	if weapon_blend >= 0.999:
		_sword.position = SWORD_POS
		_sword.rotation_degrees = _sword_rot_deg
		_sword.scale = _sword_scale_vec
		return
	var hand_xf := _hand_attach.global_transform * Transform3D(
		Basis.from_euler(Vector3(deg_to_rad(_sword_rot_deg.x),
			deg_to_rad(_sword_rot_deg.y), deg_to_rad(_sword_rot_deg.z))).scaled(
			_sword_scale_vec), SWORD_POS)
	var w := weapon_blend * weapon_blend * (3.0 - 2.0 * weapon_blend)
	_sword.global_transform = hover_xf.interpolate_with(hand_xf, w)

## ---- 手腕叠加曲线（参数 data/combat_frames.json wrist_overlay 段）----
## 相对接触帧的倍率键：+1=蓄力后仰 windup_back_deg，-1=打击下压 snap_down_deg。
func _wrist_angle_deg() -> float:
	var contact := -999
	match state:
		"attack", "counter":
			contact = contact_frame if state == "attack" else _cfg_i("counter_hit_frame", 6)
		"execute":
			var h1 := _cfg_i("execute_hit1_frame", 10)
			var h2 := _cfg_i("execute_hit2_frame", 22)
			contact = h1 if absi(state_t - h1) <= absi(state_t - h2) else h2
		_:
			return 0.0
	var rel := float(state_t - contact)
	var keys: Array = CombatConfig.section("wrist_overlay").get("keys_rel_contact", [])
	if keys.is_empty():
		return 0.0
	var mult := 0.0
	if rel <= float(keys[0][0]):
		mult = float(keys[0][1])
	elif rel >= float(keys[keys.size() - 1][0]):
		mult = float(keys[keys.size() - 1][1])
	else:
		for i in keys.size() - 1:
			var t0 := float(keys[i][0])
			var t1 := float(keys[i + 1][0])
			if rel >= t0 and rel <= t1:
				mult = lerpf(float(keys[i][1]), float(keys[i + 1][1]), (rel - t0) / (t1 - t0))
				break
	if mult >= 0.0:
		return mult * CombatConfig.num("wrist_overlay", "windup_back_deg", 28.0)
	return mult * CombatConfig.num("wrist_overlay", "snap_down_deg", 38.0)

func _setup_animation(model: Node) -> void:
	var players := model.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return
	anim_player = players[0] as AnimationPlayer
	# Quinn 2026-12-22 管线验证：GeneralSkeleton（BoneMap 重定向）模型注册 Mixamo 动捕库。
	# 三连斩=普攻（attack1 起播段1、attack2 起播段2/3）、待机/跑/格挡 Mixamo，
	# walk/hit/death/jump 用模型自带片段（同样经 BoneMap 改名）。
	var skel_check := model.find_children("*", "Skeleton3D", true, false)
	if not skel_check.is_empty() and model_path.contains("knight"):
		knight_mode = true
		attack_frames = CombatConfig.integer("knight_attack", "attack_frames", 36)
		contact_frame = CombatConfig.integer("knight_attack", "contact_frame", 12)
		cancel_frame = CombatConfig.integer("knight_attack", "cancel_frame", 24)
		var ka_speeds: Array = CombatConfig.section("knight_attack").get("phase_speeds", [])
		if ka_speeds.size() == 3:
			knight_atk_speeds = [float(ka_speeds[0]), float(ka_speeds[1]), float(ka_speeds[2])]
		var ka_from: Array = CombatConfig.section("knight_attack").get("atk_from", [])
		if ka_from.size() == 3:
			knight_atk_from = [float(ka_from[0]), float(ka_from[1]), float(ka_from[2])]
		knight_blend_start = CombatConfig.num("knight_attack", "blend_start", 0.12)
		knight_blend_recover = CombatConfig.num("knight_attack", "blend_recover", 0.35)
		knight_recover_blend_frame = CombatConfig.integer("knight_attack", "recover_blend_frame", 28)
		knight_speed_smooth_frames = CombatConfig.num("knight_attack", "speed_smooth_frames", 4.0)
		# 轨道路径是 %GeneralSkeleton:...；若导入器版本差异没改名，运行时补改名，
		# 否则全部 Mixamo 轨道对不上骨骼、模型静止（Mac 4.6 疑似此因）。
		var kskel := skel_check[0] as Skeleton3D
		if kskel.name != "GeneralSkeleton":
			kskel.name = "GeneralSkeleton"
		kskel.unique_name_in_owner = true
		var lib := AnimationLibrary.new()
		# 优先烘焙好的 .res 库（tools_bake_mixamo.gd 生成），绕开 FBX 导入差异；
		# .res 缺失时回退逐个 FBX。
		var baked = load("res://art/anims/knight_mixamo_lib.res")
		var clip_map := {"idle": "idle", "run": "run", "block": "block",
			"attack1": "downward", "attack2": "horizontal", "attack3": "backhand",
			"downward": "downward", "combo": "combo"}
		if baked is AnimationLibrary:
			for clip_name in clip_map:
				if baked.has_animation(clip_map[clip_name]):
					lib.add_animation(clip_name, baked.get_animation(clip_map[clip_name]).duplicate())
		else:
			var mixamo := {
				"idle": "res://art/anims/mixamo_idle.fbx",
				"run": "res://art/anims/mixamo_run.fbx",
				"block": "res://art/anims/mixamo_block.fbx",
				"attack1": "res://art/anims/mixamo_downward.fbx",
				"attack2": "res://art/anims/mixamo_horizontal.fbx",
				"attack3": "res://art/anims/mixamo_backhand.fbx",
				"downward": "res://art/anims/mixamo_downward.fbx",
				"combo": "res://art/anims/mixamo_combo.fbx",
			}
			for clip_name in mixamo:
				var src = load(mixamo[clip_name])
				if src is AnimationLibrary and src.has_animation("mixamo_com"):
					lib.add_animation(clip_name, src.get_animation("mixamo_com").duplicate())
		var own := {"walk": "Walking_A", "hit": "Hit_A", "death": "Death_A",
			"jump": "Jump_Start", "dive": "Dodge_Forward"}
		for clip_name in own:
			if anim_player.has_animation(own[clip_name]):
				lib.add_animation(clip_name, anim_player.get_animation(own[clip_name]).duplicate())
		var existing := anim_player.get_animation_library("")
		for clip_name in lib.get_animation_list():
			if existing.has_animation(clip_name):
				existing.remove_animation(clip_name)
			existing.add_animation(clip_name, lib.get_animation(clip_name))
		# 隐藏模型自带武器/盾（用 hero_sword 挂插槽验证持刀）
		for hide_name in ["1H_Sword", "2H_Sword", "1H_Sword_Offhand", "Badge_Shield",
				"Rectangle_Shield", "Round_Shield", "Spike_Shield"]:
			var hn := model.find_child(hide_name, true, false)
			if hn is Node3D:
				(hn as Node3D).visible = false
		atk1_speed = knight_atk_speeds[0]
		atk1_from = knight_atk_from[0]
		atk2_speed = knight_atk_speeds[0]
		atk2_from = knight_atk_from[1]
	for loop_name in ["idle", "walk", "run"]:
		var a := anim_player.get_animation(loop_name)
		if a:
			a.loop_mode = Animation.LOOP_LINEAR
	# 注意：S1 资产暂缺 attack1（劈砍）与 jump 两段，待真实片段补入后自动生效；
	# 此处不做别名冒充（不用 attack2 顶 attack1、不用 run 顶 jump），缺段时 _play_anim 自动跳过。
	# 位移由胶囊控制器驱动：把所有片段 Hip 的水平行进钉掉，只保留纵向起伏。
	var skels := model.find_children("*", "Skeleton3D", true, false)
	var skel := skels[0] as Skeleton3D if not skels.is_empty() else null
	for anim_name in anim_player.get_animation_list():
		_pin_root(anim_player.get_animation(anim_name), skel)
	_play_anim("idle", 1.0)

func _pin_root(anim: Animation, skel: Skeleton3D) -> void:
	if anim == null:
		return
	for t in anim.get_track_count():
		if anim.track_get_type(t) != Animation.TYPE_POSITION_3D:
			continue
		var path := anim.track_get_path(t)
		if path.get_subname_count() == 0:
			continue
		var bone_name := String(path.get_subname(0))
		if bone_name != "Hip" and bone_name != "Hips":
			continue
		var keys := anim.track_get_key_count(t)
		if keys == 0:
			continue
		# 轨道数值在父骨坐标系里表达，轴向与世界轴不一致（S1 的行进大头在轨道 Y 分量上），
		# 不能按分量硬钉：把世界 Up 换算进父骨坐标系，只保留位移沿 Up 的分量（纵向起伏）。
		var up := Vector3.UP
		if skel != null:
			var bi := skel.find_bone(bone_name)
			if bi >= 0:
				var up_skel := (skel.global_transform.basis.inverse() * Vector3.UP).normalized()
				var parent := skel.get_bone_parent(bi)
				if parent >= 0:
					up = (skel.get_bone_global_rest(parent).basis.inverse() * up_skel).normalized()
				else:
					up = up_skel
		var first: Vector3 = anim.track_get_key_value(t, 0)
		for k in keys:
			var v: Vector3 = anim.track_get_key_value(t, k)
			var d := v - first
			anim.track_set_key_value(t, k, first + up * d.dot(up))

func _play_anim(anim_name: String, speed: float, from_time := -1.0, force := false, blend := 0.12) -> void:
	anim_speed = speed
	if anim_player == null or not anim_player.has_animation(anim_name):
		return
	if not force and cur_anim == anim_name and anim_player.is_playing():
		return
	cur_anim = anim_name
	anim_player.speed_scale = speed
	anim_player.play(anim_name, blend)
	if from_time >= 0.0:
		anim_player.seek(from_time, true)

func forward() -> Vector3:
	return visual.basis.z.normalized()

func _overlay(node: Node, enabled: bool) -> void:
	if node is MeshInstance3D:
		node.material_overlay = flash if enabled else null
	for child in node.get_children():
		_overlay(child, enabled)

func _process(delta: float) -> void:
	# 手腕叠加角随攻击阶段走；武器变换在动画/骨骼更新后应用（process_priority=1000）。
	if _wrist_modifier != null:
		_wrist_modifier.angle_deg = _wrist_angle_deg() if weapon_blend > 0.5 else 0.0
	_apply_weapon_transform(delta)
	# 拖尾采样在武器变换落定之后（process_priority=1000，动画/骨骼已更新），
	# 历史带最新点就是这一帧画面上剑刃的真实位置，不滞后。
	_sample_trail()
	_update_trail(delta)
	# 处决慢镜头按实时帧恢复（规格 D10.4）：15 实时帧 0.3，再 6 实时帧线性回 1.0。
	if _execute_slow_start_msec > 0:
		var elapsed_frames := float(Time.get_ticks_msec() - _execute_slow_start_msec) * 60.0 / 1000.0
		var hold := float(_cfg_i("execute_slowmo_realtime_frames", 15))
		var recover := float(_cfg_i("execute_slowmo_recover_realtime_frames", 6))
		var slow := _cfg_f("execute_slowmo_scale", 0.3)
		if elapsed_frames < hold:
			Engine.time_scale = slow
		elif elapsed_frames < hold + recover:
			Engine.time_scale = lerpf(slow, 1.0, (elapsed_frames - hold) / recover)
		else:
			Engine.time_scale = 1.0
			_execute_slow_start_msec = 0

func _reset_execute_effects() -> void:
	_execute_slow_start_msec = 0
	_execute_frame_acc = 0.0
	Engine.time_scale = 1.0
	if stage != null and stage.has_method("set_execute_camera_scale"):
		stage.set_execute_camera_scale(1.0)

func _physics_process(delta: float) -> void:
	# 输入边沿在冻结检查之前记录（D1）；举剑/闪避/反击缓冲寿命只在未冻结帧减少。
	var pressed := attack and not previous_attack
	var jumped := jump and not previous_jump
	var guard_pressed := guard and not previous_guard
	var dodge_pressed := dodge and not previous_dodge
	previous_attack = attack
	previous_jump = jump
	previous_guard = guard
	previous_dodge = dodge
	if pressed:
		buf_attack_age = 0
		buf_counter_age = 0
	if jumped:
		buf_jump_age = 0
	if guard_pressed:
		buf_guard_age = 0
	if dodge_pressed:
		buf_dodge_age = 0
	if buf_attack_age < 999:
		buf_attack_age += 1
	if buf_jump_age < 999:
		buf_jump_age += 1
	_update_sword_waves(delta)
	if freeze_t > 0:
		# D8：攻击方顿帧中闪避可立即结束自身冻结（破防/受击/处决不可）。
		if not _can_dodge_cancel_freeze():
			freeze_t -= 1
			if spring_runtime != null:
				spring_runtime.set_frozen(true)
			if anim_player != null:
				anim_player.speed_scale = 0.0
			if shake_t > 0:
				_shake_apply()
			_update_counter_prompt()
			return
		freeze_t = 0
	if anim_player != null:
		anim_player.speed_scale = anim_speed
	if spring_runtime != null:
		spring_runtime.set_frozen(false)
	frame_t += 1
	var advance_state := true
	if state == "execute" and _execute_slow_start_msec > 0 \
			and state_t >= _cfg_i("execute_slowmo_start_frame", 8):
		_execute_frame_acc += Engine.time_scale
		if _execute_frame_acc < 1.0:
			advance_state = false
		else:
			_execute_frame_acc -= 1.0
	if advance_state:
		state_t += 1
	_update_stamina()
	if dodge_chain_cooldown_t > 0 and state != "dodge":
		dodge_chain_cooldown_t -= 1
	if state != "dodge":
		dodge_idle_t += 1
		if dodge_idle_t >= 20 and dodge_chain_cooldown_t <= 0:
			dodge_chain_count = 0
	else:
		dodge_idle_t = 0
	if state == "block_stagger":
		block_stagger_t = maxi(0, block_stagger_duration - state_t)
	if state == "guard_broken":
		guard_broken_t = maxi(0, _cfg_i("guard_broken_frames", 60) - state_t)
	flash_t = maxi(0, flash_t - 1)
	_overlay(visual, flash_t > 0)
	if shake_t > 0:
		shake_t -= 1
		_shake_apply()
	else:
		visual.position = Vector3.ZERO
	if hp <= 0:
		_reset_execute_effects()
		close_counter_window()
		return
	_validate_counter_window()
	if advance_state:
		if not _try_dodge_input() and not _try_guard_input():
			match state:
				"attack":
					if knight_mode and anim_player != null and cur_anim.begins_with("attack"):
						# 接近原速：前摇 1.0/打击 1.3/收招 0.9，刃向峰值落在接触帧；
						# 分段边界 ±smooth 帧 smoothstep 过渡，防速度突变割裂。
						var sm := knight_speed_smooth_frames
						var phase_speed: float = knight_atk_speeds[0]
						var t1 := smoothstep(float(contact_frame) - sm, float(contact_frame) + sm, float(state_t))
						phase_speed = lerpf(phase_speed, knight_atk_speeds[1], t1)
						var t2 := smoothstep(float(cancel_frame) - sm, float(cancel_frame) + sm, float(state_t))
						phase_speed = lerpf(phase_speed, knight_atk_speeds[2], t2)
						anim_speed = phase_speed
						anim_player.speed_scale = phase_speed
					if knight_mode and state_t == knight_recover_blend_frame \
							and not buffered and buf_attack_age > ATTACK_BUFFER:
						# 收招末段提前长混合回待机/跑，末帧姿态差摊到 0.35s。
						if direction.length_squared() > 0.001:
							_play_anim("run", 1.0, -1.0, true, knight_blend_recover)
						else:
							_play_anim("idle", 1.0, -1.0, true, knight_blend_recover)
					if state_t == contact_frame - 1:
						_spawn_slash_fx()
					if state_t == contact_frame:
						collision_mask = 1 | 4
						_do_hit()
					if 1 <= state_t and state_t < contact_frame:
						_magnet_step(delta)
					if state_t >= 4 and buf_attack_age <= ATTACK_BUFFER:
						buffered = true
					if state_t >= cancel_frame and atk_idx < 2 \
							and (buffered or buf_attack_age <= ATTACK_BUFFER):
						# 提前取消：收招段可直接衔接下一段，连招不拖沓。
						start_attack(atk_idx + 1)
					elif state_t == cancel_frame:
						if buf_attack_age <= ATTACK_BUFFER:
							buffered = true
						buf_attack_age = 999
					velocity.x = move_toward(velocity.x, 0, 8 * delta)
					velocity.z = move_toward(velocity.z, 0, 8 * delta)
					if state_t >= attack_frames:
						collision_mask = 1 | 4
						if buffered and atk_idx < 2:
							start_attack(atk_idx + 1)
						else:
							state = "idle"
				"hurt":
					velocity.x = move_toward(velocity.x, 0, 10 * delta)
					velocity.z = move_toward(velocity.z, 0, 10 * delta)
					if state_t >= HURT_FRAMES:
						state = "idle"
				"guard_raise":
					_guard_move(delta)
					if state_t >= _cfg_i("raise_frames", 13):
						_register_empty_raise()
						state = "block" if guard else "guard_lower"
						state_t = 0
				"block":
					if not guard:
						state = "guard_lower"
						state_t = 0
					_guard_move(delta)
					if buf_attack_age <= ATTACK_BUFFER:
						if not _try_counter_input():
							start_attack(0)
				"guard_lower":
					_guard_move(delta)
					if buf_attack_age <= ATTACK_BUFFER:
						if not _try_counter_input():
							start_attack(0)
					elif state_t >= _cfg_i("lower_frames", 8):
						state = "idle"
						state_t = 0
				"block_stagger":
					_guard_slide_step()
					if state_t >= 4 and _try_counter_input():
						pass
					elif state_t >= block_stagger_duration:
						state = "block" if guard else "guard_lower"
						state_t = 0
				"guard_broken":
					_guard_slide_step()
					if state_t >= _cfg_i("guard_broken_frames", 60):
						stamina = _cfg_f("guard_broken_stamina_restore", 40.0)
						stamina_regen_delay_t = _cfg_i("stamina_regen_delay_frames", 36)
						state = "idle"
						state_t = 0
				"dodge":
					_dodge_step()
					if state_t >= CombatConfig.integer("dodge", "attack_cancel_frame", 16) \
							and buf_attack_age <= ATTACK_BUFFER:
						collision_mask = 1 | 4
						start_attack(0)
					elif state_t >= CombatConfig.integer("dodge", "frames", 22):
						collision_mask = 1 | 4
						state = "idle"
						state_t = 0
				"counter", "execute":
					_counter_step(delta)
				_:
					var started := false
					if buf_attack_age <= ATTACK_BUFFER:
						started = true
						if not _try_counter_input():
							start_attack(0)
							buf_attack_age = 999
					# Quinn 2026-12-22 实机判按J剑不动：旧代码 start_attack 后继续
					# 执行移动动画选择，同帧把 attack1 覆盖回 idle，第一刀永远
					# 看不见（连招段走 attack 分支取消故可见）。出刀帧跳过移动段。
					if not started:
						velocity.x = move_toward(velocity.x, direction.x * MOVE_SPEED, ACCEL * delta)
						velocity.z = move_toward(velocity.z, direction.z * MOVE_SPEED, ACCEL * delta)
						if direction.length_squared() > 0.001:
							visual.rotation.y = lerp_angle(visual.rotation.y, atan2(direction.x, direction.z), minf(TURN_SPEED * delta, 1))
						if not is_on_floor():
							_play_anim("jump", 1.5)
						elif direction.length_squared() > 0.001:
							var h_speed := Vector2(velocity.x, velocity.z).length()
							_play_anim("run", clampf(h_speed / MOVE_SPEED, 0.35, 1.0) * MOVE_SPEED / RUN_CLIP_SPEED,
								-1.0, false, knight_blend_recover if cur_anim.begins_with("attack") else 0.12)
						else:
							_play_anim("idle", 1.0, -1.0, false,
								knight_blend_recover if cur_anim.begins_with("attack") else 0.12)
						if buf_jump_age <= JUMP_BUFFER and is_on_floor():
							velocity.y = JUMP_SPEED
							buf_jump_age = 999
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	move_and_slide()
	_update_weapon_mount()
	_track_sword_tip(delta)
	var glow_e := 0.0
	if state == "attack" and state_t >= 3 and state_t <= 9:
		glow_e = 1.8 * sin(PI * float(state_t - 3) / 6.0)
	elif is_guard_state():
		glow_e = 0.75
	elif state in ["counter", "execute"]:
		glow_e = 1.6
	for m in _sword_mats:
		m.emission_energy_multiplier = glow_e
	if snow_emitter != null:
		var h_speed := Vector2(velocity.x, velocity.z).length()
		snow_emitter.emitting = is_on_floor() and h_speed > 0.6 and hp > 0
		var want := int(lerpf(10.0, 34.0, clampf(h_speed / MOVE_SPEED, 0.0, 1.0)))
		if absi(snow_emitter.amount - want) >= 3:
			snow_emitter.amount = want
	position.x = clampf(position.x, -bounds_half, bounds_half)
	position.z = clampf(position.z, -bounds_half, bounds_half)
	_update_counter_prompt()
	if buf_guard_age < 999:
		buf_guard_age += 1
	if buf_dodge_age < 999:
		buf_dodge_age += 1
	if buf_counter_age < 999:
		buf_counter_age += 1
	if counter_window_t > 0 and frame_t > counter_open_frame:
		counter_window_t -= 1
		if counter_window_t <= 0:
			close_counter_window()

func _can_dodge_cancel_freeze() -> bool:
	return buf_dodge_age <= CombatConfig.integer("dodge", "buffer_frames", 8) \
		and state in ["idle", "attack", "guard_raise", "block", "guard_lower", "block_stagger"]

func _update_stamina() -> void:
	if stamina_regen_delay_t > 0:
		stamina_regen_delay_t -= 1
		return
	if stamina >= stamina_max or state == "guard_broken":
		return
	var rate := _cfg_f("stamina_regen_blocking_per_sec", 12.0) if is_guard_state() \
		else _cfg_f("stamina_regen_per_sec", 30.0)
	stamina = minf(stamina_max, stamina + rate / 60.0)

func _validate_counter_window() -> void:
	if counter_window_t <= 0:
		return
	if counter_target == null or not is_instance_valid(counter_target) or counter_target.hp <= 0:
		close_counter_window()
		return
	var offset := counter_target.global_position - global_position
	offset.y = 0.0
	if offset.length() > _cfg_f("counter_target_max_distance", 6.0):
		close_counter_window()

func _try_dodge_input() -> bool:
	if buf_dodge_age > CombatConfig.integer("dodge", "buffer_frames", 8):
		return false
	if dodge_chain_count >= CombatConfig.integer("dodge", "chain_limit", 2) \
			and dodge_chain_cooldown_t > 0:
		return false
	var allowed := false
	match state:
		"idle", "attack", "guard_raise", "block", "guard_lower", "block_stagger":
			allowed = true
		"counter":
			allowed = state_t >= _cfg_i("counter_cancel_frame", 18)
		"execute":
			allowed = state_t >= _cfg_i("execute_cancel_frame", 34)
	if not allowed:
		return false
	start_dodge()
	return true

func _try_guard_input() -> bool:
	if buf_guard_age > 6:
		return false
	var allowed := false
	match state:
		"idle", "guard_lower":
			allowed = true
		"attack":
			allowed = state_t >= (10 if atk_idx == 2 else 8)
		"dodge":
			allowed = state_t >= 14
		"counter":
			allowed = state_t >= _cfg_i("counter_cancel_frame", 18)
		"execute":
			allowed = state_t >= _cfg_i("execute_cancel_frame", 34)
	if not allowed:
		return false
	start_guard()
	return true

func start_guard() -> void:
	draw_weapon()
	if frame_t - last_guard_press_frame > _cfg_i("parry_empty_penalty_frames", 40) \
			and empty_raise_count >= _cfg_i("parry_empty_limit", 3):
		empty_raise_count = 0
	if empty_raise_count >= _cfg_i("parry_empty_limit", 3):
		parry_window_frames = 0
	elif empty_raise_count > 0 \
			and frame_t - last_empty_raise_frame <= _cfg_i("parry_empty_penalty_frames", 40):
		parry_window_frames = _cfg_i("parry_penalty_window_frames", 7)
	else:
		parry_window_frames = _cfg_i("parry_window_frames", 13)
		if frame_t - last_empty_raise_frame > _cfg_i("parry_empty_penalty_frames", 40):
			empty_raise_count = 0
	last_guard_press_frame = frame_t
	parry_connected = false
	_raise_counted = false
	buf_guard_age = 999
	collision_mask = 1 | 4
	state = "guard_raise"
	state_t = 0
	_play_anim("idle", 0.25)
	_emit_combat_event("guard_raise", {"parry_window": parry_window_frames})

func _register_empty_raise() -> void:
	if _raise_counted or parry_connected:
		return
	_raise_counted = true
	empty_raise_count += 1
	last_empty_raise_frame = frame_t

func start_dodge() -> void:
	if state == "guard_raise":
		_raise_counted = true # 闪避取消举剑不记空举（D10 断言 9）
	close_counter_window()
	_reset_execute_effects()
	dodge_dir = direction if direction.length_squared() > 0.001 else -forward()
	dodge_dir.y = 0.0
	dodge_dir = dodge_dir.normalized()
	visual.rotation.y = atan2(dodge_dir.x, dodge_dir.z)
	buf_dodge_age = 999
	dodge_chain_count += 1
	if dodge_chain_count >= CombatConfig.integer("dodge", "chain_limit", 2):
		dodge_chain_cooldown_t = CombatConfig.integer("dodge", "chain_cooldown_frames", 20)
	collision_mask = 1
	velocity.x = 0.0
	velocity.z = 0.0
	state = "dodge"
	state_t = 0
	_play_anim("dive", 1.6, 0.0, true)
	_emit_combat_event("dodge", {})

func _dodge_step() -> void:
	var total_frames := float(CombatConfig.integer("dodge", "frames", 22))
	var distance := CombatConfig.num("dodge", "distance_m", 3.2)
	var t1 := clampf(float(state_t) / total_frames, 0.0, 1.0)
	var t0 := clampf(float(state_t - 1) / total_frames, 0.0, 1.0)
	var ease1 := 1.0 - pow(1.0 - t1, 3.0)
	var ease0 := 1.0 - pow(1.0 - t0, 3.0)
	move_and_collide(dodge_dir * distance * (ease1 - ease0))
	velocity.x = 0.0
	velocity.z = 0.0

func _guard_move(delta: float) -> void:
	# 格挡移速 1.6m/s；自动朝向 6m 内最近敌人（360°/s），无目标跟随输入。
	var target: Node3D = null
	var best := _cfg_f("target_search_radius", 6.0)
	if stage != null:
		for enemy in stage.enemies:
			if not is_instance_valid(enemy) or enemy.hp <= 0:
				continue
			var offset: Vector3 = enemy.global_position - global_position
			offset.y = 0.0
			if offset.length() < best:
				best = offset.length()
				target = enemy
	if target != null:
		var offset := target.global_position - global_position
		var wanted := atan2(offset.x, offset.z)
		var max_step := deg_to_rad(_cfg_f("target_turn_deg_per_sec", 360.0)) * delta
		visual.rotation.y += clampf(wrapf(wanted - visual.rotation.y, -PI, PI), -max_step, max_step)
	elif direction.length_squared() > 0.001:
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(direction.x, direction.z), minf(TURN_SPEED * delta, 1.0))
	var speed := _cfg_f("move_speed", 1.6)
	velocity.x = move_toward(velocity.x, direction.x * speed, ACCEL * delta)
	velocity.z = move_toward(velocity.z, direction.z * speed, ACCEL * delta)
	_play_anim("idle", 0.25)

func _guard_slide_step() -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	if guard_slide_t >= 6 or guard_slide_dist <= 0.0:
		return
	guard_slide_t += 1
	var t1 := float(guard_slide_t) / 6.0
	var t0 := float(guard_slide_t - 1) / 6.0
	var inc := guard_slide_dist * ((1.0 - pow(1.0 - t1, 3.0)) - (1.0 - pow(1.0 - t0, 3.0)))
	move_and_collide(guard_slide_dir * inc)

func _try_counter_input() -> bool:
	if counter_window_t <= 0 or buf_counter_age > _cfg_i("counter_buffer_frames", 12):
		return false
	if state == "block_stagger" and state_t < 4:
		return false
	if state not in ["idle", "block", "guard_lower", "block_stagger"]:
		return false
	return start_counter_from_window()

func start_counter_from_window() -> bool:
	if counter_target == null or not is_instance_valid(counter_target) or counter_target.hp <= 0:
		close_counter_window()
		return false
	draw_weapon()
	var kind := counter_kind
	var target := counter_target
	close_counter_window()
	buf_attack_age = 999
	buf_counter_age = 999
	active_counter_kind = kind
	counter_target = target
	var offset := target.global_position - global_position
	offset.y = 0.0
	var dist := offset.length()
	var dir := offset.normalized() if dist > 0.001 else forward()
	visual.rotation.y = atan2(dir.x, dir.z)
	var standoff := _cfg_f("execute_standoff_m" if kind != "counter" else "counter_standoff_m", 1.2)
	var max_disp := _cfg_f("execute_max_displacement_m" if kind != "counter" else "counter_max_displacement_m", 4.0)
	var wanted_disp := minf(maxf(0.0, dist - standoff), max_disp)
	counter_move_from = global_position
	counter_move_to = global_position + dir * wanted_disp
	counter_move_total = wanted_disp
	counter_downgraded = false
	collision_mask = 1
	velocity = Vector3.ZERO
	state = "counter" if kind == "counter" else "execute"
	state_t = 0
	_execute_frame_acc = 0.0
	if state == "counter":
		_play_anim("attack2", atk2_speed, atk2_from, true)
	else:
		_play_anim("attack1", atk1_speed, atk1_from, true)
	_emit_combat_event(state, {"kind": kind})
	return true

func _counter_step(_delta: float) -> void:
	var is_execute := state == "execute"
	var move_frames := _cfg_i("execute_move_frames" if is_execute else "counter_move_frames", 3)
	if state_t >= 1 and state_t <= move_frames and counter_move_total > 0.0:
		var wanted := counter_move_from.lerp(counter_move_to, float(state_t) / float(move_frames))
		var step := wanted - global_position
		step.y = 0.0
		if step.length() > 0.0001:
			var coll := move_and_collide(step)
			if coll != null:
				counter_move_total = 0.0
		if is_execute:
			var fx = stage.get("fx") if stage != null else null
			if fx != null:
				fx.spawn_ring(global_position + Vector3.UP * 1.0, 0.35, 0.75,
					Color(0.65, 0.85, 1.0, 0.75), 1.6, 0.2)
		if state_t == move_frames:
			collision_mask = 1 | 4
			if counter_target != null and is_instance_valid(counter_target):
				var offset := counter_target.global_position - global_position
				offset.y = 0.0
				if offset.length() > REACH:
					counter_downgraded = true
					_reset_execute_effects()
					start_attack(2)
					return
	velocity.x = 0.0
	velocity.z = 0.0
	if is_execute and state_t == _cfg_i("execute_slowmo_start_frame", 8):
		_execute_slow_start_msec = Time.get_ticks_msec()
		Engine.time_scale = _cfg_f("execute_slowmo_scale", 0.3)
		_execute_frame_acc = 0.0
	if stage != null and stage.has_method("set_execute_camera_scale"):
		var cam_scale := 1.0
		if is_execute:
			if state_t <= 8:
				cam_scale = lerpf(1.0, 0.92, float(state_t) / 8.0)
			elif state_t <= 22:
				cam_scale = 0.92
			elif state_t <= 42:
				cam_scale = lerpf(0.92, 1.0, float(state_t - 22) / 20.0)
		stage.set_execute_camera_scale(cam_scale)
	if is_execute:
		if state_t == 9:
			_spawn_counter_slash(false)
		if state_t == _cfg_i("execute_hit1_frame", 10):
			var dmg := _cfg_i("execute_hit1_damage", 20)
			if active_counter_kind == "boss_execute" and counter_target != null:
				dmg = int(round(float(counter_target.max_hp) * _cfg_f("boss_execute_hit1_ratio", 0.04)))
			_counter_hit(dmg, false, "execute")
		if state_t == 16:
			_play_anim("attack2", atk2_speed, atk2_from, true)
		if state_t == 21:
			_spawn_counter_slash(true)
		if state_t == _cfg_i("execute_hit2_frame", 22):
			var dmg2 := _cfg_i("execute_hit2_damage", 28)
			if active_counter_kind == "boss_execute" and counter_target != null:
				dmg2 = int(round(float(counter_target.max_hp) * _cfg_f("boss_execute_hit2_ratio", 0.08)))
			_counter_hit(dmg2, true, "execute")
			_spawn_sword_wave()
		if state_t >= _cfg_i("execute_cancel_frame", 34) and buf_attack_age <= ATTACK_BUFFER:
			_reset_execute_effects()
			start_attack(0)
		elif state_t >= _cfg_i("execute_frames", 44):
			_reset_execute_effects()
			state = "idle"
			state_t = 0
	else:
		if state_t == 5:
			_spawn_counter_slash(true)
		if state_t == _cfg_i("counter_hit_frame", 6):
			_counter_hit(_cfg_i("counter_damage", 24), true, "counter")
		if state_t >= _cfg_i("counter_cancel_frame", 18) and buf_attack_age <= ATTACK_BUFFER:
			start_attack(0)
		elif state_t >= _cfg_i("counter_frames", 30):
			state = "idle"
			state_t = 0

func _spawn_counter_slash(heavy: bool) -> void:
	# 刀光本体是剑刃拖尾（_update_trail）；这里只在刃身加一圈电弧点缀，
	# 位置取当前刃中点，不再独立画扇面（Quinn 判刀光与刀脱节）。
	var fx = stage.get("fx") if stage != null else null
	if fx != null and fx.has_method("spawn_arc_wrap"):
		var mid := (_blade_base() + _sword_tip()) * 0.5
		fx.spawn_arc_wrap(mid, 0.95 if heavy else 0.75, 0.34 if heavy else 0.26)

func _counter_hit(dmg: int, heavy: bool, kind: String) -> void:
	if counter_target == null or not is_instance_valid(counter_target) or counter_target.hp <= 0:
		return
	var offset := counter_target.global_position - global_position
	offset.y = 0.0
	if offset.length() > REACH + 0.3:
		return
	if offset.length() > 0.001:
		visual.rotation.y = atan2(offset.x, offset.z)
	var fx2 = stage.get("fx") if stage != null else null
	if fx2 != null and fx2.has_method("spawn_arc_wrap"):
		fx2.spawn_arc_wrap(counter_target.global_position + Vector3.UP * 1.0,
			1.1 if kind == "execute" else 0.85, 0.5 if kind == "execute" else 0.35)
	counter_target.take_hit(dmg, forward(), heavy, {
		"kind": kind,
		"force_stun_frames": CombatConfig.integer("poise", "counter_stun_frames", 50),
		"knockback_m": CombatConfig.num("poise", "counter_knockback_m", 1.6),
		"knockback_frames": CombatConfig.integer("poise", "counter_knockback_frames", 14),
	})
	if stage != null and stage.has_method("apply_hitstop_custom"):
		if kind == "execute" and not heavy:
			stage.apply_hitstop_custom(self, counter_target, 4, 5)
		else:
			stage.apply_hitstop_custom(self, counter_target, 8, 12)
	if stage != null and stage.has_method("add_trauma"):
		stage.add_trauma(0.32)

func _spawn_sword_wave() -> void:
	_sword_waves.append({
		"pos": global_position + forward() * 0.8 + Vector3.UP * 1.1,
		"dir": forward(),
		"traveled": 0.0,
		"hit_ids": {},
	})
	_emit_combat_event("sword_wave", {})

func _update_sword_waves(delta: float) -> void:
	if _sword_waves.is_empty() or stage == null:
		return
	var speed := _cfg_f("sword_wave_speed_mps", 24.0)
	var length := _cfg_f("sword_wave_length_m", 6.0)
	var half_width := _cfg_f("sword_wave_width_m", 1.0) * 0.5
	var keep: Array = []
	for wave in _sword_waves:
		var step := speed * delta
		wave.pos += wave.dir * step
		wave.traveled += step
		var fx = stage.get("fx") if stage != null else null
		if fx != null:
			fx.spawn_ring(wave.pos, 0.45, 0.9, Color(0.65, 0.88, 1.0, 0.9), 2.0, 0.16)
		for enemy in stage.enemies:
			if not is_instance_valid(enemy) or enemy.hp <= 0 or enemy == counter_target:
				continue
			if wave.hit_ids.has(enemy.get_instance_id()):
				continue
			var rel: Vector3 = enemy.global_position + Vector3.UP * 1.1 - wave.pos
			var along: float = rel.dot(wave.dir)
			var side: float = (rel - wave.dir * along).length()
			if absf(along) <= step * 0.5 + 0.35 and side <= half_width + 0.32:
				wave.hit_ids[enemy.get_instance_id()] = true
				enemy.take_hit(_cfg_i("sword_wave_damage", 12), wave.dir, false, {"kind": "sword_wave"})
		if wave.traveled < length:
			keep.append(wave)
	_sword_waves = keep

func start_attack(index: int) -> void:
	draw_weapon()
	# 剑未入手不挥砍：出刀瞬间剑近瞬移入手（blend>=0.85，余下3f补齐），
	# 防第一刀剑还在从悬浮位飞、动画已挥完（Quinn 实机判剑不动叠加因）。
	weapon_blend = maxf(weapon_blend, 0.85)
	state = "attack"
	state_t = 0
	atk_idx = index
	buffered = false
	buf_attack_age = 999
	collision_mask = 1
	velocity = Vector3.ZERO
	_acquire_target()
	velocity.x = magnet_dir.x * 1.2
	velocity.z = magnet_dir.z * 1.2
	# 两段攻击各自的起播点/倍速（见文件头常量注释）；判定仍走帧数据，帧数据未动。
	# force=true 必须：同名片段还在播时不重启会让连招后段/连点看不到动作。
	if knight_mode:
		_play_anim("attack" + str(index + 1), knight_atk_speeds[0],
			knight_atk_from[mini(index, 2)], true, knight_blend_start)
	elif index == 0:
		_play_anim("attack1", atk1_speed, atk1_from, true, 0.03)
	else:
		_play_anim("attack2", atk2_speed, atk2_from, true, 0.03)

func _acquire_target() -> void:
	magnet_target = null
	magnet_remaining = 0.0
	magnet_dir = forward()
	var dir := direction if direction.length_squared() > 0.001 else forward()
	var best_score := 1e9
	var best: Node3D = null
	var best_offset := Vector3.ZERO
	for enemy in stage.enemies:
		if not is_instance_valid(enemy) or enemy.hp <= 0:
			continue
		var offset: Vector3 = enemy.position - position
		var dy: float = absf(offset.y)
		offset.y = 0.0
		var d: float = offset.length()
		if d < 0.05 or d > MAGNET_RADIUS or dy > 1.0:
			continue
		var angle: float = absf(wrapf(atan2(offset.x, offset.z) - atan2(dir.x, dir.z), -PI, PI))
		if angle > deg_to_rad(MAGNET_HALF_ANGLE):
			continue
		var score: float = d / MAGNET_RADIUS + angle / deg_to_rad(MAGNET_HALF_ANGLE) * 0.8
		if score < best_score:
			best_score = score
			best = enemy
			best_offset = offset
	if best != null:
		magnet_target = best
		magnet_dir = best_offset.normalized() if best_offset.length_squared() > 0.001 else forward()
		visual.rotation.y = atan2(magnet_dir.x, magnet_dir.z)
		magnet_remaining = minf(best_offset.length() - MAGNET_STANDOFF, MAGNET_SEG[atk_idx])
		if magnet_remaining < 0.0:
			magnet_remaining = 0.0
	else:
		magnet_remaining = MAGNET_NO_TARGET

func _magnet_step(delta: float) -> void:
	if magnet_remaining <= 0.0:
		return
	var frames_left := maxf(1.0, float(contact_frame - state_t))
	var step: float = minf(magnet_remaining / frames_left, magnet_remaining)
	if magnet_target == null:
		step = minf(step, MAGNET_NO_TARGET / float(contact_frame - 1))
	var move := magnet_dir * step
	var target_d := magnet_remaining
	if magnet_target != null and is_instance_valid(magnet_target) and magnet_target.hp > 0:
		var offset := magnet_target.position - position
		offset.y = 0.0
		target_d = offset.length()
		if target_d > MAGNET_STANDOFF:
			var wanted: float = minf(magnet_remaining / frames_left, target_d - MAGNET_STANDOFF)
			move = offset.normalized() * wanted
			step = wanted
	var coll := move_and_collide(move)
	if coll != null:
		magnet_remaining = 0.0
		return
	magnet_remaining -= step
	if magnet_target != null and is_instance_valid(magnet_target) and state_t >= contact_frame - 1:
		var final_offset := magnet_target.global_position - global_position
		final_offset.y = 0.0
		if final_offset.length() > MAGNET_STANDOFF:
			global_position = magnet_target.global_position - final_offset.normalized() * MAGNET_STANDOFF
			global_position.y = position.y
			magnet_remaining = 0.0

func _shake_apply() -> void:
	var shake := shake_dir
	shake.y = 0.0
	if shake.length_squared() > 0.0001:
		shake = shake.normalized()
	visual.position = shake * shake_amp * cos(state_t * PI)

func _do_hit() -> void:
	for enemy in stage.enemies:
		if not is_instance_valid(enemy) or enemy.hp <= 0:
			continue
		var offset: Vector3 = enemy.position - position
		offset.y = 0
		if offset.length() <= REACH and (offset.length() < 0.01 or forward().dot(offset.normalized()) >= cos(deg_to_rad(HALF_ANGLE))):
			var before: int = enemy.hp
			var heavy := atk_idx == 2
			enemy.take_hit(DAMAGE[atk_idx], forward(), heavy, {"kind": "normal"})
			stage.apply_hitstop(self, enemy, heavy)
			stage.record_hit(atk_idx, before, enemy.hp)
			stage.add_trauma(0.32 if heavy else 0.25)

func take_hit(from_dir: Vector3, damage := 8, attacker: Node3D = null,
		attack_data: Dictionary = {}) -> String:
	# D10.5 同帧结算顺序：闪避无敌 → unblockable → 背面 → 弹反 → 格挡 → 受击。
	if hp <= 0:
		return "ignored"
	if is_invulnerable():
		last_guard_result = "dodged"
		_emit_combat_event("dodged", {"damage": damage})
		return last_guard_result
	if state == "hurt":
		return "ignored"
	var attack_dir := Vector3(from_dir.x, 0.0, from_dir.z)
	if attack_dir.length_squared() < 0.0001:
		attack_dir = -forward()
	attack_dir = attack_dir.normalized()
	var source_dir := -attack_dir
	if attacker != null and is_instance_valid(attacker):
		var to_source := attacker.global_position - global_position
		to_source.y = 0.0
		if to_source.length() > 0.001:
			source_dir = to_source.normalized()
	var frontal := forward().dot(source_dir) >= cos(deg_to_rad(_cfg_f("front_half_angle_deg", 60.0)))
	var unblockable := bool(attack_data.get("unblockable", false))
	var heavy := bool(attack_data.get("heavy", false))
	if not unblockable and frontal and is_parry_window_open():
		return _resolve_parry(attack_dir, damage, attacker, attack_data)
	if not unblockable and frontal and is_guard_state():
		return _resolve_block(attack_dir, damage, attacker, attack_data, heavy)
	return _resolve_hurt(attack_dir, damage, attacker)

func _resolve_parry(attack_dir: Vector3, damage: int, attacker: Node3D,
		attack_data: Dictionary) -> String:
	parry_connected = true
	_raise_counted = true
	empty_raise_count = 0
	stamina = minf(stamina_max, stamina + _cfg_f("parry_stamina_restore", 10.0))
	freeze_t = maxi(freeze_t, 4)
	_shake(-attack_dir, 0.02, 4)
	var fx = stage.get("fx") if stage != null else null
	if fx != null and fx.has_method("spawn_parry"):
		fx.spawn_parry(global_position + forward() * 0.55 + Vector3.UP * 1.25,
			Vector3(-attack_dir.z, 0, attack_dir.x))
	Input.start_joy_vibration(0, 0.35, 0.85, 0.15)
	var result: Dictionary = {}
	if attacker != null and is_instance_valid(attacker) and attacker.has_method("apply_parry"):
		result = attacker.apply_parry(self, attack_data)
	elif attacker != null and is_instance_valid(attacker):
		attacker.freeze_t = maxi(attacker.freeze_t, 10)
		attacker.stun_t = maxi(attacker.stun_t, _cfg_i("parry_stun_normal_frames", 70))
		attacker.state = "hurt"
		attacker.state_t = 0
	var rank := String(attacker.get("rank")) if attacker != null and is_instance_valid(attacker) else "normal"
	if bool(result.get("boss_broken", false)):
		open_counter_window("boss_execute", attacker,
			_cfg_i("counter_window_boss_break_frames", 150))
	elif rank == "boss":
		open_counter_window("counter", attacker, _cfg_i("counter_window_parry_frames", 72))
	else:
		open_counter_window("execute", attacker, _cfg_i("counter_window_parry_frames", 72))
	_emit_combat_event("parry", {"damage": damage, "rank": rank})
	if guard:
		# 连续弹反：键还按着时自动续开 9 帧窗口，不算空举。
		state = "guard_raise"
		state_t = 0
		parry_window_frames = _cfg_i("parry_chain_window_frames", 9)
		parry_connected = false
		_raise_counted = true
	last_guard_result = "parry"
	return last_guard_result

func _resolve_block(attack_dir: Vector3, damage: int, attacker: Node3D,
		attack_data: Dictionary, heavy: bool) -> String:
	var guard_cost := float(attack_data.get("guard_cost", -1.0))
	if guard_cost < 0.0:
		guard_cost = float(damage) * (1.5 if heavy else 1.0)
	stamina -= guard_cost
	stamina_regen_delay_t = _cfg_i("stamina_regen_delay_frames", 36)
	guard_slide_dir = attack_dir
	guard_slide_t = 0
	freeze_t = maxi(freeze_t, 3)
	_shake(-attack_dir, 0.02, 3)
	var fx = stage.get("fx") if stage != null else null
	if fx != null and fx.has_method("spawn_block"):
		fx.spawn_block(global_position + forward() * 0.55 + Vector3.UP * 1.25,
			Vector3(-attack_dir.z, 0, attack_dir.x), heavy)
	Input.start_joy_vibration(0, 0.15, 0.30, 0.06)
	if attacker != null and is_instance_valid(attacker):
		attacker.freeze_t = maxi(attacker.freeze_t, 3)
	var boss_broken := false
	if attacker != null and is_instance_valid(attacker) and String(attacker.get("rank")) == "boss" \
			and attacker.has_method("add_break"):
		boss_broken = bool(attacker.add_break(
			CombatConfig.num("boss_break", "block_gain", 4.0), "block"))
	if stamina <= 0.0:
		stamina = 0.0
		var penetration := int(round(float(damage) * _cfg_f("guard_broken_penetration_ratio", 0.5)))
		hp = maxi(0, hp - penetration)
		flash_t = 4
		close_counter_window()
		guard_slide_dist = 0.5
		state = "guard_broken"
		state_t = 0
		guard_broken_t = _cfg_i("guard_broken_frames", 60)
		_play_anim("hit", 1.2, 0.0, true)
		_emit_combat_event("guard_broken", {"damage": penetration})
		last_guard_result = "guard_broken"
		return last_guard_result
	var chip := int(attack_data.get("chip", 0))
	if chip > 0:
		hp = maxi(0, hp - chip)
		flash_t = 3
	block_stagger_duration = _cfg_i("block_stagger_heavy_frames" if heavy else "block_stagger_frames", 16 if heavy else 10)
	block_stagger_t = block_stagger_duration
	guard_slide_dist = _cfg_f("block_slide_heavy_m" if heavy else "block_slide_m", 0.35 if heavy else 0.15)
	state = "block_stagger"
	state_t = 0
	_play_anim("hit", 3.0, 0.0, true)
	if boss_broken:
		open_counter_window("boss_execute", attacker,
			_cfg_i("counter_window_boss_break_frames", 150))
	else:
		open_counter_window("counter", attacker, _cfg_i("counter_window_block_frames", 51))
	_emit_combat_event("block", {"damage": damage, "guard_cost": guard_cost, "chip": chip})
	last_guard_result = "block"
	return last_guard_result

func _resolve_hurt(attack_dir: Vector3, damage: int, _attacker: Node3D) -> String:
	hp = maxi(0, hp - damage)
	close_counter_window()
	_reset_execute_effects()
	state = "hurt"
	state_t = 0
	flash_t = 4
	var fx = stage.get("fx") if stage != null else null
	if fx != null:
		fx.spawn_hit(global_position + Vector3.UP * 1.1 - attack_dir * 0.3,
			Vector3(-attack_dir.z, 0, attack_dir.x), false)
	freeze_t = maxi(freeze_t, 4)
	_shake(-attack_dir, 0.03, 4)
	_play_anim("death" if hp <= 0 else "hit", 1.0 if hp <= 0 else 4.0, -1.0, true)
	velocity.x = attack_dir.x * KNOCKBACK / (HURT_FRAMES / 60.0)
	velocity.z = attack_dir.z * KNOCKBACK / (HURT_FRAMES / 60.0)
	_emit_combat_event("player_hurt", {"damage": damage})
	last_guard_result = "hit"
	return last_guard_result

func _shake(dir: Vector3, amp: float, frames: int) -> void:
	shake_dir = dir
	shake_amp = amp
	shake_t = frames

## 剑刃世界方向（本地 -Z）与剑尖速度：刀光平面由此对齐实际挥砍。
func _sword_blade_dir() -> Vector3:
	if _sword == null:
		return forward()
	return (-_sword.global_transform.basis.z).normalized()

func _sword_tip() -> Vector3:
	if _sword == null:
		return global_position + Vector3.UP * 1.3
	return _sword.global_position + _sword_blade_dir() * CombatConfig.num("blade_trail", "tip_dist_m", 1.6)

## 刃根（护手外侧）：拖尾带内侧边，贴剑身不含握柄。
func _blade_base() -> Vector3:
	if _sword == null:
		return global_position + Vector3.UP * 1.1
	return _sword.global_position + _sword_blade_dir() * CombatConfig.num("blade_trail", "base_dist_m", 0.28)

func _build_trail() -> void:
	_trail = MeshInstance3D.new()
	_trail.mesh = ImmediateMesh.new()
	_trail.top_level = true
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	tm.vertex_color_use_as_albedo = true
	tm.cull_mode = BaseMaterial3D.CULL_DISABLED
	tm.no_depth_test = false
	_trail.material_override = tm
	add_child(_trail)

## 拖尾激活窗：挥砍段全程（前摇后段起采样，收招前段止），
## 反击/处决同理。剑未入手（blend<0.5）不采样，防悬浮飞入轨迹乱飘。
func _trail_active() -> bool:
	if _sword == null or weapon_blend < 0.5:
		return false
	match state:
		"attack":
			return state_t >= maxi(2, contact_frame - 8) and state_t <= cancel_frame + 6
		"counter":
			return state_t >= 1 and state_t <= _cfg_i("counter_cancel_frame", 18)
		"execute":
			return state_t >= 3 and state_t <= _cfg_i("execute_cancel_frame", 34)
	return false

## 渲染帧采样：武器变换已落定，记录当前刃根/刃尖世界坐标。
func _sample_trail() -> void:
	if _trail == null or not _trail_active():
		return
	var base := _blade_base()
	var tip := _sword_tip()
	# 跳变保护：取消衔接/瞬移时刃尖一帧跳太远就断带，不连出假轨迹。
	if _trail_hist.size() > 0 and tip.distance_to(_trail_hist[0][1]) > CombatConfig.num("blade_trail", "jump_break_m", 0.85):
		_trail_hist.clear()
	_trail_hist.push_front([base, tip, 0.0])
	# 电弧风格保留：挥砍中周期性在刃中点缠一圈小电弧。
	_trail_arc_t -= 1.0 / 60.0
	if _trail_arc_t <= 0.0:
		_trail_arc_t = CombatConfig.num("blade_trail", "arc_interval_sec", 0.07)
		var fx = stage.get("fx") if stage != null else null
		if fx != null and fx.has_method("spawn_arc_wrap"):
			fx.spawn_arc_wrap((base + tip) * 0.5,
				CombatConfig.num("blade_trail", "arc_radius_m", 0.55), 0.22)

func _update_trail(delta: float) -> void:
	if _trail == null:
		return
	var life := CombatConfig.num("blade_trail", "life_sec", 0.22)
	var dt := clampf(delta, 0.0, 0.05)
	for i in range(_trail_hist.size() - 1, -1, -1):
		_trail_hist[i][2] += dt
		if _trail_hist[i][2] > life:
			_trail_hist.remove_at(i)
	var im := _trail.mesh as ImmediateMesh
	im.clear_surfaces()
	if _trail_hist.size() < 2:
		return
	var peak := CombatConfig.num("blade_trail", "peak_alpha", 0.85)
	# 双层带：外层电蓝宽带（刃根外扩）+ 内层白芯，同一历史轨迹。
	for layer in 2:
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in _trail_hist.size():
			var h = _trail_hist[i]
			var fade := clampf(1.0 - h[2] / life, 0.0, 1.0)
			fade *= fade
			var base_p: Vector3 = h[0]
			var tip_p: Vector3 = h[1]
			if layer == 0:
				# 外层：沿刃向两端各外扩 12%，电蓝、低 alpha
				var dir := (tip_p - base_p)
				var ext := dir * 0.12
				im.surface_set_color(Color(0.30, 0.62, 1.0, peak * 0.38 * fade))
				im.surface_add_vertex(base_p - ext)
				im.surface_set_color(Color(0.45, 0.80, 1.0, peak * 0.55 * fade))
				im.surface_add_vertex(tip_p + ext)
			else:
				# 内层白芯：刃根 35%→刃尖，贴剑身亮线
				var core_base := base_p.lerp(tip_p, 0.35)
				im.surface_set_color(Color(0.75, 0.92, 1.0, peak * 0.55 * fade))
				im.surface_add_vertex(core_base)
				im.surface_set_color(Color(1.0, 1.0, 1.0, peak * fade))
				im.surface_add_vertex(tip_p)
		im.surface_end()

func _track_sword_tip(delta: float) -> void:
	if _sword == null or delta <= 0.0:
		return
	var tip := _sword_tip()
	if _prev_sword_tip != Vector3.ZERO:
		_sword_tip_vel = (tip - _prev_sword_tip) / delta
	_prev_sword_tip = tip

## 刀光扇面基：+Z=剑刃、+X=剑尖扫掠方向、+Y=平面法线。
## 扫掠方向用动画未来 0.08s 的刃向采样（确定性，不依赖帧间速度估计）。
func _slash_basis() -> Basis:
	var blade := _sword_blade_dir()
	var vel := _sword_tip_vel - blade * _sword_tip_vel.dot(blade)
	if anim_player != null and anim_player.is_playing() and _hand_attach != null:
		var pos_now := anim_player.current_animation_position
		var speed_now := anim_player.speed_scale
		anim_player.seek(pos_now + 0.08, true)
		if _skel != null:
			_skel.force_update_transform()
		_hand_attach.force_update_transform()
		if _sword != null:
			_sword.force_update_transform()
		var blade_future := _sword_blade_dir()
		anim_player.seek(pos_now, true)
		anim_player.speed_scale = speed_now
		if _skel != null:
			_skel.force_update_transform()
		_hand_attach.force_update_transform()
		if _sword != null:
			_sword.force_update_transform()
		var sweep := blade_future - blade * blade_future.dot(blade)
		if sweep.length() > 0.05:
			vel = sweep
	if vel.length() < 0.05:
		vel = forward() - blade * forward().dot(blade)
	if vel.length() < 0.1:
		vel = Vector3.UP - blade * blade.y
	vel = vel.normalized()
	var normal := blade.cross(vel).normalized()
	var x_axis := normal.cross(blade).normalized()
	return Basis(x_axis, normal, blade)

func _spawn_slash_fx() -> void:
	# Quinn 2026-12-22 判扇面刀光与刀脱节（刀挥刀的、刀光展示自己的）：
	# 旧扇面在接触帧前一帧按未来刃向采样一次性生成、静态悬在空中 0.26s，
	# 剑却按 0.6s 动作继续挥/收，两者位置必然对不上。
	# 现在刀光本体=剑刃拖尾历史带（_update_trail 逐帧采样刃根/刃尖），
	# 这里只在接触帧前给刃身加一圈电弧点缀，第三段更大。
	var fx = stage.get("fx") if stage != null else null
	if fx == null or not fx.has_method("spawn_arc_wrap"):
		return
	var mid := (_blade_base() + _sword_tip()) * 0.5
	fx.spawn_arc_wrap(mid, 0.95 if atk_idx >= 2 else 0.7, 0.34 if atk_idx >= 2 else 0.26)

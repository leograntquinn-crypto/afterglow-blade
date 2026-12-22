extends CharacterBody3D
## 3D 玩家；所有帧计数以 60Hz 物理帧运行。
const MOVE_SPEED := 4.2
const RUN_CLIP_SPEED := 4.2 # S2 run 按 A 路线重做后自然速度实测 4.20 m/s（4b），播放倍率 = 4.2/4.2 = 1.0，第 1 轮临时补丁就此恢复
const ATTACK1_PLAY_SPEED := 2.71 # attack1 片段 0.875s、接触帧 6.5@24fps=0.271s；对齐代码 CONTACT_FRAME 6/60=0.1s → 0.271/0.1=2.71，从 0 起播第一刀完整可见
const ATTACK2_PLAY_SPEED := 7.42
const ATTACK2_PLAY_FROM := 1.30 # attack2 挥砍峰值 f49@24fps=2.042s；1.30+7.42*0.1=2.04 接触对齐不变。旧值 1.54/5.0 起播即举刀位、首帧跳变 41.8px；1.30 起播举剑摊到 4 帧、跳变 32.7px（可读性返工 2026-12-22 实测）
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
const ATTACK_BUFFER := 10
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
var previous_attack := false
var previous_jump := false
var freeze_t := 0
var buf_attack_age := 999
var buf_jump_age := 999
var anim_speed := 1.0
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
var bounds_half := 29.25 # 活动边界半宽：竞技场默认 29.25，雪原 play3d 设为 109.25

func setup(owner_stage: Node) -> void:
	stage = owner_stage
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
	stage._mesh_bounds(model, Transform3D.IDENTITY, bounds)
	var box: AABB = bounds[0]
	var factor := 1.7 / box.size.y
	var normalized := Node3D.new()
	normalized.scale = Vector3.ONE * factor
	normalized.position = Vector3(-box.get_center().x, -box.position.y, -box.get_center().z) * factor
	visual.add_child(normalized)
	normalized.add_child(model)
	_setup_animation(model)
	_attach_sword(model)
	var spring_script := load("res://scripts/spring_bone_runtime.gd") as Script
	spring_runtime = spring_script.new()
	add_child(spring_runtime)
	spring_count = spring_runtime.setup(model)
	flash = StandardMaterial3D.new()
	flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash.albedo_color = Color(1, 0.08, 0.03, 0.65)
	flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var fx = stage.get("fx") if stage != null else null
	if fx != null:
		snow_emitter = fx.make_snow_emitter()
		snow_emitter.position = Vector3(0, 0.10, 0)
		add_child(snow_emitter)

## S2 素体无武器网格：单刃长剑独立资产挂 socket_weapon.R（攻击可读性返工 2026-12-22）。
## 剑本地空间：握柄中心原点、刃沿 +Y、刃口朝 +Z；挂载旋转由截帧校准。
const SWORD_MODEL := "res://art/models/hero_sword.glb"
const SWORD_ROT_DEG := Vector3(0.0, 0.0, 0.0)
const SWORD_POS := Vector3(0.0, 0.0, 0.0)

func _attach_sword(model: Node) -> void:
	if not ResourceLoader.exists(SWORD_MODEL):
		return
	var skels := model.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	var skel := skels[0] as Skeleton3D
	if skel.find_bone("socket_weapon.R") < 0:
		return
	var attach := BoneAttachment3D.new()
	attach.bone_name = "socket_weapon.R"
	skel.add_child(attach)
	var sword := (load(SWORD_MODEL) as PackedScene).instantiate() as Node3D
	sword.rotation_degrees = SWORD_ROT_DEG
	sword.position = SWORD_POS
	attach.add_child(sword)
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

func _setup_animation(model: Node) -> void:
	var players := model.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return
	anim_player = players[0] as AnimationPlayer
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

func _play_anim(anim_name: String, speed: float, from_time := -1.0) -> void:
	anim_speed = speed
	if anim_player == null or not anim_player.has_animation(anim_name):
		return
	if cur_anim == anim_name and anim_player.is_playing():
		return
	cur_anim = anim_name
	anim_player.speed_scale = speed
	anim_player.play(anim_name, 0.12)
	if from_time >= 0.0:
		anim_player.seek(from_time, true)

func forward() -> Vector3:
	return visual.basis.z.normalized()

func _overlay(node: Node, enabled: bool) -> void:
	if node is MeshInstance3D:
		node.material_overlay = flash if enabled else null
	for child in node.get_children():
		_overlay(child, enabled)

func _physics_process(delta: float) -> void:
	var pressed := attack and not previous_attack
	var jumped := jump and not previous_jump
	previous_attack = attack
	previous_jump = jump
	if pressed:
		buf_attack_age = 0
	if jumped:
		buf_jump_age = 0
	if buf_attack_age < 999:
		buf_attack_age += 1
	if buf_jump_age < 999:
		buf_jump_age += 1
	if freeze_t > 0:
		freeze_t -= 1
		if spring_runtime != null:
			spring_runtime.set_frozen(true)
		if anim_player != null:
			anim_player.speed_scale = 0.0
		if shake_t > 0:
			_shake_apply()
		return
	if anim_player != null:
		anim_player.speed_scale = anim_speed
	if spring_runtime != null:
		spring_runtime.set_frozen(false)
	state_t += 1
	flash_t = maxi(0, flash_t - 1)
	_overlay(visual, flash_t > 0)
	if shake_t > 0:
		shake_t -= 1
		_shake_apply()
	else:
		visual.position = Vector3.ZERO
	if hp <= 0:
		return
	match state:
		"attack":
			if (atk_idx < 2 and state_t == 5) or (atk_idx == 2 and state_t == 1):
				_spawn_slash_fx()
			if state_t == CONTACT_FRAME:
				collision_mask = 1 | 4
				_do_hit()
			if 1 <= state_t and state_t < CONTACT_FRAME:
				_magnet_step(delta)
			if state_t == CANCEL_FRAME:
				if buf_attack_age <= ATTACK_BUFFER:
					buffered = true
				buf_attack_age = 999
			velocity.x = move_toward(velocity.x, 0, 8 * delta)
			velocity.z = move_toward(velocity.z, 0, 8 * delta)
			if state_t >= ATTACK_FRAMES:
				collision_mask = 1 | 4
				if buffered and atk_idx < 2:
					start_attack(atk_idx + 1)
				else:
					state = "idle"
		"hurt":
			if state_t >= HURT_FRAMES:
				state = "idle"
		_:
			if buf_attack_age <= ATTACK_BUFFER:
				start_attack(0)
				buf_attack_age = 999
			velocity.x = move_toward(velocity.x, direction.x * MOVE_SPEED, ACCEL * delta)
			velocity.z = move_toward(velocity.z, direction.z * MOVE_SPEED, ACCEL * delta)
			if direction.length_squared() > 0.001:
				visual.rotation.y = lerp_angle(visual.rotation.y, atan2(direction.x, direction.z), minf(TURN_SPEED * delta, 1))
			if not is_on_floor():
				_play_anim("jump", 1.5)
			elif direction.length_squared() > 0.001:
				# 播放倍率随实际水平速度同步，起步/停步加速段脚不滑；满速时 = MOVE_SPEED/RUN_CLIP_SPEED = 1.0
				var h_speed := Vector2(velocity.x, velocity.z).length()
				_play_anim("run", clampf(h_speed / MOVE_SPEED, 0.35, 1.0) * MOVE_SPEED / RUN_CLIP_SPEED)
			else:
				_play_anim("idle", 1.0)
			if buf_jump_age <= JUMP_BUFFER and is_on_floor():
				velocity.y = JUMP_SPEED
				buf_jump_age = 999
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	move_and_slide()
	var glow_e := 0.0
	if state == "attack" and state_t >= 3 and state_t <= 9:
		glow_e = 1.8 * sin(PI * float(state_t - 3) / 6.0)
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

func start_attack(index: int) -> void:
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
	if index == 0:
		_play_anim("attack1", ATTACK1_PLAY_SPEED, 0.0)
	else:
		_play_anim("attack2", ATTACK2_PLAY_SPEED, ATTACK2_PLAY_FROM)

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
	var frames_left := maxf(1.0, float(CONTACT_FRAME - state_t))
	var step: float = minf(magnet_remaining / frames_left, magnet_remaining)
	if magnet_target == null:
		step = minf(step, MAGNET_NO_TARGET / float(CONTACT_FRAME - 1))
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
	if magnet_target != null and is_instance_valid(magnet_target) and state_t >= CONTACT_FRAME - 1:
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
			enemy.take_hit(DAMAGE[atk_idx], forward(), heavy)
			stage.apply_hitstop(self, enemy, heavy)
			stage.record_hit(atk_idx, before, enemy.hp)
			stage.add_trauma(0.32 if heavy else 0.25)

func take_hit(from_dir: Vector3) -> void:
	if state == "hurt" or hp <= 0:
		return
	hp = maxi(0, hp - 8)
	state = "hurt"
	state_t = 0
	flash_t = 4
	var fx = stage.get("fx") if stage != null else null
	if fx != null:
		fx.spawn_hit(global_position + Vector3.UP * 1.1 - from_dir * 0.3,
			Vector3(-from_dir.z, 0, from_dir.x), false)
	freeze_t = maxi(freeze_t, 4)
	_shake(-from_dir, 0.03, 4)
	_play_anim("death" if hp <= 0 else "hit", 1.0 if hp <= 0 else 4.0)
	velocity.x = from_dir.x * KNOCKBACK / (HURT_FRAMES / 60.0)
	velocity.z = from_dir.z * KNOCKBACK / (HURT_FRAMES / 60.0)

func _shake(dir: Vector3, amp: float, frames: int) -> void:
	shake_dir = dir
	shake_amp = amp
	shake_t = frames

func _spawn_slash_fx() -> void:
	# FX v1 刀光（规格 A4.1/A4.2/D7）：VfxSpec 三段节奏，普通攻击第 5 帧
	# 开始扫、爆发 0.06s 约第 8 帧扫完，头部过正面与接触帧 6 对齐最亮；
	# 重击 spec 蓄力 0.10s 超出冻结接触帧窗口，运行时压缩为 0.05s
	# （帧数据冻结优先，spec 资源保留设计值）。
	var fx = stage.get("fx") if stage != null else null
	if fx == null:
		return
	var pos := global_position + Vector3.UP * 1.30
	match atk_idx:
		0:
			fx.spawn_slash_spec(pos, visual.rotation.y, fx.SPEC_NORMAL)
		1:
			fx.spawn_slash_spec(pos, visual.rotation.y, fx.SPEC_NORMAL2, true)
		_:
			fx.spawn_slash_spec(pos, visual.rotation.y, fx.SPEC_HEAVY, false, 0.05)

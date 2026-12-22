extends CharacterBody3D
## 地面腐骨兵 AI + 可选烬翼模型/飞行状态机；帧更新按 60Hz。
const CombatConfig := preload("res://scripts/combat_config.gd")
const MAX_HP := 60
const MOVE_SPEED := 1.6
const HIT_RANGE := 2.0
const WINDUP := 21
const RECOVER_END := 49
const COOLDOWN_MIN := 46
const COOLDOWN_MAX := 84
const CHAIN_WINDOW := 75
const BREAK_FRAMES := 80
const DEATH_FRAMES := 60
const BODY_RADIUS := 0.32
const JINYI_MODEL := "res://art/models/jinyi.glb"
const BOSS_SKELETON_MODEL := "res://art/models/boss_skeleton_rigged.glb" # UniRig 绑骨版（52骨 Mixamo 标准），Quinn 令接入动画包
# Boss 动作参数源 animation-pack/animation_params.json（打击帧 60fps 手速峰值实测）：
# 横扫 1.7s 打击 t=0.78 hitstop0.09 突进0.55m；砸地 1.9s 打击 t=0.90 hitstop0.11 突进0.45m；
# 蓄力 1.6s + 旋风斩 1.92s 打击 t=0.66 hitstop0.09；出场 3.2s；追击 0.85m/s（模型1.9m→游戏2.8m 按比例放大）。
const BOSS_SCALE := 2.8 / 1.9
const BOSS_MOVES := {
	"horizontal": {"dur": 102, "hit": 47, "cancel": 75, "dmg": 16, "range": 3.4,
		"step": 0.55, "hitstop": 5, "cd_min": 70, "cd_max": 110},
	"downward": {"dur": 114, "hit": 54, "cancel": 81, "dmg": 20, "range": 2.9,
		"step": 0.45, "hitstop": 7, "cd_min": 90, "cd_max": 130},
	"spin": {"dur": 115, "hit": 40, "cancel": 84, "dmg": 18, "range": 3.6,
		"step": 0.0, "hitstop": 5, "cd_min": 130, "cd_max": 170},
}
const GRUNT_MODELS := ["res://art/models/enemy_grunt.glb", "res://art/models/grunt3d.glb", "res://art/models/corrupted_soldier.glb"]
const FLY_HEIGHT := 3.0
const FLY_SPEED := 2.2
const FLY_ATTACK_RANGE := 2.0
const FLY_ATTACK_PERIOD := 1.4

var stage: Node
var player: CharacterBody3D
var hp := MAX_HP
var max_hp := MAX_HP
var rank := "normal" # normal / elite / boss
# 敌人变体（2026-12-22 接入）：模型暂用腐骨兵换色缩放占位，正式模型
# （铁甲屠夫/影弓手/灰烛司祭本地生成）就绪后只换 model_path。
var kind := "grunt" # grunt / elite / archer / priest
var dmg := 8
var move_speed := MOVE_SPEED
var _projectiles: Array = []
var attack_kind := "melee" # melee / ranged（D4 分池）
var poise_max := 0.0
var poise := 0.0
var poise_idle_t := 9999
var break_gauge := 0.0
var break_max := 100.0
var break_idle_t := 9999
var boss_broken := false
var recoil_t := 0
var sway_t := 0
var token_held := false
var token_hold_t := 0
var circle_dir := 1.0
var circle_t := 0
var circle_switch_frames := 120
var state := "idle"
var state_t := 0
var cd := 30
var flash_t := 0
var stun_t := 0
var chain_n := 0
var chain_age := 999
var break_t := 0
var struck := false
var freeze_t := 0
var shake_t := 0
var shake_amp := 0.0
var shake_dir := Vector3.FORWARD
var knock_t := 0
var knock_total := 0
var knock_dir := Vector3.ZERO
var knock_dist := 0.0
var body_radius := BODY_RADIUS
var visual: Node3D
var sword: Node3D
var metal: StandardMaterial3D
var blade: StandardMaterial3D
var bar: MeshInstance3D
var poise_bar: MeshInstance3D
var death_t := 0
var _rng := RandomNumberGenerator.new()
var is_flying := false
var is_boss_model := false
var model_path := ""
var anim_player: AnimationPlayer
var cur_anim := ""
# 腐骨兵 Mixamo 攻击升级（2026-12-22）：Zombie 过头劈 / Mutant 横扫交替，
# BoneMap 重定向（enemy_grunt.glb.import 已配 GeneralSkeleton），起播点/速度
# 按手速峰值扫描对齐 WINDUP=21f 打击帧（probe_grunt_clip_scan 实测：
# zombie 峰值 t=1.517、mutant 峰值 t=1.233）。伤害/帧数据不变。
var _atk_variant := 0
var _mixamo_atk := false
const ATK_CLIPS := [
	{"name": "atk_zombie", "from": 1.05, "windup_speed": 1.33, "recover_speed": 0.85},
	{"name": "atk_mutant", "from": 0.85, "windup_speed": 1.09, "recover_speed": 0.95},
]
var _boss_anim := false
var _boss_started := false # 波次激活后首帧播出场
var _boss_move := ""
var _boss_atk_n := 0
var _boss_ult_cd := 0
var _boss_skel: Skeleton3D
var _blade_tip_off := Vector3.ZERO
var _blade_base_off := Vector3.ZERO
var _trail: MeshInstance3D
var _trail_hist: Array = []
var _fly_attack_t := 0.0
var _home_y := 0.05
var _flash_mat: StandardMaterial3D
var _meshes: Array = []
var _dissolved := false
var snow_emitter: CPUParticles3D

func setup(owner_stage: Node, target: CharacterBody3D, flying := false, boss_model := false, kind_in := "grunt") -> void:
	stage = owner_stage
	player = target
	is_flying = flying
	is_boss_model = boss_model
	kind = kind_in
	if boss_model:
		rank = "boss"
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	_rng.randomize()
	if is_boss_model and ResourceLoader.exists(BOSS_SKELETON_MODEL):
		model_path = BOSS_SKELETON_MODEL
		_setup_asset_model()
	elif is_flying and ResourceLoader.exists(JINYI_MODEL):
		model_path = JINYI_MODEL
		_setup_flying_model()
	elif not is_flying and not GRUNT_MODELS.filter(func(p): return ResourceLoader.exists(p)).is_empty():
		model_path = GRUNT_MODELS.filter(func(p): return ResourceLoader.exists(p))[0]
		_setup_asset_model()
	else:
		_setup_ground_model()
	attack_kind = "ranged" if (is_flying or kind in ["archer", "priest"]) else "melee"
	_build_hp_bar()
	configure_rank(rank)
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.albedo_color = Color(1, 1, 1, 0.85)
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_collect_meshes(visual)
	_apply_variant()
	var fx = stage.get("fx") if stage != null else null
	if fx != null and not is_flying:
		snow_emitter = fx.make_snow_emitter()
		snow_emitter.position = Vector3(0, 0.10, 0)
		add_child(snow_emitter)
	if is_flying:
		state = "hover"
		_home_y = FLY_HEIGHT

func _setup_ground_model() -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = BODY_RADIUS
	capsule.height = 1.55
	var cs := CollisionShape3D.new()
	cs.shape = capsule
	cs.position.y = 0.78
	add_child(cs)
	visual = Node3D.new()
	add_child(visual)
	metal = StandardMaterial3D.new()
	metal.albedo_color = Color(0.12, 0.14, 0.18)
	metal.metallic = 0.65
	metal.roughness = 0.35
	blade = StandardMaterial3D.new()
	blade.albedo_color = Color(0.18, 0.2, 0.24)
	blade.metallic = 0.85
	blade.roughness = 0.2
	blade.emission_enabled = true
	blade.emission = Color.BLACK
	part(BoxMesh.new(), Vector3(0, 0.9, 0), Vector3(0.62, 0.78, 0.34), metal)
	part(SphereMesh.new(), Vector3(0, 1.52, 0), Vector3(0.34, 0.34, 0.34), metal)
	var eye := StandardMaterial3D.new()
	eye.albedo_color = Color(1, 0.05, 0.015)
	eye.emission_enabled = true
	eye.emission = Color(1, 0.02, 0.0) * 3.0
	part(BoxMesh.new(), Vector3(0, 1.55, 0.18), Vector3(0.2, 0.07, 0.04), eye)
	part(BoxMesh.new(), Vector3(-0.42, 0.42, 0), Vector3(0.2, 0.78, 0.23), metal)
	part(BoxMesh.new(), Vector3(0.42, 0.42, 0), Vector3(0.2, 0.78, 0.23), metal)
	part(BoxMesh.new(), Vector3(-0.39, 1.05, 0), Vector3(0.18, 0.62, 0.2), metal)
	part(BoxMesh.new(), Vector3(0.39, 1.05, 0), Vector3(0.18, 0.62, 0.2), metal)
	sword = part(BoxMesh.new(), Vector3(0.55, 0.82, 0.15), Vector3(0.11, 0.85, 0.12), blade)
	sword.rotation.x = 0.2

func _setup_asset_model() -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.55 if is_boss_model else BODY_RADIUS
	capsule.height = 2.6 if is_boss_model else 1.55
	var cs := CollisionShape3D.new()
	cs.shape = capsule
	cs.position.y = 1.3 if is_boss_model else 0.78
	add_child(cs)
	if is_boss_model:
		body_radius = 0.55
	visual = Node3D.new()
	add_child(visual)
	var packed := load(model_path) as PackedScene
	if packed == null:
		_setup_ground_model()
		return
	var model := packed.instantiate() as Node3D
	visual.add_child(model)
	var bounds: Array = []
	stage._mesh_bounds(model, Transform3D.IDENTITY, bounds)
	if not bounds.is_empty():
		var box: AABB = bounds[0]
		if is_boss_model:
			# 绑骨版 1.9m 原高按 BOSS_SCALE 放到 2.8m；贴地偏移 +0.075（动画包实测）同比例放大，
			# XZ 按 AABB 中心对齐（披风/战旗在后，中心略偏后属预期）。
			model.scale = Vector3.ONE * BOSS_SCALE
			model.position = Vector3(-box.get_center().x * BOSS_SCALE,
				0.075 * BOSS_SCALE, -box.get_center().z * BOSS_SCALE)
		else:
			var factor := 1.7 / maxf(box.size.y, 0.001)
			model.scale = Vector3.ONE * factor
			model.position = Vector3(-box.get_center().x, -box.position.y, -box.get_center().z) * factor
	var aps := model.find_children("*", "AnimationPlayer", true, false)
	if not aps.is_empty():
		anim_player = aps[0] as AnimationPlayer
		# 循环片段显式设 LOOP_LINEAR：否则播完靠 _play_enemy_anim 每周期带 0.12s 混合重播，步态发糊
		for loop_name in ["idle", "walk"]:
			var a := anim_player.get_animation(loop_name)
			if a:
				a.loop_mode = Animation.LOOP_LINEAR
		if model_path.contains("enemy_grunt"):
			_register_grunt_mixamo(model)
	if is_boss_model:
		_register_boss_mixamo(model)

func _register_grunt_mixamo(model: Node) -> void:
	# 轨道路径 %GeneralSkeleton:...；导入器版本差异没改名时运行时补改名（同骑士法）。
	var skels := model.find_children("*", "Skeleton3D", true, false)
	if not skels.is_empty():
		var skel := skels[0] as Skeleton3D
		if skel.name != "GeneralSkeleton":
			skel.name = "GeneralSkeleton"
		skel.unique_name_in_owner = true
	# 优先烘焙 .res 库绕开 FBX 导入差异，缺失时回退逐个 FBX（同骑士法）。
	var lib := AnimationLibrary.new()
	var baked = load("res://art/anims/grunt_mixamo_lib.res")
	if baked is AnimationLibrary:
		for clip in ATK_CLIPS:
			if baked.has_animation(clip["name"]):
				lib.add_animation(clip["name"], baked.get_animation(clip["name"]).duplicate())
	else:
		var fbx := {"atk_zombie": "res://art/anims/mixamo_zombie.fbx",
			"atk_mutant": "res://art/anims/mixamo_mutant.fbx"}
		for clip_name in fbx:
			var src = load(fbx[clip_name])
			if src is AnimationLibrary and src.has_animation("mixamo_com"):
				lib.add_animation(clip_name, src.get_animation("mixamo_com").duplicate())
	if lib.get_animation_list().is_empty():
		return
	var existing := anim_player.get_animation_library("")
	for clip_name in lib.get_animation_list():
		if existing.has_animation(clip_name):
			existing.remove_animation(clip_name)
		existing.add_animation(clip_name, lib.get_animation(clip_name))
	_mixamo_atk = true

func _register_boss_mixamo(model: Node) -> void:
	# 轨道路径 %GeneralSkeleton:...；导入器版本差异没改名时运行时补改名（同骑士法）。
	var skels := model.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	_boss_skel = skels[0] as Skeleton3D
	if _boss_skel.name != "GeneralSkeleton":
		_boss_skel.name = "GeneralSkeleton"
	_boss_skel.unique_name_in_owner = true
	if anim_player == null:
		anim_player = AnimationPlayer.new()
		model.add_child(anim_player)
		anim_player.root_node = anim_player.get_path_to(model)
	# 优先烘焙 .res 库（warp 重定时已烘入）绕开 FBX 导入差异。
	var baked = load("res://art/anims/boss_mixamo_lib.res")
	if not (baked is AnimationLibrary):
		return
	if anim_player.has_animation_library(""):
		anim_player.remove_animation_library("")
	anim_player.add_animation_library("", baked)
	_boss_anim = anim_player.has_animation("horizontal")
	_find_blade_tip(model)
	_build_trail()
	_play_enemy_anim("idle", 0.0)

func _bone_global(bn: String) -> Transform3D:
	if _boss_skel == null:
		return Transform3D.IDENTITY
	var bi := _boss_skel.find_bone(bn)
	if bi < 0:
		return Transform3D.IDENTITY
	return _boss_skel.global_transform * _boss_skel.get_bone_global_pose(bi)

func _find_blade_tip(model: Node) -> void:
	# 剑尖实测：RightHand 权重>0.6 顶点最远点（动画包法，剑长约1.06m×BOSS_SCALE）。
	var rh := _boss_skel.find_bone("RightHand")
	if rh < 0:
		return
	var hand_rest := _bone_global("RightHand").origin
	var best := hand_rest
	var best_d := 0.0
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).mesh as ArrayMesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			if bones.is_empty():
				continue
			for i in verts.size():
				var w := 0.0
				for k in 4:
					if bones[i * 4 + k] == rh:
						w = maxf(w, weights[i * 4 + k])
				if w < 0.6:
					continue
				var wp: Vector3 = (mi as MeshInstance3D).global_transform * verts[i]
				var d := wp.distance_to(hand_rest)
				if d > best_d:
					best_d = d
					best = wp
	var hand_xf := _bone_global("RightHand")
	_blade_tip_off = hand_xf.affine_inverse() * best
	_blade_base_off = hand_xf.affine_inverse() * (hand_rest + (best - hand_rest) * 0.18)
	print("BOSS blade_len=", snappedf(best_d, 0.01), " anims=", anim_player.get_animation_list())

func _blade_points() -> Array:
	var xf := _bone_global("RightHand")
	return [xf * _blade_base_off, xf * _blade_tip_off]

func _build_trail() -> void:
	_trail = MeshInstance3D.new()
	_trail.mesh = ImmediateMesh.new()
	_trail.top_level = true
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	tm.vertex_color_use_as_albedo = true
	tm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_trail.material_override = tm
	add_child(_trail)

func _update_trail(active: bool) -> void:
	if _trail == null:
		return
	var dt := 1.0 / 60.0
	if active:
		var pts := _blade_points()
		if _trail_hist.size() > 0 and pts[1].distance_to(_trail_hist[0][1]) > 0.55 * BOSS_SCALE:
			_trail_hist.clear()
		_trail_hist.push_front([pts[0], pts[1], 0.0])
	for i in range(_trail_hist.size() - 1, -1, -1):
		_trail_hist[i][2] += dt
		if _trail_hist[i][2] > 0.16:
			_trail_hist.remove_at(i)
	var im := _trail.mesh as ImmediateMesh
	im.clear_surfaces()
	if _trail_hist.size() < 2:
		return
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in _trail_hist.size():
		var h = _trail_hist[i]
		var a := clampf(1.0 - h[2] / 0.16, 0.0, 1.0) * 0.75
		im.surface_set_color(Color(0.55, 0.85, 1.0, a * 0.55))
		im.surface_add_vertex(h[0])
		im.surface_set_color(Color(0.85, 0.97, 1.0, a))
		im.surface_add_vertex(h[1])
	im.surface_end()

func _setup_flying_model() -> void:
	var capsule := SphereShape3D.new()
	capsule.radius = 0.4
	var cs := CollisionShape3D.new()
	cs.shape = capsule
	add_child(cs)
	visual = Node3D.new()
	add_child(visual)
	var packed := load(model_path) as PackedScene
	if packed == null:
		is_flying = false
		_setup_ground_model()
		return
	var model := packed.instantiate() as Node3D
	visual.add_child(model)
	var bounds: Array = []
	stage._mesh_bounds(model, Transform3D.IDENTITY, bounds)
	if not bounds.is_empty():
		var box: AABB = bounds[0]
		var factor := 1.5 / maxf(box.size.y, 0.001)
		model.scale = Vector3.ONE * factor
		model.position = Vector3(-box.get_center().x, -box.position.y, -box.get_center().z) * factor
	var aps := model.find_children("*", "AnimationPlayer", true, false)
	if not aps.is_empty():
		anim_player = aps[0] as AnimationPlayer
		for loop_name in ["hover", "fly"]:
			var a := anim_player.get_animation(loop_name)
			if a:
				a.loop_mode = Animation.LOOP_LINEAR
	_play_fly_anim("hover")

func _build_hp_bar() -> void:
	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3(0.8, 0.08, 0.04)
	bar = MeshInstance3D.new()
	bar.mesh = bar_mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.75, 0.08, 0.05)
	bar.material_override = mat
	bar.position.y = 3.15 if is_boss_model else 2.0
	add_child(bar)
	var poise_mesh := BoxMesh.new()
	poise_mesh.size = Vector3(0.8, 0.055, 0.04)
	poise_bar = MeshInstance3D.new()
	poise_bar.mesh = poise_mesh
	var poise_mat := StandardMaterial3D.new()
	poise_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	poise_mat.albedo_color = Color(0.95, 0.62, 0.10)
	poise_bar.material_override = poise_mat
	poise_bar.position.y = 3.0 if is_boss_model else 1.88
	poise_bar.visible = false
	add_child(poise_bar)

func part(mesh: Mesh, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	instance.scale = size
	instance.material_override = material
	visual.add_child(instance)
	return instance

func _play_fly_anim(name: String) -> void:
	if anim_player == null or not anim_player.has_animation(name):
		return
	if cur_anim == name and anim_player.is_playing():
		return
	cur_anim = name
	anim_player.play(name, 0.12)


## 变体数值/外观（占位：腐骨兵换色缩放；精英=铁甲屠夫位，弓手=影弓手位，祭司=灰烛司祭位）
func _apply_variant() -> void:
	if is_boss_model or is_flying:
		return
	var tint := Color.WHITE
	match kind:
		"elite":
			rank = "elite"
			max_hp = 150
			dmg = 13
			move_speed = 1.35
			visual.scale = Vector3.ONE * 1.28
			tint = Color(1.15, 0.55, 0.45)
		"archer":
			max_hp = 45
			dmg = 7
			move_speed = 1.9
			visual.scale = Vector3.ONE * 0.94
			tint = Color(0.55, 0.85, 0.65)
		"priest":
			max_hp = 55
			dmg = 6
			move_speed = 1.5
			visual.scale = Vector3.ONE * 1.02
			tint = Color(0.75, 0.60, 1.15)
		_:
			return
	hp = max_hp
	for m in _meshes:
		if not is_instance_valid(m):
			continue
		var mi := m as MeshInstance3D
		var base_mat: Material = mi.material_override
		if base_mat == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
			base_mat = mi.mesh.surface_get_material(0)
		if base_mat is StandardMaterial3D:
			var dup := (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			dup.albedo_color = dup.albedo_color * tint
			mi.material_override = dup
	if bar != null and bar.material_override is StandardMaterial3D:
		(bar.material_override as StandardMaterial3D).albedo_color = \
			Color(0.95, 0.45, 0.08) if kind == "elite" else \
			(Color(0.25, 0.75, 0.35) if kind == "archer" else Color(0.65, 0.35, 0.95))
	if bar != null:
		bar.position.y = 2.45 if kind == "elite" else 2.0
	configure_rank(rank)

## 远程变体 AI：保持距离放风筝；弓手射箭（投射物），祭司治疗友军（无伤者则放弱法弹）。
func _ranged_ai(offset: Vector3, distance: float, delta: float) -> void:
	var fx = stage.get("fx") if stage != null else null
	if break_t > 0 or stun_t > 0 or state == "hurt":
		velocity.x = move_toward(velocity.x, 0, move_speed * 4 * delta)
		velocity.z = move_toward(velocity.z, 0, move_speed * 4 * delta)
		return
	var want := 8.5 if kind == "archer" else 7.0
	if state == "cast":
		velocity.x = 0.0
		velocity.z = 0.0
		var fire_at := 30 if kind == "archer" else 54
		var dur := 40 if kind == "archer" else 66
		if state_t == fire_at:
			if kind == "archer":
				_fire_projectile(14.0, dmg, Color(1.0, 0.85, 0.55))
			else:
				_priest_cast(fx)
		if state_t >= dur:
			state = "idle"
			state_t = 0
			cd = 150 if kind == "archer" else 360
			token_hold_t = 20
		return
	var dir := offset.normalized() if distance > 0.01 else Vector3.FORWARD
	if distance < want - 1.5:
		state = "walk"
		velocity.x = -dir.x * move_speed
		velocity.z = -dir.z * move_speed
	elif distance > want + 1.5:
		state = "walk"
		velocity.x = dir.x * move_speed
		velocity.z = dir.z * move_speed
	else:
		state = "circle"
		_circle_move(offset, distance, delta)
	if cd == 0 and distance <= 11.5:
		var token_ok: bool = stage == null or not stage.has_method("request_attack_token") \
			or stage.request_attack_token(self)
		if token_ok:
			token_held = true
			state = "cast"
			state_t = 0
			if fx != null:
				fx.spawn_windup_glow(global_position + Vector3.UP * 1.6,
					Color(1.0, 0.65, 0.25, 1.0) if kind == "archer" else Color(0.7, 0.45, 1.0, 1.0),
					0.5 if kind == "archer" else 0.9)

func _fire_projectile(speed: float, damage: int, tint: Color) -> void:
	if not is_instance_valid(player):
		return
	var from := global_position + Vector3.UP * 1.45
	var to := player.global_position + Vector3.UP * 1.1
	var vel := (to - from).normalized() * speed
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.05, 0.05, 0.55)
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = tint
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(mi)
	mi.global_position = from
	mi.look_at(from + vel, Vector3.UP)
	_projectiles.append({"node": mi, "vel": vel, "dmg": damage, "t": 0.0})

func _priest_cast(fx) -> void:
	var healed := false
	if stage != null:
		for e in stage.get("enemies"):
			if is_instance_valid(e) and e != self and e.hp > 0 and e.hp < e.max_hp \
					and String(e.get("rank")) != "boss" \
					and global_position.distance_to(e.global_position) <= 9.0:
				e.hp = mini(e.max_hp, e.hp + 22)
				e._update_hp_bar()
				healed = true
				if fx != null:
					fx.spawn_ring(e.global_position + Vector3.UP * 1.2, 0.4, 1.1,
						Color(0.65, 0.95, 0.65, 0.9), 1.8, 0.4)
	if not healed:
		_fire_projectile(9.0, dmg, Color(0.75, 0.55, 1.0))

func _update_projectiles(delta: float) -> void:
	for p in _projectiles.duplicate():
		p.t += delta
		var node: MeshInstance3D = p.node
		if not is_instance_valid(node) or p.t > 2.5:
			if is_instance_valid(node):
				node.queue_free()
			_projectiles.erase(p)
			continue
		node.global_position += p.vel * delta
		if is_instance_valid(player) and player.hp > 0 \
				and node.global_position.distance_to(player.global_position + Vector3.UP * 1.0) <= 0.65:
			var dir: Vector3 = p.vel
			dir.y = 0.0
			player.take_hit(dir.normalized(), int(p.dmg), false,
				{"unblockable": false, "heavy": false, "chip": 0})
			node.queue_free()
			_projectiles.erase(p)

func configure_rank(new_rank: String, hp_override := -1) -> void:
	rank = new_rank
	if hp_override > 0:
		max_hp = hp_override
		hp = hp_override
	if rank == "elite":
		poise_max = CombatConfig.num("poise", "elite_max", 30.0)
	elif rank == "boss":
		poise_max = CombatConfig.num("poise", "boss_max", 30.0)
		break_max = CombatConfig.num("boss_break", "max", 100.0)
	else:
		poise_max = 0.0
	poise = poise_max
	poise_idle_t = 9999
	_update_hp_bar()

func set_rank(new_rank: String, hp_override := -1) -> void:
	configure_rank(new_rank, hp_override)

func _release_token(immediate := true) -> void:
	if stage != null and stage.has_method("release_attack_token"):
		stage.release_attack_token(self, immediate)
	token_held = false
	token_hold_t = 0

func add_break(amount: float, _source := "") -> bool:
	if rank != "boss" or hp <= 0 or boss_broken:
		return false
	break_gauge = minf(break_max, break_gauge + amount)
	break_idle_t = 0
	if break_gauge >= break_max:
		boss_broken = true
		stun_t = CombatConfig.integer("boss_break", "broken_stun_frames", 150)
		state = "hurt"
		state_t = 0
		_release_token(true)
		if stage != null and stage.has_method("notify_boss_broken"):
			stage.notify_boss_broken(self)
		_update_hp_bar()
		return true
	_update_hp_bar()
	return false

func apply_parry(_attacker: Node3D, attack_data: Dictionary = {}) -> Dictionary:
	_release_token(true)
	flash_t = 4
	_apply_flash()
	var dir := Vector3.ZERO
	if player != null and is_instance_valid(player):
		dir = global_position - player.global_position
		dir.y = 0.0
		dir = dir.normalized() if dir.length() > 0.001 else visual.basis.z
	var boss_broken_now := false
	if rank == "boss":
		recoil_t = 12
		sway_t = 12
		freeze_t = maxi(freeze_t, 10)
		var chain := bool(attack_data.get("chain", false))
		boss_broken_now = add_break(CombatConfig.num("boss_break",
			"parry_chain_gain" if chain else "parry_gain", 24.0 if chain else 18.0), "parry")
		if not boss_broken_now:
			state = "idle"
			state_t = 0
			cd = maxi(cd, 30)
	elif rank == "elite":
		poise = 0.0
		poise_idle_t = 0
		stun_t = CombatConfig.integer("guard", "parry_stun_elite_frames", 60)
		state = "hurt"
		state_t = 0
		freeze_t = maxi(freeze_t, 10)
		_start_knockback_values(dir, CombatConfig.num("guard", "parry_knockback_m", 0.5), 6)
		_shake(dir, 0.05, 10)
	else:
		stun_t = CombatConfig.integer("guard", "parry_stun_normal_frames", 70)
		state = "hurt"
		state_t = 0
		freeze_t = maxi(freeze_t, 10)
		_start_knockback_values(dir, CombatConfig.num("guard", "parry_knockback_m", 0.5), 6)
		_shake(dir, 0.05, 10)
	_update_hp_bar()
	return {"stun": stun_t, "boss_broken": boss_broken_now, "break_gauge": break_gauge}

func _physics_process(delta: float) -> void:
	if freeze_t > 0:
		freeze_t -= 1
		# hitstop：动画同步停住（判定帧起 0.09–0.11s），相机/粒子继续
		if anim_player != null:
			anim_player.speed_scale = 0.0
		if shake_t > 0:
			shake_t -= 1
			_shake_apply()
		return
	if anim_player != null and anim_player.speed_scale == 0.0:
		anim_player.speed_scale = 1.0
	if shake_t > 0:
		shake_t -= 1
		_shake_apply()
	else:
		if visual != null:
			visual.position = Vector3.ZERO
	state_t += 1
	cd = maxi(0, cd - 1)
	chain_age += 1
	break_t = maxi(0, break_t - 1)
	stun_t = maxi(0, stun_t - 1)
	flash_t = maxi(0, flash_t - 1)
	_apply_flash()
	poise_idle_t += 1
	break_idle_t += 1
	recoil_t = maxi(0, recoil_t - 1)
	sway_t = maxi(0, sway_t - 1)
	if visual != null:
		visual.rotation.x = -0.14 * float(maxi(recoil_t, sway_t)) / 12.0 \
			if maxi(recoil_t, sway_t) > 0 else 0.0
	if poise_max > 0.0 and poise < poise_max \
			and poise_idle_t >= CombatConfig.integer("poise", "regen_delay_frames", 90):
		poise = poise_max
	if rank == "boss" and break_gauge > 0.0 and not boss_broken \
			and break_idle_t >= CombatConfig.integer("boss_break", "decay_delay_frames", 180):
		var decay := CombatConfig.num("boss_break", "decay_per_sec", 8.0)
		if hp * 2 < max_hp:
			decay *= 0.5
		break_gauge = maxf(0.0, break_gauge - decay / 60.0)
	if token_hold_t > 0:
		token_hold_t -= 1
		if token_hold_t <= 0:
			_release_token(true)
	if state == "hurt" and stun_t <= 0 and break_t <= 0 and hp > 0:
		state = "idle"
		state_t = 0
		cd = maxi(cd, 12)
		if rank == "boss" and boss_broken:
			boss_broken = false
			break_gauge = 0.0
	if hp <= 0:
		if is_flying and state != "down":
			state = "fall"
			_play_fly_anim("fall")
		if state == "fall":
			velocity = Vector3.DOWN * 2.5
			move_and_slide()
			if is_on_floor():
				state = "down"
				death_t = 0
			return
		state = "down"
		death_t += 1
		if _boss_anim:
			_play_enemy_anim("death", 0.16)
			_update_trail(false)
		if not _dissolved and (not _boss_anim or death_t > 150):
			_start_dissolve()
		var total := 210 if _boss_anim else DEATH_FRAMES
		var fade_from := 150 if _boss_anim else 20
		var fade := clampf(float(death_t - fade_from) / float(total - fade_from), 0.0, 1.0)
		for m in _meshes:
			if is_instance_valid(m):
				m.transparency = fade
		if death_t > total:
			queue_free()
		return
	if stage.verify_mode:
		return
	_update_projectiles(delta)
	if is_flying:
		_fly_ai(delta)
	else:
		_ground_ai(delta)
	_update_hp_bar()

func _ground_ai(delta: float) -> void:
	if not is_instance_valid(player):
		return
	var offset := player.position - position
	offset.y = 0.0
	var distance := offset.length()
	if distance > 0.05:
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(offset.x, offset.z), minf(8 * delta, 1))
	if kind in ["archer", "priest"] and not _boss_anim:
		_ranged_ai(offset, distance, delta)
	elif _boss_anim:
		_boss_ai(offset, distance, delta)
	elif break_t > 0 or stun_t > 0 or state == "hurt":
		velocity.x = move_toward(velocity.x, 0, MOVE_SPEED * 4 * delta)
		velocity.z = move_toward(velocity.z, 0, MOVE_SPEED * 4 * delta)
	else:
		if state in ["idle", "walk", "circle"]:
			var wants_attack := cd == 0 and distance <= HIT_RANGE
			var token_available: bool = stage == null or not stage.has_method("attack_token_available") \
				or stage.attack_token_available(self)
			if wants_attack and token_available:
				if stage == null or not stage.has_method("request_attack_token") \
						or stage.request_attack_token(self):
					token_held = true
					state = "atk"
					state_t = 0
					struck = false
					_atk_variant += 1
				else:
					state = "circle"
			elif distance > HIT_RANGE and (token_available or distance > CombatConfig.num("attack_tokens", "circle_max_radius_m", 5.0)):
				state = "walk"
				if distance > 0.01:
					velocity.x = offset.normalized().x * move_speed
					velocity.z = offset.normalized().z * move_speed
			elif cd == 0 and not token_available:
				state = "circle"
			else:
				state = "idle"
				velocity.x = 0.0
				velocity.z = 0.0
			if state == "circle":
				_circle_move(offset, distance, delta)
		elif state == "atk":
			velocity.x = 0.0
			velocity.z = 0.0
			var fx = stage.get("fx") if stage != null else null
			if fx != null and state_t == 1:
				fx.spawn_telegraph(self, HIT_RANGE, Color(1.0, 0.55, 0.2, 1.0),
					float(WINDUP - 1) / 60.0)
				fx.spawn_windup_glow(global_position + visual.basis.z * 0.55 + Vector3.UP * 1.95,
					Color(1.0, 0.45, 0.12, 1.0), float(WINDUP - 1) / 60.0)
			if fx != null and state_t == WINDUP - 4:
				fx.spawn_slash_spec(global_position + visual.basis.z * 0.35 + Vector3.UP * 1.30,
					visual.rotation.y, fx.SPEC_GRUNT)
			if state_t == WINDUP and not struck:
				struck = true
				if distance <= HIT_RANGE and visual.basis.z.dot(offset.normalized()) >= cos(deg_to_rad(70)):
					var result: String = player.take_hit(visual.basis.z, dmg, self, {
						"unblockable": false, "heavy": kind == "elite", "chip": 2 if kind == "elite" else 0})
					if result == "hit":
						freeze_t = maxi(freeze_t, 3)
						_shake(visual.basis.z, 0.03, 3)
			if state_t >= RECOVER_END:
				state = "idle"
				state_t = 0
				cd = _rng.randi_range(COOLDOWN_MIN, COOLDOWN_MAX)
				token_hold_t = CombatConfig.integer("attack_tokens", "hold_after_recover_frames", 20)
		if state != "atk":
			if sword != null:
				sword.rotation.x = 0.2
		else:
			if sword != null:
				sword.rotation.x = -1.2 if state_t < WINDUP else 1.3
			if blade != null:
				blade.emission = Color(1, 0.35, 0.08) if state_t < WINDUP else Color.BLACK
	_sync_asset_anim()
	if knock_t > 0:
		move_and_collide(knock_dir * (knock_dist / float(knock_total)))
		knock_t -= 1
	velocity.y = -2
	move_and_slide()
	if snow_emitter != null:
		var h_speed := Vector2(velocity.x, velocity.z).length()
		snow_emitter.emitting = state in ["walk", "circle"] and h_speed > 0.3 and hp > 0
		if snow_emitter.amount != 16:
			snow_emitter.amount = 16

func _boss_start_move(move: String) -> void:
	_boss_move = move
	state = "boss_atk"
	state_t = 0
	struck = false
	_play_enemy_anim(move, 0.16)
	var fx = stage.get("fx") if stage != null else null
	if fx != null and BOSS_MOVES.has(move):
		var mv: Dictionary = BOSS_MOVES[move]
		fx.spawn_telegraph(self, float(mv["range"]),
			Color(1.0, 0.35, 0.15, 1.0) if move != "spin" else Color(0.75, 0.3, 1.0, 1.0),
			float(mv["hit"]) / 60.0)
		fx.spawn_windup_glow(_blade_points()[1],
			Color(1.0, 0.45, 0.12, 1.0), float(mv["hit"]) / 60.0)

func _boss_ai(offset: Vector3, distance: float, delta: float) -> void:
	_boss_ult_cd = maxi(0, _boss_ult_cd - 1)
	var fx = stage.get("fx") if stage != null else null
	# 出场亮相：波次激活后首帧（物理被 play3d 休眠开关控制）
	if not _boss_started:
		_boss_started = true
		state = "entrance"
		state_t = 0
		_play_enemy_anim("entrance", 0.0)
	if break_t > 0 or stun_t > 0 or state == "hurt":
		velocity.x = move_toward(velocity.x, 0, MOVE_SPEED * 4 * delta)
		velocity.z = move_toward(velocity.z, 0, MOVE_SPEED * 4 * delta)
		_update_trail(false)
		return
	match state:
		"entrance":
			velocity.x = 0.0
			velocity.z = 0.0
			if state_t == 135 and fx != null: # t=2.25 释放震地
				fx.spawn_ring(global_position + Vector3.UP * 0.15, 0.6, 3.2,
					Color(0.65, 0.8, 1.0, 1.0), 1.6, 0.5)
				_shake(visual.basis.z, 0.04, 8)
			if state_t >= 192:
				state = "idle"
				state_t = 0
				cd = 20
		"charge":
			velocity.x = 0.0
			velocity.z = 0.0
			if fx != null and state_t % 12 == 0:
				fx.spawn_arc_wrap(_blade_points()[1], 0.55, 0.35)
			if state_t >= 96:
				_boss_start_move("spin")
		"boss_atk":
			var mv: Dictionary = BOSS_MOVES[_boss_move]
			# 突进：前摇段向玩家压步（step 按 BOSS_SCALE 放大）
			if state_t < int(mv["hit"]) and float(mv["step"]) > 0.0 and distance > 0.8:
				var sp := float(mv["step"]) * BOSS_SCALE / (float(mv["hit"]) / 60.0)
				velocity.x = offset.normalized().x * sp
				velocity.z = offset.normalized().z * sp
			else:
				velocity.x = 0.0
				velocity.z = 0.0
			var swing_from := int(mv["hit"]) - 14
			_update_trail(state_t >= swing_from and state_t <= int(mv["hit"]) + 10)
			if fx != null and state_t == int(mv["hit"]) - 4:
				fx.spawn_slash_spec(global_position + visual.basis.z * 0.8 + Vector3.UP * 1.9,
					visual.rotation.y, fx.SPEC_HEAVY, _boss_move == "horizontal")
			if state_t == int(mv["hit"]) and not struck:
				struck = true
				var in_arc := _boss_move == "spin" or \
					visual.basis.z.dot(offset.normalized()) >= cos(deg_to_rad(80))
				if distance <= float(mv["range"]) and in_arc:
					var result: String = player.take_hit(visual.basis.z, int(mv["dmg"]), self, {
						"unblockable": false, "heavy": true, "chip": 4})
					if result in ["hit", "blocked"]:
						freeze_t = maxi(freeze_t, int(mv["hitstop"]))
						_shake(visual.basis.z, 0.05, int(mv["hitstop"]))
				if _boss_move == "downward" and fx != null:
					var tip: Vector3 = _blade_points()[1]
					fx.spawn_ring(Vector3(tip.x, global_position.y + 0.12, tip.z),
						0.5, 2.6, Color(0.75, 0.82, 1.0, 1.0), 1.8, 0.45)
					fx.spawn_hit(Vector3(tip.x, global_position.y + 0.25, tip.z),
						visual.basis.x, true)
					_shake(visual.basis.z, 0.06, 10)
			if state_t >= int(mv["cancel"]) and cd == 0 and distance <= 3.4 \
					and _boss_move != "spin" and _rng.randf() < 0.45:
				# 后摇可打断点衔接下一招（cancel_from 参数）
				_boss_atk_n += 1
				_boss_start_move("downward" if _boss_move == "horizontal" else "horizontal")
				cd = _rng.randi_range(int(mv["cd_min"]), int(mv["cd_max"]))
			elif state_t >= int(mv["dur"]):
				state = "idle"
				state_t = 0
				cd = _rng.randi_range(int(mv["cd_min"]), int(mv["cd_max"]))
				token_hold_t = CombatConfig.integer("attack_tokens", "hold_after_recover_frames", 20)
				_update_trail(false)
		_:
			# idle/walk/circle：追击 0.85m/s×BOSS_SCALE≈1.25m/s
			_update_trail(false)
			var token_available: bool = stage == null or not stage.has_method("attack_token_available") \
				or stage.attack_token_available(self)
			var wants := cd == 0 and distance <= 3.4
			if wants and token_available and (stage == null \
					or not stage.has_method("request_attack_token") \
					or stage.request_attack_token(self)):
				token_held = true
				_boss_atk_n += 1
				if hp * 2 <= max_hp and _boss_ult_cd == 0 and distance >= 2.2:
					_boss_ult_cd = 720
					state = "charge"
					state_t = 0
					_play_enemy_anim("charge", 0.16)
					if fx != null:
						fx.spawn_telegraph(self, 3.6, Color(0.75, 0.3, 1.0, 1.0), 2.26)
				elif distance <= 2.6 and _boss_atk_n % 2 == 0:
					_boss_start_move("downward")
				else:
					_boss_start_move("horizontal")
			elif distance > 2.4:
				state = "walk"
				_play_enemy_anim("walk")
				var sp := 0.85 * BOSS_SCALE
				velocity.x = offset.normalized().x * sp
				velocity.z = offset.normalized().z * sp
			else:
				state = "idle"
				_play_enemy_anim("idle")
				velocity.x = 0.0
				velocity.z = 0.0

func _circle_move(offset: Vector3, distance: float, _delta: float) -> void:
	# D4：没令牌者在 3.5–5.0m 环上横移 1.0m/s，90–150 帧换向。
	circle_t += 1
	if circle_t >= circle_switch_frames:
		circle_t = 0
		circle_dir *= -1.0
		circle_switch_frames = _rng.randi_range(
			CombatConfig.integer("attack_tokens", "circle_direction_min_frames", 90),
			CombatConfig.integer("attack_tokens", "circle_direction_max_frames", 150))
	var radial := offset.normalized() if distance > 0.01 else Vector3.FORWARD
	var tangent := Vector3(-radial.z, 0.0, radial.x) * circle_dir
	var min_r := CombatConfig.num("attack_tokens", "circle_min_radius_m", 3.5)
	var max_r := CombatConfig.num("attack_tokens", "circle_max_radius_m", 5.0)
	var radial_speed := 0.0
	if distance < min_r:
		radial_speed = -0.75
	elif distance > max_r:
		radial_speed = 0.75
	var move := tangent + radial * radial_speed
	if move.length() > 0.001:
		move = move.normalized() * CombatConfig.num("attack_tokens", "circle_speed_mps", 1.0)
	velocity.x = move.x
	velocity.z = move.z

func _fly_ai(delta: float) -> void:
	if not is_instance_valid(player):
		return
	if state == "fall":
		velocity = Vector3.DOWN * 2.5
		move_and_slide()
		if is_on_floor():
			state = "down"
		return
	_fly_attack_t += delta
	var to_player := player.global_position - global_position
	var horizontal := Vector3(to_player.x, 0.0, to_player.z)
	var d := horizontal.length()
	var desired := player.global_position + Vector3.UP * FLY_HEIGHT
	if d > FLY_ATTACK_RANGE + 0.35:
		state = "move"
		_play_fly_anim("fly")
		var dir := (desired - global_position).normalized()
		velocity = dir * FLY_SPEED
	else:
		state = "hover"
		_play_fly_anim("hover")
		velocity = Vector3.ZERO
		global_position.y = lerpf(global_position.y, player.global_position.y + FLY_HEIGHT, 1.0 - exp(-2.0 * delta))
		if _fly_attack_t >= FLY_ATTACK_PERIOD:
			if stage == null or not stage.has_method("request_attack_token") \
					or stage.request_attack_token(self):
				token_held = true
				_fly_attack_t = 0.0
				state = "atk"
				_play_fly_anim("dive")
				if d <= FLY_ATTACK_RANGE and player.has_method("take_hit"):
					player.take_hit(horizontal.normalized(), 8, self, {
						"unblockable": false, "heavy": false, "chip": 0})
				token_hold_t = CombatConfig.integer("attack_tokens", "hold_after_recover_frames", 20)
		move_and_slide()
	if state == "hurt":
		_play_fly_anim("hit")
	if visual != null and horizontal.length_squared() > 0.001:
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(horizontal.x, horizontal.z), minf(6.0 * delta, 1.0))

func _play_enemy_anim(name: String, blend := 0.12) -> void:
	if anim_player == null or not anim_player.has_animation(name):
		return
	if cur_anim == name and anim_player.is_playing():
		return
	cur_anim = name
	anim_player.play(name, blend)

func _sync_asset_anim() -> void:
	if anim_player == null:
		return
	if _boss_anim:
		# Boss 动作由 _boss_ai 直接驱动；这里只接管受击/死亡
		if state == "hurt":
			_play_enemy_anim("hurt", 0.08)
		elif state in ["down", "fall"]:
			_play_enemy_anim("death", 0.16)
		return
	if state != "atk":
		anim_player.speed_scale = 1.0
	match state:
		"walk", "move", "circle":
			_play_enemy_anim("walk")
		"atk":
			if _mixamo_atk:
				var clip: Dictionary = ATK_CLIPS[_atk_variant % ATK_CLIPS.size()]
				if state_t == 0:
					# 交替变体；seek 到蓄力段起点，手速峰值对齐 WINDUP 打击帧
					cur_anim = clip["name"]
					anim_player.play(clip["name"], 0.06)
					anim_player.seek(float(clip["from"]), true)
					anim_player.speed_scale = float(clip["windup_speed"])
				elif state_t == WINDUP:
					anim_player.speed_scale = float(clip["recover_speed"])
			else:
				# 攻击混合缩短：0.12s 混合会吃掉举剑蓄力的开头（可读性返工 2026-12-22）
				_play_enemy_anim("attack" if anim_player.has_animation("attack") else "atk", 0.06)
		"hurt":
			_play_enemy_anim("hit")
		"down", "fall":
			_play_enemy_anim("death" if anim_player.has_animation("death") else "down")
		_:
			_play_enemy_anim("idle")

func _update_hp_bar() -> void:
	if bar != null:
		bar.scale.x = maxf(0.01, float(hp) / float(maxi(1, max_hp)))
	if poise_bar != null:
		poise_bar.visible = hp > 0 and poise_max > 0.0
		if poise_max > 0.0:
			poise_bar.scale.x = maxf(0.01, poise / poise_max)

func _start_knockback(dir: Vector3, heavy: bool) -> void:
	_start_knockback_values(dir, 0.8 if heavy else 0.25, 10 if heavy else 6)

func _start_knockback_values(dir: Vector3, distance: float, frames: int) -> void:
	knock_dir = Vector3(dir.x, 0.0, dir.z)
	if knock_dir.length_squared() > 0.0001:
		knock_dir = knock_dir.normalized()
	knock_total = maxi(1, frames)
	knock_t = knock_total
	knock_dist = distance

func _shake(dir: Vector3, amp: float, frames: int) -> void:
	shake_dir = dir
	shake_amp = amp
	shake_t = frames

func _shake_apply() -> void:
	if visual == null:
		return
	var shake := shake_dir
	shake.y = 0.0
	if shake.length_squared() > 0.0001:
		shake = shake.normalized()
	visual.position = shake * shake_amp * cos((state_t - shake_t) * PI)

func take_hit(dmg: int, dir: Vector3, heavy: bool, opts: Dictionary = {}) -> void:
	if hp <= 0:
		return
	var kind := String(opts.get("kind", "normal"))
	hp -= dmg
	flash_t = 4
	_apply_flash()
	poise_idle_t = 0
	var fx = stage.get("fx") if stage != null else null
	if fx != null:
		fx.spawn_hit(global_position + Vector3.UP * 1.1 - dir * 0.32,
			Vector3(-dir.z, 0, dir.x), heavy)
	if hp <= 0:
		_release_token(true)
		state = "down"
		if snow_emitter != null:
			snow_emitter.emitting = false
		if is_flying:
			state = "fall"
			_play_fly_anim("fall")
		else:
			_play_enemy_anim("death" if anim_player != null and anim_player.has_animation("death") else "down", 0.08)
			_start_dissolve()
		_update_hp_bar()
		return
	# Boss 破势：普通/重击命中累积（弹反/格挡在玩家结算侧累积）。
	if rank == "boss" and kind == "normal":
		add_break(CombatConfig.num("boss_break",
			"heavy_hit_gain" if heavy else "normal_hit_gain", 5.0 if heavy else 2.0), "hit")
		if boss_broken:
			_start_knockback(dir, heavy)
			_shake(dir, 0.06, 8)
			_update_hp_bar()
			return
	# 反击/处决：D6 击退 1.6m/14 帧、硬直 50 帧，绕过防连晕与韧性晃动。
	if opts.has("force_stun_frames"):
		_release_token(true)
		_start_knockback_values(dir, float(opts.get("knockback_m", 1.6)),
			int(opts.get("knockback_frames", 14)))
		_shake(dir, 0.08, 12)
		stun_t = int(opts.get("force_stun_frames", 50))
		state = "hurt"
		state_t = 0
		_update_hp_bar()
		return
	# 精英/Boss 韧性（D6）：轻击削 10、重击削 25；韧性 >0 时轻击只晃不硬直。
	if poise_max > 0.0:
		var poise_dmg := float(opts.get("poise_dmg",
			CombatConfig.num("poise", "heavy_damage" if heavy else "light_damage", 25.0 if heavy else 10.0)))
		poise = maxf(0.0, poise - poise_dmg)
		_start_knockback(dir, heavy)
		_shake(dir, 0.06 if heavy else 0.035, 8 if heavy else 5)
		if poise <= 0.0:
			_release_token(true)
			stun_t = CombatConfig.integer("poise", "broken_stun_frames", 40)
			state = "hurt"
			state_t = 0
		elif heavy:
			_release_token(true)
			stun_t = 20
			state = "hurt"
			state_t = 0
		else:
			sway_t = 6
		_update_hp_bar()
		return
	_start_knockback(dir, heavy)
	_shake(dir, 0.06 if heavy else 0.035, 8 if heavy else 5)
	if is_flying:
		_release_token(true)
		state = "hurt"
		state_t = 0
		_play_fly_anim("hit")
		_update_hp_bar()
		return
	if break_t > 0 and not heavy:
		_update_hp_bar()
		return
	if chain_age <= CHAIN_WINDOW:
		chain_n += 1
	else:
		chain_n = 1
	chain_age = 0
	if chain_n >= 4 and not heavy:
		chain_n = 0
		break_t = BREAK_FRAMES
		_release_token(true)
		_update_hp_bar()
		return
	var mult := maxf(0.4, 1.0 - 0.2 * float(chain_n - 1))
	stun_t = maxi(4, int(round(20.0 * mult)))
	_release_token(true)
	state = "hurt"
	state_t = 0
	_update_hp_bar()

func _collect_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		_meshes.append(node)
	for child in node.get_children():
		_collect_meshes(child)

func _apply_flash() -> void:
	# 受击闪白 2–3 帧（顿帧期间保持，读感最强），随后衰减
	if _flash_mat == null:
		return
	_flash_mat.albedo_color.a = 0.85 if flash_t >= 3 else (0.40 if flash_t > 0 else 0.0)
	for m in _meshes:
		if is_instance_valid(m):
			m.material_overlay = _flash_mat if flash_t > 0 else null

func _start_dissolve() -> void:
	# 死亡消散：魂火升起 + 灰烬沉降，身体随后 transparency 淡出（见物理分支）
	if _dissolved:
		return
	_dissolved = true
	if bar != null:
		bar.visible = false
	if poise_bar != null:
		poise_bar.visible = false
	_release_token(true)
	var fx = stage.get("fx") if stage != null else null
	if fx != null:
		fx.spawn_soul_dissolve(global_position)

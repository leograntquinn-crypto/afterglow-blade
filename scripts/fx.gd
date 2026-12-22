extends Node3D
## FX v1 特效池（规格 A4 / D7，Item 14 完成品美术）。
## 贴图全部手绘于 art/fx/（tools/paint_fx_textures.py 分层绘制），
## 斩击弧 = 扇环网格 + fx_slash shader 扫过/侵蚀 + 墨迹层；
## 粒子用 CPUParticles3D 固定容量池循环复用（A4.9），不每次 new。
## 颜色峰值守 A4.6：普通攻击 peak ≤ 2.0，火花 ≤ 2.5。

const SLASH_TEX := preload("res://art/fx/slash_arc.png")
const NOISE_TEX := preload("res://art/fx/fx_noise.png")
const SPARK_TEX := preload("res://art/fx/spark.png")
const RING_TEX := preload("res://art/fx/impact_ring.png")
const WISP_TEX := preload("res://art/fx/soul_wisp.png")
const ASH_TEX := preload("res://art/fx/ash.png")
const SNOW_TEX := preload("res://art/fx/snow_puff.png")
const FLAME_TEX := preload("res://art/fx/flame.png")
const GLOW_TEX := preload("res://art/fx/glow_halo.png")
const EMBER_TEX := preload("res://art/fx/ember.png")
const SMOKE_TEX := preload("res://art/fx/lightning_smoke.png")
const CRACK_TEX := preload("res://art/fx/ground_crack.png")
const SLASH_SHADER := preload("res://shaders/fx_slash.gdshader")
const INK_SHADER := preload("res://shaders/fx_slash_ink.gdshader")
const FLAME_SHADER := preload("res://shaders/fx_flame.gdshader")
const BILLBOARD_SHADER := preload("res://shaders/fx_billboard.gdshader")
const TELEGRAPH_SHADER := preload("res://shaders/fx_telegraph.gdshader")
const LIGHTNING_SHADER := preload("res://shaders/fx_lightning.gdshader")
const CRACK_SHADER := preload("res://shaders/fx_ground_crack.gdshader")
const SPEC_NORMAL := preload("res://data/fx/slash_normal.tres")
const SPEC_NORMAL2 := preload("res://data/fx/slash_normal2.tres")
const SPEC_HEAVY := preload("res://data/fx/slash_heavy.tres")
const SPEC_GRUNT := preload("res://data/fx/slash_grunt.tres")
const SPEC_ULT := preload("res://data/fx/lightning_ult.tres")

var _slash_mesh: ArrayMesh
var _quad_mesh: QuadMesh
var _slash_pool: Array = []
var _billboard_pool: Array = [] # 冲击环 + 蓄力光晕共用（换贴图）
var _spark_pool: Array = []
var _soul_pool: Array = []
var _telegraph_pool: Array = []
var _lightning_pool: Array = []
var _arc_pool: Array = []
var _ember_pool: Array = []
var _telegraph_mesh: ArrayMesh
var _active: Array = []
var _glows: Array = [] # 篝火/灯笼常驻光晕呼吸
var _time := 0.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	_slash_mesh = _build_slash_mesh()
	_quad_mesh = QuadMesh.new()
	_quad_mesh.size = Vector2.ONE
	for i in 8:
		_slash_pool.append(_make_slash_slot())
	for i in 16:
		_billboard_pool.append(_make_billboard_slot())
	for i in 12:
		_spark_pool.append(_make_spark_slot())
	for i in 6:
		_soul_pool.append(_make_soul_slot())
	_telegraph_mesh = _build_telegraph_mesh()
	for i in 6:
		_telegraph_pool.append(_make_telegraph_slot())
	for i in 2:
		_lightning_pool.append(_make_lightning_slot())
	for i in 4:
		_arc_pool.append(_make_arc_slot())
	for i in 6:
		_ember_pool.append(_make_ember_slot())

# ---------------------------------------------------------------- 网格/槽位

func _build_slash_mesh() -> ArrayMesh:
	# 扇环：内径 0.26、外径 1.0（单位半径，spawn 时按 REACH 缩放），
	# 张角 140°（与判定半角 70° 对齐），40×4 段。UV.x 弧长，UV.y 半径。
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var idx := PackedInt32Array()
	var seg_a := 40
	var seg_r := 4
	for i in seg_a + 1:
		var a := deg_to_rad(-70.0 + 140.0 * float(i) / seg_a)
		for j in seg_r + 1:
			var r := lerpf(0.26, 1.0, float(j) / seg_r)
			verts.append(Vector3(sin(a), 0.0, cos(a)) * r)
			uvs.append(Vector2(float(i) / seg_a, float(j) / seg_r))
			normals.append(Vector3.UP)
	for i in seg_a:
		for j in seg_r:
			var a0 := i * (seg_r + 1) + j
			var b0 := (i + 1) * (seg_r + 1) + j
			idx.append_array([a0, b0, a0 + 1, b0, b0 + 1, a0 + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _slash_material(shader: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("tex", SLASH_TEX)
	m.set_shader_parameter("noise_tex", NOISE_TEX)
	return m

func _make_slash_slot() -> Dictionary:
	var root := Node3D.new()
	root.visible = false
	add_child(root)
	var ink := MeshInstance3D.new()
	ink.mesh = _slash_mesh
	ink.material_override = _slash_material(INK_SHADER)
	ink.position.y = -0.03
	ink.scale = Vector3(1.05, 1.0, 1.05)
	ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ink)
	var arc := MeshInstance3D.new()
	arc.mesh = _slash_mesh
	arc.material_override = _slash_material(SLASH_SHADER)
	arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(arc)
	return {"root": root, "mat": arc.material_override, "ink_mat": ink.material_override, "busy": false}

func _make_billboard_slot() -> Dictionary:
	var inst := MeshInstance3D.new()
	inst.mesh = _quad_mesh
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = BILLBOARD_SHADER
	m.set_shader_parameter("tex", RING_TEX)
	inst.material_override = m
	inst.visible = false
	add_child(inst)
	return {"node": inst, "mat": m, "busy": false}

func _particle_material(tex: Texture2D, add_blend: bool, hdr: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if add_blend else BaseMaterial3D.BLEND_MODE_MIX
	m.albedo_texture = tex
	m.albedo_color = hdr
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.no_depth_test = false
	return m

func _fade_ramp(c0: Color, c1: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, c0)
	g.set_color(1, c1)
	return g

func _make_spark_slot() -> GPUParticles3D:
	# D7：轻击 12 / 重击 20，速度 3–6m/s，寿命 0.18–0.30s，橙白峰值 2.5。
	# 用 GPUParticles3D 取 align-Y-to-velocity 让火花条纹顺飞行方向。
	var p := GPUParticles3D.new()
	p.amount = 20
	p.lifetime = 0.26
	p.one_shot = true
	p.explosiveness = 0.92
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.06
	pm.direction = Vector3(0, 0.25, -1).normalized()
	pm.spread = 26.0
	pm.gravity = Vector3(0, -5.5, 0)
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 6.0
	pm.damping_min = 2.0
	pm.damping_max = 4.0
	pm.scale_min = 0.7
	pm.scale_max = 1.3
	pm.particle_flag_align_y = true
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 1))
	ramp.set_color(1, Color(0.40, 0.62, 1, 0))
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	pm.color_ramp = ramp_tex
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.045, 0.30)
	quad.material = _particle_material(SPARK_TEX, true, Color(1.55, 2.05, 2.5, 1))
	p.draw_pass_1 = quad
	p.emitting = false
	add_child(p)
	return p

func _make_soul_slot() -> Dictionary:
	# 亡灵消散：魂火缕上飘 + 灰烬沉降，两层粒子
	var wisp := CPUParticles3D.new()
	wisp.amount = 26
	wisp.lifetime = 1.35
	wisp.one_shot = true
	wisp.explosiveness = 0.75
	wisp.local_coords = false
	wisp.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	wisp.emission_box_extents = Vector3(0.32, 0.75, 0.32)
	wisp.direction = Vector3.UP
	wisp.spread = 24.0
	wisp.gravity = Vector3(0, 0.55, 0)
	wisp.initial_velocity_min = 0.55
	wisp.initial_velocity_max = 1.25
	wisp.damping_min = 0.4
	wisp.damping_max = 0.9
	wisp.scale_amount_min = 0.55
	wisp.scale_amount_max = 1.0
	wisp.color_ramp = _fade_ramp(Color(1, 1, 1, 0.95), Color(0.55, 0.45, 1, 0))
	var wq := QuadMesh.new()
	wq.size = Vector2(0.34, 0.68)
	wq.material = _particle_material(WISP_TEX, true, Color(0.85, 1.15, 2.1, 1))
	wisp.mesh = wq
	wisp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wisp.emitting = false
	add_child(wisp)
	var ash := CPUParticles3D.new()
	ash.amount = 34
	ash.lifetime = 1.15
	ash.one_shot = true
	ash.explosiveness = 0.85
	ash.local_coords = false
	ash.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	ash.emission_box_extents = Vector3(0.36, 0.8, 0.36)
	ash.direction = Vector3.UP
	ash.spread = 55.0
	ash.gravity = Vector3(0, -0.85, 0)
	ash.initial_velocity_min = 0.35
	ash.initial_velocity_max = 1.0
	ash.damping_min = 0.8
	ash.damping_max = 1.6
	ash.angle_min = -180.0
	ash.angle_max = 180.0
	ash.angular_velocity_min = -140.0
	ash.angular_velocity_max = 140.0
	ash.scale_amount_min = 0.5
	ash.scale_amount_max = 1.1
	ash.color_ramp = _fade_ramp(Color(1, 1, 1, 0.9), Color(0.6, 0.62, 0.7, 0))
	var aq := QuadMesh.new()
	aq.size = Vector2(0.11, 0.11)
	aq.material = _particle_material(ASH_TEX, false, Color(1, 1, 1, 1))
	ash.mesh = aq
	ash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ash.emitting = false
	add_child(ash)
	return {"wisp": wisp, "ash": ash, "busy_until": 0.0}

# ---------------------------------------------------------------- 对外接口

## 斩击弧（VfxSpec 三段节奏 A4.1）。flip 镜像扫向。
## charge_override >= 0 时覆盖 spec.charge（重击蓄力与冻结接触帧对齐用）。
func spawn_slash_spec(pos: Vector3, yaw: float, spec: VfxSpec, flip := false,
		charge_override := -1.0) -> void:
	var slot: Dictionary = {}
	for s in _slash_pool:
		if not s.busy:
			slot = s
			break
	if slot.is_empty():
		return
	slot.busy = true
	var root: Node3D = slot.root
	root.visible = true
	root.global_position = pos
	root.rotation = Vector3.ZERO
	root.rotate_y(yaw)
	root.rotate_object_local(Vector3.FORWARD, deg_to_rad(spec.tilt_deg))
	root.scale = Vector3(spec.radius * (-1.0 if flip else 1.0), 1.0, spec.radius)
	slot.mat.set_shader_parameter("tint", spec.tint)
	slot.mat.set_shader_parameter("peak", spec.peak)
	slot.ink_mat.set_shader_parameter("tint", Color(0.05, 0.03, 0.08, 0.42))
	var charge: float = charge_override if charge_override >= 0.0 else spec.charge
	_active.append({"kind": "slash", "slot": slot, "t": 0.0,
		"charge": charge, "burst": spec.burst, "residual": spec.residual,
		"ink_residual": spec.residual * 1.9})

## 斩击弧（对齐实际剑刃扫掠平面）：basis 局部 +Z=剑刃方向、+Y=扫掠平面法线、
## +X=扫掠方向，扇面中心线与剑刃重合，不再独立画在身前（Quinn 判刀光与刀错位）。
func spawn_slash_basis(pos: Vector3, basis: Basis, spec: VfxSpec,
		charge_override := -1.0) -> void:
	var slot: Dictionary = {}
	for s in _slash_pool:
		if not s.busy:
			slot = s
			break
	if slot.is_empty():
		return
	slot.busy = true
	var root: Node3D = slot.root
	root.visible = true
	root.global_transform = Transform3D(
		basis.orthonormalized().scaled(Vector3(spec.radius, 1.0, spec.radius)), pos)
	slot.mat.set_shader_parameter("tint", spec.tint)
	slot.mat.set_shader_parameter("peak", spec.peak)
	slot.ink_mat.set_shader_parameter("tint", Color(0.05, 0.03, 0.08, 0.42))
	var charge: float = charge_override if charge_override >= 0.0 else spec.charge
	_active.append({"kind": "slash", "slot": slot, "t": 0.0,
		"charge": charge, "burst": spec.burst, "residual": spec.residual,
		"ink_residual": spec.residual * 1.9})

## 敌人预警扇形（A4.4）：贴地跟随敌人朝向，progress 在 dur 末到达边缘=判定帧。
## tint 可格挡橙 (1.0,0.55,0.2) / 不可格挡红紫 (0.95,0.15,0.45)，峰值 1.6。
func spawn_telegraph(follow: Node3D, radius: float, tint: Color, dur: float) -> void:
	var slot: Dictionary = {}
	for s in _telegraph_pool:
		if not s.busy:
			slot = s
			break
	if slot.is_empty():
		return
	slot.busy = true
	slot.node.visible = true
	slot.node.scale = Vector3(radius, 1.0, radius)
	slot.mat.set_shader_parameter("radius_m", radius)
	_active.append({"kind": "telegraph", "slot": slot, "t": 0.0, "dur": dur,
		"follow": follow, "tint": tint})

func _build_telegraph_mesh() -> ArrayMesh:
	# 贴地扇形：半径 1（spawn 缩放）、半角 70° 与敌人判定一致，UV.x 角度、UV.y 半径
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var idx := PackedInt32Array()
	var seg_a := 40
	var seg_r := 6
	for i in seg_a + 1:
		var a := deg_to_rad(-70.0 + 140.0 * float(i) / seg_a)
		for j in seg_r + 1:
			var r := float(j) / seg_r
			verts.append(Vector3(sin(a), 0.0, cos(a)) * r)
			uvs.append(Vector2(float(i) / seg_a, r))
			normals.append(Vector3.UP)
	for i in seg_a:
		for j in seg_r:
			var a0 := i * (seg_r + 1) + j
			var b0 := (i + 1) * (seg_r + 1) + j
			idx.append_array([a0, b0, a0 + 1, b0, b0 + 1, a0 + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _make_telegraph_slot() -> Dictionary:
	var inst := MeshInstance3D.new()
	inst.mesh = _telegraph_mesh
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = TELEGRAPH_SHADER
	inst.material_override = m
	inst.visible = false
	add_child(inst)
	return {"node": inst, "mat": m, "busy": false}


func _make_ember_slot() -> CPUParticles3D:
	# 命中橙色余烬点缀（电气风配色：蓝白为主、橙点缀）
	var p := CPUParticles3D.new()
	p.amount = 10
	p.lifetime = 0.7
	p.one_shot = true
	p.explosiveness = 0.92
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.08
	p.direction = Vector3.UP
	p.spread = 68.0
	p.gravity = Vector3(0, -5.0, 0)
	p.initial_velocity_min = 1.6
	p.initial_velocity_max = 4.2
	p.damping_min = 0.8
	p.damping_max = 1.6
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	p.color_ramp = _fade_ramp(Color(1, 1, 1, 1), Color(1, 0.32, 0.05, 0))
	var quad := QuadMesh.new()
	quad.size = Vector2(0.075, 0.075)
	quad.material = _particle_material(EMBER_TEX, true, Color(2.3, 1.25, 0.45, 1))
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = false
	add_child(p)
	return p

func _spawn_ember_accent(pos: Vector3, count: int) -> void:
	for p in _ember_pool:
		if not p.emitting:
			p.amount = count
			p.global_position = pos
			p.restart()
			return

## 命中火花（D7 位置由调用方算好）+ 小冲击环。
func spawn_hit(pos: Vector3, tangent_dir: Vector3, heavy: bool) -> void:
	for p in _spark_pool:
		if not p.emitting:
			p.amount = 20 if heavy else 12
			p.global_position = pos
			var look := pos + tangent_dir
			if pos.distance_squared_to(look) > 0.0001:
				p.look_at(look, Vector3.UP)
			p.restart()
			break
	spawn_ring(pos, 0.55 if heavy else 0.38, 1.15 if heavy else 0.85,
		Color(0.62, 0.82, 1.0, 0.9), 2.4 if heavy else 2.0, 0.22)
	# 电气风：接触帧电弧爆裂 + 橙色余烬点缀（参考图配色）
	spawn_arc_wrap(pos, 0.85 if heavy else 0.65, 0.34 if heavy else 0.26)
	_spawn_ember_accent(pos, 10 if heavy else 7)

## 格挡火花：沿用手绘火花贴图与固定池，峰值遵守 A4.6。
func spawn_block(pos: Vector3, tangent_dir: Vector3, heavy: bool) -> void:
	for p in _spark_pool:
		if not p.emitting:
			p.amount = 16 if heavy else 10
			p.global_position = pos
			var look := pos + tangent_dir
			if pos.distance_squared_to(look) > 0.0001:
				p.look_at(look, Vector3.UP)
			p.restart()
			break
	spawn_ring(pos, 0.34, 0.78, Color(0.75, 0.88, 1.0, 0.9), 2.0, 0.18)

## 弹反金白火花（D10.2：24 粒、HDR 峰值 2.5）+ 冲击环。
func spawn_parry(pos: Vector3, tangent_dir: Vector3) -> void:
	for p in _spark_pool:
		if not p.emitting:
			p.amount = 24
			p.global_position = pos
			var look := pos + tangent_dir
			if pos.distance_squared_to(look) > 0.0001:
				p.look_at(look, Vector3.UP)
			p.restart()
			break
	spawn_ring(pos, 0.42, 1.05, Color(0.80, 0.90, 1.0, 0.95), 2.5, 0.24)
	spawn_arc_wrap(pos, 1.0, 0.45)

func spawn_ring(pos: Vector3, s0: float, s1: float, tint: Color, peak: float, dur: float) -> void:
	var slot := _free_billboard()
	if slot.is_empty():
		return
	slot.mat.set_shader_parameter("tex", RING_TEX)
	slot.mat.set_shader_parameter("peak", peak)
	slot.node.global_position = pos
	slot.node.visible = true
	_active.append({"kind": "ring", "slot": slot, "t": 0.0, "dur": dur,
		"s0": s0, "s1": s1, "tint": tint})

## 蓄力光晕（敌人举剑预警，给玩家闪避信息）：由小到大、渐亮，dur 末切断。
func spawn_windup_glow(pos: Vector3, tint: Color, dur: float) -> void:
	var slot := _free_billboard()
	if slot.is_empty():
		return
	slot.mat.set_shader_parameter("tex", GLOW_TEX)
	slot.mat.set_shader_parameter("peak", 1.9)
	slot.node.global_position = pos
	slot.node.visible = true
	_active.append({"kind": "glow", "slot": slot, "t": 0.0, "dur": dur, "tint": tint})

func _free_billboard() -> Dictionary:
	for s in _billboard_pool:
		if not s.busy:
			s.busy = true
			return s
	return {}

## 死亡消散：魂火 + 灰烬（身体淡出由敌人自身 transparency 驱动）。
func spawn_soul_dissolve(pos: Vector3) -> void:
	for s in _soul_pool:
		if _time >= s.busy_until:
			s.busy_until = _time + 1.5
			s.wisp.global_position = pos + Vector3.UP * 0.85
			s.ash.global_position = pos + Vector3.UP * 0.85
			s.wisp.restart()
			s.ash.restart()
			spawn_arc_wrap(pos + Vector3.UP * 0.9, 1.05, 0.65)
			return

## 雪地脚步尘：挂在角色脚下，调用方按速度开关 emitting / amount_ratio。
func make_snow_emitter() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 30
	p.lifetime = 0.55
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.30
	p.direction = Vector3(0, 1, 0)
	p.spread = 62.0
	p.gravity = Vector3(0, -1.6, 0)
	p.initial_velocity_min = 0.35
	p.initial_velocity_max = 0.95
	p.damping_min = 1.2
	p.damping_max = 2.2
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.5
	p.color_ramp = _fade_ramp(Color(1, 1, 1, 0.70), Color(0.92, 0.95, 1, 0))
	var quad := QuadMesh.new()
	quad.size = Vector2(0.42, 0.42)
	quad.material = _particle_material(SNOW_TEX, false, Color(1, 1, 1, 1))
	p.mesh = quad
	p.emitting = false
	return p

## 篝火：火焰面片 + 光晕 + 上飘余烬（常驻）。pos 为火堆中心地面点。
func make_campfire(pos: Vector3, flame_scale := 1.0) -> void:
	var holder := Node3D.new()
	holder.position = pos
	add_child(holder)
	_add_flame(holder, Vector3(0, 0.62 * flame_scale, 0), Vector2(0.95, 1.35) * flame_scale, 1.7)
	_add_flame(holder, Vector3(0.10, 0.48 * flame_scale, 0.06), Vector2(0.62, 0.95) * flame_scale, 1.45)
	_add_glow(holder, Vector3(0, 0.55 * flame_scale, 0), 2.6 * flame_scale, 0.34)
	var ember := CPUParticles3D.new()
	ember.amount = 16
	ember.lifetime = 1.7
	ember.local_coords = false
	ember.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	ember.emission_sphere_radius = 0.28
	ember.direction = Vector3.UP
	ember.spread = 26.0
	ember.gravity = Vector3(0.12, 0.85, 0)
	ember.initial_velocity_min = 0.5
	ember.initial_velocity_max = 1.1
	ember.damping_min = 0.2
	ember.damping_max = 0.5
	ember.scale_amount_min = 0.5
	ember.scale_amount_max = 1.0
	ember.color_ramp = _fade_ramp(Color(1, 1, 1, 1), Color(1, 0.3, 0.05, 0))
	var eq := QuadMesh.new()
	eq.size = Vector2(0.07, 0.07)
	eq.material = _particle_material(EMBER_TEX, true, Color(2.2, 1.2, 0.45, 1))
	ember.mesh = eq
	ember.position = Vector3(0, 0.35, 0)
	holder.add_child(ember)

## 石灯笼：小火焰 + 光晕。pos 为灯室中心。
func make_lantern(pos: Vector3) -> void:
	var holder := Node3D.new()
	holder.position = pos
	add_child(holder)
	_add_flame(holder, Vector3.ZERO, Vector2(0.34, 0.52), 1.5)
	_add_glow(holder, Vector3.ZERO, 1.5, 0.30)

func _add_flame(parent: Node3D, at: Vector3, size: Vector2, peak: float) -> void:
	var inst := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = size
	inst.mesh = quad
	inst.position = at
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = FLAME_SHADER
	m.set_shader_parameter("tex", FLAME_TEX)
	m.set_shader_parameter("noise_tex", NOISE_TEX)
	m.set_shader_parameter("phase", _rng.randf())
	m.set_shader_parameter("peak", peak)
	inst.material_override = m
	parent.add_child(inst)

func _add_glow(parent: Node3D, at: Vector3, size: float, alpha: float) -> void:
	var inst := MeshInstance3D.new()
	inst.mesh = _quad_mesh
	inst.position = at
	inst.scale = Vector3.ONE * size
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = BILLBOARD_SHADER
	m.set_shader_parameter("tex", GLOW_TEX)
	m.set_shader_parameter("tint", Color(1.0, 0.62, 0.30, alpha))
	m.set_shader_parameter("peak", 1.25)
	inst.material_override = m
	parent.add_child(inst)
	_glows.append({"mat": m, "alpha": alpha, "phase": _rng.randf() * TAU})

# ---------------------------------------------------------------- 雷击大招
# 参考图风格：蓝白主闪电从天劈落 + 多级分叉电弧 + 紫蓝烟柱 +
# 落点地面放射电裂纹 + 橙火花点缀 + HDR 亮芯（A4.6 大招 peak 3.0）。
# 节奏走 SPEC_ULT（A4.1 大招 0.40/0.12/0.80）：前摇预警圈+聚集电弧，
# 爆发落雷最亮并结算伤害（on_strike 回调），残留电弧衰减+裂纹扩散。

func _lightning_material(tint: Color, peak: float, core_width: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = LIGHTNING_SHADER
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("peak", peak)
	m.set_shader_parameter("core_width", core_width)
	m.set_shader_parameter("alpha_mul", 0.0)
	return m

func _bolt_mi(parent: Node3D, mat: ShaderMaterial) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	parent.add_child(mi)
	return mi

func _flat_quad(parent: Node3D, tex: Texture2D, tint: Color, peak: float, y: float) -> Dictionary:
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.orientation = PlaneMesh.FACE_Y
	mi.mesh = quad
	mi.position.y = y
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = CRACK_SHADER
	m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("peak", peak)
	m.set_shader_parameter("alpha_mul", 0.0)
	m.set_shader_parameter("reveal", 0.0)
	mi.material_override = m
	mi.visible = false
	parent.add_child(mi)
	return {"node": mi, "mat": m}

func _burst_particles(parent: Node3D, amount: int, lifetime: float, tex: Texture2D,
		hdr: Color, quad_size: Vector2, vel_min: float, vel_max: float,
		gravity: Vector3, ramp: Gradient, y: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = true
	p.explosiveness = 0.94
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.35
	p.direction = Vector3.UP
	p.spread = 72.0
	p.gravity = gravity
	p.initial_velocity_min = vel_min
	p.initial_velocity_max = vel_max
	p.damping_min = 0.6
	p.damping_max = 1.8
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	p.color_ramp = ramp
	var quad := QuadMesh.new()
	quad.size = quad_size
	quad.material = _particle_material(tex, true, hdr)
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position.y = y
	p.emitting = false
	parent.add_child(p)
	return p

func _make_lightning_slot() -> Dictionary:
	var root := Node3D.new()
	root.visible = false
	add_child(root)
	var main_mat := _lightning_material(Color(0.45, 0.72, 1.0, 1.0), SPEC_ULT.peak, 0.20)
	var glow_mat := _lightning_material(Color(0.28, 0.48, 1.0, 1.0), 1.6, 0.55)
	var branch_mat := _lightning_material(Color(0.42, 0.66, 1.0, 1.0), 2.6, 0.28)
	var smoke := CPUParticles3D.new()
	smoke.amount = 16
	smoke.lifetime = 1.25
	smoke.one_shot = true
	smoke.explosiveness = 0.55
	smoke.local_coords = false
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.55
	smoke.direction = Vector3.UP
	smoke.spread = 20.0
	smoke.gravity = Vector3(0.25, 1.15, 0.0)
	smoke.initial_velocity_min = 2.0
	smoke.initial_velocity_max = 3.8
	smoke.damping_min = 0.5
	smoke.damping_max = 1.1
	smoke.angle_min = -180.0
	smoke.angle_max = 180.0
	smoke.angular_velocity_min = -55.0
	smoke.angular_velocity_max = 55.0
	smoke.scale_amount_min = 0.9
	smoke.scale_amount_max = 1.45
	smoke.color_ramp = _fade_ramp(Color(1, 1, 1, 0.34), Color(0.55, 0.45, 1, 0))
	var sq := QuadMesh.new()
	sq.size = Vector2(1.25, 2.1)
	sq.material = _particle_material(SMOKE_TEX, true, Color(0.20, 0.36, 1.05, 1))
	smoke.mesh = sq
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.position.y = 0.7
	smoke.emitting = false
	root.add_child(smoke)
	var embers := _burst_particles(root, 48, 0.85, EMBER_TEX,
		Color(2.3, 1.25, 0.45, 1), Vector2(0.09, 0.09), 3.0, 7.5,
		Vector3(0, -6.5, 0), _fade_ramp(Color(1, 1, 1, 1), Color(1, 0.32, 0.05, 0)), 0.25)
	var sparks := _burst_particles(root, 34, 0.55, SPARK_TEX,
		Color(1.5, 2.0, 2.5, 1), Vector2(0.05, 0.42), 4.0, 8.5,
		Vector3(0, -4.0, 0), _fade_ramp(Color(1, 1, 1, 1), Color(0.45, 0.65, 1, 0)), 0.35)
	var warn := _flat_quad(root, RING_TEX, Color(0.48, 0.32, 1.0, 1.0), 1.6, 0.06)
	var crack := _flat_quad(root, CRACK_TEX, Color(0.50, 0.62, 1.0, 1.0), 2.6, 0.10)
	var light := OmniLight3D.new()
	light.position.y = 2.2
	light.light_color = Color(0.65, 0.80, 1.0)
	light.light_energy = 0.0
	light.omni_range = 13.0
	light.light_volumetric_fog_energy = 2.5
	root.add_child(light)
	return {
		"root": root, "busy": false,
		"main_mi": _bolt_mi(root, main_mat), "main_mat": main_mat,
		"glow_mi": _bolt_mi(root, glow_mat), "glow_mat": glow_mat,
		"branch_mi": _bolt_mi(root, branch_mat), "branch_mat": branch_mat,
		"smoke": smoke, "embers": embers, "sparks": sparks,
		"warn": warn, "crack": crack, "light": light,
	}

func _make_arc_slot() -> Dictionary:
	var root := Node3D.new()
	root.visible = false
	add_child(root)
	var mat := _lightning_material(Color(0.45, 0.70, 1.0, 1.0), 2.4, 0.30)
	return {"root": root, "busy": false, "mi": _bolt_mi(root, mat), "mat": mat}

## 中点位移分形折线：a→b，rough 为首层横向偏移量（米）。
func _bolt_points(a: Vector3, b: Vector3, rough: float, iters: int) -> PackedVector3Array:
	var pts := PackedVector3Array([a, b])
	var r := rough
	for _i in iters:
		var next := PackedVector3Array()
		for j in pts.size() - 1:
			var p0 := pts[j]
			var p1 := pts[j + 1]
			next.append(p0)
			var mid := (p0 + p1) * 0.5
			var dir := (p1 - p0).normalized()
			var side := dir.cross(Vector3.RIGHT)
			if side.length_squared() < 0.01:
				side = dir.cross(Vector3.FORWARD)
			side = side.normalized()
			var side2 := dir.cross(side).normalized()
			mid += side * _rng.randf_range(-r, r) + side2 * _rng.randf_range(-r, r)
			next.append(mid)
		next.append(pts[pts.size() - 1])
		pts = next
		r *= 0.52
	return pts

## 折线集 → 交叉带状网格（两组侧向提示，任意镜头角度可读）。
## lines: Array[PackedVector3Array]（局部坐标），widths: Array[float]。
func _ribbon_mesh(lines: Array, widths: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var hints := [Vector3.RIGHT, Vector3.FORWARD]
	for li in lines.size():
		var pts: PackedVector3Array = lines[li]
		var width: float = widths[li]
		for hint in hints:
			var base := verts.size()
			for i in pts.size():
				var dir: Vector3
				if i == 0:
					dir = (pts[1] - pts[0]).normalized()
				elif i == pts.size() - 1:
					dir = (pts[i] - pts[i - 1]).normalized()
				else:
					dir = (pts[i + 1] - pts[i - 1]).normalized()
				var side := dir.cross(hint)
				if side.length_squared() < 0.001:
					side = dir.cross(Vector3.UP)
				side = side.normalized()
				var taper := sin(PI * clampf(float(i) / maxf(1.0, pts.size() - 1), 0.02, 0.98))
				var half := width * 0.5 * (0.35 + 0.65 * taper)
				verts.append(pts[i] - side * half)
				verts.append(pts[i] + side * half)
				var v := float(i) / maxf(1.0, pts.size() - 1)
				uvs.append(Vector2(0, v))
				uvs.append(Vector2(1, v))
			for i in pts.size() - 1:
				var a0 := base + i * 2
				idx.append_array([a0, a0 + 1, a0 + 2, a0 + 1, a0 + 3, a0 + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

## 生成一帧雷击几何：主干 + 多级分叉（局部坐标，落点为原点）。
func _regen_lightning(slot: Dictionary, strength: float) -> void:
	var top := Vector3(_rng.randf_range(-1.6, 1.6), 15.0, _rng.randf_range(-1.6, 1.6))
	var main := _bolt_points(top, Vector3.ZERO, 1.35, 5)
	slot.main_mi.mesh = _ribbon_mesh([main], [0.23])
	slot.glow_mi.mesh = _ribbon_mesh([main], [0.72])
	var lines: Array = []
	var widths: Array = []
	var branch_count := int(round(lerpf(5.0, 11.0, strength)))
	for i in branch_count:
		var at := main[_rng.randi_range(4, main.size() - 6)]
		var dir := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.85, -0.15),
			_rng.randf_range(-1, 1)).normalized()
		var len := _rng.randf_range(1.6, 4.6) * (0.5 + 0.5 * strength)
		var bp := _bolt_points(at, at + dir * len, 0.42, 4)
		lines.append(bp)
		widths.append(0.16)
		# 二级分叉
		if _rng.randf() < 0.75:
			var at2 := bp[_rng.randi_range(2, bp.size() - 3)]
			var dir2 := (dir + Vector3(_rng.randf_range(-0.9, 0.9),
				_rng.randf_range(-0.5, 0.1), _rng.randf_range(-0.9, 0.9))).normalized()
			lines.append(_bolt_points(at2, at2 + dir2 * len * 0.45, 0.22, 3))
			widths.append(0.08)
	slot.branch_mi.mesh = _ribbon_mesh(lines, widths)

## 雷击大招：pos 为落点地面，on_strike(pos) 在爆发帧回调结算伤害。
func spawn_lightning(pos: Vector3, on_strike: Callable) -> bool:
	var slot: Dictionary = {}
	for s in _lightning_pool:
		if not s.busy:
			slot = s
			break
	if slot.is_empty():
		return false
	slot.busy = true
	slot.root.visible = true
	slot.root.global_position = pos
	slot.root.rotation.y = _rng.randf() * TAU
	slot.warn.node.visible = true
	slot.warn.node.scale = Vector3.ONE * SPEC_ULT.radius * 2.6
	slot.crack.node.visible = false
	slot.crack.node.scale = Vector3.ONE * SPEC_ULT.radius * 2.7
	slot.main_mi.visible = false
	slot.glow_mi.visible = false
	slot.branch_mi.visible = true
	slot.light.light_energy = 0.0
	_active.append({"kind": "lightning", "slot": slot, "t": 0.0, "pos": pos,
		"on_strike": on_strike, "struck": false, "regen_t": 1.0})
	return true

func _update_lightning(e: Dictionary, delta: float) -> void:
	var slot: Dictionary = e.slot
	var t: float = e.t
	var charge := SPEC_ULT.charge
	var burst_end := charge + SPEC_ULT.burst
	var total := burst_end + SPEC_ULT.residual
	e.regen_t += delta
	if t < charge:
		# 前摇：紫蓝预警圈收缩脉动 + 天空聚集电弧 + 微光渐强
		var k := t / charge
		var pulse := 0.75 + 0.25 * sin(t * 34.0)
		slot.warn.mat.set_shader_parameter("alpha_mul", (0.25 + 0.75 * k) * pulse)
		slot.warn.mat.set_shader_parameter("reveal", 1.0)
		var s := SPEC_ULT.radius * 2.6 * lerpf(1.25, 1.0, k)
		slot.warn.node.scale = Vector3.ONE * s
		if e.regen_t >= 0.07:
			e.regen_t = 0.0
			_regen_lightning(slot, 0.35 + 0.4 * k)
		slot.branch_mat.set_shader_parameter("alpha_mul", 0.18 + 0.5 * k * k)
		slot.light.light_energy = 2.2 * k * k
		return
	if not e.struck:
		e.struck = true
		slot.warn.node.visible = false
		slot.main_mi.visible = true
		slot.glow_mi.visible = true
		slot.crack.node.visible = true
		slot.smoke.restart()
		slot.embers.restart()
		slot.sparks.restart()
		_regen_lightning(slot, 1.0)
		e.regen_t = 0.0
		if e.on_strike.is_valid():
			e.on_strike.call(e.pos)
	if t < burst_end:
		# 爆发：主干最亮、快速抖动重生、落点强闪
		var k2 := (t - charge) / SPEC_ULT.burst
		if e.regen_t >= 0.028:
			e.regen_t = 0.0
			_regen_lightning(slot, 1.0)
		var flicker := _rng.randf_range(0.78, 1.0)
		slot.main_mat.set_shader_parameter("alpha_mul", flicker)
		slot.glow_mat.set_shader_parameter("alpha_mul", 0.55 * flicker)
		slot.branch_mat.set_shader_parameter("alpha_mul", 0.95 * flicker)
		slot.crack.mat.set_shader_parameter("reveal", clampf(k2 * 1.6, 0.0, 1.0))
		slot.crack.mat.set_shader_parameter("alpha_mul", 1.0)
		slot.light.light_energy = lerpf(9.5, 5.0, k2)
		return
	# 残留：电弧衰减闪烁、裂纹扩散后淡出、烟柱上飘（粒子自有寿命）
	var k3 := clampf((t - burst_end) / SPEC_ULT.residual, 0.0, 1.0)
	if e.regen_t >= 0.085:
		e.regen_t = 0.0
		_regen_lightning(slot, 1.0 - k3 * 0.7)
	var decay := pow(1.0 - k3, 1.6) * _rng.randf_range(0.45, 1.0)
	slot.main_mat.set_shader_parameter("alpha_mul", decay)
	slot.glow_mat.set_shader_parameter("alpha_mul", decay * 0.5)
	slot.branch_mat.set_shader_parameter("alpha_mul", decay * 0.9)
	slot.crack.mat.set_shader_parameter("reveal", 1.0)
	slot.crack.mat.set_shader_parameter("alpha_mul", pow(1.0 - k3, 1.25))
	slot.light.light_energy = 5.0 * pow(1.0 - k3, 2.0)
	if t >= total:
		slot.root.visible = false
		slot.light.light_energy = 0.0
		slot.busy = false
		_active.erase(e)

## 小电弧缠绕（弹反/处决/命中爆裂）：目标身上随机分叉电弧闪烁衰减。
func spawn_arc_wrap(pos: Vector3, radius := 0.9, dur := 0.4) -> void:
	var slot: Dictionary = {}
	for s in _arc_pool:
		if not s.busy:
			slot = s
			break
	if slot.is_empty():
		return
	slot.busy = true
	slot.root.visible = true
	slot.root.global_position = pos
	slot.mi.visible = true
	_active.append({"kind": "arc", "slot": slot, "t": 0.0, "dur": dur,
		"radius": radius, "regen_t": 1.0})

func _regen_arc(slot: Dictionary, radius: float) -> void:
	var lines: Array = []
	var widths: Array = []
	for i in 8:
		var a := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1.1, 0.4),
			_rng.randf_range(-1, 1)).normalized() * radius * _rng.randf_range(0.5, 0.85)
		var b := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0.2, 1.2),
			_rng.randf_range(-1, 1)).normalized() * radius * _rng.randf_range(0.5, 0.9)
		lines.append(_bolt_points(a, b, radius * 0.34, 4))
		widths.append(0.07)
	slot.mi.mesh = _ribbon_mesh(lines, widths)

func _update_arc(e: Dictionary, delta: float) -> void:
	var slot: Dictionary = e.slot
	e.regen_t += delta
	if e.regen_t >= 0.05:
		e.regen_t = 0.0
		_regen_arc(slot, e.radius)
	var k := clampf(e.t / e.dur, 0.0, 1.0)
	slot.mat.set_shader_parameter("alpha_mul",
		pow(1.0 - k, 1.2) * _rng.randf_range(0.55, 1.0))
	if k >= 1.0:
		slot.root.visible = false
		slot.busy = false
		_active.erase(e)

# ---------------------------------------------------------------- 池更新

func _process(delta: float) -> void:
	_time += delta
	for g in _glows:
		var a: float = g.alpha * (0.88 + 0.12 * sin(_time * 7.3 + g.phase)
			+ 0.05 * sin(_time * 13.7 + g.phase * 2.0))
		g.mat.set_shader_parameter("tint", Color(1.0, 0.62, 0.30, a))
	for e in _active.duplicate():
		e.t += delta
		match e.kind:
			"slash":
				_update_slash(e)
			"telegraph":
				_update_telegraph(e)
			"ring":
				var k: float = clampf(e.t / e.dur, 0.0, 1.0)
				var s: float = lerpf(e.s0, e.s1, 1.0 - pow(1.0 - k, 2.2))
				e.slot.node.scale = Vector3.ONE * s
				var tint: Color = e.tint
				tint.a *= pow(1.0 - k, 1.4)
				e.slot.mat.set_shader_parameter("tint", tint)
				if k >= 1.0:
					_release_billboard(e)
			"lightning":
				_update_lightning(e, delta)
			"arc":
				_update_arc(e, delta)
			"glow":
				var k2: float = clampf(e.t / e.dur, 0.0, 1.0)
				e.slot.node.scale = Vector3.ONE * lerpf(0.55, 1.35, k2 * k2)
				var tint2: Color = e.tint
				tint2.a *= k2 * k2 * 0.85
				e.slot.mat.set_shader_parameter("tint", tint2)
				if k2 >= 1.0:
					_release_billboard(e)

func _update_slash(e: Dictionary) -> void:
	# A4.1 三段：蓄力（微亮渐显）→ 爆发（头部扫过，接触帧最亮）→ 残留（侵蚀消散）
	var slot: Dictionary = e.slot
	var t: float = e.t
	var charge: float = e.charge
	var burst: float = e.burst
	var sweep := 0.0
	var alpha := 0.0
	var erode := 0.0
	if t < charge:
		var k := t / maxf(charge, 0.001)
		sweep = 0.06 * k
		alpha = 0.30 * k
	elif t < charge + burst:
		var k2 := (t - charge) / maxf(burst, 0.001)
		sweep = lerpf(0.06, 1.0, pow(k2, 0.85))
		alpha = lerpf(0.55, 1.0, k2)
	else:
		sweep = 1.0
		var k3: float = clampf((t - charge - burst) / maxf(e.residual, 0.001), 0.0, 1.0)
		alpha = pow(1.0 - k3, 1.35)
		erode = k3 * 0.85
	slot.mat.set_shader_parameter("sweep", sweep)
	slot.mat.set_shader_parameter("alpha_mul", alpha)
	slot.mat.set_shader_parameter("erode_amt", erode)
	# 墨迹：扫过同步，残留更久（ink_residual）
	var ink_alpha := alpha
	var ink_erode := 0.0
	if t >= charge + burst:
		var ik: float = clampf((t - charge - burst) / maxf(e.ink_residual, 0.001), 0.0, 1.0)
		ink_alpha = pow(1.0 - ik, 1.1)
		ink_erode = ik * 0.8
	slot.ink_mat.set_shader_parameter("sweep", sweep)
	slot.ink_mat.set_shader_parameter("alpha_mul", ink_alpha)
	slot.ink_mat.set_shader_parameter("erode_amt", ink_erode)
	if t >= charge + burst + e.ink_residual:
		slot.root.visible = false
		slot.busy = false
		_active.erase(e)

func _update_telegraph(e: Dictionary) -> void:
	var slot: Dictionary = e.slot
	var follow: Node3D = e.follow
	if is_instance_valid(follow):
		var visual: Node3D = follow.get("visual")
		var yaw := visual.rotation.y if visual != null else follow.rotation.y
		slot.node.global_position = follow.global_position + Vector3.UP * 0.07
		slot.node.rotation = Vector3(0, yaw, 0)
	var k: float = clampf(e.t / e.dur, 0.0, 1.0)
	slot.mat.set_shader_parameter("progress", k)
	var tint: Color = e.tint
	# 出现快速淡入，判定帧后立刻切断（不残留误导）
	tint.a = clampf(e.t / 0.06, 0.0, 1.0) * (1.0 if k < 1.0 else 0.0)
	slot.mat.set_shader_parameter("tint", tint)
	if k >= 1.0:
		slot.node.visible = false
		slot.busy = false
		_active.erase(e)

func _release_billboard(e: Dictionary) -> void:
	e.slot.node.visible = false
	e.slot.busy = false
	_active.erase(e)

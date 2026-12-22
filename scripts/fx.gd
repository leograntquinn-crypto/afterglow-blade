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
const SLASH_SHADER := preload("res://shaders/fx_slash.gdshader")
const INK_SHADER := preload("res://shaders/fx_slash_ink.gdshader")
const FLAME_SHADER := preload("res://shaders/fx_flame.gdshader")
const BILLBOARD_SHADER := preload("res://shaders/fx_billboard.gdshader")
const TELEGRAPH_SHADER := preload("res://shaders/fx_telegraph.gdshader")
const SPEC_NORMAL := preload("res://data/fx/slash_normal.tres")
const SPEC_NORMAL2 := preload("res://data/fx/slash_normal2.tres")
const SPEC_HEAVY := preload("res://data/fx/slash_heavy.tres")
const SPEC_GRUNT := preload("res://data/fx/slash_grunt.tres")

var _slash_mesh: ArrayMesh
var _quad_mesh: QuadMesh
var _slash_pool: Array = []
var _billboard_pool: Array = [] # 冲击环 + 蓄力光晕共用（换贴图）
var _spark_pool: Array = []
var _soul_pool: Array = []
var _telegraph_pool: Array = []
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
	ramp.set_color(1, Color(1, 0.55, 0.2, 0))
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	pm.color_ramp = ramp_tex
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.045, 0.30)
	quad.material = _particle_material(SPARK_TEX, true, Color(2.5, 1.85, 1.05, 1))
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
	wisp.color_ramp = _fade_ramp(Color(1, 1, 1, 0.95), Color(0.5, 0.8, 1, 0))
	var wq := QuadMesh.new()
	wq.size = Vector2(0.34, 0.68)
	wq.material = _particle_material(WISP_TEX, true, Color(1.05, 1.4, 1.75, 1))
	wisp.mesh = wq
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
		Color(1.0, 0.72, 0.38, 0.9), 2.4 if heavy else 2.0, 0.22)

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
	spawn_ring(pos, 0.42, 1.05, Color(1.0, 0.82, 0.35, 0.95), 2.5, 0.24)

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

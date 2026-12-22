extends SceneTree
## 攻击可读性截帧探针：游戏标准镜头（45°/16m/FOV38）下逐物理帧截取攻击序列，
## 量剑尖屏幕轨迹（px）。用法（需渲染，Xvfb+opengl3）：
##   godot --path . --rendering-driver opengl3 --script res://tools/capture_attack_read.gd -- --who=grunt --tag=before
## who: grunt | hero1 | hero2。输出 qa/grunt_attack_read/<tag>_<who>/fNN.png + 终端 CSV。

var who := "grunt"
var tag := "before"
var opt_from := -1.0
var opt_speed := -1.0
var sword_attach: BoneAttachment3D
var cam: Camera3D
var skel: Skeleton3D
var tip_bone := -1
var tip_bind := Vector3.ZERO  # 剑尖顶点在骨骼空间（bind）的位置

func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--who="):
			who = a.trim_prefix("--who=")
		elif a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
		elif a.begins_with("--from="):
			opt_from = a.trim_prefix("--from=").to_float()
		elif a.begins_with("--speed="):
			opt_speed = a.trim_prefix("--speed=").to_float()
	call_deferred("_run")

func _mesh_bounds(node: Node, xf: Transform3D, out: Array) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var box: AABB = xf * mi.get_aabb()
		if out.is_empty():
			out.append(box)
		else:
			out[0] = (out[0] as AABB).merge(box)
	for c in node.get_children():
		var cx := xf
		if c is Node3D:
			cx = xf * (c as Node3D).transform
		_mesh_bounds(c, cx, out)

func _find_tip(model: Node) -> void:
	var skels := model.find_children("*", "Skeleton3D", true, false)
	skel = skels[0] as Skeleton3D
	tip_bone = skel.find_bone("socket_weapon.R")
	var sock_bind: Vector3 = skel.get_bone_global_rest(tip_bone).origin
	var best := _scan_tip(model, sock_bind)
	if best < 0.0:
		# S2 剑并在身体网格、socket 无权重顶点：退到 hand.R 权重顶点中离手最远者
		tip_bone = skel.find_bone("hand.R")
		if tip_bone < 0:
			tip_bone = skel.find_bone("R_Hand")
		sock_bind = skel.get_bone_global_rest(tip_bone).origin
		best = _scan_tip(model, sock_bind)
	print("TIP bone=", tip_bone, " name=", skel.get_bone_name(tip_bone), " bind=", tip_bind, " len_from_socket=", best)

func _scan_tip(model: Node, sock_bind: Vector3) -> float:
	var best := -1.0
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.skin == null or mi.mesh == null:
			continue
		# skin bind 骨名 -> 骨骼索引
		var bind_bone: Array[int] = []
		for bi in mi.skin.get_bind_count():
			bind_bone.append(skel.find_bone(mi.skin.get_bind_name(bi)))
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			if bones.is_empty():
				continue
			var per := bones.size() / verts.size()
			for vi in verts.size():
				var w := 0.0
				for k in per:
					if bind_bone[bones[vi * per + k]] == tip_bone:
						w += weights[vi * per + k]
				if w > 0.5:
					var d := verts[vi].distance_to(sock_bind)
					if d > best:
						best = d
						tip_bind = verts[vi]
	return best

func _tip_world() -> Vector3:
	if sword_attach != null:
		return sword_attach.global_transform * Vector3(0, 0, -0.725)  # glTF: Blender+Y -> -Z
	var pose := skel.get_bone_global_pose(tip_bone)
	var rest := skel.get_bone_global_rest(tip_bone)
	return skel.global_transform * (pose * rest.affine_inverse() * tip_bind)

func _run() -> void:
	# 环境：地面 + 光 + 背景（近似游戏画面亮度即可，量测与轨迹不依赖美术）
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.62, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.75, 0.85)
	env.ambient_light_energy = 0.9
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 1.2
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.82, 0.85, 0.9)
	ground.material_override = gm
	root.add_child(ground)

	cam = Camera3D.new()
	cam.fov = 38.0
	root.add_child(cam)
	# 焦点在原点（玩家位），镜头 16m/45°；腐骨兵在焦点前方 2m 面向镜头（攻击距离内）
	var focus := Vector3(0, 0.85, 0)
	cam.global_position = focus + Vector3(0, 16.0 * sin(deg_to_rad(45.0)), 16.0 * cos(deg_to_rad(45.0)))
	cam.look_at(focus, Vector3.UP)
	cam.current = true

	var path := "res://art/models/enemy_grunt.glb"
	var height := 1.7
	if who != "grunt":
		path = "res://art/models/feisun_s2.glb"
	var model := (load(path) as PackedScene).instantiate() as Node3D
	root.add_child(model)
	var bounds: Array = []
	_mesh_bounds(model, Transform3D.IDENTITY, bounds)
	var box: AABB = bounds[0]
	var factor := height / maxf(box.size.y, 0.001)
	model.scale = Vector3.ONE * factor
	if who == "grunt":
		model.position = Vector3(-box.get_center().x, -box.position.y, -box.get_center().z) * factor + Vector3(0, 0, -2.0)
		model.rotation.y = 0.0  # 面向 +Z（镜头）
	else:
		model.position = Vector3(-box.get_center().x, -box.position.y, -box.get_center().z) * factor
		model.rotation.y = 0.0  # 模型默认面向 -Z，背对镜头如实机
	_find_tip(model)
	if who != "grunt" and ResourceLoader.exists("res://art/models/hero_sword.glb"):
		sword_attach = BoneAttachment3D.new()
		sword_attach.bone_name = "socket_weapon.R"
		skel.add_child(sword_attach)
		var sword := (load("res://art/models/hero_sword.glb") as PackedScene).instantiate() as Node3D
		sword_attach.add_child(sword)
	var aps := model.find_children("*", "AnimationPlayer", true, false)
	var ap := aps[0] as AnimationPlayer
	print("CLIPS ", ap.get_animation_list())
	# 手动步进：软件渲染帧耗时会让墙钟动画跑在物理帧计数前面，必须确定性 advance(1/60)
	ap.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.play("idle")
	for i in 30:
		ap.advance(1.0 / 60.0)
		await process_frame

	var dir := "res://qa/grunt_attack_read/%s_%s" % [tag, who]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	# 按游戏代码播放参数起播
	var total_frames := 55
	if who == "grunt":
		ap.play("attack", 0.06)
	elif who == "hero1":
		ap.speed_scale = opt_speed if opt_speed > 0 else 2.71
		ap.play("attack1", 0.12)
		ap.seek(opt_from if opt_from >= 0 else 0.0, true)
		total_frames = 30
	else:
		ap.speed_scale = opt_speed if opt_speed > 0 else 6.70
		ap.play("attack2", 0.12)
		ap.seek(opt_from if opt_from >= 0 else 1.42, true)
		total_frames = 30
	print("frame,tip_x,tip_y,delta_px,tip_world_y")
	var prev := Vector2(-9999, -9999)
	var path_len := 0.0
	var max_delta := 0.0
	for f in total_frames:
		ap.advance(1.0 / 60.0)
		await process_frame
		await process_frame
		var tw := _tip_world()
		var sp := cam.unproject_position(tw)
		var d := 0.0
		if prev.x > -9000:
			d = sp.distance_to(prev)
			path_len += d
			max_delta = maxf(max_delta, d)
		prev = sp
		print("%d,%.1f,%.1f,%.1f,%.2f" % [f, sp.x, sp.y, d, tw.y])
		var img := root.get_texture().get_image()
		img.save_png("%s/f%02d.png" % [dir, f])
	print("SUMMARY who=%s tag=%s path_px=%.1f max_delta_px=%.1f viewport=%s" % [
		who, tag, path_len, max_delta, str(root.size)])
	quit()

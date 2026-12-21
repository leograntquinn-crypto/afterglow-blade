extends SceneTree
## S2 弹簧骨物理验收探针（4b）：在 play3d 场景里驱动主角奔跑/急停，
## 采样马尾骨骼世界偏移（相对静止基线），并在 run 中段与 attack1 接触帧截帧。
## 用法（需渲染，非 headless）：
##   godot --path . --rendering-driver opengl3 --script res://tools/probe_s2_spring.gd -- --god
## 输出：res://captures_s2/ 下的 PNG + 标准输出的 S2SPRING 数据行。

const OUT_DIR := "res://captures_s2"
const TIP_BONES := ["Ponytail_03", "Ponytail_05", "PonytailTip", "HairMid"]

var _scene: Node
var _fighter: CharacterBody3D
var _skel: Skeleton3D
var _tip_idx := {}

func _init() -> void:
	call_deferred("_run")

func _key(code: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)

func _tip_offsets() -> Dictionary:
	# 马尾各采样骨相对 Head 骨的世界位置偏移（世界空间，单位 m）
	var head_i := _skel.find_bone("Head")
	var head_pos := _skel.get_bone_global_pose(head_i).origin
	var out := {}
	for name in _tip_idx:
		var p := _skel.get_bone_global_pose(_tip_idx[name]).origin
		out[name] = p - head_pos
	return out

func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(path)
	print("S2SPRING SHOT ", path)

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var packed := load("res://scenes/play3d.tscn") as PackedScene
	_scene = packed.instantiate()
	root.add_child(_scene)
	for i in 20:
		await physics_frame
	_fighter = _scene.get("fighter")
	# 把敌人挪远，保证一段干净的奔跑
	for e in _scene.get("enemies"):
		e.position = Vector3(40, 0, 40)
	_skel = _fighter.find_children("*", "Skeleton3D", true, false)[0]
	for b in TIP_BONES:
		var bi := _skel.find_bone(b)
		if bi >= 0:
			_tip_idx[b] = bi
	print("S2SPRING bones=", _tip_idx.keys())
	# --- 静止基线（1 秒） ---
	for i in 60:
		await physics_frame
	var base := _tip_offsets()
	print("S2SPRING BASE ", base)
	# --- 奔跑 2.5 秒，采样最大偏移 ---
	_key(KEY_W, true)
	var max_run := {}
	for name in _tip_idx:
		max_run[name] = 0.0
	var t := 0
	while t < 150:
		await physics_frame
		t += 1
		var off := _tip_offsets()
		for name in _tip_idx:
			var d: float = (off[name] - base[name]).length()
			max_run[name] = maxf(max_run[name], d)
		if t == 90:
			_shot(OUT_DIR + "/spring_run_mid.png")
	print("S2SPRING RUN_MAX_DEV ", max_run)
	# --- 急停：松开按键后 1 秒内的过冲 ---
	_key(KEY_W, false)
	var max_stop := {}
	for name in _tip_idx:
		max_stop[name] = 0.0
	t = 0
	while t < 60:
		await physics_frame
		t += 1
		var off := _tip_offsets()
		for name in _tip_idx:
			var d: float = (off[name] - base[name]).length()
			max_stop[name] = maxf(max_stop[name], d)
		if t == 9:
			_shot(OUT_DIR + "/spring_stop_overshoot.png")
	print("S2SPRING STOP_MAX_DEV ", max_stop)
	# --- attack1 接触帧截帧 ---
	for i in 30:
		await physics_frame
	_key(KEY_J, true)
	var captured := false
	var guard := 0
	while not captured and guard < 120:
		await physics_frame
		guard += 1
		if _fighter.get("state") == "attack" and int(_fighter.get("state_t")) >= 6:
			_shot(OUT_DIR + "/attack1_contact.png")
			captured = true
	_key(KEY_J, false)
	print("S2SPRING ATTACK_CAPTURED ", captured)
	quit(0)

extends SceneTree
## 雷击大招截帧：前摇预警 / 落雷峰值 / 地面裂纹 / 消散残留 + 电气刀光。
## 标准镜头 45°/16m/FOV38；time_scale 0.2 连拍存 captures_lightning/burst/，
## 事后按蓝白像素选峰值帧。用法：DISPLAY=:99 godot --path . \
##   --rendering-driver opengl3 --script res://tools/capture_lightning.gd

const OUT_DIR := "res://captures_lightning/"
const BURST_DIR := "res://captures_lightning/burst/"

var _play: Node3D
var _field: Node3D

func _init() -> void:
	call_deferred("_run")

func _wait_physics(n: int) -> void:
	for i in n:
		await physics_frame

func _burst(prefix: String, count: int) -> void:
	for i in count:
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_png(ProjectSettings.globalize_path(
			BURST_DIR + "%s_%02d.png" % [prefix, i]))
	print("CAPTURE burst ", prefix, " x", count)

func _key(code: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)

func _run() -> void:
	_play = (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(_play)
	await process_frame
	_field = _play.get_node("FieldV5")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BURST_DIR))
	var fighter = _play.fighter
	var enemy = _play.enemies[0]
	# 摆台：出生点空地，主角朝北，敌人正前方 3.2m，镜头身后标准位
	var fy: float = _field.height_at(0.0, 100.0)
	fighter.global_position = Vector3(0.0, fy + 0.1, 100.0)
	fighter.velocity = Vector3.ZERO
	fighter.visual.rotation.y = PI
	_play._yaw = 0.0
	_play._pitch = -deg_to_rad(45.0)
	_play._distance = 16.0
	var ey: float = _field.height_at(0.0, 96.8)
	enemy.global_position = Vector3(0.0, ey + 0.05, 96.8)
	enemy.velocity = Vector3.ZERO
	enemy.cd = 9999
	enemy.set_physics_process(true)
	for other in _play.enemies.slice(1):
		other.global_position = Vector3(60, 5, 60)
	Engine.time_scale = 0.2
	await _wait_physics(60)
	# 雷击全程连拍（前摇 0.4 + 爆发 0.12 + 残留 0.8，慢放 5 倍）
	_play.cast_lightning()
	await _burst("bolt", 46)
	# 电气刀光：attack1 连拍（敌人复活摆回前方）
	enemy.hp = 60
	enemy.state = "idle"
	enemy.global_position = Vector3(0.0, ey + 0.05, 98.4)
	await _wait_physics(40)
	_key(KEY_J, true)
	await _wait_physics(3)
	_key(KEY_J, false)
	var guard := 0
	while guard < 600 and not (fighter.state == "attack" and fighter.state_t >= 4):
		await physics_frame
		guard += 1
	await _burst("slash", 14)
	Engine.time_scale = 1.0
	quit(0)

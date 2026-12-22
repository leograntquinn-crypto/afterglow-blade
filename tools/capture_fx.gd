extends SceneTree
## FX v1 截帧：斩击接触帧 / 命中火花 / 腐骨兵预警+劈砍 / 死亡消散 / 篝火 / 雪尘。
## 游戏标准镜头 45° 俯角、16m、FOV 38。
## llvmpipe 渲染帧间隔 0.15–0.3s，刀光全程 0.44s 只活约 2 个渲染帧，
## 故战斗段 time_scale=0.25 + 连拍存 captures_fx/burst/，事后按像素选峰值帧。
## 用法：DISPLAY=:99 godot --path . --rendering-driver opengl3 \
##     --script res://tools/capture_fx.gd
## 注意：Compatibility 软件渲染，截帧作特效接线证据，正式观感以真实 GPU 为准。

const OUT_DIR := "res://captures_fx/"
const BURST_DIR := "res://captures_fx/burst/"

var _play: Node3D
var _field: Node3D

func _init() -> void:
	call_deferred("_run")

func _wait_physics(n: int) -> void:
	for i in n:
		await physics_frame

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT_DIR + file))
	print("CAPTURE saved ", file, " size=", img.get_size())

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

func _place_fighter(x: float, z: float, face: Vector2) -> void:
	var y: float = _field.height_at(x, z)
	_play.fighter.global_position = Vector3(x, y + 0.1, z)
	_play.fighter.velocity = Vector3.ZERO
	_play.fighter.visual.rotation.y = atan2(face.x, face.y)
	_play._yaw = atan2(-face.x, -face.y)
	_play._pitch = -deg_to_rad(45.0)
	_play._distance = 16.0

func _run() -> void:
	_play = (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(_play)
	await process_frame
	_field = _play.get_node("FieldV5")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BURST_DIR))
	var fighter = _play.fighter
	var enemy = _play.enemies[0]

	# 1) 篝火（出生点附近 (4,92)）：火焰面片+光晕+余烬
	_place_fighter(0.5, 97.5, Vector2(0.55, -0.83).normalized())
	await _wait_physics(100)
	await _shot("fx_campfire.png")

	# 战斗摆台：出生点空地，敌人摆到主角正前方 1.6m，镜头在身后
	Engine.time_scale = 0.25
	_place_fighter(0.0, 100.0, Vector2(0, -1))
	var ey: float = _field.height_at(0.0, 98.4)
	enemy.global_position = Vector3(0.0, ey + 0.05, 98.4)
	enemy.velocity = Vector3.ZERO
	enemy.cd = 9999
	enemy.set_physics_process(true)
	for other in _play.enemies.slice(1):
		other.global_position = Vector3(60, 5, 60)
	await _wait_physics(70)

	# 2) 主角 attack1 刀光+火花连拍（第 5 帧起扫，接触帧 6）
	_key(KEY_J, true)
	await _wait_physics(3)
	_key(KEY_J, false)
	var guard := 0
	while guard < 600 and not (fighter.state == "attack" and fighter.state_t >= 4):
		await physics_frame
		guard += 1
	await _burst("slash1", 14)

	# 3) 连段 attack2 横扫连拍
	guard = 0
	while guard < 600 and fighter.state == "attack" and fighter.state_t < 12:
		await physics_frame
		guard += 1
	_key(KEY_J, true)
	await _wait_physics(3)
	_key(KEY_J, false)
	guard = 0
	while guard < 900 and not (fighter.state == "attack" and fighter.atk_idx == 1 and fighter.state_t >= 4):
		await physics_frame
		guard += 1
	await _burst("slash2", 14)

	# 4) 腐骨兵预警扇形+蓄力光晕、竖劈刀光连拍
	guard = 0
	while guard < 900 and fighter.state == "attack":
		await physics_frame
		guard += 1
	enemy.global_position = Vector3(0.0, ey + 0.05, 98.4)
	enemy.hp = 60
	enemy.state = "idle"
	enemy.state_t = 0
	enemy.cd = 0
	guard = 0
	while guard < 900 and not (enemy.state == "atk" and enemy.state_t >= 13):
		await physics_frame
		guard += 1
	await _burst("windup", 6)
	guard = 0
	while guard < 900 and not (enemy.state == "atk" and enemy.state_t >= 19):
		await physics_frame
		guard += 1
	await _burst("chop", 12)

	# 5) 死亡消散连拍（魂火+灰烬+身体淡出）
	guard = 0
	while guard < 900 and enemy.state == "atk" and enemy.state_t < 30:
		await physics_frame
		guard += 1
	enemy.take_hit(999, Vector3(0, 0, -1), true)
	await _wait_physics(16)
	await _burst("death", 8)

	# 6) 雪地脚步尘（主角向北跑）
	Engine.time_scale = 0.5
	_key(KEY_W, true)
	await _wait_physics(60)
	await _shot("fx_snow_steps.png")
	_key(KEY_W, false)
	Engine.time_scale = 1.0
	quit(0)

extends SceneTree
## 场景集成包截帧：play3d 雪原三视角（出生点 / 战斗区 / 神社鸟居望 Boss 场），
## 游戏标准镜头 45° 俯角、16m、FOV 38，地形+道具+角色同框。
## 用法：DISPLAY=:99 godot --path . --rendering-driver opengl3 \
##     --script res://tools/capture_scene_integration.gd
## 注意：本机 llvmpipe 软件渲染（Compatibility），FogVolume 本体不可见、
## 近处地形有软件光栅伪影；截帧只作接线证据，非 P1–P7 正式验收。

const OUT_DIR := "res://captures_scene_integration/"

var _play: Node3D
var _field: Node3D

func _init() -> void:
	call_deferred("_run")

func _teleport(x: float, z: float, view_dir: Vector2) -> void:
	var y: float = _field.height_at(x, z)
	_play.fighter.global_position = Vector3(x, y + 0.1, z)
	_play.fighter.velocity = Vector3.ZERO
	_play.fighter.visual.rotation.y = atan2(view_dir.x, view_dir.y)
	# 镜头在角色背后：offset 方向 = -view_dir，yaw = atan2(offset.x, offset.z)。
	_play._yaw = atan2(-view_dir.x, -view_dir.y)
	_play._pitch = -deg_to_rad(45.0)
	_play._distance = 16.0

func _shot(file: String) -> void:
	# 等镜头缰绳收敛 + 雪/雾沉降（墙钟约 2.5s）。
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 2500:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT_DIR + file))
	print("CAPTURE saved ", file, " size=", img.get_size(),
		" fighter=", _play.fighter.global_position)

func _run() -> void:
	_play = (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(_play)
	await process_frame
	_field = _play.get_node("FieldV5")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	# 1) 出生点朝北：出生鸟居 + 篝火 + 主干道入框。
	_teleport(0.0, 100.0, Vector2(0.0, -1.0))
	await _shot("scene_spawn.png")
	# 2) mob1 战斗区东南缘朝西北：休眠/激活的腐骨兵 + 立石入框。
	_teleport(-44.0, 53.0, Vector2(-0.83, -0.55).normalized())
	await _shot("scene_mob1.png")
	# 3) 神社区朝西南望 Boss 场：石灯笼 + 裂纹 + 远山环入框。
	_teleport(31.0, -58.0, Vector2(-0.77, -0.64).normalized())
	await _shot("scene_shrine_boss.png")
	quit(0)

extends SceneTree
## 场景地图重做包截帧：出生台地 / mob1 / 冻溪堤道+mob2 / 神社台地 /
## Boss 门+祭坛场 / 路线中段，游戏标准镜头 45° 俯角、16m、FOV 38。
## 用法：DISPLAY=:99 godot --path . --rendering-driver opengl3 \
##     --script res://tools/capture_scene_map.gd
## 注意：本机 llvmpipe 软件渲染（Compatibility），FogVolume 本体不可见、
## 体积雾/SSAO/辉光打折；截帧作地图/材质/光照证据，非 P1–P7 正式验收。

const OUT_DIR := "res://captures_props_local/"

var _play: Node3D
var _field: Node3D

func _init() -> void:
	call_deferred("_run")

func _teleport(x: float, z: float, view_dir: Vector2) -> void:
	var y: float = _field.height_at(x, z)
	_play.fighter.global_position = Vector3(x, y + 0.1, z)
	_play.fighter.velocity = Vector3.ZERO
	_play.fighter.visual.rotation.y = atan2(view_dir.x, view_dir.y)
	_play._yaw = atan2(-view_dir.x, -view_dir.y)
	_play._pitch = -deg_to_rad(45.0)
	_play._distance = 16.0

func _shot(file: String) -> void:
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
	# 1) 出生台地朝西北：入口鸟居 + 篝火 + 主路入框。
	_teleport(2.0, 86.0, Vector2(-0.35, -1.0).normalized())
	await _shot("props_spawn.png")
	# 2) mob1 东南缘朝西北：营地 + 立石分割。
	_teleport(-16.0, 50.0, Vector2(-0.75, -0.66).normalized())
	await _shot("props_mob1.png")
	# 3) 冻溪堤道朝东北：冰面 + 冰凌 + mob2 北岸营地。
	_teleport(-6.0, 22.0, Vector2(0.85, -0.53).normalized())
	await _shot("props_creek_mob2.png")
	# 4) 路线中段（mob2→神社）朝西南：神社台地 + 篝火暖光。
	_teleport(2.0, -20.0, Vector2(-0.82, -0.57).normalized())
	await _shot("props_route_shrine.png")
	# 5) Boss 门前朝北：鸟居 + 石灯笼 + 祭坛场围边 + 远山。
	_teleport(-2.0, -42.0, Vector2(0.1, -1.0).normalized())
	await _shot("props_boss_gate.png")
	# 6) Boss 场内朝北：围边竞技场 + 远景雪峰剪影。
	_teleport(2.0, -58.0, Vector2(0.0, -1.0))
	await _shot("props_boss_field.png")
	quit(0)

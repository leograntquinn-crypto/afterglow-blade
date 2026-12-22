extends SceneTree
## 场景地面包截帧（2026-12-22）：出生点雪地膜 / Boss 竞技场 / 背景卡环。
## 用法：xvfb-run godot --path . --rendering-driver opengl3 \
##     --script res://tools/capture_scene_pack.gd
## VM llvmpipe 软件渲染，作摆位/材质证据；正式观感以 Mac/4090 为准。

const OUT_DIR := "res://captures_scene_pack/"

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
	print("CAPTURE saved ", file, " fighter=", _play.fighter.global_position)

func _run() -> void:
	_play = (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(_play)
	await process_frame
	_field = _play.get_node("FieldV5")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_teleport(2.0, 86.0, Vector2(-0.35, -1.0).normalized())
	await _shot("pack_spawn.png")
	_teleport(2.0, -52.0, Vector2(0.0, -1.0))
	await _shot("pack_boss_arena.png")
	_teleport(2.0, -66.0, Vector2(0.0, -1.0))
	await _shot("pack_boss_center.png")
	quit(0)

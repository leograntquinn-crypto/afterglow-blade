extends SceneTree
## 场景集成包探针：play3d 雪原接线断言。
## 用法：godot --headless --path . --script res://tools/probe_scene_integration.gd
## 末行：SCENEINT PASS / SCENEINT FAIL n

var fails: Array[String] = []

func ok(cond: bool, msg: String) -> void:
	print("SCENEINT ", "ok " if cond else "FAIL ", msg)
	if not cond:
		fails.append(msg)

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var play := (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(play)
	for i in 90:
		await physics_frame
	var field: Node3D = play.get_node_or_null("FieldV5")
	ok(field != null, "field_v5 instanced into play3d")
	if field == null:
		print("SCENEINT FAIL ", fails.size())
		quit(1)
		return
	var props := field.get_node_or_null("Props")
	ok(props != null and props.get_child_count() == 93,
		"props=93 got=%s" % (props.get_child_count() if props else -1))
	var fog := field.get_node_or_null("FogVolumes")
	ok(fog != null and fog.get_child_count() == 8,
		"fog_volumes=8 got=%s" % (fog.get_child_count() if fog else -1))
	ok(field.get_node_or_null("PreviewCamera") == null, "preview camera removed")
	ok(play.get_node_or_null("Moonlight") != null, "moonlight present")
	var walls := play.get_node_or_null("AirWalls")
	ok(walls != null and walls.get_child_count() == 4,
		"air_walls=4 got=%s" % (walls.get_child_count() if walls else -1))
	var occluders := get_nodes_in_group("occluder")
	ok(occluders.size() >= 46, "occluder_group>=46 got=%d" % occluders.size())
	var torii_radius := 0.0
	for node in occluders:
		if String(node.name) == "torii_0":
			torii_radius = float(node.get_meta("fade_radius", 0.0))
	ok(torii_radius > 3.0, "torii fade_radius>3 got=%.2f" % torii_radius)
	var weather := field.get_node_or_null("Weather")
	ok(weather != null and weather.get("follow") == play.fighter, "weather follows fighter")
	# 出生点贴地：fighter 应落在 spawn 区地形高度上并站稳。
	var spawn_y: float = field.height_at(0.0, 100.0)
	ok(absf(play.fighter.position.y - spawn_y) < 0.35,
		"fighter grounded at spawn y=%.3f terrain=%.3f" % [play.fighter.position.y, spawn_y])
	ok(play.fighter.is_on_floor(), "fighter is_on_floor at spawn")
	ok(play.fighter.bounds_half > 100.0, "fighter bounds widened %.2f" % play.fighter.bounds_half)
	# 第一波在 mob1 区休眠待命，贴地。
	ok(play.enemies.size() == 3, "wave1 count=3 got=%d" % play.enemies.size())
	ok(not play._wave_active, "wave1 dormant before approach")
	for e in play.enemies:
		var gy: float = field.height_at(e.position.x, e.position.z)
		ok(absf(e.position.y - gy) < 0.4,
			"enemy grounded at %s y=%.3f terrain=%.3f" % [str(e.position), e.position.y, gy])
		ok(not e.is_physics_processing(), "enemy dormant physics off")
	# 走进战斗区范围 → 激活。
	play.fighter.global_position = Vector3(-40.0, field.height_at(-40.0, 56.0) + 0.1, 56.0)
	play.fighter.velocity = Vector3.ZERO
	for i in 30:
		await physics_frame
	ok(play._wave_active, "wave1 activates on approach")
	for e in play.enemies:
		ok(e.is_physics_processing(), "enemy physics on after activation")
	print("SCENEINT PASS" if fails.is_empty() else "SCENEINT FAIL %d" % fails.size())
	quit(0 if fails.is_empty() else 1)

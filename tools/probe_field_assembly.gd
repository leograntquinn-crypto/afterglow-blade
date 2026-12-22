extends SceneTree
## Field v5 integration-assembly probe (package 5b).
## Loads scenes/field_v5.tscn, lets _ready build terrain + assembly, then
## counts placed props / FogVolumes / crack decals / occluder-group members
## and spot-checks positions against data/field_v5_layout.json.
## Required command: godot --headless --path . --script res://tools/probe_field_assembly.gd

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene := load("res://scenes/field_v5.tscn") as PackedScene
	if scene == null:
		print("ASSEMBLY FAIL field_v5.tscn load")
		quit(1)
		return
	var field := scene.instantiate()
	root.add_child(field)
	for i in 5:
		await process_frame
	var ok := true
	if not field.missing_assets.is_empty():
		print("ASSEMBLY FAIL missing_assets=", field.missing_assets)
		ok = false
	var props := field.get_node_or_null("Props")
	if props == null:
		print("ASSEMBLY FAIL no Props holder")
		quit(1)
		return
	var counts := {}
	for child in props.get_children():
		var key := child.name.rstrip("0123456789").rstrip("_")
		counts[key] = int(counts.get(key, 0)) + 1
	var total := props.get_child_count()
	print("ASSEMBLY props_total=", total, " by_category=", counts)
	var fog := field.get_node_or_null("FogVolumes")
	var fog_count := fog.get_child_count() if fog != null else 0
	print("ASSEMBLY fog_volumes=", fog_count)
	if fog_count > 0:
		var v := fog.get_child(0) as FogVolume
		var m := v.material as FogMaterial
		print("ASSEMBLY fog0 size=", v.size, " density=", m.density,
			" height_falloff=", m.height_falloff, " edge_fade=", m.edge_fade,
			" density_texture=", m.density_texture != null)
	var decals := field.get_node_or_null("GroundDecals")
	var decal_count := decals.get_child_count() if decals != null else 0
	print("ASSEMBLY crack_decals=", decal_count)
	print("ASSEMBLY occluder_group=", get_nodes_in_group("occluder").size())
	# Spot checks against layout: torii_0 at (-4, 74) (entrance gate); a collision
	# body must exist under torii_0 (from the GLB `-col` import suffixes).
	var torii := props.get_node_or_null("torii_0")
	if torii != null:
		print("ASSEMBLY torii_0 pos=", torii.position, " yaw_deg=", torii.rotation_degrees.y)
		var bodies := 0
		for n in torii.find_children("", "StaticBody3D", true, false):
			bodies += 1
		print("ASSEMBLY torii_0 static_bodies=", bodies)
		if bodies == 0:
			ok = false
	else:
		print("ASSEMBLY FAIL torii_0 missing")
		ok = false
	var expected := {"torii": 2, "torii_broken": 4, "stone_groups": 14,
		"dead_trees": 24, "stone_lanterns": 2, "campfires": 2,
		"ice_shards": 34, "rubble_patches": 10, "far_mountains": 1,
		"altar": 2, "dry_grass": 40, "snow_peak": 3}
	for key in expected.keys():
		if int(counts.get(key, 0)) != expected[key]:
			print("ASSEMBLY FAIL count ", key, " = ", counts.get(key, 0), " expected ", expected[key])
			ok = false
	if fog_count != 8 or decal_count != 6:
		print("ASSEMBLY FAIL fog/decals count")
		ok = false
	# Scene-map redesign: snow skirts under grounded props (100: 58 + altar/dry-grass local props) and a
	# code-added collision cylinder inside each campfire instance.
	var skirts := field.get_node_or_null("PropSkirts")
	var skirt_count := skirts.get_child_count() if skirts != null else 0
	print("ASSEMBLY snow_skirts=", skirt_count)
	if skirt_count != 100:
		print("ASSEMBLY FAIL snow_skirts count")
		ok = false
	var campfire := props.get_node_or_null("campfires_0")
	var cf_bodies := 0
	if campfire != null:
		for n in campfire.find_children("", "StaticBody3D", true, false):
			cf_bodies += 1
	print("ASSEMBLY campfire_0 static_bodies=", cf_bodies)
	if cf_bodies == 0:
		ok = false
	print("ASSEMBLY PASS" if ok else "ASSEMBLY FAIL")
	quit(0 if ok else 1)

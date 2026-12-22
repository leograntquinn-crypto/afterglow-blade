extends Node3D
## Field v5 snow-region code package. No generated stand-in assets are used:
## heightmap, splat map and four PBR texture sets are explicit external dependencies.
## This script builds reproducible 32m terrain tiles from imported source data at runtime.

const MAP_SIZE := 384.0
const TILE_SIZE := 32.0
const TILE_COUNT := 12
const WALKABLE_HALF := 110.0
const HEIGHT_PATH := "res://data/field_v5_height.exr"
const SPLAT_PATH := "res://data/splat_v5.png"
const ENV_PATH := "res://env/afterglow_night.tres"
const TERRAIN_SHADER_PATH := "res://shaders/terrain_v5.gdshader"
const HEIGHT_PIXELS := 1537
const HEIGHT_SCALE := 40.0
const HEIGHT_OFFSET := -4.0
const COLLISION_STEP := 1.0
# Heightmap is 1537px over 384m = 4px/m. Tile mesh/collision vertices are
# 1m apart, so pixel sampling must step 4px per vertex (scene-integration
# fix 2026-12-22: previously stepped 1px, so mesh+collision sampled only
# the NW quadrant stretched 4x and never matched height_at()/layout).
const HEIGHT_PX_PER_M := 4
const PBR_MATERIAL_PATH := "res://art/terrain/field_v5_pbr.tres"
const PBR_TEX_DIR := "res://art/terrain/textures/"
const PBR_LAYERS := ["snow", "rock", "dirt", "grass"]
# --- Integration assembly (package 5b): props / fog volumes / crack decals.
# Placement is data-driven from the layout single source of truth; prop
# heights are sampled from the heightmap via height_at().
const LAYOUT_PATH := "res://data/field_v5_layout.json"
const PROP_DIR := "res://art/props/"
const FOG_NOISE_PATH := "res://art/terrain/fog_density_noise.tres"
const CRACK_ALBEDO_PATH := "res://art/terrain/decals/crack_decal_albedo.png"
const CRACK_NORMAL_PATH := "res://art/terrain/decals/crack_nor_gl_1k.jpg"
## Categories registered in the `occluder` group for camera fade (spec C6.3).
const OCCLUDER_CATEGORIES := ["torii", "torii_broken", "dead_trees", "stone_groups", "stone_lanterns", "altar"]
## Local TRELLIS.2 props (2026-12-22, Quinn: replace placeholders with the
## 4090-generated set). GLBs are unit-normalized, centered at origin, Y-up;
## size/min_y measured from accessor bounds. target = world height (or width
## when by_width). colliders: [x_offset_m, radius_m, height_m] cylinders in
## prop-local space (placeholder `-col` proxies replaced by these).
const LOCAL_PROPS := {
	"torii": {"file": "prop_torii_game.glb", "size_y": 0.995, "min_y": -0.497, "target": 5.6,
		"colliders": [[-1.75, 0.34, 5.0], [1.75, 0.34, 5.0]]},
	"torii_broken": {"file": "prop_broken_torii_game.glb", "size_y": 0.897, "min_y": -0.449, "target": 4.4,
		"colliders": [[-1.55, 0.34, 4.0], [1.55, 0.34, 2.2]]},
	"stone_lanterns": {"file": "prop_lantern_game.glb", "size_y": 1.003, "min_y": -0.503, "target": 1.9,
		"colliders": [[0.0, 0.40, 1.9]]},
	"campfires": {"file": "prop_campfire_game.glb", "size_y": 1.001, "min_y": -0.502, "target": 1.7,
		"colliders": []},
	"dead_trees": {"file": "prop_deadtree_game.glb", "size_y": 1.005, "min_y": -0.504, "target": 6.8,
		"colliders": [[0.0, 0.55, 3.0]]},
	"ice_shards": {"file": "prop_ice_game.glb", "size_x": 1.001, "min_y": -0.334, "target": 2.6, "by_width": true,
		"colliders": []},
	"rubble_patches": {"file": "prop_rubble_game.glb", "size_x": 0.957, "min_y": -0.184, "target": 4.4, "by_width": true,
		"extra_sink": 0.12, "colliders": []},
	"altar": {"file": "prop_altar_game.glb", "size_x": 1.005, "min_y": -0.303, "target": 7.5, "by_width": true,
		"colliders": [[0.0, 2.9, 3.0]]},
	"dry_grass": {"file": "prop_grass_game.glb", "size_x": 0.985, "min_y": -0.466, "target": 1.7, "by_width": true,
		"colliders": []},
	"snow_peak": {"file": "prop_peak_game.glb", "size_y": 1.002, "min_y": -0.501, "target": 95.0,
		"colliders": []},
}
## Stone groups keep the a/b/c size ladder via target width.
const STONE_WIDTHS := {"a": 3.8, "b": 3.2, "c": 2.6}
const STONE_DEF := {"file": "prop_stones_game.glb", "size_x": 0.991, "min_y": -0.313, "by_width": true}
## FogVolume / crack-decal points live in data/field_v5_layout.json
## (fog_points / crack_points, scene-map redesign 2026-12-22) so the map
## design stays in the single data source. These consts are only fallbacks
## if an older layout without the keys is loaded.
const FOG_POINTS := [
	Vector2(-70, 28), Vector2(-30, 19), Vector2(2, 13), Vector2(46, 17),
	Vector2(96, 10), Vector2(-8, 80), Vector2(-7, -55), Vector2(-12, -80),
]
const CRACK_POINTS := [
	Vector2(-27, 40), Vector2(21, 0), Vector2(-45, -16),
	Vector2(38, -38), Vector2(-15, -32), Vector2(2, -66),
]
## Snow-skirt radius per prop category (grounding mound, see _build_skirts).
const SKIRT_RADIUS := {
	"torii": 3.6, "torii_broken": 3.4, "stone_lanterns": 1.5,
	"campfires": 2.0, "stone_groups": 3.0, "dead_trees": 1.8,
	"rubble_patches": 2.6, "altar": 4.4, "dry_grass": 1.1,
}
## far_mountains ring colors as authored in tools/build_props.py.
const FAR_RING_COLORS := [Color(0.30, 0.36, 0.50), Color(0.38, 0.44, 0.58), Color(0.46, 0.51, 0.64)]
## Scene ground pack (2026-12-22, 4090 local TRELLIS.2, Quinn: 场景地面没做).
## Snow membrane tiles conform to height_at() so feet/collision are untouched;
## arena top disc sits at terrain height in the boss zone; backdrop cards ring
## the map in 8 directions (single card only covers one view direction).
const SCENE_PACK_DIR := "res://art/terrain/scene_pack/"
const SNOW_TILE_CENTERS := [
	Vector2(-46, 46), Vector2(46, 46), Vector2(-46, -46), Vector2(46, -46),
]
const SNOW_MEMBRANE_LIFT := 0.04
const ARENA_CENTER := Vector2(2, -66) # layout boss zone center
const ARENA_DIAMETER := 23.0
const ARENA_TOP_LOCAL_Y := 0.044 # measured inner-disc max y, unit-normalized GLB
const BACKDROP_RING_COUNT := 8

var _prop_scenes: Dictionary = {}

var height_image: Image
var terrain_shader: Shader
var field_material: ShaderMaterial
var field_environment: Environment
var missing_assets: Array[String] = []

func _ready() -> void:
	_load_assets()
	if missing_assets.is_empty():
		_build_terrain()
		_build_environment()
		_build_props()
		_build_scene_pack()
		_build_skirts()
		_build_fog_volumes()
		_build_ground_decals()
		_build_vignette()
	else:
		push_warning("Field v5 external asset dependencies missing: %s" % ", ".join(missing_assets))

func _load_assets() -> void:
	if not ResourceLoader.exists(HEIGHT_PATH):
		missing_assets.append(HEIGHT_PATH)
	else:
		height_image = Image.load_from_file(ProjectSettings.globalize_path(HEIGHT_PATH))
		if height_image == null or height_image.get_width() != HEIGHT_PIXELS or height_image.get_height() != HEIGHT_PIXELS:
			missing_assets.append("%s (expected %dx%d EXR)" % [HEIGHT_PATH, HEIGHT_PIXELS, HEIGHT_PIXELS])
	if not ResourceLoader.exists(SPLAT_PATH):
		missing_assets.append(SPLAT_PATH)
	var shader_res := load(TERRAIN_SHADER_PATH) as Shader
	if shader_res == null:
		missing_assets.append(TERRAIN_SHADER_PATH)
	else:
		terrain_shader = shader_res
	if ResourceLoader.exists(ENV_PATH):
		field_environment = load(ENV_PATH) as Environment
	else:
		missing_assets.append(ENV_PATH)

func _build_terrain() -> void:
	# Prefer the authored PBR material (art/terrain/field_v5_pbr.tres). Its
	# Texture2DArray parameters are not bound in the file: Godot 4.7 does not
	# serialize code-created layered textures (their layers save as nulls),
	# so the arrays are assembled at load time from the shipped layer maps.
	var pbr := load(PBR_MATERIAL_PATH) as ShaderMaterial
	if pbr != null:
		field_material = pbr
	else:
		field_material = ShaderMaterial.new()
		field_material.shader = terrain_shader
		var splat := load(SPLAT_PATH) as Texture2D
		field_material.set_shader_parameter("splat_map", splat)
	_bind_pbr_arrays()
	var img := height_image
	for tz in TILE_COUNT:
		for tx in TILE_COUNT:
			var x0 := tx * int(TILE_SIZE / COLLISION_STEP) * HEIGHT_PX_PER_M
			var z0 := tz * int(TILE_SIZE / COLLISION_STEP) * HEIGHT_PX_PER_M
			var tile := _make_tile(x0, z0)
			tile.position = Vector3(-MAP_SIZE * 0.5 + tx * TILE_SIZE, 0.0, -MAP_SIZE * 0.5 + tz * TILE_SIZE)
			add_child(tile)
			var body := StaticBody3D.new()
			body.collision_layer = 1
			body.collision_mask = 0
			var collision := CollisionShape3D.new()
			var height_shape := HeightMapShape3D.new()
			height_shape.map_width = 33
			height_shape.map_depth = 33
			var data := PackedFloat32Array()
			data.resize(33 * 33)
			for z in 33:
				for x in 33:
					var ix := clampi(x0 + x * HEIGHT_PX_PER_M, 0, img.get_width() - 1)
					var iz := clampi(z0 + z * HEIGHT_PX_PER_M, 0, img.get_height() - 1)
					data[z * 33 + x] = img.get_pixel(ix, iz).r * HEIGHT_SCALE + HEIGHT_OFFSET
			height_shape.map_data = data
			collision.shape = height_shape
			collision.position = Vector3(TILE_SIZE * 0.5, 0.0, TILE_SIZE * 0.5)
			body.add_child(collision)
			tile.add_child(body)

func _bind_pbr_arrays() -> void:
	var albedo := _make_layer_array("_albedo_2k.png", 2048)
	var normal := _make_layer_array("_nor_gl_2k.png", 1024)
	var rough := _make_layer_array("_rough_2k.png", 1024)
	if albedo != null and normal != null and rough != null:
		field_material.set_shader_parameter("albedo_array", albedo)
		field_material.set_shader_parameter("normal_array", normal)
		field_material.set_shader_parameter("rough_array", rough)
		field_material.set_shader_parameter("use_textures", true)
	else:
		push_warning("Field v5: PBR layer textures incomplete, textured layers disabled")
		field_material.set_shader_parameter("use_textures", false)

func _make_layer_array(suffix: String, size: int) -> Texture2DArray:
	var images: Array[Image] = []
	for layer in PBR_LAYERS:
		var tex := load(PBR_TEX_DIR + layer + suffix) as Texture2D
		if tex == null:
			return null
		var img := tex.get_image()
		if img == null:
			return null
		img.convert(Image.FORMAT_RGBA8)
		if img.get_width() != size:
			img.resize(size, size, Image.INTERPOLATE_LANCZOS)
		img.generate_mipmaps()
		images.append(img)
	var arr := Texture2DArray.new()
	if arr.create_from_images(images) != OK:
		return null
	return arr

func _make_tile(x0: int, z0: int) -> MeshInstance3D:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for z in 33:
		for x in 33:
			var ix := clampi(x0 + x * HEIGHT_PX_PER_M, 0, height_image.get_width() - 1)
			var iz := clampi(z0 + z * HEIGHT_PX_PER_M, 0, height_image.get_height() - 1)
			var h := height_image.get_pixel(ix, iz).r * HEIGHT_SCALE + HEIGHT_OFFSET
			vertices.append(Vector3(x * COLLISION_STEP, h, z * COLLISION_STEP))
			normals.append(_height_normal(ix, iz))
			uvs.append(Vector2(float(ix) / float(HEIGHT_PIXELS - 1), float(iz) / float(HEIGHT_PIXELS - 1)))
	for z in 32:
		for x in 32:
			var i := z * 33 + x
			# Winding fixed 2026-12-21 (scene v5 asset-package verification):
			# the original order (i, i+33, i+1) wound front faces DOWNWARD, so
			# with the terrain shader's cull_back the terrain was invisible from
			# above. Proven by minimal repro: original winding renders nothing
			# from above, flipped winding renders correctly.
			indices.append_array(PackedInt32Array([i, i + 1, i + 33, i + 1, i + 34, i + 33]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = field_material
	return instance

func _height_normal(ix: int, iz: int) -> Vector3:
	var l := height_image.get_pixel(maxi(0, ix - HEIGHT_PX_PER_M), iz).r * HEIGHT_SCALE + HEIGHT_OFFSET
	var r := height_image.get_pixel(mini(height_image.get_width() - 1, ix + HEIGHT_PX_PER_M), iz).r * HEIGHT_SCALE + HEIGHT_OFFSET
	var b := height_image.get_pixel(ix, maxi(0, iz - HEIGHT_PX_PER_M)).r * HEIGHT_SCALE + HEIGHT_OFFSET
	var f := height_image.get_pixel(ix, mini(height_image.get_height() - 1, iz + HEIGHT_PX_PER_M)).r * HEIGHT_SCALE + HEIGHT_OFFSET
	return Vector3(l - r, 2.0 * COLLISION_STEP, b - f).normalized()

func _build_environment() -> void:
	var world := WorldEnvironment.new()
	world.environment = field_environment
	add_child(world)

func height_at(world_x: float, world_z: float) -> float:
	if height_image == null:
		return 0.0
	var px := clampf((world_x + MAP_SIZE * 0.5) / MAP_SIZE * (HEIGHT_PIXELS - 1), 0.0, HEIGHT_PIXELS - 1.0)
	var pz := clampf((world_z + MAP_SIZE * 0.5) / MAP_SIZE * (HEIGHT_PIXELS - 1), 0.0, HEIGHT_PIXELS - 1.0)
	return height_image.get_pixel(int(px), int(pz)).r * HEIGHT_SCALE + HEIGHT_OFFSET

func is_walkable(world_x: float, world_z: float) -> bool:
	return absf(world_x) <= WALKABLE_HALF and absf(world_z) <= WALKABLE_HALF

# ---------------------------------------------------------------------------
# Integration assembly (package 5b). All placement comes from
# data/field_v5_layout.json; nothing is positioned by hand here except the
# FogVolume / crack-decal point lists above (spec C4 / WP4 decal dressing).
# ---------------------------------------------------------------------------

func _load_layout() -> Dictionary:
	var f := FileAccess.open(LAYOUT_PATH, FileAccess.READ)
	if f == null:
		push_warning("Field v5: layout missing: %s" % LAYOUT_PATH)
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("Field v5: layout JSON invalid")
		return {}
	return parsed

func _hash_yaw(x: float, z: float) -> float:
	var s := sin(x * 12.9898 + z * 78.233) * 43758.5453
	return (s - floorf(s)) * 360.0

func _prop_scene(file: String) -> PackedScene:
	if not _prop_scenes.has(file):
		_prop_scenes[file] = load(PROP_DIR + file) as PackedScene
	return _prop_scenes[file]

func _place_prop(holder: Node3D, def: Dictionary, category: String, idx: int,
		x: float, z: float, yaw_deg: float, sink_m: float) -> void:
	var scene := _prop_scene(String(def["file"]))
	if scene == null:
		push_warning("Field v5: prop scene missing: %s" % def["file"])
		return
	var inst := scene.instantiate() as Node3D
	inst.name = "%s_%d" % [category, idx]
	# Unit-normalized GLB centered at origin: scale to world target, then
	# lift so the measured min_y sits on the terrain (minus layout sink).
	var basis_size := float(def["size_x"]) if def.get("by_width", false) else float(def["size_y"])
	var s := float(def["target"]) / basis_size
	inst.scale = Vector3.ONE * s
	var ground_y := height_at(x, z) if category != "snow_peak" else -2.0
	inst.position = Vector3(x, ground_y - sink_m - float(def.get("extra_sink", 0.0)) - float(def["min_y"]) * s, z)
	inst.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	if category in OCCLUDER_CATEGORIES:
		inst.add_to_group("occluder")
	holder.add_child(inst)
	# Simple cylinder colliders replacing the placeholder GLBs' `-col`
	# proxies. Added in world scale: parent counter-scales via 1/s on the
	# body so radius/height below are meters.
	for col in def.get("colliders", []):
		var body := StaticBody3D.new()
		body.name = "col_%s_%d" % [category, idx]
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = Vector3(float(col[0]) / s, float(col[2]) * 0.5 / s + float(def["min_y"]), 0.0)
		body.scale = Vector3.ONE / s
		var collision := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = float(col[1])
		cyl.height = float(col[2])
		collision.shape = cyl
		body.add_child(collision)
		inst.add_child(body)
	if category == "campfires":
		# campfire.glb ships without a -col proxy (spec C5 wants a cylinder);
		# add one here so the player cannot walk through the fire ring.
		var body := StaticBody3D.new()
		body.name = "campfire_col_%d" % idx
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = Vector3(0.0, 0.4 / s + float(def["min_y"]), 0.0)
		body.scale = Vector3.ONE / s
		var collision := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.85
		cyl.height = 0.8
		collision.shape = cyl
		body.add_child(collision)
		inst.add_child(body)

func _build_props() -> void:
	var layout := _load_layout()
	if layout.is_empty():
		return
	var holder := Node3D.new()
	holder.name = "Props"
	add_child(holder)
	var props: Dictionary = layout.get("props", {})
	for category in props.keys():
		if category == "far_mountains":
			_place_far_mountains(holder)
			continue
		_place_category(holder, category, props[category])
	# Formerly tripo_pending (altar / dry grass / snow peak): local models
	# now exist, place at the reserved layout positions.
	var pending: Dictionary = layout.get("tripo_pending", {})
	_place_category(holder, "altar", pending.get("altar", []))
	_place_category(holder, "dry_grass", pending.get("dry_grass_clusters", []))
	_place_category(holder, "snow_peak", pending.get("snow_peak", []))

func _place_category(holder: Node3D, category: String, entries: Array) -> void:
	for i in entries.size():
		var entry: Dictionary = entries[i]
		var pos: Array = entry["pos"]
		var def: Dictionary
		if category == "stone_groups":
			def = STONE_DEF.duplicate()
			var w := float(STONE_WIDTHS.get(String(entry.get("variant", "a")), 3.2))
			def["target"] = w
			def["colliders"] = [[0.0, w * 0.32, w * 0.55]]
		elif LOCAL_PROPS.has(category):
			def = (LOCAL_PROPS[category] as Dictionary).duplicate()
			if category == "dead_trees" and i % 2 == 1:
				def["target"] = 6.1  # a/b silhouette ladder, one local model
		else:
			push_warning("Field v5: no local prop def for category %s" % category)
			continue
		var x := float(pos[0])
		var z := float(pos[1])
		var yaw := float(entry.get("yaw_deg", _hash_yaw(x, z)))
		var sink := float(entry.get("sink_m", 0.0))
		_place_prop(holder, def, category, i, x, z, yaw, sink)

func _place_far_mountains(holder: Node3D) -> void:
	# The GLB is authored in world coordinates (rings at 260/320/390m, base
	# y=-5), so it sits at the origin unrotated. Layout note + spec A1.10:
	# scene side renders it unshaded / fog-only, so override each ring's
	# material with an unshaded material in its authored color.
	var scene := _prop_scene("far_mountains.glb")
	if scene == null:
		push_warning("Field v5: far_mountains.glb missing")
		return
	var inst := scene.instantiate() as Node3D
	inst.name = "far_mountains"
	holder.add_child(inst)
	for node in inst.find_children("", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var idx := mi.name.trim_prefix("far_ring_")
		if idx.is_valid_int() and int(idx) < FAR_RING_COLORS.size():
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = FAR_RING_COLORS[int(idx)]
			mi.material_override = mat

func _layout_points(key: String, fallback: Array) -> Array:
	var layout := _load_layout()
	var raw: Array = layout.get(key, [])
	if raw.is_empty():
		return fallback
	var out: Array = []
	for entry in raw:
		var pos: Array = entry
		out.append(Vector2(float(pos[0]), float(pos[1])))
	return out

# Scene ground pack: snow membrane + boss arena + backdrop card ring.
# Visual only — terrain collision and height_at() gameplay heights unchanged.
func _build_scene_pack() -> void:
	var holder := Node3D.new()
	holder.name = "ScenePack"
	add_child(holder)
	_build_snow_membrane(holder)
	_build_boss_arena(holder)
	_build_backdrop_ring(holder, "distant_peaks.glb", 3.2)
	_build_backdrop_ring(holder, "dead_forest.glb", 3.8)

func _pack_mesh(file: String) -> MeshInstance3D:
	var scene := load(SCENE_PACK_DIR + file) as PackedScene
	if scene == null:
		push_warning("Field v5: scene pack asset missing: %s" % file)
		return null
	var inst := scene.instantiate() as Node3D
	var found := inst.find_children("", "MeshInstance3D", true, false)
	if found.is_empty():
		push_warning("Field v5: scene pack asset has no mesh: %s" % file)
		return null
	return found[0] as MeshInstance3D

func _build_snow_membrane(holder: Node3D) -> void:
	var src := _pack_mesh("snow_ground.glb")
	if src == null:
		return
	var arrays := src.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	# Tint down: authored snow albedo is daylight-bright and washes out the
	# night scene (VM capture 2026-12-22); align with moonlit terrain tone.
	var material := (src.mesh.surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
	if material != null:
		material.albedo_color = Color(0.36, 0.42, 0.56)
	for t in SNOW_TILE_CENTERS.size():
		var center: Vector2 = SNOW_TILE_CENTERS[t]
		var conformed := PackedVector3Array()
		var normals := PackedVector3Array()
		conformed.resize(verts.size())
		normals.resize(verts.size())
		for i in verts.size():
			var wx := center.x + verts[i].x
			var wz := center.y + verts[i].z
			var wy := height_at(wx, wz) + SNOW_MEMBRANE_LIFT
			# Keep the membrane below the flat arena disc inside its radius;
			# terrain undulation otherwise pokes through the stone top.
			if Vector2(wx, wz).distance_to(ARENA_CENTER) < ARENA_DIAMETER * 0.55:
				wy = minf(wy, height_at(ARENA_CENTER.x, ARENA_CENTER.y) + 0.02)
			conformed[i] = Vector3(verts[i].x, wy, verts[i].z)
			var e := 1.5
			normals[i] = Vector3(
				height_at(wx - e, wz) - height_at(wx + e, wz), 2.0 * e,
				height_at(wx, wz - e) - height_at(wx, wz + e)).normalized()
		var tile_arrays := arrays.duplicate()
		tile_arrays[Mesh.ARRAY_VERTEX] = conformed
		tile_arrays[Mesh.ARRAY_NORMAL] = normals
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tile_arrays)
		if material != null:
			mesh.surface_set_material(0, material)
		var mi := MeshInstance3D.new()
		mi.name = "snow_membrane_%d" % t
		mi.mesh = mesh
		mi.position = Vector3(center.x, 0.0, center.y)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)

func _build_boss_arena(holder: Node3D) -> void:
	var scene := load(SCENE_PACK_DIR + "boss_arena_game.glb") as PackedScene
	if scene == null:
		push_warning("Field v5: boss arena missing")
		return
	var inst := scene.instantiate() as Node3D
	inst.name = "boss_arena"
	var ground_y := height_at(ARENA_CENTER.x, ARENA_CENTER.y)
	# Sink the raised platform so its walkable top disc matches terrain height;
	# rim stones stay above ground as arena dressing. No new collision.
	inst.position = Vector3(ARENA_CENTER.x,
		ground_y + 0.10 - ARENA_TOP_LOCAL_Y * ARENA_DIAMETER, ARENA_CENTER.y)
	inst.scale = Vector3.ONE * ARENA_DIAMETER
	# TRELLIS export ships metallicFactor=1; stone arena must be dielectric.
	for node in inst.find_children("", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var mat := mi.mesh.surface_get_material(0) as StandardMaterial3D
		if mat != null:
			var fixed := mat.duplicate() as StandardMaterial3D
			fixed.metallic = 0.0
			fixed.roughness = 0.92
			mi.material_override = fixed
	holder.add_child(inst)

func _build_backdrop_ring(holder: Node3D, file: String, scale_m: float) -> void:
	var scene := load(SCENE_PACK_DIR + file) as PackedScene
	if scene == null:
		push_warning("Field v5: backdrop card missing: %s" % file)
		return
	for i in BACKDROP_RING_COUNT:
		var inst := scene.instantiate() as Node3D
		inst.name = "%s_%d" % [file.get_basename(), i]
		inst.rotation_degrees = Vector3(0.0, i * 360.0 / BACKDROP_RING_COUNT, 0.0)
		inst.scale = Vector3.ONE * scale_m
		inst.position = Vector3(0.0, -2.0, 0.0)
		for node in inst.find_children("", "MeshInstance3D", true, false):
			(node as MeshInstance3D).cast_shadow = \
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(inst)

# Snow skirts: a low radial mound disc under each grounded prop, vertex-alpha
# faded at the rim, so props sit in drifted snow instead of on a hard seam.
# One shared unit disc mesh, scaled per category; separate holder so the
# Props child count (probe-asserted) is unchanged.
func _build_skirts() -> void:
	var layout := _load_layout()
	if layout.is_empty():
		return
	var holder := Node3D.new()
	holder.name = "PropSkirts"
	add_child(holder)
	var mesh := _make_skirt_mesh()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.52, 0.57, 0.67, 1.0)
	mat.roughness = 0.95
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mesh.surface_set_material(0, mat)
	var props: Dictionary = layout.get("props", {})
	var pending: Dictionary = layout.get("tripo_pending", {})
	props = props.duplicate()
	props["altar"] = pending.get("altar", [])
	props["dry_grass"] = pending.get("dry_grass_clusters", [])
	for category in SKIRT_RADIUS.keys():
		var radius := float(SKIRT_RADIUS[category])
		var entries: Array = props.get(category, [])
		for i in entries.size():
			var pos: Array = entries[i]["pos"]
			var x := float(pos[0])
			var z := float(pos[1])
			var sink := float(entries[i].get("sink_m", 0.0))
			var mi := MeshInstance3D.new()
			mi.name = "skirt_%s_%d" % [category, i]
			mi.mesh = mesh
			mi.position = Vector3(x, height_at(x, z) - sink + 0.03, z)
			mi.scale = Vector3(radius, 1.0, radius)
			mi.rotation_degrees = Vector3(0.0, _hash_yaw(x, z), 0.0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(mi)

func _make_skirt_mesh() -> ArrayMesh:
	# Unit-radius disc: raised center ring profile, alpha 0.85 -> 0 at rim.
	var rings := [[0.0, 0.15, 0.55], [0.45, 0.11, 0.5], [0.75, 0.05, 0.3], [1.0, 0.0, 0.0]]
	var segments := 20
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for r in rings.size():
		var radius := float(rings[r][0])
		var y := float(rings[r][1])
		var alpha := float(rings[r][2])
		for i in segments + 1:
			var a := TAU * float(i) / float(segments)
			# Slight rim wobble so the drift edge is not a perfect circle.
			var wob := 1.0 + 0.10 * sin(a * 3.0 + 1.7) * radius
			vertices.append(Vector3(cos(a) * radius * wob, y, sin(a) * radius * wob))
			normals.append(Vector3.UP)
			colors.append(Color(1.0, 1.0, 1.0, alpha))
	for r in rings.size() - 1:
		for i in segments:
			var a := r * (segments + 1) + i
			var b := a + segments + 1
			indices.append_array(PackedInt32Array([a, b, a + 1, a + 1, b, b + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

# Vignette + grain (spec C6.2). CanvasLayer 0: above the 3D view, below the
# play3d HUD (default layer 1). Mouse-transparent.
func _build_vignette() -> void:
	var shader := load("res://shaders/vignette_grain.gdshader") as Shader
	if shader == null:
		return
	var layer := CanvasLayer.new()
	layer.name = "Vignette"
	layer.layer = 0
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = shader
	rect.material = mat
	layer.add_child(rect)
	add_child(layer)

func _build_fog_volumes() -> void:
	var holder := Node3D.new()
	holder.name = "FogVolumes"
	add_child(holder)
	var mat := FogMaterial.new()
	mat.albedo = Color(0.72, 0.76, 0.92)
	mat.density = 0.4
	mat.height_falloff = 1.2
	mat.edge_fade = 0.6
	var noise := load(FOG_NOISE_PATH) as Texture3D
	if noise != null:
		mat.density_texture = noise
	else:
		push_warning("Field v5: fog density noise missing: %s" % FOG_NOISE_PATH)
	var points := _layout_points("fog_points", FOG_POINTS)
	for i in points.size():
		var p: Vector2 = points[i]
		var vol := FogVolume.new()
		vol.name = "FogVolume_%d" % i
		vol.material = mat
		vol.size = Vector3(20.0, 4.0, 20.0)
		vol.position = Vector3(p.x, height_at(p.x, p.y) + 1.5, p.y)
		holder.add_child(vol)

func _build_ground_decals() -> void:
	var albedo := load(CRACK_ALBEDO_PATH) as Texture2D
	if albedo == null:
		push_warning("Field v5: crack decal albedo missing: %s" % CRACK_ALBEDO_PATH)
		return
	var normal := load(CRACK_NORMAL_PATH) as Texture2D
	var holder := Node3D.new()
	holder.name = "GroundDecals"
	add_child(holder)
	var points := _layout_points("crack_points", CRACK_POINTS)
	for i in points.size():
		var p: Vector2 = points[i]
		var decal := Decal.new()
		decal.name = "CrackDecal_%d" % i
		decal.texture_albedo = albedo
		if normal != null:
			decal.texture_normal = normal
		decal.size = Vector3(7.0, 2.0, 7.0)
		decal.albedo_mix = 0.9
		decal.modulate = Color(1.0, 1.0, 1.0, 0.9)
		decal.position = Vector3(p.x, height_at(p.x, p.y) + 0.3, p.y)
		decal.rotation_degrees = Vector3(0.0, _hash_yaw(p.x, p.y), 0.0)
		holder.add_child(decal)

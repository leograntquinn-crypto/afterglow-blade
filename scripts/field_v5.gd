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
const OCCLUDER_CATEGORIES := ["torii", "torii_broken", "dead_trees", "stone_groups", "stone_lanterns"]
## FogVolume points (spec C4): frozen creek line, behind the spawn torii,
## behind the shrine torii, and a low spot on the boss-field edge.
const FOG_POINTS := [
	Vector2(-110, 60), Vector2(-45, 70), Vector2(10, 58), Vector2(70, 66),
	Vector2(140, 58), Vector2(-6, 106), Vector2(44, -60), Vector2(-14, -98),
]
## Crack decal points: rock-dominant combat zones (mob3 / elite / shrine / boss).
const CRACK_POINTS := [
	Vector2(-58, -24), Vector2(-46, -38), Vector2(52, -22),
	Vector2(24, -54), Vector2(-8, -78), Vector2(10, -90),
]
## far_mountains ring colors as authored in tools/build_props.py.
const FAR_RING_COLORS := [Color(0.30, 0.36, 0.50), Color(0.38, 0.44, 0.58), Color(0.46, 0.51, 0.64)]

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
		_build_fog_volumes()
		_build_ground_decals()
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

func _place_prop(holder: Node3D, file: String, category: String, idx: int,
		x: float, z: float, yaw_deg: float, sink_m: float) -> void:
	var scene := _prop_scene(file)
	if scene == null:
		push_warning("Field v5: prop scene missing: %s" % file)
		return
	var inst := scene.instantiate() as Node3D
	inst.name = "%s_%d" % [category, idx]
	inst.position = Vector3(x, height_at(x, z) - sink_m, z)
	inst.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	if category in OCCLUDER_CATEGORIES:
		inst.add_to_group("occluder")
	holder.add_child(inst)

func _build_props() -> void:
	var layout := _load_layout()
	if layout.is_empty():
		return
	var holder := Node3D.new()
	holder.name = "Props"
	add_child(holder)
	var props: Dictionary = layout.get("props", {})
	const FILE_FOR := {
		"torii": "torii.glb",
		"torii_broken": "torii_broken.glb",
		"stone_lanterns": "stone_lantern.glb",
		"campfires": "campfire.glb",
		"ice_shards": "ice_shards.glb",
		"rubble_patches": "rubble_patch.glb",
	}
	for category in props.keys():
		if category == "far_mountains":
			_place_far_mountains(holder)
			continue
		var entries: Array = props[category]
		for i in entries.size():
			var entry: Dictionary = entries[i]
			var pos: Array = entry["pos"]
			var file := ""
			if category == "stone_groups":
				file = "stone_group_%s.glb" % String(entry.get("variant", "a"))
			elif category == "dead_trees":
				file = "dead_tree_a.glb" if i % 2 == 0 else "dead_tree_b.glb"
			else:
				file = String(FILE_FOR.get(category, ""))
			if file == "":
				push_warning("Field v5: no GLB mapping for prop category %s" % category)
				continue
			var x := float(pos[0])
			var z := float(pos[1])
			var yaw := float(entry.get("yaw_deg", _hash_yaw(x, z)))
			var sink := float(entry.get("sink_m", 0.0))
			_place_prop(holder, file, category, i, x, z, yaw, sink)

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
	for i in FOG_POINTS.size():
		var p: Vector2 = FOG_POINTS[i]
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
	for i in CRACK_POINTS.size():
		var p: Vector2 = CRACK_POINTS[i]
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

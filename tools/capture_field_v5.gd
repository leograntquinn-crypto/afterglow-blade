extends SceneTree
## Field v5 assembly-evidence capture (package 5b).
## Renders scenes/field_v5.tscn from the game-standard camera (45 deg pitch,
## 16 m distance, FOV 38) focused on the spawn point, waits ~3 s for snow /
## mist to settle, and saves a PNG. The scene's PreviewCamera node is moved
## to the standard rig transform (adding a second current camera proved
## unreliable in the Compatibility renderer). Run with a real display driver:
##   DISPLAY=:99 godot --path . --rendering-driver opengl3 \
##       --script res://tools/capture_field_v5.gd
## NOTE: on this machine rendering is llvmpipe software GL (Compatibility).
## Volumetric fog (FogVolume) is not supported by this renderer and the
## scene uses the night environment, so the frame is assembly evidence
## only, NOT the spec P1-P7 acceptance (real GPU, 1080p, Forward+).

const OUT_DIR := "res://captures_field_v5/"

func _init() -> void:
	call_deferred("_run")

func _shot(cam: Camera3D, focus: Vector3, file: String, yaw_sign := 1.0) -> void:
	var pitch := deg_to_rad(45.0)
	cam.position = focus + Vector3(0.0, 16.0 * sin(pitch), yaw_sign * 16.0 * cos(pitch))
	await process_frame  # let the new global transform settle before look_at
	cam.look_at(focus, Vector3.UP)
	cam.current = true
	# Let particles/mist settle for ~3 s of wall time.
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 3000:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT_DIR + file))
	print("CAPTURE saved ", file, " size=", img.get_size(),
		" cam_pos=", cam.global_position, " focus=", focus)

func _run() -> void:
	var scene := load("res://scenes/field_v5.tscn") as PackedScene
	var field := scene.instantiate()
	root.add_child(field)
	await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var cam := field.get_node("PreviewCamera") as Camera3D
	# Primary frame: standard rig (45 deg pitch, 16 m, FOV 38) on the shrine
	# zone, camera north of the focus looking south — torii, stone lantern,
	# terrain far band and ground mist in one frame. (Yaw chosen because on
	# this machine's llvmpipe, terrain within ~20 m of the camera is dropped
	# by a software-rasterizer artifact — see the integration report; the
	# far band renders correctly.)
	var shrine := Vector3(30.0, field.height_at(30.0, -60.0) + 1.0, -60.0)
	await _shot(cam, shrine, "field_standard.png", -1.0)
	# Secondary frame: same rig on the spawn point looking north. Kept as
	# artifact evidence: the near terrain is dropped by the same llvmpipe
	# artifact, only the torii legs and campfire read.
	var spawn := Vector3(0.0, field.height_at(0.0, 100.0) + 1.0, 100.0)
	await _shot(cam, spawn, "field_spawn_llvmpipe.png")
	quit(0)

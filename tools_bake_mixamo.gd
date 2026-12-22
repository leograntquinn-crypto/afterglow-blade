extends SceneTree
## 把 Mixamo FBX 动作烘焙成 .res AnimationLibrary，绕开不同 Godot 版本 FBX 导入差异。
## 用法: godot --headless --path . -s res://tools_bake_mixamo.gd

func _init() -> void:
	var sources := {
		"idle": "res://art/anims/mixamo_idle.fbx",
		"run": "res://art/anims/mixamo_run.fbx",
		"block": "res://art/anims/mixamo_block.fbx",
		"combo": "res://art/anims/mixamo_combo.fbx",
		"downward": "res://art/anims/mixamo_downward.fbx",
		"horizontal": "res://art/anims/mixamo_horizontal.fbx",
		"backhand": "res://art/anims/mixamo_backhand.fbx",
	}
	var lib := AnimationLibrary.new()
	for clip_name in sources:
		var src = load(sources[clip_name])
		if src is AnimationLibrary and src.has_animation("mixamo_com"):
			var a: Animation = src.get_animation("mixamo_com").duplicate()
			lib.add_animation(clip_name, a)
			print("BAKE ", clip_name, " len=", snappedf(a.length, 0.001), " tracks=", a.get_track_count(),
				" path0=", a.track_get_path(0))
		else:
			printerr("BAKE FAIL ", clip_name, " src=", src)
	var err := ResourceSaver.save(lib, "res://art/anims/knight_mixamo_lib.res")
	print("BAKE save err=", err)
	# 腐骨兵攻击升级（2026-12-22）：Zombie 过头劈 / Mutant 横扫
	var grunt_sources := {
		"atk_zombie": "res://art/anims/mixamo_zombie.fbx",
		"atk_mutant": "res://art/anims/mixamo_mutant.fbx",
	}
	var glib := AnimationLibrary.new()
	for clip_name in grunt_sources:
		var gsrc = load(grunt_sources[clip_name])
		if gsrc is AnimationLibrary and gsrc.has_animation("mixamo_com"):
			var ga: Animation = gsrc.get_animation("mixamo_com").duplicate()
			glib.add_animation(clip_name, ga)
			print("BAKE grunt ", clip_name, " len=", snappedf(ga.length, 0.001),
				" tracks=", ga.get_track_count(), " path0=", ga.track_get_path(0))
		else:
			printerr("BAKE grunt FAIL ", clip_name, " src=", gsrc)
	var gerr := ResourceSaver.save(glib, "res://art/anims/grunt_mixamo_lib.res")
	print("BAKE grunt save err=", gerr)
	quit()

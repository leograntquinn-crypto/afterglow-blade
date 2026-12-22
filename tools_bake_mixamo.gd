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
	# 骸骨统领 Boss 动画包（2026-12-22 Quinn 令接入）：warp 重定时烘焙，
	# 参数源 animation-pack/animation_params.json，打击帧实测见该文件。
	var boss_sources := {
		"magic": "res://art/anims/boss_magic.fbx",
		"idle": "res://art/anims/boss_idle.fbx",
		"run": "res://art/anims/boss_run.fbx",
		"horizontal": "res://art/anims/boss_horizontal.fbx",
		"downward": "res://art/anims/boss_downward.fbx",
		"spin360": "res://art/anims/boss_spin.fbx",
		"hurt": "res://art/anims/boss_hurt.fbx",
		"death": "res://art/anims/boss_death.fbx",
	}
	var bsrc := {}
	for key in boss_sources:
		var s = load(boss_sources[key])
		if s is AnimationLibrary and s.get_animation_list().size() > 0:
			bsrc[key] = s.get_animation(s.get_animation_list()[0])
		else:
			printerr("BAKE boss FAIL ", key)
	var blib := AnimationLibrary.new()
	blib.add_animation("entrance", _warp(bsrc.magic, [[0.0, 1.13, 1.9], [1.13, 1.55, 0.35], [1.55, 2.7, 0.95]]))
	var bidle := _warp(bsrc.idle, [[0.0, 2.53, 3.2]])
	bidle.loop_mode = Animation.LOOP_LINEAR
	blib.add_animation("idle", bidle)
	var bwalk := _warp(bsrc.run, [[0.0, 0.7, 1.4]])
	bwalk.loop_mode = Animation.LOOP_LINEAR
	blib.add_animation("walk", bwalk)
	blib.add_animation("horizontal", _warp(bsrc.horizontal, [[0.0, 0.75, 0.58], [0.75, 1.15, 0.50], [1.15, 2.4, 0.62]]))
	blib.add_animation("downward", _warp(bsrc.downward, [[0.0, 0.62, 0.68], [0.62, 1.02, 0.44], [1.02, 2.27, 0.78]]))
	blib.add_animation("charge", _warp(bsrc.magic, [[0.0, 1.13, 1.6]]))
	blib.add_animation("spin", _warp(bsrc.spin360, [[0.45, 0.85, 0.45], [0.85, 1.30, 0.42], [1.30, 3.17, 1.05]]))
	blib.add_animation("hurt", _warp(bsrc.hurt, [[0.0, 1.37, 1.1]]))
	blib.add_animation("death", _warp(bsrc.death, [[0.0, 3.67, 3.2]]))
	for n in blib.get_animation_list():
		var ba := blib.get_animation(n)
		print("BAKE boss ", n, " len=", snappedf(ba.length, 0.01),
			" tracks=", ba.get_track_count(), " path0=", ba.track_get_path(0))
	var berr := ResourceSaver.save(blib, "res://art/anims/boss_mixamo_lib.res")
	print("BAKE boss save err=", berr)
	quit()

# 分段线性时间映射重采样（源 animation-pack godot_demo/main.gd warp()），
# Hips XZ 清零原地化，位移由状态机根运动驱动。
func _warp(src: Animation, segs: Array) -> Animation:
	var out := Animation.new()
	var total := 0.0
	for s in segs:
		total += s[2]
	out.length = total
	var map_t := func(dt: float) -> float:
		var acc := 0.0
		for s in segs:
			if dt <= acc + s[2]:
				var f := clampf((dt - acc) / s[2], 0.0, 1.0)
				return lerpf(s[0], s[1], f)
			acc += s[2]
		return segs[segs.size() - 1][1]
	var steps := int(ceil(total * 60.0))
	for tr in src.get_track_count():
		src.track_set_interpolation_type(tr, Animation.INTERPOLATION_LINEAR)
		var path := src.track_get_path(tr)
		var type := src.track_get_type(tr)
		var nt := out.add_track(type)
		out.track_set_path(nt, path)
		out.track_set_interpolation_type(nt, Animation.INTERPOLATION_LINEAR)
		var is_hips_pos := type == Animation.TYPE_POSITION_3D and str(path).ends_with(":Hips")
		for i in range(steps + 1):
			var dt := total * float(i) / float(steps)
			var st: float = map_t.call(dt)
			match type:
				Animation.TYPE_POSITION_3D:
					var v: Vector3 = src.position_track_interpolate(tr, st)
					if is_hips_pos:
						v.x = 0.0
						v.z = 0.0
					out.track_insert_key(nt, dt, v)
				Animation.TYPE_ROTATION_3D:
					out.track_insert_key(nt, dt, src.rotation_track_interpolate(tr, st))
				Animation.TYPE_SCALE_3D:
					out.track_insert_key(nt, dt, src.scale_track_interpolate(tr, st))
	return out

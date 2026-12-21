extends SceneTree
## 腐骨兵真模型验收：模型挂钩、动画片段、地面状态机（walk/atk/hurt/down）。
## 用法：godot --headless --path . --script res://tools/verify_grunt.gd
## 末行：GRUNT PASS / GRUNT FAIL n

var fails: Array[String] = []

func ok(cond: bool, msg: String) -> void:
	print(("ok   " if cond else "FAIL ") + msg)
	if not cond:
		fails.append(msg)

func _init() -> void:
	call_deferred("_run")

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _run() -> void:
	var ps := load("res://scenes/combat3d.tscn") as PackedScene
	var s = ps.instantiate()
	root.add_child(s)
	await process_frame
	s.set_physics_process(false)
	s.verify_mode = false
	# 移走场景自带敌人，避免干扰
	for e in s.enemies:
		e.global_position = Vector3(200, 0.05, 200)
		e.freeze_t = 999999
	var f = s.fighter
	f.global_position = Vector3.ZERO
	var Enemy := load("res://scripts/enemy3d.gd") as GDScript
	var g = Enemy.new()
	s.add_child(g)
	g.global_position = Vector3(0, 0.05, -8.0)
	g.setup(s, f, false)
	await _frames(2)
	ok(not g.is_flying, "腐骨兵走地面分支")
	ok(g.model_path.ends_with("enemy_grunt.glb"), "模型路径指向 art/models/enemy_grunt.glb（实测 %s）" % g.model_path)
	ok(g.anim_player != null, "真模型自带 AnimationPlayer")
	if g.anim_player != null:
		var clips: Array = g.anim_player.get_animation_list()
		var want := ["idle", "walk", "attack", "hit", "death"]
		var have := true
		for w in want:
			have = have and clips.has(w)
		ok(have, "5 段地面动画齐全（实测 %s）" % str(clips))
	# 骨骼存在且数量合理
	var skels: Array[Node] = g.find_children("*", "Skeleton3D", true, false)
	ok(skels.size() >= 1, "模型带 Skeleton3D")
	if skels.size() >= 1:
		print("     bones=", (skels[0] as Skeleton3D).get_bone_count())

	# walk：远处目标应进入 walk 并靠近
	g.global_position = Vector3(0, 0.05, -8.0)
	var d0 := Vector2(g.global_position.x - f.global_position.x, g.global_position.z - f.global_position.z).length()
	await _frames(40)
	var d1 := Vector2(g.global_position.x - f.global_position.x, g.global_position.z - f.global_position.z).length()
	ok(g.state == "walk" or g.state == "atk" or g.state == "idle", "远距离接近目标（状态 %s）" % g.state)
	ok(d1 < d0, "向目标靠近（%.2f → %.2f）" % [d0, d1])

	# atk：贴近后进入攻击
	f.hp = 100
	g.global_position = Vector3(0, 0.05, -1.2)
	await _frames(90)
	ok(g.state == "atk" or f.hp < 100, "近身进入 atk 或已命中（玩家 HP=%d，状态=%s）" % [f.hp, g.state])

	# hurt：受击进入 hurt 状态
	g.take_hit(5, Vector3.FORWARD, false)
	ok(g.state == "hurt", "受击进入 hurt 状态（实测 %s）" % g.state)
	g.freeze_t = 0

	# down：致命伤后进入 down（死亡片段），随后被回收
	g.take_hit(999, Vector3.FORWARD, true)
	await _frames(2)
	ok(g.state == "down", "致命伤后进入 down/死亡（实测 %s）" % g.state)
	await _frames(120)
	ok(not is_instance_valid(g), "死亡约 1s 后被回收（DEATH_FRAMES=60）")

	print("GRUNT PASS" if fails.is_empty() else "GRUNT FAIL %d" % fails.size())
	quit(0 if fails.is_empty() else 1)

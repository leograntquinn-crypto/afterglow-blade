extends SceneTree
## 战斗增量截帧：格挡 / 弹反瞬间 / 精英韧性条（Xvfb + opengl3 运行）。
## 用法：DISPLAY=:99 godot --path . --rendering-driver opengl3 --script res://tools/capture_combat_increments.gd

var stage: Node3D
var fighter: CharacterBody3D
var enemy: CharacterBody3D

func _init() -> void:
	call_deferred("_run")

func _wait(n: int) -> void:
	for i in n:
		await physics_frame

func _reset(rank_name := "normal") -> void:
	Engine.time_scale = 1.0
	stage._token_holders = {"melee": null, "ranged": null}
	stage._token_cooldowns = {"melee": 0, "ranged": 0}
	fighter.hp = 100
	fighter.stamina = 100.0
	fighter.state = "idle"
	fighter.state_t = 0
	fighter.freeze_t = 0
	fighter.velocity = Vector3.ZERO
	fighter.position = Vector3(0, 0.05, 3)
	fighter.visual.rotation = Vector3(0, PI, 0)
	fighter.direction = Vector3.ZERO
	fighter.attack = false
	fighter.jump = false
	fighter.guard = false
	fighter.dodge = false
	fighter.previous_attack = false
	fighter.previous_guard = false
	fighter.previous_dodge = false
	fighter.empty_raise_count = 0
	fighter.close_counter_window()
	for i in stage.enemies.size():
		var e: CharacterBody3D = stage.enemies[i]
		e.set_physics_process(false)
		e.configure_rank(rank_name if i == 0 else "normal", 60)
		e.hp = 60
		e.state = "idle"
		e.state_t = 0
		e.stun_t = 0
		e.break_t = 0
		e.freeze_t = 0
		e.cd = 9999
		e.velocity = Vector3.ZERO
		e.position = Vector3(0, 0.05, 1.4) if i == 0 else Vector3(-8 + i * 16, 0.05, -8)
		e.visual.rotation = Vector3.ZERO
		e._update_hp_bar()

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := "res://captures_combat/%s.png" % name
	var err := img.save_png(path)
	print("CAPTURE ", name, " err=", err, " size=", img.get_size())

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://captures_combat"))
	stage = (load("res://scenes/combat3d.tscn") as PackedScene).instantiate()
	root.add_child(stage)
	await _wait(8)
	stage.manual_input_override = true
	fighter = stage.fighter
	enemy = stage.enemies[0]

	# 格挡瞬间：按住至格挡态后接腐骨兵一刀。
	_reset()
	fighter.guard = true
	var guard := 0
	while guard < 80 and fighter.state != "block":
		await physics_frame
		guard += 1
	fighter.take_hit(Vector3(0, 0, 1), 8, enemy)
	await _wait(2)
	await _shot("01_block")

	# 弹反瞬间：举剑第 5 帧判定，金白火花 + 处决提示环。
	_reset()
	fighter.guard = true
	guard = 0
	while guard < 60 and not (fighter.state == "guard_raise" and fighter.state_t >= 5):
		await physics_frame
		guard += 1
	fighter.take_hit(Vector3(0, 0, 1), 8, enemy)
	fighter.guard = false
	await _wait(2)
	await _shot("02_parry")

	# 韧性条：精英韧性 30 -> 两下轻击后剩 10，头顶橙条可见。
	_reset("elite")
	enemy.take_hit(12, Vector3(0, 0, -1), false, {"kind": "normal"})
	enemy.take_hit(12, Vector3(0, 0, -1), false, {"kind": "normal"})
	await _wait(4)
	await _shot("03_poise_bar")

	print("CAPTURE DONE")
	quit(0)

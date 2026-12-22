extends SceneTree
## 探针：收刀/待机/跑步剑尖离地高度（Quinn 截图红框穿地）。
## 用法: godot --headless --path . -s tools/probe_weapon_ground.gd

func _init() -> void:
	var scene = (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	await physics_frame
	var fighter = scene.get("fighter")
	print("GROUND fighter=", fighter, " knight=", fighter.get("knight_mode"))
	var sword: Node3D = fighter.get("_sword")
	print("GROUND sword=", sword)
	var min_tip := 999.0
	var min_pelvis := 999.0
	var samples := 0
	for i in 900:
		await physics_frame
		if sword == null or not is_instance_valid(sword):
			break
		var blend: float = fighter.get("weapon_blend")
		if blend > 0.05:
			continue
		var tip: Vector3 = sword.global_transform * Vector3(0, 0, -0.725)
		var ground_y: float = fighter.global_position.y
		min_tip = minf(min_tip, tip.y - ground_y)
		samples += 1
		if i % 120 == 0:
			print("GROUND i=", i, " state=", fighter.get("state"),
				" blend=", snappedf(blend, 0.01), " tip_rel=", snappedf(tip.y - ground_y, 0.003),
				" fighter_y=", snappedf(ground_y, 0.003))
	print("GROUND samples=", samples, " min_tip_rel=", snappedf(min_tip, 0.003),
		" PASS=", min_tip > 0.05)
	quit()

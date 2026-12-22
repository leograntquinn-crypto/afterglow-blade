extends SceneTree
## 扫描 Mixamo 攻击片段全程：手位 / 刃向 dot_fwd / dot_up，选起播相位

func _init() -> void:
	var scene = (load("res://scenes/play3d.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	await physics_frame
	var fighter = scene.get("fighter")
	fighter.set("weapon_blend", 1.0)
	fighter.set("weapon_target", 1.0)
	var ap: AnimationPlayer = fighter.get("anim_player")
	var sword: Node3D = fighter.get("_sword")
	for clip in ["attack1", "attack2", "attack3"]:
		var anim := ap.get_animation(clip)
		print("SCAN ", clip, " len=%.3f" % anim.length)
		ap.play(clip)
		var t := 0.0
		while t <= anim.length:
			fighter.set("state", "attack")
			fighter.set("weapon_blend", 1.0)
			fighter.set("weapon_target", 1.0)
			ap.seek(t, true)
			await process_frame
			await process_frame
			var blade: Vector3 = (-sword.global_transform.basis.z).normalized()
			var fwd: Vector3 = fighter.call("forward")
			var rel: Vector3 = sword.global_position - fighter.global_position
			print("SCAN %s t=%.2f hand=(%.2f,%.2f,%.2f) dot_fwd=%.2f dot_up=%.2f" % [
				clip, t, rel.x, rel.y, rel.z, blade.dot(fwd), blade.dot(Vector3.UP)])
			t += 0.1
	print("SCAN DONE")
	quit(0)

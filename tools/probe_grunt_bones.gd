extends SceneTree
## 探针：腐骨兵骨骼/片段 + 骑士收刀剑尖离地。
## 用法: godot --headless --path . -s tools/probe_grunt_bones.gd

func _dump_model(path: String) -> void:
	var packed := load(path) as PackedScene
	if packed == null:
		print("PROBE load_fail ", path)
		return
	var model := packed.instantiate() as Node3D
	root.add_child(model)
	await process_frame
	var skels := model.find_children("*", "Skeleton3D", true, false)
	print("PROBE model=", path, " skeletons=", skels.size())
	for s in skels:
		var skel := s as Skeleton3D
		var bones: Array = []
		for i in skel.get_bone_count():
			bones.append(str(i, ":", skel.get_bone_name(i), "(p", skel.get_bone_parent(i), ")"))
		print("PROBE skel=", skel.name, " bones=", skel.get_bone_count(), " ", bones)
		for i in skel.get_bone_count():
			var rest := skel.get_bone_global_rest(i)
			print("PROBE rest ", skel.get_bone_name(i), " origin=", rest.origin)
	var aps := model.find_children("*", "AnimationPlayer", true, false)
	for a in aps:
		var ap := a as AnimationPlayer
		print("PROBE anims=", ap.get_animation_list())
		for n in ap.get_animation_list():
			var anim := ap.get_animation(n)
			var paths: Array = []
			for t in mini(4, anim.get_track_count()):
				paths.append(str(anim.track_get_path(t)))
			print("PROBE anim ", n, " len=", anim.length, " tracks=", anim.get_track_count(), " paths=", paths)
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	for m in meshes:
		var mi := m as MeshInstance3D
		print("PROBE mesh ", mi.name, " aabb=", mi.get_aabb(), " skin=", mi.skin != null)
	model.queue_free()
	await process_frame

func _init() -> void:
	await _dump_model("res://art/models/enemy_grunt.glb")
	await _dump_model("res://art/models/hero_sword.glb")
	quit()

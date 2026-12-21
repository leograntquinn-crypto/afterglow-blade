extends SceneTree
## S2 素体专项探针：确认 feisun_s2.glb 可实例化，并把骨链与 spring_bone_runtime.gd
## 的探测清单（HAIR_CHAINS / CLOTH_CHAINS 端点 + 中间段 + Root）逐项对照。
## 用法：godot --headless --path . --script res://tools/probe_s2.gd

const CHAINS := {
	"HairRoot>HairTip": ["HairRoot", "HairMid", "HairTip"],
	"Hair_01>Hair_05": ["Hair_01", "Hair_02", "Hair_03", "Hair_04", "Hair_05"],
	"PonytailRoot>PonytailTip": ["PonytailRoot", "Ponytail_01", "Ponytail_02", "Ponytail_03", "Ponytail_04", "Ponytail_05", "PonytailTip"],
	"WaistClothL_01>WaistClothL_03": ["WaistClothL_01", "WaistClothL_02", "WaistClothL_03"],
	"WaistClothR_01>WaistClothR_03": ["WaistClothR_01", "WaistClothR_02", "WaistClothR_03"],
	"WaistL_01>WaistL_03": ["WaistL_01", "WaistL_02", "WaistL_03"],
	"WaistR_01>WaistR_03": ["WaistR_01", "WaistR_02", "WaistR_03"],
}

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load("res://art/models/feisun_s2.glb") as PackedScene
	if packed == null:
		print("S2PROBE FAIL: feisun_s2.glb load failed")
		quit(1)
		return
	var model := packed.instantiate()
	root.add_child(model)
	print("S2PROBE instantiated ok")
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		print("S2PROBE FAIL: no Skeleton3D")
		quit(1)
		return
	var skeleton := skeletons[0] as Skeleton3D
	print("S2PROBE bones=", skeleton.get_bone_count())
	var fail := 0
	# Root 骨单独核对
	var root_idx := skeleton.find_bone("Root")
	print("CHAIN Root present=", root_idx >= 0)
	if root_idx < 0:
		fail += 1
	for chain_name in CHAINS:
		var bones: Array = CHAINS[chain_name]
		var line: String = "CHAIN " + str(chain_name) + ": "
		var prev := -1
		var chain_ok := true
		for i in bones.size():
			var idx := skeleton.find_bone(bones[i])
			if idx < 0:
				line += bones[i] + "=MISSING "
				chain_ok = false
			else:
				var parent_ok := true
				if i > 0:
					parent_ok = skeleton.get_bone_parent(idx) == prev
				line += bones[i] + ("=ok " if parent_ok else "=BADPARENT ")
				if not parent_ok:
					chain_ok = false
				prev = idx
		line += "-> " + ("OK" if chain_ok else "FAIL")
		print(line)
		if not chain_ok:
			fail += 1
	# 用运行时本体的探测逻辑复核：setup 应配置满 7 条链
	var runtime_script := load("res://scripts/spring_bone_runtime.gd") as Script
	var runtime: Node = runtime_script.new()
	root.add_child(runtime)
	var configured: int = runtime.setup(model, skeleton)
	print("S2PROBE runtime configured chains=", configured, " (expect 7)")
	if configured != 7:
		fail += 1
	# 核心骨抽查（与 S1 同名，为 4b 迁移留路）
	var core := ["Hip", "Pelvis", "Waist", "Spine01", "Spine02", "Head",
		"L_Thigh", "L_Calf", "L_Foot", "L_Upperarm", "L_Forearm", "L_Hand",
		"R_Thigh", "R_Calf", "R_Foot", "R_Upperarm", "R_Forearm", "R_Hand"]
	var core_missing: Array[String] = []
	for b in core:
		if skeleton.find_bone(b) < 0:
			core_missing.append(b)
	print("S2PROBE core missing=", core_missing)
	if not core_missing.is_empty():
		fail += 1
	print("S2PROBE ", "PASS" if fail == 0 else "FAIL")
	quit(0 if fail == 0 else 1)

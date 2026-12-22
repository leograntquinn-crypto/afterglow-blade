extends SkeletonModifier3D
## 手腕叠加层（业界常规 additive bone layer）：在 AnimationPlayer 姿势之上
## 给持剑手腕骨骼叠加程序化旋转，补预设/手K 动作缺失的甩腕发力。
## 角度由 player3d 按攻击阶段曲线驱动（data/combat_frames.json wrist_overlay 段），
## 本修饰器只负责在骨骼修饰栈里把旋转乘到当前姿势上，不改动画资产。
## 实测 S2 剑刃方向在 R_Hand 骨骼本地空间约为 -Z，手腕俯仰轴 = 本地 X。

var bone_name := "R_Hand"
var axis_local := Vector3.RIGHT
var angle_deg := 0.0
var _bone_idx := -1


func _process_modification() -> void:
	if absf(angle_deg) < 0.01:
		return
	var skel := get_skeleton()
	if skel == null:
		return
	if _bone_idx < 0:
		_bone_idx = skel.find_bone(bone_name)
		if _bone_idx < 0:
			return
	var pose := skel.get_bone_pose_rotation(_bone_idx)
	var overlay := Quaternion(axis_local.normalized(), deg_to_rad(angle_deg))
	skel.set_bone_pose_rotation(_bone_idx, pose * overlay)

# 开源角色管线验证报告（2026-12-22，零花费）

目的：Quinn 决定是否给 Tripo 充会员导出前，先用开源免费角色完整验证
「模型 + Mixamo 动捕 + 武器插槽 + Godot BoneMap 重定向」管线，并按 Quinn
追加指令直接替换进游戏当主角录视频。

## 角色来源与许可
- KayKit Adventurers 1.0「Knight.glb」，作者 Kay Lousberg，**CC0**（商用免署名）。
- 来源：GitHub KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0，
  固定 commit 672074b73ba276876a19e8816ecdc5241817ab47，sha256
  60428e3abc09ba83e595d256e3af8c5c976b46cdae599f0802fc82b4a3445168（与上游一致）。
- 41 骨、自带 76 条动画、handslot.r 武器槽、Q 版低模比例。

## 管线每步与卡点
1. 下载角色+贴图：直链成功，约 1 分钟。
2. BoneMap 配置：无头环境下手写 .import 的 `_subresources`（键名带下划线，
   写错会被导入器静默丢弃）；BoneMap 以 Object(...) 内嵌序列化。
   Knight 骨名（hips/spine/chest/upperarm.l…）与 Mixamo（mixamorig_*）
   各一份映射表，存 art/models/knight_bonemap.tres、art/anims/mixamo_bonemap.tres。
3. 卡点①：remove_tracks 三项开 true 会把 Mixamo 动作轨道删到只剩 1 条
   （Hips）；全部关 false 后 53 轨道完整重定向到 %GeneralSkeleton。
4. 卡点②：AnimationPlayer 默认库同名 ""，add_animation_library 静默失败；
   改为往现有库 add_animation。
5. 武器：hero_sword.glb 挂 handslot.r，weapon_mount.enabled 恢复 true；
   卡点③收刀/拔刀插值会覆写剑 local scale，需把 _sword_scale/_sword_rot_deg
   纳入变换计算。刃长校准 0.71×1.5≈1.07m。
6. 动作接入状态机：三连斩 combo=普攻（attack1 起播 0.15s、attack2 起播
   1.75s，倍速 4.6 对齐冻结 22f/接触 6f）、Mixamo 待机/跑/格挡，
   walk/hit/death/jump/dive 用模型自带片段。冻结帧数据未改。
7. 录制：Xvfb+opengl3 Movie Maker 24fps，软件渲染极慢，850 秒墙钟只录到
   24.4 秒游戏时间（第 1 波打完肃清），未达 30 秒目标，如实记录。

## 验收
- --import exit 0；VERIFY PASS；PLAY VICTORY 75.92s / 76.65s（基线约 74.90s，
  headless 时序方差内，demo 机器人通关逻辑未受影响）。
- 视频：~/workspace/pipeline_test/hero_test.mp4（960×540，24.4s，含跑动+三连斩打怪+第1波肃清）
- 截帧：captures/knight_sheet.png（待机/跑/三连斩三帧/格挡近景）

## 如实效果判断
- 管线成立：开源模型→BoneMap 重定向→Mixamo 持刀动捕→武器插槽→状态机，
  全链在真游戏里跑通，无爆炸扭曲、无轨道丢失。
- 观感短板（不粉饰）：①KayKit 是 Q 版大头比例，与游戏暗黑写实风不搭，
  这是测试角色本身的问题，不是管线问题；②Mixamo 脊柱动作套到 Q 版短躯干
  上有驼背感（Fix Silhouette 已开，仍明显）；③剑握持在拳边、手指无握持
  姿势层（模型无手指骨）；④攻击倍速 4.6 偏快，刀光与接触帧对齐是近似。
- 对 Tripo 决策的含义：Tripo 模型绑骨选 Mixamo 标准、导出后走同一条
  BoneMap 链，动作质量上限由 Mixamo 动捕决定（真人发力链），模型比例
  正常时驼背感应显著小于本次 Q 版测试。管线本身不构成充会员的障碍；
  是否充取决于 Quinn 对 Tripo 模型本身质量的判断。

## 回滚
play3d.gd HERO_MODEL 改回 res://art/models/feisun_s2.glb 即恢复原主角；
S2 文件未删。weapon_mount.enabled 如需关回 false。

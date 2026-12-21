# S2 集成报告（第 4 包下半 / 4b）

日期：2026-12-22。施工：Muse（按 Fable 5.2 指导与 A 路线规格）。基线 HEAD fa73044（4a）。
产物：`art/models/feisun_s2.glb`（18,335,056 B，13 段动画，91 骨）。S1 文件未动（md5 `c5467614411b83243b9035ef59243c2b`，与施工前一致）。

## 1. 片段迁移（13/13 全部成功）

方法：世界空间增量重定向。逐帧采样 S1 骨骼世界变换，取增量 D = P1·A1⁻¹，经朝向换算 C = RotZ(−90°) 映射到 S2 骨骼（S1 朝 +X、S2 朝 −Y），再按 S2 静止姿势求局部轨道；四元数符号连续性强制；BoneRoot→Root 映射；S1 58 根骨全部映射，0 根未映射。没有按骨名拷贝局部旋转（S2 骨 roll 未复刻 S1，拷贝必错）。

验收（真 Blender depsgraph 求值，每段抽 5 帧，S2 世界姿势 vs S1 世界姿势）：

| 片段 | 时长 (s) | 最大平移误差 (mm) | 最大旋转误差 (°) |
|---|---|---|---|
| attack1 | 0.875 | 0.001 | 0.0 |
| attack2 | 6.5833 | 0.001 | 0.0 |
| cast | 5.375 | 0.001 | 0.0 |
| death | 8.4583 | 0.001 | 0.0 |
| dive | 2.7083 | 0.001 | 0.0 |
| hit | 1.2917 | 0.001 | 0.0 |
| hit2 | 1.7083 | 0.001 | 0.0 |
| idle | 15.3333 | 0.001 | 0.0 |
| jump | 2.2083 | 0.001 | 0.0 |
| jump_down | 3.7083 | 0.002 | 0.0 |
| relax | 17.5833 | 0.001 | 0.0 |
| run（迁移版，后被重做版替换） | 1.25 | 0.002 | 0.0 |
| walk | 2.3333 | 0.001 | 0.0 |

另抽 15 个姿势渲染与 S1 原版对照（run@8、attack1@6、attack2@70、death@200、dive@30、jump_down@45、hit@15、relax@200 等），姿势一致、无走样、无新增穿模。渲染存 `~/workspace/feisun_s2_work/4b/renders/`。

## 2. run 按 A 路线重做（本包核心）

**单位口径（重要披露）**：指导文件的 4.2 m/s 是游戏单位（主角在引擎内归一化为 1.7 m）。资产空间地速 V = 4.2 / 1.7 = 2.4706 单位/s。据此锁定：单步步长 0.828 资产单位 = 1.41 游戏米（指导区间 1.26–1.51 内），步态周期 0.667 s（指导区间 0.62–0.72 内），新 run 为单周期 16 帧 @24fps 循环（第 16 帧 = 第 0 帧）。

构造：Hip 水平位置钉死在静止位（只保留源片段折叠平均的纵向 bob）；非腿部骨骼取源 run 两个步态周期折叠平均后重采样（相位对齐新接触中心）；双腿由构造的踝目标做两骨 IK（极点取源膝盖随 Hip 平移），脚掌世界朝向与脚趾基底取源片段。着地相按构造恒速：每脚整数 4 帧着地，脚掌相对地面速度恒等于 V；摆动相用源片段的摆动进度曲线回程，离地瞬间带 0.02 踵抬升（消除 IK 过伸，IK 钳制 0 次）。

实测（在导出的最终 GLB 上复测，非 blend 内自测）：

- 着地相脚速（游戏单位）：左脚均值 **4.206 m/s**，右脚均值 **4.202 m/s**（规格 4.2 ± 0.2 ✓）；逐段范围 3.88–4.47 m/s。
- 着地滑移量：每段着地相脚掌水平滑移 ≤ **0.01 mm**（构造恒速，残差为导出重采样误差）。
- Hip 水平漂移：≈ 5×10⁻⁸ m（≈0）。
- 手/前臂–大腿间距（全 17 帧，探针定义同 P0 诊断：手+手指+前臂主导顶点 vs 同侧大腿主导顶点）：最小值 左 **6.37 cm** / 右 **5.28 cm**，**0 帧低于 2 cm**。逐帧 (cm，左/右)：f0 8.28/5.28、f1 6.68/7.79、f2 7.77/10.40、f3 9.86/11.26、f4 11.59/12.45、f5 12.43/11.86、f6 10.43/11.17、f7 7.10/9.70、f8 6.37/9.21、f9 9.22/6.90、f10 11.20/6.26、f11 12.11/6.44、f12 13.52/8.04、f13 13.58/9.03、f14 12.47/7.71、f15 10.34/5.89、f16 = f0。
- 为达成间距，run 的 Upperarm 带了窗口化摆动平面偏移（过腿相位外展 + 变号俯仰，参数由求值网格上的数值梯度扫描定，见施工脚本 `rebuild_run.py` 与 `dbg_sweep.py`）；渲染抽查（f0/f2/f4/f8/f12）手臂摆动自然、无外撇畸形。

## 3. attack1 在 S2 上落地

随迁移完成：时长 0.875 s = 22 帧 @24fps，与第 3 包规格一致（接触帧 6–7、可取消帧 10 由代码侧帧数据驱动，片段本身完全原地、Hip 恒定，与 S1 版同规格）。引擎内截帧验证：在 `state == "attack"` 且 `state_t == 6`（CONTACT_FRAME）时刻截得接触帧（`captures_s2/attack1_contact.png`）。已知代码侧偏差（第 3 包记录，非本包改动）：`player3d.gd` 以速度 5.0、从 1.0 s 处播放 attack1，本包未动。

## 4. 换装集成（代码改动全清单）

- `scripts/play3d.gd`：`HERO_MODEL` 由 `feisun_s1.glb` 改为 `feisun_s2.glb`（S1 文件保留作 fallback）。
- **`scripts/player3d.gd` 第 4 行（显著披露，全包唯一战斗代码改动）**：`RUN_CLIP_SPEED` 由 `2.26` 改为 `4.2`，同行注释同步更新。第 239 行播放公式 `MOVE_SPEED / RUN_CLIP_SPEED` 未动，播放倍率由 1.86 恢复为 **1.0**——该常量本就是第 1 轮为等 A 路线片段打的临时补丁。其余战斗代码与帧数据一字未动。
- `tools/verify_spring_bone.gd`：探针模型路径改指 `feisun_s2.glb`（工具文件）。
- 新增 `tools/probe_s2_spring.gd`：弹簧骨物理验收探针（见 §6）。

## 5. 权重修复（偏差项 — 4a 遗留缺陷，阻塞本包验收，故就地修复并披露）

间距验收初期读数异常（前臂–大腿最小 0.2 cm），排查结论分两层：

1. **我的 QA 脚本先有 bug**：杠杆扫描把探针骨切到 XYZ 旋转模式后未还原，后续间距测量里手臂四元数轨道被忽略、手臂冻在静止姿势——第一批间距读数无效，已修复脚本（保存/还原 rotation_mode）并全部重测。
2. **4a 权重真缺陷**：腰侧躯干表面有一片顶点被距离衰减重绘误涂为前臂主导（静止位 |x|≈0.07、z≈0.57–0.59 处，前臂权重最高 0.77）。这些顶点在 run 中被手臂摆动拖拽（第 9 帧位移达约 7.7 cm，腰侧皮肤被拉向大腿），且使间距探针读到假的近距离。4a 的三验未覆盖此类（普查按主导组归区、杠杆扫描未探躯干顶点）。

修复：把距前臂骨段 >4.5 cm 的顶点上的 L/R_Forearm 权重清零并归一化其余权重（共 2842 个顶点；无剩余权重者按最近躯干骨段赋值）。修复前施工文件备份在 `~/workspace/feisun_s2_work/4b/s2_migrated.blend.bak_pre_weight_repair`。修复后复验：权重普查跨区项全 0、>4 影响 0、微权重 0、和≠1 为 0；杠杆扫描跨区最大位移 **0.000 mm**（迁移未污染权重，规格 <1 mm ✓）；间距达 §2 数值。

## 6. 弹簧骨验收

资产探针（`tools/verify_spring_bone.gd`，指向 S2 后）原文：

```
SPRINGBONE ENGINE SpringBoneSimulator3D=true
SPRINGBONE BONES=91 CONFIGURED_CHAINS=7
SPRINGBONE MISSING_CHAIN_BONES=[]
SPRINGBONE PASS: configured native SpringBoneSimulator3D; visual trajectory/penetration suite still requires final chain asset
```

由 S1 时代的 BLOCKED 变 PASS，7 条链（头发 3 + 腰布 4）全部配置、无缺失骨。

物理摆动（引擎内实测，`tools/probe_s2_spring.gd`，Xvfb+opengl3，play3d 场景 --god）：马尾链骨在迁移片段中无轨道（S1 无此链），其运动全部来自 SpringBoneSimulator3D。采样骨相对 Head 骨世界偏移、与静止基线的最大偏差：

- 奔跑 2.5 s：Ponytail_03 **2.10 cm**、Ponytail_05 **2.90 cm**、PonytailTip **3.31 cm**、HairMid **2.50 cm**。
- 急停后 1 s（过冲/衰减）：PonytailTip **1.71 cm**、HairMid **1.76 cm**、Ponytail_05 **1.35 cm**、Ponytail_03 **0.84 cm**。

截帧：`captures_s2/spring_run_mid.png`（run 中段）、`captures_s2/spring_stop_overshoot.png`（急停后 0.15 s）、`captures_s2/attack1_contact.png`（attack1 接触帧）；副本存 `~/workspace/feisun_s2_work/4b/captures/`。注：游戏镜头固定 16 m，截帧中人物偏小，近景姿态以 Blender 渲染为准。

## 7. 引擎验收（Godot 4.7.2，输出原文）

- `--headless --path . --import`：退出码 0，无错误。
- `scenes/combat3d.tscn -- --verify`：`VERIFY PASS`（伤害 12/12/16 未动）。
- `scenes/play3d.tscn -- --demo --god`：

```
PLAY hero model=res://art/models/feisun_s2.glb anims=["attack1", "attack2", "cast", "death", "dive", "hit", "hit2", "idle", "jump", "jump_down", "relax", "run", "walk"]
PLAY VICTORY time=44.2999999999988
```

时长与 44.30 s 基线一致（连续两次复跑均为 44.30；施工后首次运行曾出现一次 45.77 s，其后复跑回归 44.30，如实记录）。

## 8. 偏差项汇总

1. §5 权重修复超出 4b 严格范围（4a 缺陷），因其直接阻塞本包间距验收而就地修复，已全量复验并保留修复前备份。
2. PLAY VICTORY 首次运行 45.77 s 离群一次，复跑两次均 44.30 s，与基线一致。
3. 引擎截帧受固定镜头距离限制，人物在帧内偏小；姿态近景验收以 Blender Cycles 渲染为准（图存 4b 工作区 renders/）。
4. 施工中间文件 `migrate_stats.json` 的片段键名带 `.001` 后缀（仅 JSON 记账，GLB 内片段名 exact 无后缀）。
5. run 的手臂摆动平面带窗口化偏移（§2），属 A 路线重做内的姿态修正，非源片段原样；Quinn 实机手感判定仍为准。

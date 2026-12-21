# 腐骨兵真模型报告（Package 2）

日期：2026-12-21 · 执行：Muse（按 Fable 指导 docs/3D_MODEL_AND_FEEL_GUIDE.md 的地面敌人规格）
交付物：`art/models/enemy_grunt.glb`（14,256,316 字节，自包含 GLB，贴图内嵌 bufferView，无外部文件依赖）

## 1. 挂钩与规格对齐（以代码为准）

- `scripts/enemy3d.gd` 的 `GRUNT_MODELS` 第一候选即 `res://art/models/enemy_grunt.glb`，本次按此名交付。
- 代码 `_setup_asset_model()` 按包围盒把模型归一化到身高 1.7m 并贴地居中；源模型高 1.0（Tripo 归一化），缩放无畸变。
- 代码期望片段名：`idle / walk / attack（fallback atk）/ hit（hurt 状态）/ death（fallback down）`，全部按主名交付，另附别名 `hurt`、`down`。
- 规格（指导 §3.5）：60k–100k 可变形三角面 → 实测 **78,999 面**（Body 74,000 + Sword 4,999）；贴图 2K（由 4K 缩至 2048）；碰撞胶囊仍在代码侧，未动。

## 2. 源母版普查（Stage A）

- 源：`~/workspace/tripo_h35_test/h35_skeleton.glb`（Tripo H3.5 纯文字生成）。
- 普查结果：**单一网格对象，无杂散物体**（无 Icosphere 类混入）；2,569,705 顶点 / 4,967,450 面；单材质，UVMap 完整，4K basecolor/normal/RM 三贴图。
- 朝向 −Y（Blender），T-pose，右手（−X 侧）持剑，剑尖垂至脚边。
- 剑分离：按 loose-part 分类（部件中心贴近剑脊线、薄、位于持剑侧）分离出 **57 个部件 / 217,090 顶点**（含缠握把的手指块，渲染核验剑身/十字护手/骷髅剑首完整，身体无缺损）。
- 减面：Decimate-Collapse 保原 UV——Body → 74,000 面，Sword → 4,999 面，合计 78,999 面。贴图 4096 → 2048。

## 3. 骨骼（Stage B，共 27 骨）

按指导 §3.7 核心骨表命名（Blender 米制、Z-up、面向 −Y、脚底为原点）：

- 链：root（非 deform）→ pelvis → spine_01 → spine_02 → chest → neck → head；socket_head、socket_back（非 deform）。
- 双侧：clavicle → upper_arm → forearm → hand；thigh → shin → foot → toe；socket_weapon.L（非 deform）、**socket_weapon.R（deform，专带剑）**。
- 关节位置由源网格切片统计实测（踝 z≈0.075、膝 z≈0.31、髋 z≈0.52、肩 z≈0.815、肘 x≈±0.30、腕 x≈±0.415）。
- 静止姿势为 T-pose（与源网格一致；动画全部在本骨骼上原创，无重定向错位）。此点与指导的 A-pose 通用建议不同，属有意偏差，见第 8 节。

## 4. 权重（距离衰减重涂 + 硬规则）

方法：每顶点取最近 4 个骨段，w = 1/(d² + 1e-4)，先归一化再套硬规则（顺序执行）：

1. 主导组互斥：手臂主导顶点腿部权重清零，反之亦然；
2. 中线规则：腿部主导且左右拉力近平衡（比值 > 0.5）的顶点（裆布等）整体归 pelvis；
3. 侧纯度：肢体主导顶点只保留同侧肢体权重；
4. 双腿防张开规则：同时带左右腿权重的顶点按平衡度归 pelvis 或主导大腿（修裆下织物被双腿撕开）；
5. **裙甲软化规则**：z ∈ [0.14, 0.58] 且距最近腿骨段 > 0.078 的悬垂裙甲/布片顶点（实测 9,144 个），70% 腿部权重移交 pelvis——见第 6 节缺陷记录；
6. 微权重清理：< 0.01 清零并再归一化（迭代 4 次）。
- 剑：100% socket_weapon.R。

## 5. 验收三件套（Fable 定版标准）

原始 CSV 在 `~/workspace/grunt_work/qa/`（weight_audit.csv / lever_scan.csv / clearance.csv）。**未随仓库提交**：Godot 编辑器会把项目内 .csv 当翻译文件导入，本机实测触发导入进程崩溃（double free），属工程隐患，故 CSV 留在工作目录，关键数字抄录于下；渲染验收图在仓库 `qa/enemy_grunt/renders/`。

### ① 权重普查 — 全过
| 项 | 结果 | 门线 |
|---|---|---|
| 顶点数（Body） | 60,443 | — |
| 最大影响骨数 | 4 | ≤ 4 |
| 权重和偏离 1±0.01 的顶点 | 0 | 0 |
| 微权重（<0.01）残留 | 0 | 0 |
| 手臂主导顶点带腿权重 | 0.0 | 0 |
| 腿主导顶点带手臂权重 | 0.0 | 0 |
| 左右混合（各指标） | 0.0 | 0 |

### ② 杠杆扫描 — 硬指标全过
逐骨旋转 0.6 rad（本地 X/Z 双轴），测跨区域探针位移：
- **手臂 ↔ 腿 跨区位移最大值 = 0.0 mm**（门线 < 1mm），≥1mm 的行数 = 0；
- 其余非相邻肢体对（臂↔臂、腿↔腿、腿→头）均为 0.0mm；
- 非零项只剩骨骼层级内的正常带动：躯干骨带动全体（pelvis 旋转约 300mm 量级，属刚性跟随非串扰）、肩/髋接缝混合（臂→躯干 ≤38mm、腿→躯干 ≤30mm）、颈肩接缝 8.8–27.2mm——均为相邻区域蒙皮混合，非跨区串扰，压力姿势渲染下无撕裂（见 ③）。

### ③ 全动画渲染验收 + 压力姿势 + 间距
- 全部片段逐帧渲染审看（Cycles CPU）：idle/walk/attack/hit/death 的关键帧 + 静止正/侧/背 360° + 头骨特写（牙/鼻腔/青色眼窝完好）+ 双手特写（持剑手缠握把、指节可辨）；
- 压力姿势 7 项：双臂上举、抱胸、举刀、深蹲（正+侧）、大跨步、扭腰 60°——无肩塌、无接缝撕裂、无明显穿插；
- 手↔大腿最小间距（逐帧测，qa/clearance.csv）：idle **2.24cm**、attack **2.15cm**、hit **2.67cm**（均 ≥ 2cm 门线）；walk 最小 **1.41cm**（f6 右手过腿瞬间，无接触）；death 最小 **0.05cm**（f4 右手在倒地过程中擦过腿侧，全程无负间距=无穿透）——后两项如实记录，见第 8 节。

## 6. 施工中发现并修复的缺陷（裙甲张开）

- 现象：walk 双腿分开帧（f0 侧面），腰裙（fauld+裆布）张成一张刚性大扇面。
- 定位：先证伪了「双腿权重撕布」（抽查顶点权重为干净单侧）；隔离渲染证实扇面是 **z 0.14–0.36 的长悬垂裙片**——它们贴腿悬挂、按距离被涂上腿骨权重，腿一动就整片刚性跟转。
- 修复：新增裙甲软化规则（第 4 节第 5 条），悬垂片改以 pelvis 为主导（悬挂姿态由骨盆决定，符合真实裙甲的垂挂行为）；同时 walk 摆幅 0.62 → 0.47 rad、周期 16f → 12f。
- 复验：walk f0 侧面扇面消失，裙片在双腿间自然垂挂；walk 全周期脚底最低点 z ∈ [−0.0036, +0.0012] m（贴地误差 ≤ 4mm）；步速核算：步长 2×0.445×sin(0.47) ≈ 0.403m，0.5s 一周期两步 → **1.61 m/s vs 代码 1.6 m/s（差 ≈ 1%）**。

## 7. 动画片段（Blender 手工著述，24fps，全部原地，位移由代码控制）

| 片段 | 帧 | 时长 | 内容 |
|---|---|---|---|
| idle | 48f 循环 | 2.00s | 呼吸（spine_02/chest）、头部微摆、持剑警戒姿 |
| walk | 12f 循环 | 0.50s | 步幅匹配代码移速 1.6 m/s（差 ≈1%），手臂与同侧腿反相摆动 |
| attack | 20f | 0.79s | 横向低扫：f4 蓄势 → f8 峰 → **f10 挥砍命中位**（剑尖经数值网格搜索定姿，扫过身前低位）→ f13 过冲 → f19 回位 |
| hit | 10f | 0.375s | 受击后仰（脊柱反弓+头后甩+骨盆后推），回位守势 |
| death | 24f | 0.96s | 膝弯 → 后仰倒地 → 平躺（f23 全身最低点 z = +0.0013，无沉地） |
| hurt / down | — | — | hit / death 的别名副本（指导命名） |

每片段 19 条骨骼轨道，全身关键帧，无片段间姿势泄漏（统一由 BASE 警戒姿出发）。

## 8. 已知偏差与未完成项（如实列）

1. **静止姿势为 T-pose**，非指导通用建议的 A-pose 30–45°：源网格即 T-pose，动画全部在本骨骼原创，无重定向问题；仅为记录性偏差。
2. **walk 手↔腿最小间距 1.41cm**，低于指导 2cm 线：源雕塑的双手本就垂在腿侧（静止即贴腿），过腿瞬间 1.41cm 为几何下限，全程无接触、无穿透。再外推手臂会成罗圈姿态，故保留并记录。
3. **death f4–f8 右手擦腿 0.05–0.47cm**：倒地过程中手自然擦过腿侧，无穿透（最小间距 > 0），保留。
4. **杠杆扫描的相邻接缝项**（颈肩 8.8–27.2mm、肩/髋接缝 ≤38mm）：极端单骨 0.6 rad 旋转下的相邻区域混合位移，非跨区串扰（硬指标手臂↔腿 = 0.0mm）；压力姿势渲染无可见撕裂。
5. **attack 视觉命中帧 f10（0.42s）略晚于代码伤害帧**（WINDUP 21f@60Hz = 0.35s）：伤害判定由代码帧数据决定，片段仅为视觉呈现；0.07s 的视觉滞后在实机中为剑扫过后伤害生效的观感，未改代码（红线）。
6. 未做：腐骨兵以外的地面敌人（铁甲屠夫/影弓手/灰烛司祭）仍为盒子代理；本包只交付腐骨兵。实机手感（动画观感）待 Quinn 在 Mac 上试玩判定，机器人截图不代替。

## 9. 引擎验收（Godot 4.7.2，真跑原文）

导入（最终仓库状态）：
```
$ godot --headless --path . --import   → exit=0，error 行数 0
```

模型结构（tools/inspect_model.gd）：
```
SKELETON Skeleton3D bones=27
ANIMPLAYER AnimationPlayer clips=["attack", "death", "down", "hit", "hurt", "idle", "walk"]
CLIP attack len=0.79  CLIP death len=0.96  CLIP hit len=0.375  CLIP idle len=2.0  CLIP walk len=0.5（各 19 轨）
```

战斗回归（未碰任何帧数据/战斗代码）：
```
VERIFY light 3 stun=12 break=0
VERIFY light 4 stun=12 break=80
VERIFY death HP=0 state=down
VERIFY PASS
```

真模型专项验收（新增 tools/verify_grunt.gd，仿 verify_jinyi.gd）：
```
ok   腐骨兵走地面分支
ok   模型路径指向 art/models/enemy_grunt.glb（实测 res://art/models/enemy_grunt.glb）
ok   真模型自带 AnimationPlayer
ok   5 段地面动画齐全（实测 ["attack", "death", "down", "hit", "hurt", "idle", "walk"]）
ok   模型带 Skeleton3D（bones=27）
ok   远距离接近目标（状态 walk）
ok   向目标靠近（8.62 → 7.55）
ok   近身进入 atk 或已命中（玩家 HP=92，状态=walk）  ← 敌人伤害 8 与帧数据一致
ok   受击进入 hurt 状态（实测 hurt）
ok   致命伤后进入 down/死亡（实测 down）
ok   死亡约 1s 后被回收（DEATH_FRAMES=60）
GRUNT PASS
```

整局演示（与换模型前基线 44.30s 完全一致）：
```
PLAY hero model=res://art/models/feisun_s1.glb anims=[…12 clips]
PLAY wave 1 start count=3 / cleared
PLAY wave 2 start count=4 / cleared
PLAY wave 3 start count=5 / cleared
PLAY VICTORY time=44.2999999999988
```

截帧验收：Xvfb :99 + `--rendering-driver opengl3` 跑 `--demo --god --capture`，play_2.png（存 qa/enemy_grunt/renders/ingame_play_capture.png）可见两名腐骨兵真模型在场内与主角交战（带剑、贴图、阴影正常，红血条在头顶），非盒子回退。

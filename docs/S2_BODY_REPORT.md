# S2 素体报告（第 4 包 · 4a：素体 + 骨骼 + 权重）

交付：`art/models/feisun_s2.glb`（新文件，15,611,348 B）。`feisun_s1.glb` 未动（提交前后 md5 一致）。本包不换装、不迁移动画、不改 `player3d.gd` 与任何战斗代码/帧数据。

## 规格对齐

| 项 | 规格（docs/3D_MODEL_AND_FEEL_GUIDE.md §3.2/3.3） | 实际 |
|---|---|---|
| 可变形三角面 | 80k–150k | **135,000**（源 4,818,842 → 减面，UV 保留） |
| 顶点 | — | 99,994 |
| 贴图 | 4K | 4096² basecolor / normal / RM（源贴图直用） |
| 骨骼 | 核心骨与 S1 对齐 + 发链/腰布链按 spring_bone_runtime.gd 探测名 + Root | **91 骨**，见下 |
| 顶点组 | — | 67（24 骨按设计不带权重：Root、4 socket、12 腰布链骨、FacialBone、NeckTwist01/02、UpperarmTwist×4） |

源母版普查：`h35_feisun_body.glb` 单网格对象、无杂散物体、510 个松散件（减面后连通分量 633）。

## 骨骼（91 骨）

- 核心骨名与 S1 **逐字一致**（为 4b 片段迁移留路）：Root → Hip → Pelvis；Waist（父 Hip）→ Spine01 → Spine02 → NeckTwist01 → NeckTwist02 → Head → FacialBone；双侧 Clavicle → Upperarm → Forearm → Hand + 每侧 15 指骨（Pinky/Ring/Mid/Index/Thumb 1–3）；双侧 Thigh → Calf → Foot → ToeBase。
- 关节位置由 S1 骨骼移植，变换 `(x,y,z)_s2 = (y_s1, −x_s1 + 0.0084, z_s1)`（S1 朝 +X、S2 朝 −Y、L = +X），并按 S2 本体切片测量复核（腕/踝/趾地标误差 ≤ ~1cm）。
- 发链（命名与 `spring_bone_runtime.gd` 探测逐字一致）：HairRoot → HairMid → HairTip（头顶链）；Hair_01 → … → Hair_05（前额中线刘海链）；PonytailRoot → Ponytail_01..05 → PonytailTip（沿马尾实测质心著骨）。
- 腰布链（素体无布料顶点，骨先就位供探测与 4b 换装）：WaistClothL/R_01..03、WaistL/R_01..03，父 Pelvis。
- Socket（非变形）：socket_weapon.R（父 R_Hand）、socket_weapon.L（父 L_Hand）、socket_back（父 Spine02）、socket_head（父 Head）。
- 与 S1 的有意差异：① S1 的 BoneRoot 改名 **Root**（运行时与指南要求）；② S1 的 Pelvis 骨朝一侧髋突出（Tripo 怪癖），S2 改为居中下指（head (0, −0.028, 0.552) → tail (0, −0.030, 0.505)），名与层级不变；③ S1 只有右侧 UpperarmTwist01/02，S2 双侧镜像补齐（twist 骨不参与权重候选，见下）。
- 朝向/尺度沿 S1 惯例：朝 −Y、Z-up、脚底 z=0、全高 1.0 归一化单位；游戏内缩放由 4b 处理。

## 权重方法

距离衰减重涂（第 2 包路线）+ 本包针对英雄骨骼的增补：

1. **主体**：4 最近骨段，w = 1/(d²+ε)；候选排除 Root/面部/NeckTwist/UpperarmTwist。**手指骨距离上限 0.035、Hand 上限 0.045**——源 A 姿双手贴大腿，15 根短指骨段曾以距离优势绑架大腿前表面顶点（实测顶点权重 {Pelvis 0.35, R_Pinky1 0.33, R_Pinky2 0.31}、无大腿权重），上限后消除。
2. **分类**：逐顶点底色用 PIL 在 sRGB 空间采样 4096² 导出贴图（Blender `image.pixels` 是线性空间，阈值不可用——此坑已在过程记录中定案）；连通分量级分类（分量内 hair/red 占比 ≥40% 为发）：马尾 34,461 顶点 / 蝴蝶结 2,434 / 前发 19,877。马尾另加**走廊规则**：质心距马尾折线 <0.055 的发类分量一律归马尾（红丝带条挂在 y≈0.015 边界上、曾漏分类被 R_Upperarm 绑架，走廊规则修复）。
3. **发部**：马尾顶点只落 Ponytail 链、按沿链距离分布；蝴蝶结落 {PonytailRoot, Ponytail_01}；前发中线（|x|<0.035）落 Hair 链 + Head，且按高度衰减（z 0.88→0.78 渐入 Head 0.75）防侧分刘海在仰头时甩成鳍片；侧分刘海只落 {Head, Spine02}。
4. **硬规则**（第 2 包思路）：R1 手/腿组互斥（小组清零）；R2 肢体侧纯度（双腿均衡 → 归 Pelvis）；R4 臂主导顶点清 Pelvis；R5 腿主导清 Waist/Spine01/Spine02；R6 Head 主导清臂/腿/Pelvis。
5. **服装/折痕软化**：dark 类（比基尼）跨髋顶点腿权重 75% 移 Pelvis；髋折痕带（z 0.43–0.55、前面）任意类腿权重 50% 移 Pelvis。
6. **壳层协调**（本包新增，针对碎壳源）：空间协调（8mm 邻域 45/55 混合、发/体两宇宙隔离、手腿冲突邻居跳过）+ 颈区（z 0.70–0.88）追加 3 轮平滑 + 网格图拉普拉斯 4 轮。源网格是数百张重合壳层（皮/发/衣片），逐壳赋权不一致会在骨旋转时碎成硬片，此步使相邻壳层权重场连续。
7. **指骨所有权保证**：每根指骨从同手已带指权重顶点中取最近 20 个、移交其指权重总量的 50%（R_Ring3/L_Ring3 曾在 1/d² 竞争中全军覆没、零顶点）。
8. 微权重清理（<0.01 清零、上限 4 影响、归一化，迭代至稳定）。

## 三验（Fable 定版标准）

**① 权重普查**（qa/stageD，终版）：

| 检查 | 结果 |
|---|---|
| L/R 臂探针 × 同侧/对侧腿权重 max | **0 / 0** |
| L/R 大腿 × 同侧/对侧臂权重 max | **0 / 0** |
| >4 影响顶点 / 微权重 / 和≠1 / 无权重顶点 | 0 / 0 / 0 / 0 |
| 左右肢体同 >0.1 顶点 | 0 |

**② 杠杆扫描**（67 根带权骨 × X/Z 轴 0.6 rad，探针按主导区域）：跨区域（非层级）位移 ≥0.5mm 的骨-探针对 = **0**；硬门 手→腿 = **0.00 mm**、腿→手 = **0.00 mm**（线 <1mm）。

**③ 姿势渲染验收**（Cycles CPU，13 张 + 脸/双手特写，存 `qa/feisun_s2/renders/`）：静止正/侧/背、脸部特写、双手特写、双臂上举、抱臂、大步、扭腰、仰头、深蹲正/侧逐帧查过。验收中发现并修复的缺陷：指骨绑架大腿（距离上限）、并查集实现 bug 污染分量分类致发锁双壳撕裂（770 个伪分量 vs 真实 633；已改为 union 时 find 并留注释）、侧分刘海鳍片（高度衰减）、颈肩壳层碎片（壳层协调）、红丝带被上臂绑架（走廊规则）、深蹲裆部尖刺（折痕软化）、Ring3 零顶点（所有权保证）。

身份对照：脸、银白单马尾、黑蝴蝶结、红丝带、蓝眼与母版渲染逐项对照，减面后无走样；双手五指分离完好。

附加量化（仰头姿势邻居应变扫描）：>6mm 应变顶点 3,251（绝大多数在发内子件边界，渲染不可见）；最大值 49.1mm 位于 1 个孤立单顶点分量（源碎片，渲染不可见）。

## 引擎侧验证（仅可载入级）

- `godot --headless --path . --import`：exit 0，error 行 0。
- 探针 `tools/probe_s2.gd`：**S2PROBE PASS**——可实例化、骨数 91、Root 存在、18 个核心骨全在；`spring_bone_runtime.setup()` 实际配置链数 = **7**。

骨链对照表（探针逐项核对存在性 + 父子链序）：

| 运行时探测链 | S2 骨链 | 结果 |
|---|---|---|
| HairRoot→HairTip | HairRoot → HairMid → HairTip | OK |
| Hair_01→Hair_05 | Hair_01 → Hair_02 → Hair_03 → Hair_04 → Hair_05 | OK |
| PonytailRoot→PonytailTip | PonytailRoot → Ponytail_01..05 → PonytailTip | OK |
| WaistClothL_01→WaistClothL_03 | WaistClothL_01 → _02 → _03 | OK |
| WaistClothR_01→WaistClothR_03 | WaistClothR_01 → _02 → _03 | OK |
| WaistL_01→WaistL_03 | WaistL_01 → _02 → _03 | OK |
| WaistR_01→WaistR_03 | WaistR_01 → _02 → _03 | OK |

## 偏差与已知项

- **静止姿势手贴大腿**：静止时手-大腿最小间距 L 0.17cm / R 0.16cm，是源雕刻姿势本身的几何接触，非权重拖拽（杠杆扫描 0.00mm 为证）。与第 2 包 walk 1.41cm 项同性质，如实记录。
- **深蹲时比基尼前面板仍有拉伸**（下缘波浪）：源服装几何在深屈下的固有拉伸，无撕裂无尖刺；正式服装在 4b 换装，不在本包处理范围。
- **腰布链无顶点**：素体无布料，12 根腰布链骨仅供运行时探测与 4b 换装赋权。
- **骨 roll 未复刻 S1**：关节位置/方向按移植变换对齐，roll 未逐骨比对；4b 重定向请用全局空间换算，不要假设 roll 一致。
- 本包无动画（设计如此）；弹簧骨运行时本包只做探测级验证，未做物理模拟验收（随 4b 动画一起验）。

## 给 4b 的注意事项

1. 片段迁移按骨名映射：核心骨与 S1 同名；注意 Root（原 BoneRoot）与居中后的 Pelvis 两处差异。
2. 换装网格赋权时：腰布链骨已就位（父 Pelvis），裙布顶点按链距离分布；注意本包的壳层协调教训——服装壳与身体壳重合处权重场要连续。
3. 弹簧骨：7 条链探测全通；马尾顶点已沿链分布，可直接开 SpringBoneSimulator3D 验摆动（本包 QA 姿势中的马尾弯曲为手工 pose，非物理结果）。
4. 身高归一化 1.0、朝 −Y：接入 player3d 时按 S1 的现有缩放/朝向处理对齐。

## 过程文件

- 工作区：`~/workspace/feisun_s2_work/`（scripts/ 全流水线、qa/ 日志与 lever_scan_s2.csv、renders*/ 各轮验收图）。
- 仓库内验收图：`qa/feisun_s2/renders/`（终版 16 张）。
- 构建脚本：`scripts/stageA_decimate.py`（减面）、`stageC_build.py`（著骨+赋权）、`stageD_qa.py`（普查+杠杆）、`stageE_render.py`（渲染验收）、`stageF_export.py`（导出）。

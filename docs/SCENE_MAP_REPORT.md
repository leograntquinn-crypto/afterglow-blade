# 雪原场景地图重做报告（2026-12-22）

Quinn 判定：现场景不好看、场景地图没做。本包在隔离 worktree
`afterglow-scene-map-wt`（分支 `scene-map`，基于 godot HEAD d275c81，
Quinn 12:22 批准隔离施工）重做第一关地图：地图设计 + 地形 + 地面材质 +
光照氛围 + 道具重排。Tripo 道具母版已生成但 Quinn 下令暂不导出，本包
不依赖新模型，道具类别/数量不变、位置与 Tripo 清单一一对应，导出后
可直接替换。未动 godot 主分支（战斗包并行施工，合并由主控做）。

## 旧地图的问题（诊断）

旧布局路线之字形横穿 220m 核心区：出生 (0,100) → mob1 (-52,48) →
mob2 (50,30) → Boss (0,-84)，三段直线 73 / 104 / 124m。这就是雪原
接线后 demo 通关 96.35s（灰盒 44.30s）的主因：大半时间在赶路。
冻溪在南侧横切但与路线无关，读不出是溪；地面泥土/岩石压过雪层；
背景纯色；道具接地生硬。

## 新地图设计（`tools/gen_scene_map_layout.py` → `data/field_v5_layout.json`）

一条可读的 S 形北上路线，地标串联、光源引导、收窄放宽：

```
出生台地 (0,84) r10 ─ 入口鸟居 (-4,74) + 篝火
  → 雪原营地 mob1 (-27,40) r14
  → 冻溪堤道 (0,14) 过溪（冰面 + 冰凌 + 雾团）
  → 冻溪营地 mob2 (21,0) r13（北岸）
  → 祭坛台地 shrine (-15,-32) r15（篝火 + 石灯笼，休整地标）
  → Boss 门鸟居 (-3,-50) + 石灯笼
  → 祭坛 Boss 场 (2,-66) r21（围边竞技场，雪峰远景在后）
侧翼预留：mob3 (-45,-16) r14、elite (38,-38) r15（未来波次/精英）
```

- 三段直线 **52 / 62 / 69m**（旧 73/104/124m）；主路折线 203m。
  激活半径 26m（play3d 不变）下，死赶路约 6.1 / 8.7 / 10.2s 每段。
- 战斗空地尺度不变（半径按规格 C1），区内高差 ≤0.19m、坡度 ≤5°
  （生成器校验，见下）。
- 视线引导：两座鸟居门框住路线节点，4 盏暖光（2 篝火 + 2 灯笼，
  play3d 读 layout 同步）依次出现在出生/神社/Boss 门，冻溪冰面
  横切路线作中段地标，Boss 场围边 + 远山环收口。
- 俯视地图图：`captures_scene_map/map_topdown.png`（地形晕渲 +
  splat 着色 + 路线/分区/地标标注，`tools/render_scene_map.py` 生成），
  供 Quinn 判图。

## 地形重做（`tools/gen_field_v5.py` 升级后重生成高度图/splat）

- 冻溪：平底冰床（深 1.5m）+ 两岸堤岸隆起（+0.38m）+ 主路过溪处
  堤道（雕刻在路径上淡出，过溪是走冰面不是下沟）；溪雕刻/堤岸在
  战斗区圆盘内淡出，保证 mob2 北岸圆盘坡度合规。
- 地标地貌：神社台地抬高 +0.85m、Boss 场围边环（r≈25.5m、高约
  1.5m、南侧入口留缺口）、出生台地 +0.35m——三处读得出是"地方"。
- 主路：平滑 + 0.07m 踩实凹槽，路线在剪影上可读。
- 山脚环：104m 起陡升 + ridged 噪声岩棱，剪影是峭壁不是沙丘；
  核心区高差 5.25m（规格 ≤6m）。
- EXR 改为手写无压缩 scanline 写出器（本机无 OpenEXR），Godot
  tinyexr 正常读取（FIELDV5 + height_at 探针验证）；高度图 9.47MB。
- 4px/m 采样对齐（场景集成包修复）未回退，地形网格/碰撞/
  `height_at()`/layout 四者一致。

生成器校验输出（原文节选）：

```
  PASS core relief <= 6m : 5.25 m
  PASS zone mob1 relief <= 0.8m : 0.17 m
  PASS zone mob2 slope <= 12deg : 4.2 deg
  PASS zone boss relief <= 0.8m : 0.19 m
  PASS foothill ring within 18-35m : min 21.4 max 35.0
  PASS main path >= 180m : 203 m
  splat dominant rock(G): 20.4% of map
  splat dominant dirt(B): 3.4% of map
  splat R (snow bias): mean 0.75; on path 0.48; in creek 0.16
```

## 地面材质（`shaders/terrain_v5.gdshader` 按规格 C2/C3 补齐）

此前缺失、本包补上：层间**高度混合**（过渡宽 0.08，禁线性插值）、
陡坡（>35°）岩石**三平面映射**、四层法线/粗糙度按权重真混合
（此前只绑岩石法线 + 雪粗糙度）、40m 宏观明暗噪声杀平铺重复、
雪面微闪、雪 albedo 压到冷色 0.72–0.82。
**冻溪冰面**：splat B 高值区呈 pale-blue 冰 + 两层 ridged 裂纹线 +
气泡噪声 + 低粗糙度（0.16）高镜面，读得出是冻住的溪面。
splat 配比一轮修正：首版截帧泥土/岩石占满画面（雪只剩斑块），
已把岩石圆盘/路径/接地圈强度下调、雪权重上调，雪重新成为主体。

道具接地三件套：splat 接地土圈（每件道具下踩实圈，生成器按类别
半径绘制）+ **雪裙**（`field_v5.gd` 代码生成低矮雪堆盘，58 件，
顶点 alpha 羽化、共享网格）+ 原有 sink 下沉。道具不再悬浮/硬接缝。

## 光照氛围

- 环境：纯色背景 → **程序化夜空**（`env/afterglow_night.tres`，
  `tools/gen_env_v5.gd` 同步；深蓝天顶→冷灰地平线，远山剪影有
  天空可衬）；泛光改 SOFTLIGHT（规格 C6.2，与 FX 包 A4.6 峰值
  封顶口径一致）。注：`glow_hdr_threshold=1.0` 是默认值，
  ResourceSaver 不再序列化该行，运行时值不变。
- 冷月光/暖光/雾参数沿用规格 C4/C6.1（play3d 接线未动）；FogVolume
  8 个、裂纹 Decal 6 个点位改读 layout（`fog_points`/`crack_points`，
  单一数据源）：雾团沿新冻溪线 + 两座鸟居背后 + Boss 场边缘；
  裂纹在六个战斗区。
- **暗角 + 颗粒**（规格 C6.2 此前缺失）：`shaders/vignette_grain.gdshader`
  + CanvasLayer 0（3D 之上、HUD 之下），暗角 0.22、颗粒 0.025。
- 篝火补碰撞圆柱（campfire.glb 无 `-col` 代理，规格 C5 要求；
  此前剩余项关闭）。其余道具 GLB 自带 `-col` 已核（鸟居/残鸟居/
  立石/枯树/灯笼均有；冰凌/碎石按规格无碰撞）。

## 道具重排与 Tripo 替换对应表

类别/数量不变（93 实例、occluder 组 46，探针口径不变），全部按
新地图重摆：立石群作战斗区边缘分割 + 路线弯道标记；枯树核心区
6 棵作路线剪影、18 棵在侧翼/山脚（规格 C5）；冰凌 34 沿新冻溪
两岸、堤道与 mob2 附近加密；残鸟居 4 处路线侧地标。布局生成器
断言：散布道具距主路 ≥3.2m、不进刷怪环、间距下限——不堵路不卡怪。

| 类别 | 现占位模型 | Tripo 母版 | 位置 |
|---|---|---|---|
| torii ×2 | torii.glb | 鸟居（设计图版+文字版） | 入口门 / Boss 门 |
| torii_broken ×4 | torii_broken.glb | 残鸟居 | 路线侧 4 处 |
| stone_lanterns ×2 | stone_lantern.glb | 石灯笼（两版） | Boss 门 / 神社 |
| campfires ×2 | campfire.glb | 篝火 | 出生 / 神社 |
| stone_groups ×14 | stone_group_a/b/c.glb | 立石组 | 区边缘/弯道 |
| dead_trees ×24 | dead_tree_a/b.glb | 枯树（两版） | 核心 6 + 侧翼 18 |
| ice_shards ×34 | ice_shards.glb | 冰凌 | 冻溪两岸 |
| rubble_patches ×10 | rubble_patch.glb | 碎石堆 | 石地/残鸟居旁 |
| altar（未摆） | — | 祭坛（两版） | layout `tripo_pending`：神社台地 / Boss 场北缘 |
| dry_grass（未摆） | — | 枯草丛 | `tripo_pending` 40 簇预留位（东坡+路线侧） |
| snow_peak（未摆） | far_mountains 环 | 雪峰 | `tripo_pending`：正北/西北/东北远景 |
| far_mountains ×1 | far_mountains.glb | （雪峰导出后增强） | 三圈剪影环 |

祭坛/枯草/雪峰无现成模型，未拿别的东西冒充摆位；位置已预留在
layout，导出后按表入场。

## 验收（真跑，Godot 4.7.2，原文）

```
--headless --path . --import：exit 0
FIELDV5 PASS
ASSEMBLY props_total=93 by_category={ "campfires": 2, "dead_trees": 24, "far_mountains": 1, "ice_shards": 34, "rubble_patches": 10, "stone_groups": 14, "stone_lanterns": 2, "torii": 2, "torii_broken": 4 }
ASSEMBLY fog_volumes=8
ASSEMBLY crack_decals=6
ASSEMBLY occluder_group=46
ASSEMBLY torii_0 pos=(-4.0, 0.181705, 74.0) yaw_deg=-145.9
ASSEMBLY snow_skirts=58
ASSEMBLY campfire_0 static_bodies=1
ASSEMBLY PASS
SCENEINT ok fighter grounded at spawn y=0.268 terrain=0.268
SCENEINT ok wave1 dormant before approach
SCENEINT ok wave1 activates on approach
SCENEINT PASS（全 24 项 ok）
VERIFY PASS
GRUNT PASS
SPRINGBONE PASS
```

`scenes/play3d.tscn -- --demo --god`：

```
PLAY wave 1 start count=3 zone=mob1
PLAY wave 1 active zone=mob1
PLAY wave 1 cleared
PLAY wave 2 start count=4 zone=mob2
PLAY wave 2 active zone=mob2
PLAY wave 2 cleared
PLAY wave 3 start count=5 zone=boss
PLAY wave 3 active zone=boss
PLAY VICTORY time=71.6166666666639
```

**通关 96.35s → 71.62s（-24.7s）**，差值全部来自路线缩短；
战斗帧数据未动。剩余赶路仍约 25s/全程，再压缩需缩小战斗区或
加疾跑，待 Quinn 实机判（未自行改冻结数值）。

截帧（Xvfb :99 + opengl3，`tools/capture_scene_map.gd`，标准镜头
45°/16m/FOV38，960×540）：`captures_scene_map/` 共 7 张——
`map_topdown.png`（俯视地图图）、`map_spawn.png`（出生台地+篝火）、
`map_mob1.png`、`map_creek_mob2.png`（冻溪冰面+冰凌）、
`map_route_shrine.png`（路线中段+神社方向）、`map_boss_gate.png`
（Boss 门+灯笼）、`map_boss_field.png`。

## 如实声明（限制与剩余项）

- 本机 llvmpipe 软件渲染（Compatibility/opengl3）：FogVolume 本体
  不可见（引擎报错 `shader type fog not supported in OpenGL
  renderer`）、体积雾/SSAO/辉光打折，地面读感偏平。雾团视觉与
  P1–P7 正式验收留待真实 GPU（Mac Forward+ 实机），截帧只作
  地图/材质/光照证据。
- 现占位道具模型本身的问题未修（非本包范围，Tripo 母版替换时
  一并解决）：鸟居柱/灯笼柱呈无纹理亮白、立石组块面发暗发糊。
- 枯草丛仍未摆（无 alpha 草卡 + Tripo 枯草未导出），位置已预留。
- FogVolume 漂移（规格 C4 按 0.3m/s 平移）仍未做：Godot 无
  FogMaterial 偏移 API 沿用旧结论，未冒充实现。
- 探针同步更新：`probe_scene_integration.gd` 出生/激活坐标改新
  地图；`probe_field_assembly.gd` 新增雪裙 58 + 篝火碰撞断言。

## 红线遵守

冻结帧数据未动（VERIFY PASS）；未改主角/敌人模型与动画；未碰
main 与 2D；未导出 Tripo；无纯色/线性渐变占位贴图（地面为
CC0 PBR 四层 + 高度混合，冰面/雪裙/暗角为着色器构造并在报告
明示）。改动文件：`data/field_v5_layout.json`、
`data/field_v5_height.exr`、`data/splat_v5.png`、
`env/afterglow_night.tres`、`scripts/field_v5.gd`、
`shaders/terrain_v5.gdshader`、`shaders/vignette_grain.gdshader`（新）、
`tools/gen_scene_map_layout.py`（新）、`tools/render_scene_map.py`（新）、
`tools/capture_scene_map.gd`（新）、`tools/gen_field_v5.py`、
`tools/gen_env_v5.gd`、两支探针、截帧 7 张、本文档。
未改 `scripts/play3d.gd`（战斗包并行，避免冲突；分区/暖光/刷怪
全部经 layout 数据生效）。

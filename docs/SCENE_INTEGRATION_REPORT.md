# 雪原场景接进可玩场景报告（2026-12-22）

持续开发队列场景集成包：在 worktree `afterglow-scene-wt`（分支
`scene-integration`，基于 godot HEAD 9991636）施工，与主线并行。
目标：`scenes/play3d.tscn` 不再用灰盒竞技场，战斗发生在 field_v5 雪原里。

## 接线方式

全部接线在 `scripts/play3d.gd`（流程层），战斗代码与帧数据未动：

- **场景**：`_build_field()` 实例化 `scenes/field_v5.tscn`（地形 144 瓦片
  + 高度图碰撞、93 道具、8 FogVolume、6 裂纹 Decal、WeatherRig 飘雪/
  贴地雾/风线、夜环境 `env/afterglow_night.tres`），移除其 PreviewCamera，
  镜头仍用定版 CameraRig3D（45°/16m/FOV38）。
- **光照**（规格 C6.1 / A1.2 / A1.3）：冷月光 DirectionalLight3D
  (0.70,0.78,1.0)、能量 1.0、仰角 35°、PSSM 4 级、阴影距离 70m、
  `light_volumetric_fog_energy=1.0`；2 篝火 + 2 石灯笼暖色 OmniLight
  （点位读 layout，与道具摆位同源），体积雾能量 2.0，篝火带火焰发光体。
- **出生点/刷怪点对齐布局**：出生点 = layout `spawn` 区中心 (0,100)；
  三波（3/4/5 不变）依次刷在 `mob1`（雪原营地）→ `mob2`（冻溪营地）→
  `boss`（Boss 场）战斗区，环形布点半径 min(区半径×0.55, 9m)，y 全部
  `height_at()` 采样贴地。敌人休眠待命（物理关、idle 动画照播），玩家
  距战斗区中心 ≤26m 时整波激活，不跨图追人。HUD 波次行未激活时显示
  「前往<战斗区>（N 米）」引导，激活后显示余敌数。
- **边界**：可活动区 |x|,|z| ≤ 110 四面隐形空气墙（高 24m）+ 玩家
  钳制放宽到 109.25（`player3d.bounds_half` 新增变量，竞技场默认
  29.25 不变，play3d 设 109.25）。山环在视觉上收口。
- **遮挡淡出**：field_v5 已注册的 46 个 occluder 道具按类别给
  `fade_radius`（鸟居 3.4 / 残鸟居 2.6 / 立石 2.0 / 枯树 1.3 /
  石灯笼 0.8），CameraRig3D 标记时读取；淡出走
  `GeometryInstance3D.transparency` 逐实例，不串共享材质。
- **天气跟随**：WeatherRig `set_follow(fighter)`，雪/风/贴地雾跟玩家走；
  顺修 `weather_rig.gd` 贴地雾 y 固定 0 的问题（改跟随焦点 y，地形
  起伏处不再埋进地下）。

## 施工中发现并修复的存量缺陷：地形采样步长差 4 倍

探针首跑玩家在出生点自由落体穿地（y=-17）。定位：高度图 1537px /
384m = **4px/m**，但 `field_v5.gd` 瓦片网格与碰撞按 1px/顶点采样
（`x0 = tx*32`、步长 1），实际只采了高度图西北象限并拉伸 4 倍——
地形网格/碰撞从来没和 `height_at()`/layout 对齐过（出生点瓦片碰撞
高度 17.4–24.9m，真实地形 0.3m）。道具按 `height_at` 摆位，与网格
错位；此前装配探针只核道具点位、截帧只看远景带，未暴露。

修复（`scripts/field_v5.gd`，场景代码）：新增 `HEIGHT_PX_PER_M := 4`，
瓦片原点与顶点/碰撞采样步长乘 4，法线采样同步改 ±4px。修复后地形
网格、碰撞、`height_at()`、layout 四者对齐；冻溪、主干道、战斗区
平整带出现在布局规定的位置。FIELDV5 / ASSEMBLY 探针复跑仍 PASS。

## 验收输出（原文，Godot 4.7.2）

`--headless --path . --import`：exit 0。

新增探针 `tools/probe_scene_integration.gd`（加载 play3d 断言接线）：

```
PLAY wave 1 start count=3 zone=mob1
SCENEINT ok field_v5 instanced into play3d
SCENEINT ok props=93 got=93
SCENEINT ok fog_volumes=8 got=8
SCENEINT ok preview camera removed
SCENEINT ok moonlight present
SCENEINT ok air_walls=4 got=4
SCENEINT ok occluder_group>=46 got=46
SCENEINT ok torii fade_radius>3 got=3.40
SCENEINT ok weather follows fighter
SCENEINT ok fighter grounded at spawn y=0.325 terrain=0.325
SCENEINT ok fighter is_on_floor at spawn
SCENEINT ok fighter bounds widened 109.25
SCENEINT ok wave1 count=3 got=3
SCENEINT ok wave1 dormant before approach
SCENEINT ok enemy grounded at (-47.03952, -0.415761, 53.88929) y=-0.416 terrain=-0.466
SCENEINT ok enemy dormant physics off
SCENEINT ok enemy grounded at (-49.37997, -0.450037, 40.75946) y=-0.450 terrain=-0.500
SCENEINT ok enemy dormant physics off
SCENEINT ok enemy grounded at (-59.58051, -0.409319, 49.35126) y=-0.409 terrain=-0.459
SCENEINT ok enemy dormant physics off
PLAY wave 1 active zone=mob1
SCENEINT ok wave1 activates on approach
SCENEINT ok enemy physics on after activation
SCENEINT ok enemy physics on after activation
SCENEINT ok enemy physics on after activation
SCENEINT PASS
```

回归（全部真跑）：

```
VERIFY PASS
FIELDV5 PASS
ASSEMBLY props_total=93 ... fog_volumes=8 occluder_group=46
ASSEMBLY PASS
GRUNT PASS
SPRINGBONE PASS: configured native SpringBoneSimulator3D; ...
```

`scenes/play3d.tscn -- --demo --god`（headless）：

```
PLAY hero model=res://art/models/feisun_s2.glb anims=["attack1", "attack2", "cast", "death", "dive", "hit", "hit2", "idle", "jump", "jump_down", "relax", "run", "walk"]
PLAY wave 1 start count=3 zone=mob1
PLAY wave 1 active zone=mob1
PLAY wave 1 cleared
PLAY wave 2 start count=4 zone=mob2
PLAY wave 2 active zone=mob2
PLAY wave 2 cleared
PLAY wave 3 start count=5 zone=boss
PLAY wave 3 active zone=boss
PLAY VICTORY time=96.3499999999958
```

通关时间 44.30s → **96.35s**，差值是出生点→mob1→mob2→boss 的
区际行进（自动战斗直线赶路，未被道具/冻溪卡住）。战斗本身帧数据未变。

截帧（Xvfb :99 + opengl3，`tools/capture_scene_integration.gd`，
标准镜头 45°/16m/FOV38）：

```
CAPTURE saved scene_spawn.png size=(960, 540) fighter=(0.0, 0.325144, 100.0)
CAPTURE saved scene_mob1.png size=(960, 540) fighter=(-44.0, -0.44939, 53.0)
CAPTURE saved scene_shrine_boss.png size=(960, 540) fighter=(31.0, 0.181069, -58.0)
```

`captures_scene_integration/` 三张：出生点（主干道+出生鸟居+篝火暖光+
HUD 引导）、mob1 战斗区（腐骨兵激活迎战+贴地雾）、神社区（石灯笼
暖光+鸟居）。地形+道具+角色同框，角色贴地、影子正常。

## 如实声明（渲染限制）

- 本机 llvmpipe 软件渲染走 Compatibility/opengl3：**FogVolume 本体
  不可见**（引擎报错 `shader type fog not supported in OpenGL
  renderer`），体积雾/SSAO/辉光等 Forward+ 效果在本机截帧里都打折，
  地面读感偏平、远山环在标准镜头下被雾吃掉。雾团视觉与 P1–P7
  正式验收留待真实 GPU（Forward+，Mac 实机），本包截帧只作接线证据。
- mob1 截帧前景立石组有一块亮白无纹理感的岩石（stone_group 资产
  存量问题，非本包引入），待资产侧修。

## 未完成 / 剩余项

1. **区际行进偏长**：波次间赶路约 20–25s/段。已用 HUD 距离引导
   缓解；是否加疾跑/缩短区距/改波次区位，待 Quinn 实机判。
2. **枯草丛、FogVolume 漂移**：沿用 5b 包剩余项，未变。
3. **烬翼（--jinyi）**：刷怪点已对齐 mob2 区上空，飞行高度按玩家
   y+3 计算，未单独验收。
4. 敌人休眠时 idle 动画照播、物理关；玩家远程手段不存在，不会被
   休眠敌人白打。此为接线层行为，未改 enemy3d 状态机。

## 红线遵守

帧数据冻结（VERIFY 12/12/16 不变）；未改主角/敌人模型与动画；
波次/HUD/胜负逻辑保留（仅刷怪点位与休眠激活、HUD 文案扩展）；
未碰 main 与 2D。改动文件：`scripts/play3d.gd`（接线）、
`scripts/field_v5.gd`（采样步长修复）、`scripts/player3d.gd`
（bounds_half 变量，默认行为不变）、`scripts/weather_rig.gd`
（雾 y 跟随）、新增探针/截帧工具与截帧、本文档。

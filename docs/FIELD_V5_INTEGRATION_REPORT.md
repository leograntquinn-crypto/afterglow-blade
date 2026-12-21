# 场景 v5 集成装配报告（2026-12-21）

持续开发队列第 5b 包：把第 1 包（`docs/FIELD_V5_ASSET_REPORT.md`）交付的雪原
资产真正装配进 `scenes/field_v5.tscn`。对照规格
`docs/GUIZANG_ABSORPTION_SPEC.md` C 节 WP3（FogVolume 部分）与 WP4（点缀物）。

## 装配内容（全部在 `scripts/field_v5.gd`，场景代码，非战斗代码）

`_ready` 在地形与环境建成后依次调用 `_build_props()`、
`_build_fog_volumes()`、`_build_ground_decals()`。

### 1. 道具摆位（WP4）——点位来源：`data/field_v5_layout.json`（单一事实源）

- 93 个实例：torii 2、torii_broken 4、stone_groups 14（按 layout 的
  variant 选 a/b/c)、dead_trees 24（a/b 按序号交替）、stone_lanterns 2、
  campfires 2、ice_shards 34、rubble_patches 10、far_mountains 1。
- 高度一律由 `height_at(x, z)` 从高度图采样；yaw 用 layout 给定值
  （torii / torii_broken)，其余类别用坐标确定性哈希角（可复现）；
  sink_m 用 layout 给定值（torii_broken 0.35–0.55m)。
- 碰撞：道具 GLB 的 `-col` 代理随导入场景实例自动生效（导入设置
  `use_name_suffixes=true`)。探针抽验 torii_0 含 2 个 StaticBody3D。
- 遮挡分组（规格 C6.3):torii / torii_broken / dead_trees / stone_groups /
  stone_lanterns 共 46 个实例注册进 `occluder` 组，供镜头淡出逻辑使用。
- far_mountains：按 layout 注记与规格 A1.10 在场景侧处理——三圈剪影环
  以其著述原色（build_props.py 中 (0.30,0.36,0.50) / (0.38,0.44,0.58) /
  (0.46,0.51,0.64)）覆写为 unshaded 材质，仅受雾影响。

### 2. FogVolume（WP3）——参数来源：规格 C4

8 个盒形 FogVolume，尺寸 20×4×20m，共享一个 FogMaterial:
`density = 0.4`、`height_falloff = 1.2`、`edge_fade = 0.6`、
`density_texture = art/terrain/fog_density_noise.tres`（第 1 包交付的
64³ 噪声），albedo 取环境体积雾色 (0.72, 0.76, 0.92)。
点位按规格「低洼处、冻溪和山门背后」：冻溪线 5 个
(-110,60) / (-45,70) / (10,58) / (70,66) / (140,58)，出生鸟居背后
(-6,106)，神社鸟居背后 (44,-60)，Boss 场边缘低洼 (-14,-98)；
y 为地形高度 + 1.5m。

### 3. 地面裂纹 Decal（WP4）——已做

Poly Haven CC0 `mud_cracked_dry_riverbed_002` 1K（diffuse / normal /
roughness 原图存 `art/terrain/decals/`）。源图为不透明地面照片，
Decal 所需 alpha 由 `tools/build_crack_decal.py` 以局部对比度派生
（比 12px 邻域显著更暗的像素 = 裂纹线；强裂纹覆盖率 14.9%），
RGB 乘灰棕色调使裂纹在岩区呈冷色石缝。派生方法与参数写在脚本
docstring 与 `art/terrain/decals/README.md`，可复现。
6 个 Decal（7×2×7m，albedo_mix 0.9）摆在岩主导战斗区：
mob3 (-58,-24) / (-46,-38)、精英 (52,-22)、神社 (24,-54)、
Boss (-8,-78) / (10,-90)，高度采样自高度图，yaw 为坐标哈希角。
只绑 albedo + normal：`texture_orm` 要求 AO/Rough/Metal 通道打包，
随包 roughness 是独立灰度图、通道语义不符，故不绑（见 decals README）。

### 4. 枯草丛（WP4)——未做，条件不具备（如实）

已交付的枯草贴图（Poly Haven `withered_grass`) 是 **RGB 不透明地面
照片（无 alpha 通道）**，是地表材质而非草叶剪影卡；Poly Haven 纹理库
无 alpha 植被卡。用它做交叉面片只能得到贴着地面照片的方片，属于
拿不合规格的贴图冒充草丛——未做。地表层的枯草着色已由第 1 包的
splat A 通道 + L3 草地纹理承担。剩余：取得带 alpha 的枯草叶卡贴图
（或以实拍/绘制方式著述一张）后，按规格 A1.7 用 MultiMesh + 风摆
shader 铺设。

## 验收输出（原文，Godot 4.7.2)

`--headless --path . --import`：exit 0，无错误。

`tools/verify_field_v5.gd`：

```
FIELDV5 PASS
```

`tools/verify_field_v5.gd` 之外新增装配探针 `tools/probe_field_assembly.gd`
（加载 field_v5.tscn 后计数与抽验点位）：

```
ASSEMBLY props_total=93 by_category={ "campfires": 2, "dead_trees": 24, "far_mountains": 1, "ice_shards": 34, "rubble_patches": 10, "stone_groups": 14, "stone_lanterns": 2, "torii": 2, "torii_broken": 4 }
ASSEMBLY fog_volumes=8
ASSEMBLY fog0 size=(20.0, 4.0, 20.0) density=0.40000000596046 height_falloff=1.20000004768372 edge_fade=0.60000002384186 density_texture=true
ASSEMBLY crack_decals=6
ASSEMBLY occluder_group=46
ASSEMBLY torii_0 pos=(-6.0, 0.322955, 93.0) yaw_deg=130.699996948242
ASSEMBLY torii_0 static_bodies=2
ASSEMBLY PASS
```

回归 `scenes/combat3d.tscn -- --verify`：

```
VERIFY combo 1 hit: HP 60 -> 48 damage=12
VERIFY combo 2 hit: HP 48 -> 36 damage=12
VERIFY combo 3 hit: HP 36 -> 20 damage=16
VERIFY light 1 stun=20 break=0
VERIFY light 2 stun=16 break=0
VERIFY light 3 stun=12 break=0
VERIFY light 4 stun=12 break=80
VERIFY death HP=0 state=down
VERIFY PASS
```

回归 `scenes/play3d.tscn -- --demo --god`：

```
PLAY hero model=res://art/models/feisun_s2.glb anims=["attack1", "attack2", "cast", "death", "dive", "hit", "hit2", "idle", "jump", "jump_down", "relax", "run", "walk"]
PLAY wave 1 start count=3
PLAY wave 1 cleared
PLAY wave 2 start count=4
PLAY wave 2 cleared
PLAY wave 3 start count=5
PLAY VICTORY time=44.2999999999988
```

与基线 44.30s 一致，装配未影响现行 demo。

截帧（Xvfb :99 + `--rendering-driver opengl3`，
`tools/capture_field_v5.gd`）：

```
CAPTURE saved field_standard.png size=(960, 540) cam_pos=(30.0, 12.49296, -71.31371) focus=(30.0, 1.179247, -60.0)
CAPTURE saved field_spawn_llvmpipe.png size=(960, 540) cam_pos=(0.0, 12.63866, 111.3137) focus=(0.0, 1.324948, 100.0)
```

主帧 `captures_field_v5/field_standard.png` 为游戏标准镜头
（45° 俯角、16m 距离、FOV 38）对神社区：石灯笼、鸟居柱、地形远景带、
贴地雾片与飘雪同框可见。

## 如实声明（渲染限制）

- 本机为 llvmpipe 软件渲染（Compatibility / OpenGL3)。**FogVolume 的
  fog 型 shader 不被该渲染器支持**（引擎原样报错
  `shader type fog not supported in OpenGL renderer`)，故雾团本体在
  本机截帧中不可见，只能以探针核实其节点、参数与密度贴图绑定；
  其视觉确认与 P1–P7 正式截图验收一并留待真实 GPU（Forward+)。
  本机试过 `--rendering-driver vulkan`，Xvfb 下缺
  `VK_KHR_surface` 实例扩展、回退 OpenGL，此路不通。
- 同一 llvmpipe 伪影（第 1 包已记录南侧瓦片版本）：标准镜头下
  **距相机约 20m 内的地形瓦片不被光栅化**，远景带渲染正确；已用
  对照截帧定位（关雾对照、snowmask 调试视图、换朝向/换区域对照），
  144 块瓦片与高度数据经引擎内探针核实无误，判断为软件光栅化伪影、
  非装配缺陷。出生点截帧 `field_spawn_llvmpipe.png` 作为该伪影的
  证据帧保留。
- 本包截帧只作装配证据，**不冒充 P1–P7 通过**；P1–P7 按规格在
  开发机（真实 GPU、1080p 高画质）执行。

## 未完成 / 剩余项

1. **枯草丛 MultiMesh**：贴图条件不具备（见上），未做。
2. **FogVolume 密度噪声平移**（规格 C4 的 0.3m/s 漂移）：Godot 4.7
   `FogMaterial` 不提供 density_texture 的滚动/偏移接口，雾团为静态，
   漂移未实现。
3. **FogVolume / P1–P7 视觉验收**：本机渲染器不支持，留待真实 GPU。
4. **与 play3d 的玩法接线**（把战斗放进 field 场景）:属玩法代码，
   按本包边界未动，已另有 Fable 工单在排队。
5. campfire 无碰撞代理：第 1 包著述即如此（小件地面道具），本包未改。
6. 裂纹 Decal 的 ORM 未绑：通道打包条件不具备（见上），只绑
   albedo + normal。

## 红线遵守

未碰战斗代码与帧数据（回归 12/12/16、PLAY VICTORY 44.30s 与基线
一致）；未碰 main 分支与 2D 旧文件；`project.godot` 无改动。
对 `scripts/field_v5.gd` 的改动仅限场景装配（道具/雾团/Decal)。

# 场景 v5 雪原资产包报告（2026-12-21）

持续开发队列第 1 包。对照 `docs/3D_BUILD_REPORT.md` §5 的 FIELDV5 BLOCKED 清单与
`docs/GUIZANG_ABSORPTION_SPEC.md` C 节（WP1–WP6 / P1–P7）交付资产侧内容。

## 交付物

| 文件 | 说明 |
|---|---|
| `data/field_v5_height.exr` | 1537×1537 float32 R 通道高度图，ZIP 压缩，8,755,650 B |
| `data/splat_v5.png` | 1024×1024 RGBA 材质控制图（R 雪权重偏置 / G 岩 / B 冻土 / A 枯草） |
| `data/field_v5_layout.json` | 布局单一事实源（区域/主路/冻溪/道具点位），生成器与后续 WP4 摆位共用 |
| `art/terrain/field_v5_pbr.tres` | 地形 ShaderMaterial（绑定地形 shader 与 splat；纹理数组在运行时组装，见「引擎限制」） |
| `art/terrain/textures/` | Poly Haven CC0 四层 PBR（albedo/normal/rough），含未改动原图与增益处理后的 albedo |
| `art/terrain/fog_density_noise.tres` | FogVolume 密度噪声：NoiseTexture3D 64³，seamless，FastNoiseLite seed 20261112，frequency 0.045，octaves 4 |
| `art/props/*.glb` | 道具 12 件（见下），带真实 PBR 材质与 `-col` 碰撞代理 |
| `tools/gen_field_v5.py` | 高度图 + splat 确定性生成器（可复现） |
| `tools/build_props.py` | 道具 Blender 构建脚本（可复现） |

## 高度图生成方法与参数（程序化著述，非占位）

- 工具：Python（numpy / Pillow / OpenEXR），`SEED=20261112` 全程确定性。
- 解码契约（与 `scripts/field_v5.gd` 一致）：`h = EXR.r × 40.0 − 4.0`，EXR 存 `v=(h+4)/40`。
- 地形配方（规格 C1）：fbm 缓坡基底 + 东侧抬升；丘陵环用方形距离
  smoothstep(106,156) 推到 18–35m 钳制山脊；7 个战斗区用 smooth-min（k=3m）
  压平并叠 0.8m 边缘噪声 + ±0.07m 微起伏；主路（485m 折线，宽 4m）向强平滑
  高度混合；冻溪（南侧折线，宽 7m）下切 1.3m。
- 生成器自校验（全部 PASS）：核心区起伏 3.46m（≤6）；各战斗区起伏 ≤0.21m
  （≤0.8）、最大坡度 ≤10.2°（≤12°）；丘陵环 21.5–34.2m（18–35）；主路长 485m（≥180）。
- 引擎内复核（`height_at` 网格采样）：min −1.74 / max 33.65；
  h(0,100)=0.32、h(0,116)=2.93、h(0,−84)=−0.07、h(0,−190)=26.81、h(190,0)=26.53，
  与 Python 模型一致。144 块地形瓦片 AABB 全局包围盒 (−192,−0.55,−192)–(192,34.45,192)，
  与设计一致。

## Splat 绘制规则

- 通道语义以随包 `shaders/terrain_v5.gdshader` 为准：R=雪偏置乘子、G=碎石岩、
  B=冻土（同时是湿度源，B>0.6 压雪）、A=枯草。
- 所有边界加 ±4m 噪声抖动（无直线边）：岩盘位于 mob3/精英/神社/Boss 区；
  枯草扇区在东侧（圆心 (100,0)，smoothstep 78–100）；溪床 B=0.95；
  主路 B=0.85 且 **R 压到恰好 0.20**（规格要求）；其余按坡度/高度规则推导。
- 统计：岩主导 19.0%（规格区域目标 20%）、枯草主导 13.0%、冻土 5.5%、
  R 均值 0.75、主路 R=0.20、溪床 R=0.18。

## 贴图来源（全部 CC0）

来源 Poly Haven（https://polyhaven.com/license ，CC0），2026-12-21 下载。
候选先以 1K diffuse 预览 + 平均亮度筛过。增益是对 sRGB diffuse 的乘法校正，
使亮度落入规格带；原图（`*_diff_2k.jpg` 等）与处理后 albedo 并排存放，
细节见 `art/terrain/textures/README.md`。

| 层 | Poly Haven 资产 | 增益 | 校正后亮度 | 规格带 |
|---|---|---|---|---|
| L0 雪 | snow_02 | ×1.13 | 0.732 | 0.72–0.78 ✓ |
| L1 岩 | aerial_ground_rock | ×0.52 | 0.222 | 0.18–0.25 ✓ |
| L2 冻土 | brown_mud_dry | ×0.62 | 0.228 | — |
| L3 枯草 | withered_grass | ×0.74 | 0.438 | — |

淘汰：snow_field_aerial（斑驳）、dark_rock（太暗+可见拼接缝）、sparse_grass
（绿色活草）、cliff_side / gray_rocks / aerial_rocks_01 / mud_cracked_dry_03 /
coast_land_rocks_01。
道具贴图（1K，`art/props/textures/`）：bark_brown_02、dark_wood，及岩层贴图
1K 降采样版（供 GLB 内嵌）。

## 道具（Blender 4.2 脚本构建，真实 PBR，无无贴图占位）

torii（248 面，2 碰撞体）、torii_broken（140)、stone_group_a/b/c(1120/896/672)、
dead_tree_a/b（各 150 面低多边形 + 树皮 PBR，1 碰撞体）、stone_lantern（57)、
campfire（760，岩石圈+焦木；无碰撞体，火焰属代码侧 VFX)、ice_shards（48)、
rubble_patch（1600)、far_mountains（960，三圈 260/320/390m 剪影环，平色材质，
场景侧设为 unshaded/仅雾）。碰撞代理为独立低模，命名带 Godot `-col` 后缀，
导入后自动生成 StaticBody3D（已抽验：torii 8 网格/2 碰撞体、dead_tree_a
2 网格/1 碰撞体、far_mountains 3 网格/0 碰撞体）。

## 对 scripts/field_v5.gd 的两处改动（场景代码，非战斗代码；必须披露）

1. **纹理数组运行时组装**（新增 `_bind_pbr_arrays()` 等）：引擎实测限制——
   GDScript 创建的 Texture2DArray 在保存时不保留层图像（编辑器场景上下文与
   EditorImportPlugin 上下文同样，存出的 .res 仅 308B、重载 0 层；独立 Image
   资源序列化正常）。故 `field_v5_pbr.tres` 只绑定可序列化内容，albedo/normal/
   rough 三组数组在场景加载时从随包层贴图组装（albedo 2048px，normal/rough
   1024px，未压缩约 130MB VRAM；试过 BPTC 运行时压缩，单张 2048² 约 25s，不可用）。
2. **地形瓦片三角形绕序修复**（`_make_tile` 索引序）：原序
   `(i, i+33, i+1, …)` 使正面朝下，配合地形 shader 的 `cull_back`，地形从上方
   完全不可见。最小复现证明：原绕序网格从上方渲染为空，翻转后正常。这是随
   Fable 场景代码潜伏的缺陷——此前资产缺失、视觉验收未跑，故未暴露。修复后
   俯瞰/高角度截帧可见完整纹理化地形（见验收）。

## 验收输出（原文）

`--headless --path . --import`：无错误（exit 0）。

`tools/verify_field_v5.gd`：

```
FIELDV5 PASS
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
PLAY hero model=res://art/models/feisun_s1.glb anims=["attack2", "cast", "death", "dive", "hit", "hit2", "idle", "jump", "jump_down", "relax", "run", "walk"]
PLAY wave 1 start count=3
PLAY wave 1 cleared
PLAY wave 2 start count=4
PLAY wave 2 cleared
PLAY wave 3 start count=5
PLAY VICTORY time=44.2999999999988
```

截帧（Xvfb :99 + opengl3，诊断日光）：俯瞰与 40m/130m 高度视角下地形完整
渲染（雪原 + 岩/冻土 splat 分区 + 主路可辨）。

## 未完成 / 已知问题（如实）

1. **低掠射角截帧异常（本机软件渲染）**：约 11m 高、俯角 ~4.5° 的截帧中，
   中景地形在 llvmpipe（Xvfb 软件 GL）下不渲染，仅远景丘陵成楔形可见；
   空间二分证明楔形来自南侧瓦片的异常投影。同一场景数据在俯瞰/高角度
   渲染正确，AABB/高度/材质绑定均经引擎内探针核实——判断为软件渲染管线
   在大三角形掠射裁剪下的伪影，非资产缺陷。游戏正式镜头为 45° 斜俯视，
   不在此角度域。**P1–P7 截图验收按规格本就定在开发机（真实 GPU、1080p
   高画质）于集成阶段执行，本包不冒充其已通过。**
2. **枯草丛**未建：需 alpha 草叶贴图 / shader MultiMesh，属 WP4 代码侧，本包未做。
3. **地面裂纹 Decal**未做：需专门绘制的 decal 贴图，本包未做。
4. **FogVolume 节点摆放**未做：密度噪声资源已交付；节点摆放属 WP3 场景/代码侧。
5. 道具摆位（按 `field_v5_layout.json` 点位）、碰撞与场景集成属 WP4，未在本包。
6. campfire 无碰撞代理（小件地面道具，摆位阶段按需处理）。

## 红线遵守

未碰战斗代码与帧数据（回归 12/12/16 与 PLAY VICTORY 44.30s 与基线一致）；
未碰 main 分支与 2D 旧文件；`project.godot` 无改动。

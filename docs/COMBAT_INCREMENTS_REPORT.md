# 战斗增量包报告：格挡 / 弹反 / 反击 / 处决 + 攻击令牌 + 韧性条

日期：2026-12-22
分支：`godot`（基线 `d275c81` 特效包）
规格来源：`docs/GUIZANG_ABSORPTION_SPEC.md` D1/D2/D4/D5/D6/D8/D9/D10、`docs/FABLE_COMBAT_WORKORDER.md`、`docs/FX_V1_REPORT.md`
数值落盘：`data/combat_frames.json`（冻结项 + guard/attack_tokens/poise/boss_break/dodge），运行时由 `scripts/combat_config.gd` 读取。

## 做了什么

### 1. 格挡（D1/D10.1）

- 按键：`Q` / 鼠标侧键 4 / 手柄 L1，按住格挡；HUD 操作说明已同步（combat 与 play 两处）。
- 举剑 13 帧、收剑 8 帧；正面 ±60° 内可挡，背后与 `unblockable` 攻击照常受击。
- 体力上限 100；普通格挡耗 8（伤害 ×1.0），重击 ×1.5，另支持攻击数据显式 `guard_cost` 与 `chip` 削血。
- 格挡成功：双方冻结 3 帧、屏震、手柄震动、蓝白火花+冲击环（复用 FX v1 手绘贴图与固定池）、小后退（普通 0.15m / 重击 0.35m）、格挡僵直 10/16 帧。
- 格挡移动 1.6m/s，自动朝向 6m 内最近敌人（≤360°/s）。
- 体力回复：受击/格挡后延迟 36 帧，普通 30/s、格挡中 12/s；HUD 血条下新增绿色体力条（≤20 变红）。
- 破防：体力扣到 ≤0 时 50% 穿透、60 帧破防硬直、后退 0.5m，结束后体力恢复 40；破防中闪避/攻击无效。
- 音效钩子：stage 新增 `combat_event` 信号与 `emit_combat_event()`，格挡/弹反/反击/处决/破防/Boss 破势均发事件；当前无音频资产，只有钩子与手柄震动。

### 2. 弹反（D2/D10.2）

- 举剑前 13 帧为弹反窗；判定落在窗内触发弹反，不扣体力、回 10 体力。
- 普通敌人硬直 70 帧、精英 60 帧并打空韧性、击退 0.5m、敌人冻结 10 帧；玩家冻结 4 帧、屏震、手柄震动。
- 弹反特效：金白火花 24 粒、HDR 峰值 2.5、冲击环（A4 规格，复用手绘贴图）。
- 空举惩罚：举剑未接到攻击即记空举；40 帧内再举弹反窗缩为 7 帧；连续空举 3 次后须等满 40 帧才恢复 13 帧窗。
- 连弹：弹反后仍按住格挡，自动开 9 帧连弹窗；Boss 连弹破势收益 +24（普通弹反 +18）。
- 弹反普通/精英敌人开 72 帧处决窗；弹反 Boss 开 72 帧反击窗，Boss 破势打满开 150 帧处决窗。

### 3. 反击（D10.3）

- 格挡成功开 51 帧反击窗；窗内按 `J` 触发反击斩：30 帧、判定第 6 帧、伤害 24、突进至距目标 1.2m（上限 4m）、前 10 帧无敌、第 18 帧起可取消。
- 提示：玩家脚下金色光环（外径 1.2m）+ 目标头顶 `J` 标记，最后 15 帧闪烁；目标死亡/超距自动关窗。
- 命中：击退 1.6m/14 帧、硬直 50 帧，绕过防连晕与韧性晃动规则。

### 4. 处决（D10.4）

- 弹反普通/精英或 Boss 破势后，窗内按 `J` 触发：44 帧、突进至 1.2m（上限 6m）、两段判定第 10/22 帧、伤害 20+28=48、第 34 帧起可取消。
- 慢动作：第 8 帧起 `Engine.time_scale=0.3` 持续 15 个实时帧，再 6 个实时帧恢复 1.0；处决状态按缩放后游戏帧推进，慢动作计时按实时帧。
- 镜头微推：相机距离系数 1.0→0.92（16m→约 14.7m），第 22 帧后回收；不改玩家滚轮缩放。
- 第二段放出剑气：长 6m、宽 1.0m、速度 24m/s、伤害 12，可命中沿途其他敌人。
- Boss 处决按最大生命比例：4% + 8% = 12%。
- 动画复用现有片段：反击 `attack2`、处决 `attack1`→`attack2`、格挡慢速 `idle`、受击/破防 `hit`、闪避 `dive`。**专用格挡/弹反/反击/处决/闪避动画资产不存在，列入缺口，不假装完成。**
- 残血处决：规格 D10 只定义弹反/Boss 破势处决，未给残血阈值，本包未自行发明数值；需要 Quinn 定阈值后再接。

### 5. 闪避（D8，D10 优先级依赖）

- 此前 3D 代码只有跳跃、无闪避；本包按冻结值补齐：22 帧、位移 3.2m、无敌帧 2–13、第 16 帧起可取消攻击、连闪上限 2 次后冷却 20 帧、输入缓冲 8 帧。
- 按键：`Shift` / `K` / 手柄 B（规格未命名闪避键，此为本包选定，已写入 HUD）。
- 优先级：闪避 > 格挡 > 反击/处决 > 普通攻击；闪避可取消举剑与攻击后摇，可取消攻击者命中停顿。

### 6. 攻击令牌（D4）

- 近战池与远程池各 1 个令牌；同屏同时近战攻击的普通敌人 ≤1。
- 令牌从前摇第 0 帧持有到收招结束后再 20 帧；持有者被打断/死亡/被弹反立即释放，下一申请者延迟 30–60 帧。
- 没令牌且冷却就绪的敌人进入 `circle`：在玩家 3.5–5.0m 环上以 1.0m/s 横移，90–150 帧换向；令牌空出后可接近，先到攻击距离者得令牌。
- 精英无视令牌，但精英攻击期间压制普通敌人令牌；Boss 独立攻击并冻结普通敌人令牌；玩家处决期间不发新令牌（已前摇者继续）。
- 烬翼走远程池：俯冲判定前申请远程令牌，被拒则悬停等待重试。
- 顺带修复：敌人 `hurt` 硬直结束后此前会永久卡在 hurt 状态，现正确恢复 idle（冷却至少 12 帧）。这会改变 demo 节奏，见验收说明。

### 7. 韧性与 Boss 破势（D5/D6/D9）

- 敌人新增 `rank`（normal/elite/boss）接口；当前波次仍全 normal，精英/Boss 资产与 AI 未落地，接口由探针验证。
- 精英韧性 30：轻击削 10、重击削 25；韧性 >0 时轻击只晃动不硬直、不打断攻击，重击打断；韧性打空硬直 40 帧；90 帧未受击回满。
- 头顶韧性条：血条下方橙条，精英/Boss 显示。
- Boss 破势条上限 100：弹反 +18、连弹 +24、格挡 +4、普通命中 +2、重击 +5、打断接口 +12；180 帧未累积后以 8/s 衰减（半血以下衰减减半）；≥80 发光变亮；打满硬直 150 帧并开 150 帧处决窗。
- Boss HUD：顶部中央血条 + 自中心向两侧生长的金色破势条，无 Boss 时隐藏。
- Boss 受弹反不进普通硬直：后仰 12 帧 + 破势累积。

### 冻结项核对

- 主角三段伤害 12/12/16、接触帧 6、敌人伤害 8、敌人 WINDUP 21 帧（0.35s）、防连晕 4 下 80 帧、磁吸 4m/±60°/1.52m 均未改；verify 输出见下。
- 未改任何模型/动画资产；未碰 `main` 与 2D 文件。
- 可格挡预警仍为橙色扇形；不可格挡红紫 `(0.95, 0.15, 0.45)` 为结算与配色规则，当前波次无不可格挡攻击，由探针以攻击数据验证结算。

## 验收（真跑输出）

### import

```text
import_exit=0
```

### combat3d --verify

```text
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

### 新探针 tools/probe_combat_increments.gd（33 条断言）

```text
COMBATINC ok parry at raise frame10 result=parry
COMBATINC ok parry enemy stun=70 got=70
COMBATINC ok parry stamina/hp unchanged
COMBATINC ok parry opens execute window72 got=72/execute
COMBATINC ok execute dash dist=1.2 got state=execute dist=1.200
COMBATINC ok execute slowmo at frame10 scale=0.300
COMBATINC ok execute total damage48 hp=12
COMBATINC ok sword wave damage12 hp=48
COMBATINC ok block at raise frame20 result=block
COMBATINC ok block stamina=92 got=92.0
COMBATINC ok block stagger=10 got=10
COMBATINC ok block no chip + counter window51 hp=100 window=51
COMBATINC ok counter slash triggered state=counter
COMBATINC ok counter damage24 hp=36
COMBATINC ok expired counter window -> normal attack state=attack idx=0
COMBATINC ok empty raise counted=1
COMBATINC ok empty-raise penalty window7 result=block
COMBATINC ok back attack hits hp=92 stamina=100.0
COMBATINC ok unblockable hits hp=92 stamina=100.0
COMBATINC ok guard broken result=guard_broken t=60 hp=96
COMBATINC ok dodge invalid while guard broken state=guard_broken
COMBATINC ok dodge cancels guard raise state=dodge
COMBATINC ok dodge iframes result=dodged hp=100
COMBATINC ok token melee cap1 max_atk=1 saw_atk=true
COMBATINC ok token-denied enemies circle
COMBATINC ok elite poise20 sway state=idle poise=20.0
COMBATINC ok elite poise10 sway state=idle poise=10.0
COMBATINC ok elite poise broken stun40 poise=0.0 stun=40
COMBATINC ok elite poise bar visible
COMBATINC ok boss parry break=18 result=parry gauge=18.0
COMBATINC ok boss broken stun150 stun=150
COMBATINC ok boss execute window150 got=150/boss_execute
COMBATINC ok boss HUD visible
COMBATINC PASS
```

覆盖规格 D10 十条断言：弹反窗/格挡体力/空举惩罚/背后/不可格挡/破防/处决突进+慢动作+48 伤/窗口过期/闪避优先/Boss 破势，另加令牌上限 600 帧扫描、韧性三下打空、反击 24 伤、剑气 12 伤。

### 既有探针

```text
FX PASS
GRUNT PASS
SPRINGBONE PASS: configured native SpringBoneSimulator3D; visual trajectory/penetration suite still requires final chain asset
SCENEINT PASS
```

### play3d --demo --god

```text
PLAY hero model=res://art/models/feisun_s2.glb anims=["attack1", "attack2", "cast", "death", "dive", "hit", "hit2", "idle", "jump", "jump_down", "relax", "run", "walk"]
PLAY wave 1 start count=3 zone=mob1
PLAY wave 1 active zone=mob1
PLAY wave 1 cleared
PLAY wave 2 start count=4 zone=mob2
PLAY wave 2 active zone=mob2
PLAY wave 2 cleared
PLAY wave 3 start count=5 zone=boss
PLAY wave 3 active zone=boss
PLAY VICTORY time=101.083333333329
```

时长说明：雪原基线 96.35s -> 本包 101.08s（+4.73s）。原因有二，均为预期行为而非回归：① 攻击令牌使同波敌人不再同时贴身攻击，没令牌者在 3.5–5.0m 环上走位，demo 驱动逐个追打的路程变长；② 修复敌人 hurt 硬直结束后永久卡死的问题，敌人恢复行动后 demo 需要真实打完每一只。此前基线里被打进 hurt 的敌人实际上已退出战斗，96.35s 是含此缺陷的数字。

### Xvfb 截帧（captures_combat/，960×540，llvmpipe/Compatibility）

- `captures_combat/01_block.png`：格挡瞬间，金色反击环+目标头顶 J 提示、体力条、HUD 新按键说明可见。
- `captures_combat/02_parry.png`：弹反瞬间，敌人白闪、处决提示环与 J 标记可见。
- `captures_combat/03_poise_bar.png`：精英韧性 30→10，头顶红血条下橙色韧性条可见。
- 截帧工具：`tools/capture_combat_increments.gd`。llvmpipe 只作接线证据，正式观感以 Quinn Mac Forward+ 实机为准。

## 缺口清单（如实）

1. 无专用动画资产：格挡/弹反/反击/处决/闪避均复用现有片段（idle/hit/attack1/attack2/dive），动作可信度待 Quinn 实机判定，专用片段需另开动画包。
2. 处决无真残影网格，用冲击环作运动强调；A4 残影未做。
3. 无音频资产：只有 `combat_event` 钩子与手柄震动，格挡/弹反音效待音频包。
4. 无真实精英/Boss 敌人资产与专属 AI：rank/韧性/破势/Boss HUD 为接口，探针验证，未进波次。
5. 当前波次无不可格挡攻击与投射物攻击：结算顺序、红紫预警配色规则、远程令牌池已实现并由探针数据验证，无实战调用方。
6. 残血处决未做：规格无阈值，等 Quinn 定。
7. 闪避键 Shift/K/手柄 B 为本包选定（规格未命名），Quinn 可改。
8. 格挡/弹反/反击手感、提示环亮度、韧性条可读性均待 Quinn Mac 实机判定；引擎数字不覆盖实机结论。

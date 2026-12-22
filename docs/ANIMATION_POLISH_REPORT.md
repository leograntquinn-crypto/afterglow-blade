# 动作质量包报告（2026-12-22）

Quinn 实机判定（验收标准）逐条对照：

| Quinn 原话 | 处理 | 结果 |
|---|---|---|
| 「现在不飘了」 | run 速度/步幅构造不动；仅修权重 + 起步/停步播放倍率随实际速度同步 | 满速倍率仍 1.0；加速段脚不滑 |
| 「手在摆动的时候还是黏的大腿那一侧，能看到明显的被拉起来一些，但没有撕坏」 | 定位：腰/髋侧皮肤带 Upperarm 权重（见 §1）；原位修复 | 手臂骨对下半身拖拽 80.3/33.2mm → 0.00mm；渲染拉扯消失 |
| 「腐骨兵样子没问题」 | 模型不动，只做动作 | — |
| 「动作都还没做好，包括打击、走路等动作，包括小怪的走路动作」 | 主角 walk/idle 重做、attack 播放对齐；腐骨兵 walk 重做、attack 重定时、death 落定 | 见 §2 §3 |

## 1. 手-大腿拉扯定位与修复

诊断方法：蒙皮贡献分解（逐骨 w·(M−I)·v），run 摆臂极值帧 f5/f12/f13。

根因（与 4b 修的腰侧前臂权重同族，但这次是 Upperarm）：
- Waist 主导顶点带 L_Upperarm 权重最高 0.425（120 顶点），run f5 最大拖拽 80.3mm（资产单位；游戏单位 ×1.7 = 136mm）；R 侧最高 0.198，最大 33.2mm。
- L_Upperarm 主导顶点落在外髋表面（rest ≈(0.07–0.096, −0.05..0, 0.53–0.56)，Upperarm 0.50–0.54 / Hip ~0.46），形成摆臂时被拉起的可见暗色皮瓣（f13 后摆上提、f5 前摆前凸），与 Quinn 描述方向一致。
- 既往普查/杠杆探针集只覆盖手/前臂主导与大腿主导顶点，Waist 主导带臂权重、臂主导落在髋上两类逃逸。本次新增探针：waistverts(z<0.64)×arm 权重、手臂链→下半身蒙皮贡献。

修复（原位改权重，不动网格/骨骼）：
- 第一轮：非臂主导且 z<0.64 顶点清臂链权重，549 顶点（L_Upperarm 394 / R_Upperarm 155，最大 0.425）→ 贡献拖拽 0.00mm，但渲染皮瓣仍在（臂主导髋顶点未动）。
- 第二轮：rest 距对应臂骨段 >0.04 且 z<0.66 的臂权重全清（不论主导），归一化 + 髋带 Laplacian 权重平滑 3 轮 + ≤4 影响/微权重修剪。命中 2,973 顶点，平滑带 5,122 顶点，共触及 7,909。5 个肘部顶点 fallback 误派 Spine01，已按最近臂骨段修正。
- 复验：AUDIT 全零（含新探针）；杠杆扫描臂骨→大腿/腰探针全 0.000mm；run 手-大腿间距 min L 6.55 / R 5.35 资产cm（游戏单位 11.1 / 9.1cm，0 帧 <2cm）；贡献拖拽双侧 0.00mm。
- 渲染前后对比：qa/anim_polish/hand_thigh_before_after.png（f5/f13 左髋、f12 右髋），皮瓣消失，像素变化 2.85%/2.25%/1.25%。

## 2. 主角动作

### walk 重做（原片段 56f 移动式，2 周期）
- 原自然速度 ≈1.055 m/s（游戏单位），且源片段自身滑脚（接触行程 0.36 < V·tc 0.463），手-大腿间距 min L 0.47 / R 0.26cm（贴腿）。
- 代码无 walk 状态（只有 run/idle），无代码步行速度可对齐；按腿长几何（0.437 资产单位）取无钳制最大诚实速度重做：24f 周期、TC=13、S_TD=+0.14、S_LO=−0.21、髋下沉 0.016、上臂外展 4°、半帧密键、髋水平钉死。
- 结果：自然速度 1.098 m/s；接触脚速 L 1.062–1.136 / R 1.076–1.121 m/s；滑移 0.00mm；IK 钳制 0（余量 4.0mm）；手-大腿间距 L 2.91 / R 2.74cm。将来若加 walk 状态，代码速度应设 1.10 m/s。

### run 摆臂
- 正面渲染 f5/f13：前摆手至胸高、肘弯曲自然，后摆不外张；间距游戏单位 L 11.1 / R 9.1cm。Quinn 已认可 run 手感，轨迹不动。
- 代码：播放倍率随实际水平速度同步（clamp 0.35–1.0 × MOVE_SPEED/RUN_CLIP_SPEED），起步/停步加速段脚不滑，满速仍 1.0。
- 顺带清掉 run 片段里马尾/头发/腰布弹簧链的恒等轨道 270 条 fcurve（4b 重做时全骨打键；红线：弹簧链纯物理无轨道）。清后引擎内马尾摆幅变大：PonytailTip 跑动最大偏移 3.31→7.12cm、急停过冲 1.71→4.41cm（probe_s2_spring 实测），是否过飘待 Quinn 实机判。

### attack1 / attack2 播放对齐（帧数据冻结：22帧/接触6/伤害12/取消10 未动）
- attack1：起播 0.0、倍速 2.71（接触帧 6.5@24fps=0.271s 对齐代码 CONTACT_FRAME 6/60=0.1s）。旧参数（seek 1.0、5.0 倍速）把 0.875s 片段压没，第一刀不可见。
- attack2：挥砍峰值实测 f49（手速峰值 4.3 资产单位/s，t=2.042s）；起播 1.54、倍速 5.0 → 判定帧落在峰值。旧起播 1.0 时判定落在举刀中段（f36）。

### idle 重做
- 原片段 15.33s：脚在滑（脚 x 漂移 14–20cm 游戏单位）、手贴大腿（间距 min L 0.02cm）、呼吸被大幅重心游走淹没。
- 重做：182f 循环（7.58s = 2 个呼吸周期 3.79s，合设计律 ~3.8s）；脚 IK 钉死（漂移 0.00mm）；脊柱/锁骨/上臂呼吸微动；重心微转移（髋 x ±0.006 资产单位、roll ±1.4°）；头微动；上臂世界系外展 4°。
- 结果：手-大腿间距 L 4.19 / R 3.03cm；脚漂移 0.00mm。

## 3. 腐骨兵动作

### walk 重做（原 12f 太跳，且速度单位错误）
- 旧报告称 walk 自然速度 1.61 m/s，实为资产单位；游戏单位 = 1.61×1.7 = 2.74 m/s vs 代码 1.6，脚在滑冰。
- 重做：24f@24fps、TC=13、V 资产 = 1.6/1.7 = 0.9412、S_TD=+0.23、S_LO=−0.280、骨盆基高 0.466（屈膝潜行，膝屈中段 52°）、骨盆 bob/sway/yaw + 胸反 yaw + 手臂反向摆动（L 34°/R 26°，持剑臂小）+ 头 bob + 脚跟-脚尖滚动、半帧密键。
- 结果：接触脚速核心段 1.571–1.629 m/s（均值 1.600，代码 1.6）；滑移 0.00mm；IK 钳制 0（余量 2.1mm）。
- 代码：idle/walk（及烬翼 hover/fly）显式 LOOP_LINEAR，原来靠每周期 0.12s 混合重播，步态发糊。

### attack 重定时 / hit / death
- attack 打击键 f10（0.417s）→ f8.4（0.35s = 代码 WINDUP 21f@60Hz），恢复段拉伸保总长 19f。剑柄速度峰值 f8.9→f7.4，打击姿势与判定帧重合。
- death：末段三键相同冻结 0.29s → 加 f18 过冲落定 + f21 回稳；hurt/down 别名同步。
- hit：检查无明显僵硬，未改。
- 全部片段烘焙为四元数键（原 Euler Bezier 半帧密键采样）：骨骼 rotation_mode 与 fcurve 类型不一致时键在 Blender 评估与 glTF 导出中会失效（walk 新四元数键曾在 XYZ 模式下渲染成 T-pose），统一后消除此类隐患。

## 4. 验收（原文输出，Godot 4.7.2）

```
--import exit=0
VERIFY light 2 stun=16 break=0 / light 3 stun=12 / light 4 stun=12 break=80 / death HP=0 state=down
VERIFY PASS
PLAY hero model=res://art/models/feisun_s2.glb anims=["attack1", "attack2", "cast", "death", "dive", "hit", "hit2", "idle", "jump", "jump_down", "relax", "run", "walk"]
PLAY wave 1 start count=3 / wave 1 cleared / wave 2 start count=4 / wave 2 cleared / wave 3 start count=5
PLAY VICTORY time=44.2999999999988
SPRINGBONE BONES=91 CONFIGURED_CHAINS=7 / MISSING_CHAIN_BONES=[] / SPRINGBONE PASS
GRUNT PASS
FIELDV5 PASS
ASSEMBLY PASS
S2SPRING RUN_MAX_DEV PonytailTip=0.0712 / STOP_MAX_DEV PonytailTip=0.0441 / ATTACK_CAPTURED true
```

导出 GLB 复验（Blender 回导入 feisun_s2.glb）：
```
AUDIT 全零（armverts×leg / thighverts×arm / 跨侧 / waistverts(z<0.64)×arm / gt4 / micro / sum!=1 均为 0）
LEVER 臂骨→大腿/腰探针全 0.000mm（thigh→waist 29.7–32.9mm 为髋褶合法混合，相邻区域）
RUN clearance min L=6.55 R=5.35（资产cm；游戏 11.1/9.1cm）
CONTRIB arm->lower max over run: L=0.00mm R=0.00mm
```

关键帧渲染：qa/anim_polish/hand_thigh_before_after.png、hero_walk_idle.png、hero_attack.png、grunt_walk.png、grunt_combat.png。
S1 fallback 字节未动（md5 c5467614411b83243b9035ef59243c2b）。帧数据未动。

## 5. 剩余问题
- walk/idle 游戏内未接线（代码无 walk 状态；idle 已接线）。walk 自然速度 1.10 m/s 备将来 walk 状态用。
- 腐骨兵膝屈 52° 潜行姿态是否过深，待 Quinn 实机判。
- attack1 倍速 2.71 后全程 0.32s 播完（22f@60=0.367s 攻击总时长内），收势段略快于取消帧，待实机判。
- 马尾纯物理摆幅变大（Tip 7.12cm），是否过飘待实机判。
- 铁甲屠夫/影弓手/灰烛司祭仍为方块代理（Tripo 登录阻塞，另线）。

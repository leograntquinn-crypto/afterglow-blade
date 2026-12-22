class_name VfxSpec
extends Resource
## 特效三段节奏规格（规格 A4.1）：蓄力 → 爆发（扫过）→ 残留消散。
## 普通攻击 0 / 0.06 / 0.20s；重击 0.10 / 0.08 / 0.35s；大招 0.40 / 0.12 / 0.80s。
## 实例资源在 data/fx/*.tres，fx.gd 按此驱动刀光扫过与侵蚀。

@export var charge := 0.0 ## 蓄力段：弧微亮渐显（武器蓄光），不扫过
@export var burst := 0.06 ## 爆发段：头部扫完整个扇环
@export var residual := 0.20 ## 残留段：侵蚀撕碎消散（墨迹层为其 1.9 倍）
@export var peak := 2.0 ## HDR 峰值（A4.6：普通 ≤2.0，整体 ≤3.0）
@export var tint := Color(0.55, 0.85, 1.0, 1.0)
@export var radius := 2.1 ## 扇环外径（米）
@export var tilt_deg := 0.0 ## 绕前向轴滚转：0=横扫，±65~78≈竖劈

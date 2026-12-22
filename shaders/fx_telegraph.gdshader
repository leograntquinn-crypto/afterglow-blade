shader_type spatial;
// 敌人预警图形（规格 A4.4）：贴地扇形，条纹向外流动（1.5m/s），
// 进度亮线从内向外推进、到边缘那一刻 = 判定帧；外缘亮框收口。
// 可格挡橙 (1.0,0.55,0.2) / 不可格挡红紫 (0.95,0.15,0.45)，HDR 峰值 1.6。
// 网格 UV.x = 角度 0..1，UV.y = 半径 0(内)..1(外)，半径米数经 radius_m 传入。
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform vec4 tint : source_color = vec4(1.0, 0.55, 0.2, 1.0);
uniform float progress = 0.0; // 0..1，判定帧到达 1
uniform float radius_m = 2.0;
uniform float peak = 1.6;

void fragment() {
	float r = UV.y;
	// 向外流动条纹：波长 0.45m，速度 1.5m/s
	float flow = fract(r * radius_m / 0.45 - TIME * 1.5 / 0.45);
	float stripes = smoothstep(0.0, 0.35, flow) * smoothstep(1.0, 0.55, flow);
	// 两侧角度边缘收淡，避免硬切
	float side = smoothstep(0.0, 0.06, UV.x) * smoothstep(1.0, 0.94, UV.x);
	// 外缘亮框
	float rim = smoothstep(0.94, 0.995, r);
	// 进度亮线（高斯窄带）
	float line = exp(-pow((r - progress) / 0.035, 2.0));
	// 已推进区域底色略亮，未推进区域更透
	float fill = mix(0.16, 0.30, step(r, progress));
	float a = (fill + stripes * 0.22 + rim * 0.75 + line * 0.9) * side;
	// 出现/消失由 CPU 经 tint.a 驱动
	ALBEDO = tint.rgb * peak * (0.55 + 0.45 * max(rim, line));
	ALPHA = clamp(a, 0.0, 0.92) * tint.a;
}

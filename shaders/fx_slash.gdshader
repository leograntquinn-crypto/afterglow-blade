shader_type spatial;
// 斩击弧（规格 A4.2）：扇环网格 UV.x=弧长 0..1（挥砍方向），UV.y=半径 0(内)..1(外)。
// 贴图 art/fx/slash_arc.png 手绘：外缘亮芯 + 内尾衰减 + 条纹 + 丝线 + 侵蚀。
// sweep = 扫过头部进度（CPU 按帧数据驱动，接触帧头部过正面）；
// erode_amt 随残留期上升，噪声侵蚀把弧撕碎消散。
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(0.55, 0.85, 1.0, 1.0);
uniform float sweep = 0.0;
uniform float alpha_mul = 1.0;
uniform float erode_amt = 0.0;
uniform float peak = 2.0;

void fragment() {
	vec4 base = texture(tex, vec2(UV.x, 1.0 - UV.y));
	float head = sweep * 1.3;
	// 头部最亮，身后保留底亮残影（残留段由 alpha_mul/erode 消散）
	float trail = step(UV.x, head) * (0.65 + 0.35 * smoothstep(head - 0.6, head, UV.x));
	float n = texture(noise_tex, vec2(UV.x * 2.0 - sweep * 0.8, UV.y * 0.8)).r;
	float erode = smoothstep(erode_amt, erode_amt + 0.28, n + 0.25);
	float intensity = base.a * trail * erode * alpha_mul;
	// 电气风：沿弧长窜动的细电弧丝线（高频噪声阈值），头部附近最密，
	// 蓝白亮芯叠在刀光上，挥砍带电弧拖尾。
	float fil_n = texture(noise_tex, vec2(UV.x * 5.0 - sweep * 4.0, UV.y * 2.5)).g;
	float fil_n2 = texture(noise_tex, vec2(UV.x * 11.0 - sweep * 7.0, UV.y * 4.0 + 0.37)).b;
	float filaments = smoothstep(0.68, 0.92, fil_n) * 0.8
		+ smoothstep(0.74, 0.95, fil_n2) * 0.6;
	float head_near = smoothstep(head - 0.85, head, UV.x);
	float arc = filaments * head_near * trail * erode * alpha_mul;
	vec3 arc_col = mix(tint.rgb, vec3(0.85, 0.93, 1.0), 0.75);
	ALBEDO = base.rgb * tint.rgb * peak * intensity + arc_col * peak * arc * 0.9;
	ALPHA = clamp(intensity + arc * 0.8, 0.0, 1.0) * tint.a;
}

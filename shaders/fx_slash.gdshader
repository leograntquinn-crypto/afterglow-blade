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
	ALBEDO = base.rgb * tint.rgb * peak * intensity;
	ALPHA = intensity * tint.a;
}

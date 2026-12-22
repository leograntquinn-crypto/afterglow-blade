shader_type spatial;
// 斩击墨迹层（规格 A4.2）：同网格垫在刀光下方的深色残影，存活更久，
// 在亮雪地上给刀光压出对比。blend_mix，颜色深蓝黑。
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(0.05, 0.03, 0.08, 0.35);
uniform float sweep = 0.0;
uniform float alpha_mul = 1.0;
uniform float erode_amt = 0.0;
uniform float peak = 1.0;

void fragment() {
	vec4 base = texture(tex, vec2(UV.x, 1.0 - UV.y));
	float head = sweep * 1.3;
	// 头部最亮，身后保留底亮残影（残留段由 alpha_mul/erode 消散）
	float trail = step(UV.x, head) * (0.65 + 0.35 * smoothstep(head - 0.6, head, UV.x));
	float n = texture(noise_tex, vec2(UV.x * 2.0 - sweep * 0.8, UV.y * 0.8)).r;
	float erode = smoothstep(erode_amt, erode_amt + 0.28, n + 0.25);
	ALBEDO = tint.rgb * peak;
	ALPHA = base.a * trail * erode * alpha_mul * tint.a;
}

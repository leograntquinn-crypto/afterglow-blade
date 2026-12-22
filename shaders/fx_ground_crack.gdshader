shader_type spatial;
// 地面放射电裂纹 / 雷击预警圈：贴地 Quad，手绘裂纹贴图。
// reveal 0..1 控制裂纹由中心向外扩散揭示；tint/peak/alpha_mul 由 CPU 池驱动。
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(0.65, 0.78, 1.0, 1.0);
uniform float peak = 2.6;
uniform float alpha_mul = 1.0;
uniform float reveal = 1.0;

void fragment() {
	vec4 base = texture(tex, UV);
	float r = length(UV - vec2(0.5)) * 2.0;
	// 揭示前沿带一点亮边，像电流向外窜
	float front = exp(-pow((r - reveal) / 0.06, 2.0)) * step(r, reveal + 0.06);
	float vis = smoothstep(reveal + 0.04, reveal - 0.10, r);
	float a = base.a * vis * alpha_mul * tint.a;
	ALBEDO = base.rgb * tint.rgb * peak + tint.rgb * front * peak * 0.6;
	ALPHA = clamp(a + front * base.a * 0.5 * alpha_mul, 0.0, 1.0);
}

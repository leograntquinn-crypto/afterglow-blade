shader_type spatial;
// 雷击电弧带状网格：UV.x 横跨带宽（0..1），UV.y 沿弧长。
// 横截面 = 白蓝亮芯高斯 + 外层辉光羽化；tint/peak/alpha_mul 由 CPU 池驱动。
// A4.6：大招主干 peak ≤ 3.0，分叉 ≤ 2.6，辉光层 ≤ 1.6。
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec4 tint : source_color = vec4(0.75, 0.88, 1.0, 1.0);
uniform float peak = 3.0;
uniform float alpha_mul = 1.0;
uniform float core_width = 0.16; // 亮芯半宽（UV 单位）

void fragment() {
	float d = abs(UV.x - 0.5) * 2.0;
	float core = exp(-pow(d / max(core_width, 0.01), 2.0));
	float halo = pow(clamp(1.0 - d, 0.0, 1.0), 2.2);
	float a = clamp(core + halo * 0.55, 0.0, 1.0) * alpha_mul * tint.a;
	// 芯部向白推，边缘保留 tint 蓝紫
	vec3 col = mix(tint.rgb, vec3(1.0), core * 0.55);
	ALBEDO = col * peak * a;
	ALPHA = a;
}

shader_type spatial;
// 篝火/灯笼火焰面片：手绘火焰贴图（art/fx/flame.png）+ 滚动噪声侵蚀
// 向上舔卷 + 顶点摇曳 + 闪烁。柱面公告板（只绕 Y 朝向镜头，火焰保持竖直）。
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float phase = 0.0;
uniform float peak = 1.6;
uniform float alpha_mul = 1.0;

void vertex() {
	// 焰尖摇曳：UV.y=0 为焰尖，偏移随高度平方放大
	float sway = sin(TIME * 3.1 + phase * 6.2831) + 0.6 * sin(TIME * 5.7 + phase * 12.0);
	VERTEX.x += sway * pow(1.0 - UV.y, 2.0) * 0.045;
	vec3 world_pos = MODEL_MATRIX[3].xyz;
	vec3 to_cam = CAMERA_POSITION_WORLD - world_pos;
	to_cam.y = 0.0;
	vec3 fwd = normalize(to_cam);
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(right * sx, 0.0),
		vec4(0.0, sy, 0.0, 0.0),
		vec4(fwd, 0.0),
		vec4(world_pos, 1.0));
}

void fragment() {
	vec4 base = texture(tex, UV);
	// 噪声向上滚动侵蚀：焰尖先被撕碎，焰根保持完整
	float n = texture(noise_tex, vec2(UV.x * 1.6 + phase, UV.y * 1.1 + TIME * 0.45)).r;
	float n2 = texture(noise_tex, vec2(UV.x * 3.1 - phase, UV.y * 2.2 + TIME * 0.8)).g;
	float erode = smoothstep(0.0, 0.42, n * 0.65 + n2 * 0.35 + UV.y * 0.62);
	float flicker = 0.92 + 0.08 * sin(TIME * 11.0 + phase * 39.0)
		+ 0.05 * sin(TIME * 23.0 + phase * 71.0);
	float intensity = base.a * erode * alpha_mul;
	ALBEDO = base.rgb * peak * flicker * intensity;
	ALPHA = intensity;
}

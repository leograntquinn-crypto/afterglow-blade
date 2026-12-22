shader_type canvas_item;
// 暗角 + 颗粒（规格 C6.2：暗角强度 0.22、半径 0.65 起；颗粒 0.025）。
// 由 field_v5.gd 以 CanvasLayer(layer=0) 挂载，位于 3D 之上、HUD 之下。
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
uniform float vignette_strength = 0.22;
uniform float vignette_start = 0.65;
uniform float grain_amount = 0.025;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec4 c = texture(screen_texture, SCREEN_UV);
	vec2 d = SCREEN_UV - vec2(0.5);
	d.x *= 1.6; // 16:9 下近似圆形暗角
	float r = length(d) * 1.25;
	float vig = smoothstep(vignette_start, 1.15, r) * vignette_strength;
	c.rgb *= 1.0 - vig;
	float grain = hash(SCREEN_UV * vec2(1920.0, 1080.0) + fract(TIME) * 371.0) - 0.5;
	c.rgb += grain * grain_amount;
	COLOR = c;
}

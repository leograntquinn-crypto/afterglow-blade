shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// 四层 PBR：L0 雪 / L1 裂纹岩 / L2 冻土 / L3 枯草地（Texture2DArray）。
// 场景地图重做（2026-12-22）按规格 C2/C3 补齐此前缺失项：
// - 层间高度混合（height blend，过渡宽 0.08），禁止线性插值糊成一片；
// - 陡坡（>35°）岩石层三平面映射，消除拉伸条纹；
// - 四层法线/粗糙度按混合权重真混合（此前只绑了岩石法线+雪粗糙度）；
// - 冻溪冰面：splat B 高值区（wet）呈 pale-blue 冰、裂纹线、低粗糙度
//   菲涅尔反光，读得出是冻住的溪面而不是泥沟；
// - 宏观明暗噪声（40m 尺度 ±8%）消除平铺重复感；雪面微闪。
// 未提供贴图时 use_textures=false，以规格基色 fallback，不代表成品外观。
uniform bool use_textures = false;
uniform sampler2DArray albedo_array : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normal_array : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray rough_array : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D splat_map : filter_linear_mipmap, repeat_disable;
uniform float snow_amount = 1.0;
uniform float detail_scale = 0.4;
uniform float macro_scale = 0.025;
uniform bool debug_snowmask = false;

varying vec3 world_pos;
varying vec3 world_normal;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// 高度混合权重：weight + height 比较，过渡宽 depth（规格 C2: 0.08）。
vec4 height_blend(vec4 weights, vec4 heights, float depth) {
	vec4 h = weights + heights;
	float m = max(max(h.x, h.y), max(h.z, h.w)) - depth;
	vec4 b = max(h - vec4(m), vec4(0.0));
	return b / max(b.x + b.y + b.z + b.w, 1e-4);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 splat = texture(splat_map, UV);
	float n_macro = vnoise(world_pos.xz * macro_scale);
	float n_detail = vnoise(world_pos.xz * detail_scale);
	float slope = smoothstep(0.72, 0.86, world_normal.y);
	// wet：冻溪冰床（splat B 高值且平坦）。路径 B=0.85 也偏高，用更陡的
	// 阈值 + 冰床 B=0.95 把两者分开，路径只沾一点潮气光泽。
	float wet = smoothstep(0.80, 0.92, splat.b) * slope;
	float snow = clamp(smoothstep(0.26, 0.56, n_macro + 0.25 * n_detail) * slope * (1.0 - wet) * splat.r * snow_amount, 0.0, 1.0);
	// 宏观明暗（40m）+ 冷暖微变，杀平铺重复感（规格 C2）。
	float macro = 0.92 + 0.16 * vnoise(world_pos.xz * 0.025 + 31.7);
	vec3 macro_tint = mix(vec3(0.97, 0.99, 1.04), vec3(1.03, 1.0, 0.96),
		vnoise(world_pos.xz * 0.011 + 7.3));

	vec3 c_snow = vec3(0.74, 0.76, 0.80);
	vec3 c_rock = vec3(0.21, 0.22, 0.24);
	vec3 c_dirt = vec3(0.24, 0.20, 0.16);
	vec3 c_grass = vec3(0.30, 0.29, 0.18);
	vec3 col = c_rock * splat.g + c_dirt * splat.b + c_grass * splat.a;
	col = mix(col, c_snow, snow);
	ROUGHNESS = mix(0.85, 0.6, snow);
	SPECULAR = 0.35;

	if (use_textures) {
		vec2 duv = world_pos.xz * detail_scale;
		vec3 snow_t = texture(albedo_array, vec3(duv, 0.0)).rgb;
		vec3 rock_t = texture(albedo_array, vec3(duv, 1.0)).rgb;
		vec3 dirt_t = texture(albedo_array, vec3(duv, 2.0)).rgb;
		vec3 grass_t = texture(albedo_array, vec3(duv, 3.0)).rgb;
		// 陡坡三平面岩石（规格 C2：坡度 > 35°，即 N.y < 0.82）。
		float tri = smoothstep(0.86, 0.70, world_normal.y);
		if (tri > 0.001) {
			vec3 bw = pow(abs(world_normal), vec3(4.0));
			bw /= (bw.x + bw.y + bw.z);
			vec3 rock_tri = texture(albedo_array, vec3(world_pos.zy * detail_scale, 1.0)).rgb * bw.x
				+ texture(albedo_array, vec3(world_pos.xz * detail_scale, 1.0)).rgb * bw.y
				+ texture(albedo_array, vec3(world_pos.xy * detail_scale, 1.0)).rgb * bw.z;
			rock_t = mix(rock_t, rock_tri, tri);
		}
		// 雪 albedo 压到 0.72–0.78 冷色（规格 C2，防泛光成片发光）。
		snow_t = mix(vec3(0.72, 0.75, 0.82), snow_t * vec3(0.78, 0.81, 0.88), 0.55);
		rock_t *= 1.18;
		dirt_t *= 1.22;
		// 高度混合：以各层 albedo 亮度作高度代理（裂纹/土块凸起先露头）。
		vec4 w = vec4(snow * 1.35, splat.g, splat.b, splat.a);
		vec4 hgt = vec4(dot(snow_t, vec3(0.333)), dot(rock_t, vec3(0.333)),
			dot(dirt_t, vec3(0.333)), dot(grass_t, vec3(0.333)));
		vec4 bw4 = height_blend(w, hgt * 0.55, 0.08);
		col = snow_t * bw4.x + rock_t * bw4.y + dirt_t * bw4.z + grass_t * bw4.w;
		// 法线/粗糙度按同一权重混合。
		vec3 nrm = texture(normal_array, vec3(duv, 0.0)).rgb * bw4.x
			+ texture(normal_array, vec3(duv, 1.0)).rgb * bw4.y
			+ texture(normal_array, vec3(duv, 2.0)).rgb * bw4.z
			+ texture(normal_array, vec3(duv, 3.0)).rgb * bw4.w;
		NORMAL_MAP = normalize(nrm);
		NORMAL_MAP_DEPTH = 0.85;
		ROUGHNESS = texture(rough_array, vec3(duv, 0.0)).r * bw4.x
			+ texture(rough_array, vec3(duv, 1.0)).r * bw4.y
			+ texture(rough_array, vec3(duv, 2.0)).r * bw4.z
			+ texture(rough_array, vec3(duv, 3.0)).r * bw4.w;
		// 雪面微闪：细格 hash 闪点，只在雪层 + 近距离（mip 自然衰减）。
		float glint = step(0.997, hash(floor(world_pos.xz * 14.0))) * bw4.x;
		col += vec3(0.35, 0.38, 0.45) * glint;
	}

	// 冻溪冰面：pale blue + 裂纹线 + 低粗糙度。裂纹用两层 ridged 噪声。
	if (wet > 0.001) {
		float crack1 = 1.0 - abs(vnoise(world_pos.xz * 0.55) * 2.0 - 1.0);
		float crack2 = 1.0 - abs(vnoise(world_pos.xz * 1.7 + 13.1) * 2.0 - 1.0);
		float cracks = smoothstep(0.93, 0.995, crack1) * 0.7
			+ smoothstep(0.95, 0.998, crack2) * 0.45;
		float bubble = vnoise(world_pos.xz * 3.1);
		vec3 ice = mix(vec3(0.42, 0.52, 0.66), vec3(0.62, 0.71, 0.82),
			vnoise(world_pos.xz * 0.23 + 4.7));
		ice = mix(ice, vec3(0.85, 0.90, 0.97), clamp(cracks, 0.0, 1.0) * 0.8);
		ice *= 0.92 + 0.14 * bubble;
		col = mix(col, ice, wet);
		ROUGHNESS = mix(ROUGHNESS, 0.16 + 0.25 * clamp(cracks, 0.0, 1.0), wet);
		SPECULAR = mix(SPECULAR, 0.85, wet);
	}

	col *= macro * macro_tint;
	if (debug_snowmask) {
		ALBEDO = vec3(snow);
	} else {
		ALBEDO = col;
	}
}

shader_type canvas_item;

// AAA 九州水墨厚涂 GPU 地形与动态江河 Shader（彻底替代 2000 年低清像素地砖）
uniform sampler2D biome_map : filter_linear, repeat_disable;
uniform sampler2D hydro_map : filter_linear, repeat_disable;

uniform sampler2D tex_plains : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_loess : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_snow : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_jiangnan : filter_linear_mipmap, repeat_enable;

uniform vec2 world_size = vec2(6720.0, 10720.0);

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

// 双尺度旋转抗平铺采样，缩放任何倍率都看不到重复瓷砖感
vec3 sample_antitile(sampler2D tex, vec2 wpos, float tile_px) {
	vec2 uv1 = wpos / tile_px;
	vec2 uv2 = (mat2(vec2(0.8, -0.6), vec2(0.6, 0.8)) * wpos) / (tile_px * 2.17) + vec2(0.37, 0.71);
	vec3 c1 = texture(tex, uv1).rgb;
	vec3 c2 = texture(tex, uv2).rgb;
	float m = vnoise(wpos / (tile_px * 1.65));
	return mix(c1, c2, 0.35 + m * 0.25);
}

void fragment() {
	vec2 wpos = UV * world_size;
	vec4 bm = texture(biome_map, UV);
	vec4 hy = texture(hydro_map, UV);

	float w_loess = bm.r;
	float w_jn = bm.g;
	float w_snow = bm.b;
	float w_pl = bm.a;
	float w_sum = max(0.001, w_loess + w_jn + w_snow + w_pl);
	w_loess /= w_sum; w_jn /= w_sum; w_snow /= w_sum; w_pl /= w_sum;

	// 1. 四大生态手绘厚涂无缝贴图混合
	vec3 c_pl = sample_antitile(tex_plains, wpos, 520.0);
	vec3 c_lo = sample_antitile(tex_loess, wpos, 540.0);
	vec3 c_sn = sample_antitile(tex_snow, wpos, 500.0);
	vec3 c_jn = sample_antitile(tex_jiangnan, wpos, 520.0);
	vec3 land = c_pl * w_pl + c_lo * w_loess + c_sn * w_snow + c_jn * w_jn;

	// 宏观自然色斑变化（打破单调，呈现《三国志11》水墨山川晕染层次）
	float macro_n = vnoise(wpos / 680.0);
	float detail_n = vnoise(wpos / 95.0);
	land *= 0.90 + macro_n * 0.16 + (detail_n - 0.5) * 0.06;

	// 2. 山脉高程柔和坡面光照（左上暖阳 + 右下青墨阴影）
	vec2 texel = vec2(1.0 / 336.0, 1.0 / 536.0);
	float e_l = texture(hydro_map, UV - vec2(texel.x, 0.0)).b;
	float e_r = texture(hydro_map, UV + vec2(texel.x, 0.0)).b;
	float e_u = texture(hydro_map, UV - vec2(0.0, texel.y)).b;
	float e_d = texture(hydro_map, UV + vec2(0.0, texel.y)).b;
	float slope = (e_l - e_r) * 0.7 + (e_u - e_d) * 0.7;
	land *= clamp(1.0 + slope * 0.65, 0.78, 1.18);
	// 高地微带淡墨青石韵
	land = mix(land, land * vec3(0.84, 0.86, 0.82), smoothstep(0.28, 0.78, hy.b) * 0.35);

	// 3. 九州古道（暖赭石夯土官道 + 细碎石子质感，清晰贯通各城城门）
	float road_m = smoothstep(0.16, 0.52, hy.g);
	vec3 road_col = vec3(0.62, 0.53, 0.37) * (0.90 + detail_n * 0.22);
	road_col = mix(road_col, vec3(0.70, 0.71, 0.69), w_snow * 0.52);
	float road_edge = smoothstep(0.08, 0.22, hy.g) * (1.0 - road_m);
	land = mix(land, land * 0.84, road_edge * 0.50);
	land = mix(land, road_col, road_m * 0.84);

	// 4. AAA 动态流动江河与岸滩浅水（基于平滑 SDF）
	float sdf = hy.r + (vnoise(wpos / 65.0) - 0.5) * 0.032;
	// 湿润沙岸过渡带
	float shore = smoothstep(0.57, 0.495, sdf) * smoothstep(0.45, 0.495, sdf);
	vec3 sand_col = mix(vec3(0.58, 0.50, 0.36), vec3(0.68, 0.72, 0.74), w_snow * 0.65);
	land = mix(land, sand_col * (0.90 + detail_n * 0.16), shore * 0.72);

	// 水面本体（深黛青江心 -> 翡翠浅滩 -> 流动双层水波 + 阳光金鳞 + 白色岸浪）
	float water_mask = smoothstep(0.505, 0.478, sdf);
	if (water_mask > 0.001) {
		float depth = clamp((0.495 - sdf) / 0.38, 0.0, 1.0);
		vec2 wuv1 = wpos / 88.0 + vec2(TIME * 0.14, TIME * 0.07);
		vec2 wuv2 = wpos / 52.0 - vec2(TIME * 0.09, -TIME * 0.11);
		float rip1 = vnoise(wuv1);
		float rip2 = vnoise(wuv2);
		float ripple = rip1 * 0.6 + rip2 * 0.4;

		vec3 shallow_col = vec3(0.24, 0.46, 0.47);
		vec3 deep_col = vec3(0.10, 0.25, 0.34);
		vec3 wcol = mix(shallow_col, deep_col, smoothstep(0.0, 0.85, depth));
		// 水波明暗与暖阳金光波鳞
		wcol += vec3(0.08, 0.11, 0.10) * (ripple - 0.5);
		float glint = smoothstep(0.76, 0.90, rip1 * rip2 * 1.55);
		wcol += vec3(0.32, 0.28, 0.18) * glint;

		// 岸边柔和白沫涟漪
		float foam_wave = sin(sdf * 130.0 - TIME * 2.8 + rip1 * 5.0) * 0.5 + 0.5;
		float foam = smoothstep(0.42, 0.49, sdf) * smoothstep(0.505, 0.488, sdf) * (0.45 + 0.55 * foam_wave);
		wcol = mix(wcol, vec3(0.84, 0.89, 0.88), foam * 0.58);

		// 渡口浅滩石阶提示
		if (hy.a > 0.35 && road_m > 0.2) {
			wcol = mix(wcol, vec3(0.46, 0.46, 0.40), 0.38);
		}
		land = mix(land, wcol, water_mask);
	}

	// 5. 高空缓慢飘过的淡墨云影 + 宣纸细微纸纹
	float cloud = vnoise(wpos / 1150.0 + vec2(TIME * 0.012, TIME * 0.006));
	float cloud_sh = smoothstep(0.56, 0.84, cloud) * 0.11;
	land *= (1.0 - cloud_sh);

	float paper = (hash21(floor(wpos * 0.35)) - 0.5) * 0.018;
	land = clamp(land + vec3(paper), 0.0, 1.0);

	COLOR = vec4(land, 1.0);
}

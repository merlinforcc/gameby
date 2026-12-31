shader_type canvas_item;

// 国风水墨青绿山水调色 + 轻宣纸纤维 + 淡墨浮云 Shader
// 柔和消除老式 256 色地图的生硬颗粒感，赋予《三国志11》般的温润水墨山川质感
uniform float paper_strength : hint_range(0.0, 0.25) = 0.075;
uniform float cloud_strength : hint_range(0.0, 0.20) = 0.06;
uniform vec2 world_offset = vec2(0.0, 0.0);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	// 轻量 5 点软化采样，抚平 256 色抖动噪点同时保留建筑细节
	vec2 px = TEXTURE_PIXEL_SIZE * 0.65;
	vec4 c0 = texture(TEXTURE, UV);
	vec4 c1 = texture(TEXTURE, UV + vec2(px.x, 0.0));
	vec4 c2 = texture(TEXTURE, UV - vec2(px.x, 0.0));
	vec4 c3 = texture(TEXTURE, UV + vec2(0.0, px.y));
	vec4 c4 = texture(TEXTURE, UV - vec2(0.0, px.y));
	vec3 col = (c0.rgb * 4.0 + c1.rgb + c2.rgb + c3.rgb + c4.rgb) / 8.0;

	// 青绿宣纸水墨校色（微暖纸底、略微降低刺眼饱和、增强明暗层次）
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	vec3 ink_tint = mix(vec3(0.11, 0.13, 0.12), vec3(0.96, 0.93, 0.84), smoothstep(0.05, 0.95, lum));
	col = mix(col, col * vec3(0.96, 0.98, 0.90) * 0.78 + ink_tint * 0.28, 0.38);

	// 宣纸细微纤维纹理
	vec2 wp = (world_offset + UV * 512.0) * 0.08;
	float paper = noise(wp * 2.5) * 0.5 + noise(wp * 6.0) * 0.5;
	col += (paper - 0.5) * paper_strength;

	// 缓动淡墨高空云影
	vec2 cp = (world_offset + UV * 512.0) * 0.0022 + vec2(TIME * 0.012, TIME * 0.005);
	float cloud = smoothstep(0.48, 0.82, noise(cp) * 0.65 + noise(cp * 2.1) * 0.35);
	col = mix(col, col * 0.84 + vec3(0.06, 0.07, 0.06), cloud * cloud_strength);

	COLOR = vec4(clamp(col, 0.0, 1.0), c0.a);
}

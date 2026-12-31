shader_type canvas_item;

// 城池周边夯土空地（压在旧地图残影之上、城池原画之下），边缘带噪声柔和融入草地
uniform vec4 dirt_a : source_color = vec4(0.47, 0.40, 0.28, 1.0);
uniform vec4 dirt_b : source_color = vec4(0.36, 0.31, 0.21, 1.0);
uniform vec4 grass_tint : source_color = vec4(0.40, 0.42, 0.22, 1.0);
uniform float edge_soft = 0.16;
uniform float seed = 0.0;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21) + seed);
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			   mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < 5; k++) {
		v += a * vnoise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float ang = atan(uv.y, uv.x);
	float wob = (fbm(vec2(ang * 2.2, seed) + 3.0) - 0.5) * 0.16;
	float d = length(uv) + wob;
	float mask = 1.0 - smoothstep(1.0 - edge_soft - 0.08, 1.0 - 0.02, d);

	vec2 p = UV * vec2(18.0, 18.0);
	float n = fbm(p);
	float n2 = fbm(p * 3.1 + 7.0);
	vec3 col = mix(dirt_b.rgb, dirt_a.rgb, smoothstep(0.30, 0.75, n));
	col *= 0.90 + n2 * 0.18;
	// 外圈逐渐混入草色，避免硬边
	float rim = smoothstep(0.55, 0.98, d);
	col = mix(col, grass_tint.rgb, rim * 0.55);
	COLOR = vec4(col, mask);
}

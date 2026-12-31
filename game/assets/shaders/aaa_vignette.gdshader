shader_type canvas_item;

// 极轻度电影级暖阳暗角氛围（增强 16:9 画面纵深与史诗厚重感，绝不遮挡视线）
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv * vec2(0.88, 1.0));
	float vig = smoothstep(0.72, 1.38, r) * 0.28;
	COLOR = vec4(0.05, 0.04, 0.03, vig);
}

shader_type canvas_item;

// 阵营动态换色着色器：
// 识别 2.5D 预渲染精灵中的纯品红通道（R高、B高、G极低），
// 在保留原始 3D 渲染明暗层次的前提下替换为势力颜色。
uniform vec4 faction_color : source_color = vec4(0.18, 0.74, 0.35, 1.0);
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (tex.a < 0.01) {
		discard;
	}

	float magenta_strength = min(tex.r, tex.b) - tex.g;
	vec3 out_rgb = tex.rgb;
	if (magenta_strength > 0.25) {
		float shade = max(tex.r, tex.b);
		float mask = clamp((magenta_strength - 0.25) * 2.5, 0.0, 1.0);
		vec3 tinted = faction_color.rgb * (0.35 + 0.85 * shade);
		out_rgb = mix(out_rgb, tinted, mask);
	}

	// 受击/施法闪白反馈
	out_rgb = mix(out_rgb, vec3(1.0, 0.96, 0.85), flash_amount * 0.75);
	COLOR = vec4(out_rgb, tex.a);
}

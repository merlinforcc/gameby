shader_type canvas_item;

// 旋转淡金水墨云纹选中光晕 Shader（纤细雅致描金环）
uniform vec4 ring_color : source_color = vec4(0.96, 0.84, 0.42, 0.88);
uniform float pulse_speed = 2.0;

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	if (r > 1.0) {
		discard;
	}
	float ang = atan(uv.y, uv.x);
	float wave = sin(ang * 8.0 - TIME * pulse_speed) * 0.018;
	float ring = smoothstep(0.93 + wave, 0.88 + wave, r) * smoothstep(0.81 + wave, 0.86 + wave, r);
	float inner_ring = smoothstep(0.76, 0.73, r) * smoothstep(0.69, 0.72, r) * 0.35;
	float inner_glow = smoothstep(0.84, 0.25, r) * 0.10;
	float pulse = 0.85 + 0.15 * sin(TIME * 2.8);
	float alpha = clamp((ring * 0.92 + inner_ring + inner_glow) * pulse, 0.0, 1.0) * ring_color.a;
	vec3 col = mix(ring_color.rgb, vec3(1.0, 0.98, 0.84), ring * 0.50);
	COLOR = vec4(col, alpha);
}

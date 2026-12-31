shader_type canvas_item;

// 让手绘山峰/树丛底部边缘柔和淡入大地草坪与雪原，同时完整保留原画明亮暖阳色彩
void fragment() {
	float bottom_fade = 1.0 - smoothstep(0.84, 0.99, UV.y);
	float side_fade = 1.0 - smoothstep(0.42, 0.50, abs(UV.x - 0.5)) * smoothstep(0.60, 0.92, UV.y);
	COLOR.a *= mix(0.25, 1.0, bottom_fade) * mix(0.35, 1.0, side_fade);
}

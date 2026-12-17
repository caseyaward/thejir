shader_type canvas_item;
// Shimmer for highlight outlines: a soft gleam sweeps across the border
// and the whole outline pulses gently.
uniform vec2 rect_size = vec2(750.0, 1050.0);
uniform float speed = 0.55;
uniform float strength = 0.75;
varying vec2 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float d = (local_pos.x + local_pos.y) / (rect_size.x + rect_size.y);
	float t = fract(TIME * speed) * 1.6 - 0.3;
	float band = 1.0 - smoothstep(0.0, 0.09, abs(d - t));
	COLOR.rgb += band * strength;
	COLOR.rgb *= 0.88 + 0.16 * sin(TIME * 4.0);
}

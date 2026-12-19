shader_type canvas_item;
// Shows only a circle of the texture, with a soft edge.
uniform float softness = 0.012;
void fragment() {
	float d = distance(UV, vec2(0.5));
	// COLOR already holds the texture here; multiplying by it again darkens the picture.
	COLOR.a *= 1.0 - smoothstep(0.5 - softness, 0.5, d);
}

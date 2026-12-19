shader_type canvas_item;
// Aster coin: a bright band of light sweeps across the gold every few seconds.
uniform float speed = 0.32;
uniform float band = 0.13;
uniform float strength = 0.85;
uniform float offset = 0.0;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float t = fract(TIME * speed + offset) * 3.0 - 1.0;
	float d = abs((UV.x + UV.y * 0.55) - t);
	float s = smoothstep(band, 0.0, d);
	// Only the gold picks up the shine, not the white outline.
	float gold = clamp((c.r - c.b) * 2.0, 0.0, 1.0);
	c.rgb += vec3(1.0, 0.96, 0.78) * s * strength * gold;
	COLOR = c * COLOR;
}

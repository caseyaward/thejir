// Roguelike UI FX Pack — Card Hover Lift & Beat Pulse
// Engine: Godot 4.3+ / 4.7.2 (canvas_item — Control / TextureRect / Sprite2D)
// Primary Control: fill_amount (0.0 .. 1.0)
// Hover lift with hand-inked rune-tick rim breathing on the wind-up/snap/hold/drift beat plus rising ember sparks.
shader_type canvas_item;
render_mode blend_add;

uniform float fill_amount : hint_range(0.0, 1.0) = 0.88;
uniform vec4 primary_color : source_color = vec4(0.28, 0.84, 0.96, 1.0);
uniform vec4 secondary_color : source_color = vec4(0.16, 0.46, 0.78, 1.0);
uniform float intensity : hint_range(0.2, 2.5) = 1.3;
uniform float speed : hint_range(0.0, 6.0) = 1.25;
uniform float reduced_motion : hint_range(0.0, 1.0) = 0.0;

varying vec4 v_modulate;

const vec3 EMBER_CORE = vec3(1.0, 0.945, 0.839);

float hash21(vec2 p) {
	vec2 q = fract((p + vec2(137.41, 241.83)) * vec2(0.1031, 0.1030));
	q += dot(q, q.yx + 33.33);
	return fract((q.x + q.y) * q.x);
}

vec2 hash22(vec2 p) {
	float h1 = hash21(p + vec2(17.3, 41.9));
	float h2 = hash21(p + vec2(93.1, 12.7));
	return vec2(h1, h2);
}

float vnoise(vec2 p) {
	vec2 q = p + vec2(137.2, 241.7);
	vec2 i = floor(q);
	vec2 f = fract(q);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

// Trait 2: Flowing ridge-noise veins (never flat gradients)
float ridge_veins(vec2 p) {
	float sum = 0.0;
	float amp = 0.56;
	mat2 m = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 3; i++) {
		float r = 1.0 - abs(vnoise(p) * 2.0 - 1.0);
		sum += pow(r, 2.4) * amp;
		p = m * p * 2.08 + vec2(4.3, 7.1);
		amp *= 0.5;
	}
	return clamp(sum, 0.0, 1.0);
}

// Trait 2: Voronoi cellular fracture cracks (1.0 on veins, 0.0 inside cells)
float voronoi_cracks(vec2 p) {
	vec2 q = p + vec2(37.4, 81.2);
	vec2 n = floor(q);
	vec2 f = fract(q);
	float md1 = 8.0;
	float md2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = hash22(n + g);
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < md1) {
				md2 = md1;
				md1 = d;
			} else if (d < md2) {
				md2 = d;
			}
		}
	}
	float edge = sqrt(md2) - sqrt(md1);
	return smoothstep(0.18, 0.015, edge);
}

// Trait 3: Hand-inked stroke weight variation along an angle
float ink_weight(float ang) {
	return 1.0 + 0.18 * sin(ang * 5.0 + 0.7) + 0.12 * cos(ang * 11.0 - 1.3);
}

// Trait 3: Irregular hand-cut radial rune ticks (never sterile even dashes)
float rune_ticks(float ang, float count) {
	float warped = ang + 0.16 * sin(ang * 3.0 + 0.5) + 0.09 * cos(ang * 7.0 - 0.8);
	float cell = fract((warped / 6.28318530718) * count);
	float id = floor((warped / 6.28318530718) * count);
	float skip_mask = step(0.16, hash21(vec2(id, count)));
	return smoothstep(0.14, 0.03, abs(cell - 0.5)) * skip_mask;
}

// Trait 3: Thorned danger edge offset (small inward/outward barbs)
float thorn_offset(float ang, float count) {
	float s1 = abs(fract((ang / 6.28318530718) * count) - 0.5) * 2.0;
	float barb = pow(1.0 - s1, 2.2) - 0.32;
	float asym = 0.75 + 0.25 * sin(ang * 5.0 + 1.1);
	return barb * asym * 0.055;
}

// Trait 4: Signature ember spark — rises, drifts sideways, cools from #FFF1D6 to element colour
vec4 ember_sparks(vec2 uv, float scale, float t, vec3 elem_rim) {
	vec2 q = (uv + vec2(17.0, 29.0)) * scale;
	vec2 cell = floor(q);
	vec2 f = fract(q);
	vec3 col = vec3(0.0);
	float mask = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 nb = vec2(float(i), float(j));
			vec2 id = cell + nb;
			float h1 = hash21(id + vec2(11.7, 37.2));
			float h2 = hash21(id + vec2(61.3, 19.8));
			float h3 = hash21(id + vec2(83.9, 5.4));
			if (h3 > 0.58) {
				float life = fract(t * (0.42 + h2 * 0.35) + h1);
				float drift_x = sin(life * 5.2 + h1 * 6.28318) * 0.22;
				float rise_y = 0.85 - life * 0.85;
				vec2 pos = nb + vec2(0.25 + h1 * 0.5 + drift_x, rise_y);
				float rad = mix(0.11, 0.04, life);
				float d = length(f - pos);
				float sp = smoothstep(rad, rad * 0.2, d) * smoothstep(0.0, 0.12, life) * smoothstep(1.0, 0.25, life);
				vec3 sp_col = mix(EMBER_CORE, elem_rim, smoothstep(0.12, 0.78, life));
				col += sp_col * sp;
				mask = max(mask, sp);
			}
		}
	}
	return vec4(col, mask);
}

// Trait 5: The EmberForge motion beat — wind-up (0..0.15), snap (0.15..0.24), hold (0.24..0.44), drift (0.44..1.0)
float ember_beat(float p) {
	float x = clamp(p, 0.0, 1.0);
	if (x < 0.15) {
		return mix(0.0, 0.12, smoothstep(0.0, 0.15, x));
	} else if (x < 0.24) {
		return mix(0.12, 1.0, smoothstep(0.15, 0.24, x));
	} else if (x < 0.44) {
		return mix(1.0, 0.92, (x - 0.24) / 0.20);
	}
	float d = (x - 0.44) / 0.56;
	return 0.92 * pow(1.0 - d, 1.85);
}

// Cel-step quantizer (default 3..5 steps; smooth when steps < 1.5)
float cel_band(float v, float steps) {
	if (steps < 1.5) {
		return clamp(v, 0.0, 1.0);
	}
	float s = floor(steps + 0.5);
	float q = floor(clamp(v, 0.0, 0.999) * s) / max(1.0, s - 1.0);
	return mix(q, clamp(v, 0.0, 1.0), 0.14);
}

float sd_round_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + vec2(r);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	float rm = clamp(reduced_motion, 0.0, 1.0);
	float t = TIME * speed * mix(1.0, 0.25, rm);
	float f = clamp(fill_amount, 0.0, 1.0);
	float beat = mix(ember_beat(fract(t * 0.55)), 0.62, rm);
	float bob = (beat - 0.35) * 0.018 * f * (1.0 - rm);
	float sc = mix(1.0, 0.93, f);
	vec2 centered = (UV - vec2(0.5)) * sc + vec2(0.5, 0.5 + 0.025 * f + bob);
	float in_bounds = step(0.0, centered.x) * step(centered.x, 1.0) * step(0.0, centered.y) * step(centered.y, 1.0);
	vec4 base_tex = texture(TEXTURE, clamp(centered, vec2(0.0), vec2(1.0))) * v_modulate;
	vec2 p = centered * 2.0 - 1.0;
	float ang = atan(p.y, p.x);
	float d = sd_round_box(p, vec2(0.84, 0.88), 0.08);
	float rim = smoothstep(0.095 * ink_weight(ang), 0.0, abs(d)) * (0.45 + 0.55 * beat);
	float ticks = rune_ticks(ang, 14.0) * smoothstep(0.11, 0.01, abs(d + 0.02));
	float aura = smoothstep(0.16, 0.0, max(d, 0.0)) * step(0.0, d) * (0.45 + 0.55 * beat);
	vec4 sp = ember_sparks(UV, 7.0, t, primary_color.rgb);
	vec3 glow = mix(secondary_color.rgb, primary_color.rgb, clamp(rim, 0.0, 1.0));
	glow = mix(glow, EMBER_CORE, smoothstep(0.045, 0.0, abs(d)) * (0.55 + 0.45 * beat));
	vec3 out_rgb = base_tex.rgb * (1.0 + 0.07 * f * beat) + (glow * (rim + ticks * 0.55) + sp.rgb * (rim + aura) * 1.1) * intensity * f * 0.9;
	float out_a = clamp(max(base_tex.a * in_bounds, (aura * 0.72 + sp.a * aura) * f), 0.0, 1.0);
	COLOR = vec4(out_rgb, out_a);
}

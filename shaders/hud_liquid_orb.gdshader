// Roguelike UI FX Pack — HUD Cel-Stepped Liquid Orb
// Engine: Godot 4.3+ / 4.7.2 (canvas_item — Control / TextureRect / Sprite2D)
// Primary Control: fill_amount (0.0 .. 1.0)
// Cel-stepped liquid orb (default 4 bands, smooth at 0) with flowing ridge veins, hand-inked rune ring, cream meniscus & ember sparks.
shader_type canvas_item;

uniform float fill_amount : hint_range(0.0, 1.0) = 0.72;
uniform vec4 primary_color : source_color = vec4(0.9, 0.18, 0.14, 1.0);
uniform vec4 secondary_color : source_color = vec4(0.3, 0.04, 0.08, 1.0);
uniform float cel_steps : hint_range(0.0, 6.0) = 4.0;
uniform float intensity : hint_range(0.3, 2.5) = 1.28;
uniform float speed : hint_range(0.0, 4.0) = 1.15;
uniform float detail : hint_range(1.5, 8.0) = 3.4;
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
	vec2 p = vec2(UV.x * 2.0 - 1.0, (1.0 - UV.y) * 2.0 - 1.0);
	float r = length(p);
	float ang = atan(p.y, p.x);
	float rm = clamp(reduced_motion, 0.0, 1.0);
	float t = TIME * speed * mix(1.0, 0.25, rm);
	float f = clamp(fill_amount, 0.0, 1.0);
	float sphere = smoothstep(0.84, 0.81, r);
	float fill_y = mix(-0.87, 0.87, f);
	float wave = (sin(p.x * 5.2 + t * 3.5) * 0.048 + sin(p.x * 9.2 - t * 4.8) * 0.020) * sin(f * 3.14159265) * mix(1.0, 0.20, rm);
	float liquid = smoothstep(fill_y + wave + 0.020, fill_y + wave - 0.020, p.y) * sphere;
	float meniscus = exp(-abs(p.y - (fill_y + wave)) * 34.0) * sphere * smoothstep(0.01, 0.08, f) * smoothstep(0.99, 0.92, f);
	float veins = ridge_veins(p * detail - vec2(0.0, t * 0.65));
	float shade_raw = clamp(0.24 + veins * 0.62 + (p.y + 0.78) * 0.28, 0.0, 1.0);
	float shade = cel_band(shade_raw, cel_steps);
	vec4 sp = ember_sparks(UV, 5.8, t * 0.9, primary_color.rgb);
	float ink_rim = smoothstep(0.055 * ink_weight(ang), 0.010, abs(r - 0.82));
	float ticks = rune_ticks(ang, 16.0) * smoothstep(0.08, 0.015, abs(r - 0.85));
	float spec1 = smoothstep(0.24, 0.05, length(p - vec2(-0.30, 0.32))) * 0.72 * sphere;
	float spec2 = smoothstep(0.10, 0.02, length(p - vec2(-0.15, 0.47))) * 0.45 * sphere;
	vec3 liq_col = mix(secondary_color.rgb, primary_color.rgb, shade);
	liq_col = mix(liq_col, EMBER_CORE, smoothstep(0.78, 0.98, veins) * 0.35);
	vec3 col = mix(vec3(0.06, 0.05, 0.10), liq_col * intensity * 0.92, liquid);
	col += EMBER_CORE * (meniscus * 0.95 + (spec1 + spec2) * 0.75 + ticks * 0.55) + sp.rgb * liquid * 0.95 + mix(primary_color.rgb, EMBER_CORE, 0.55) * ink_rim * 0.72;
	float alpha = clamp(max(max(sphere * 0.28, liquid), max(ink_rim * 0.94, ticks * 0.85)) + spec1 * 0.6, 0.0, 1.0);
	COLOR = vec4(col * v_modulate.rgb, alpha * v_modulate.a);
}

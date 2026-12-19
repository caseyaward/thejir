// Roguelike UI FX Pack — HUD Damage Pop (Beat & Crit Burst)
// Engine: Godot 4.3+ / 4.7.2 (canvas_item — Control / TextureRect / Sprite2D)
// Primary Control: progress (0.0 .. 1.0)
// Wind-up/snap/hold/drift damage pop with warm cream flash, thorned crit shock-ring, and drifting ember sparks.
shader_type canvas_item;

uniform float progress : hint_range(0.0, 1.0) = 0.24;
uniform vec4 primary_color : source_color = vec4(1.0, 0.945, 0.839, 1.0);
uniform vec4 secondary_color : source_color = vec4(0.96, 0.3, 0.14, 1.0);
uniform float intensity : hint_range(0.3, 2.5) = 1.48;
uniform float crit_mode : hint_range(0.0, 1.0) = 0.0;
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
	float p_val = clamp(progress, 0.0, 1.0);
	float crit = clamp(crit_mode, 0.0, 1.0);
	// Wind-up coil (0..0.15), snap overshoot (0.15..0.24), hold (0.24..0.44), drift (0.44..1.0)
	float beat = ember_beat(p_val);
	float raw_scale = p_val < 0.15
		? mix(0.72, 0.58, smoothstep(0.0, 0.15, p_val))
		: mix(0.84, 1.18 + crit * 0.24, beat);
	float scale = mix(raw_scale, mix(0.92, 1.05 + crit * 0.08, smoothstep(0.0, 0.35, p_val)), rm);
	float rise = smoothstep(0.14, 1.0, p_val) * (0.16 + crit * 0.05) * mix(1.0, 0.45, rm);
	float shake = sin(p_val * 58.0) * exp(-max(0.0, p_val - 0.14) * 8.0) * step(0.14, p_val) * 0.032 * crit * (1.0 - rm);
	vec2 uv = (UV - vec2(0.5 + shake, 0.56 - rise)) / max(0.28, scale) + vec2(0.5);
	float in_bounds = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
	vec4 base_tex = texture(TEXTURE, clamp(uv, vec2(0.0), vec2(1.0))) * v_modulate;
	float snap_flash = mix(exp(-abs(p_val - 0.20) * 18.0), exp(-abs(p_val - 0.26) * 5.5) * 0.65, rm);
	float fade = smoothstep(1.0, 0.62, p_val);
	vec2 cp = UV * 2.0 - 1.0;
	float ang = atan(cp.y, cp.x);
	float thorn_r = length(cp) + thorn_offset(ang, 12.0) * crit;
	float burst_ring = exp(-abs(thorn_r - smoothstep(0.14, 0.85, p_val) * 0.72) * 24.0) * (1.0 - p_val) * step(0.14, p_val) * crit;
	vec4 sp = ember_sparks(UV, 6.5, p_val * mix(2.2, 0.65, rm), secondary_color.rgb) * step(0.15, p_val);
	vec3 num_col = mix(secondary_color.rgb, primary_color.rgb, clamp(0.45 + snap_flash * 0.55, 0.0, 1.0));
	num_col = mix(num_col, EMBER_CORE, clamp(snap_flash * 0.9, 0.0, 1.0));
	vec3 burst_col = mix(secondary_color.rgb, EMBER_CORE, smoothstep(0.4, 0.9, burst_ring));
	vec3 out_rgb = base_tex.rgb * num_col * (1.0 + snap_flash * intensity * 0.7) + (burst_col * burst_ring + sp.rgb * (0.45 + 0.55 * crit)) * intensity;
	float out_a = clamp(max(max(base_tex.a * in_bounds, burst_ring * 0.88), sp.a * 0.75 * crit), 0.0, 1.0) * fade;
	COLOR = vec4(out_rgb, out_a);
}

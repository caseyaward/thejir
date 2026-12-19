// Roguelike UI FX Pack — Card Elemental Vein Dissolve
// Engine: Godot 4.3+ / 4.7.2 (canvas_item — Control / TextureRect / Sprite2D)
// Primary Control: progress (0.0 .. 1.0)
// Voronoi-vein fracture dissolve on the wind-up/snap/hold/drift beat: cream ember core, element rim, drifting sparks.
shader_type canvas_item;

uniform float progress : hint_range(0.0, 1.0) = 0.44;
uniform vec4 primary_color : source_color = vec4(0.98, 0.36, 0.08, 1.0);
uniform vec4 secondary_color : source_color = vec4(0.58, 0.12, 0.04, 1.0);
uniform float edge_width : hint_range(0.03, 0.26) = 0.12;
uniform float intensity : hint_range(0.3, 3.0) = 1.7;
uniform float detail : hint_range(2.0, 12.0) = 5.5;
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
	vec2 uv = UV;
	vec4 base_tex = texture(TEXTURE, uv) * v_modulate;
	float rm = clamp(reduced_motion, 0.0, 1.0);
	float p_val = clamp(progress, 0.0, 1.0);
	// Wind-up pre-glow (0..0.15) heats fracture veins before snap dissolve & long ember drift
	float burn_p = mix(smoothstep(0.12, 0.96, p_val), p_val, rm);
	float veins = ridge_veins(uv * detail + vec2(1.7, 3.3));
	float cracks = voronoi_cracks(uv * (detail * 0.85));
	float grad = clamp(veins * 0.62 + (1.0 - cracks) * 0.22 + uv.y * 0.16, 0.0, 1.0);
	float ew = max(0.02, edge_width);
	float thresh = mix(-ew, 1.0 + ew, burn_p);
	float body = smoothstep(thresh - 0.015, thresh + 0.015, grad);
	float is_active = step(0.005, p_val) * step(p_val, 0.995);
	float preheat = smoothstep(0.0, 0.15, p_val) * smoothstep(0.32, 0.14, p_val) * cracks * mix(1.0, 0.45, rm);
	float burn_band = smoothstep(ew, 0.0, abs(grad - thresh)) * is_active;
	float hot_core = smoothstep(ew * 0.40, 0.0, abs(grad - thresh)) * is_active;
	vec3 rim_col = mix(secondary_color.rgb, primary_color.rgb, smoothstep(ew, ew * 0.28, abs(grad - thresh)));
	vec3 edge_col = mix(rim_col, EMBER_CORE, clamp(hot_core + preheat * 0.6, 0.0, 1.0)) * intensity;
	vec4 sp = ember_sparks(uv, detail * 1.35, p_val * mix(2.4, 0.65, rm), primary_color.rgb);
	float spark_zone = smoothstep(ew * 2.2, 0.0, abs(grad - thresh)) * is_active;
	vec3 out_rgb = mix(base_tex.rgb, edge_col, clamp(burn_band * 1.15 + preheat * 0.75, 0.0, 1.0)) + sp.rgb * spark_zone * intensity;
	float out_a = base_tex.a * clamp(max(max(body, burn_band), sp.a * spark_zone), 0.0, 1.0);
	COLOR = vec4(out_rgb, out_a);
}

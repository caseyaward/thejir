// Roguelike UI FX Pack — Card Rarity Seal (Form-Driven Tiers)
// Engine: Godot 4.3+ / 4.7.2 (canvas_item — Control / TextureRect / Sprite2D)
// Primary Control: fill_amount (0.0 .. 1.0)
// Rarity expressed through form (rarity_tier 0..4): inked rim -> rune ticks -> veins -> extra ring -> ember core & dense sparks. Uses glow_pad so outer glow & sparks spill cleanly past the card edges without clipping.
shader_type canvas_item;
render_mode blend_add;

uniform float fill_amount : hint_range(0.0, 1.0) = 0.9;
uniform float rarity_tier : hint_range(0.0, 4.0) = 4.0;
uniform vec4 primary_color : source_color = vec4(0.98, 0.62, 0.16, 1.0);
uniform vec4 secondary_color : source_color = vec4(0.76, 0.32, 0.1, 1.0);
uniform float intensity : hint_range(0.2, 2.5) = 1.25;
uniform float speed : hint_range(0.0, 5.0) = 1.4;
uniform float border_width : hint_range(0.02, 0.16) = 0.06;
uniform float glow_pad : hint_range(0.0, 0.28) = 0.1;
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
	float pad = clamp(glow_pad, 0.0, 0.28);
	float inv_scale = 1.0 / max(0.35, 1.0 - pad * 2.0);
	vec2 card_uv = (uv - vec2(0.5)) * inv_scale + vec2(0.5);
	float in_card = step(0.0, card_uv.x) * step(card_uv.x, 1.0) * step(0.0, card_uv.y) * step(card_uv.y, 1.0);
	vec4 base_tex = texture(TEXTURE, clamp(card_uv, vec2(0.0), vec2(1.0))) * v_modulate * in_card;
	float rm = clamp(reduced_motion, 0.0, 1.0);
	float t = TIME * speed * mix(1.0, 0.25, rm);
	float f = clamp(fill_amount, 0.0, 1.0);
	float tier = clamp(rarity_tier, 0.0, 4.0);
	vec2 p = card_uv * 2.0 - 1.0;
	float ang = atan(p.y, p.x);
	float w_ink = ink_weight(ang);
	float d_outer = sd_round_box(p, vec2(0.85, 0.89), 0.08);
	float d_inner = sd_round_box(p, vec2(0.75, 0.79), 0.06);
	float bw = max(0.015, border_width) * w_ink;
	float beat = mix(0.55 + 0.45 * ember_beat(fract(t * 0.35)), 0.78, rm);

	// Smooth fade to zero before the outer quad edge so the spilling glow never cuts flat
	vec2 quad_p = abs(uv * 2.0 - 1.0);
	float quad_fade = smoothstep(1.0, 0.84, max(quad_p.x, quad_p.y));

	// Tier 0+: Asymmetric border seal — tight inward falloff (keeps card title clean!) + generous outward spill
	float bw_asym = d_outer < 0.0 ? bw * 0.28 : bw * 0.92;
	float rim1 = exp(-abs(d_outer) / max(0.008, bw_asym)) * quad_fade;
	float spill_reach = bw * (2.2 + tier * 0.65);
	float outer_aura = exp(-max(d_outer, 0.0) / max(0.035, spill_reach * 0.50)) * smoothstep(spill_reach * 1.35, 0.0, max(d_outer, 0.0)) * step(-0.012, d_outer) * quad_fade;

	// Tier 1+: Hand-cut irregular rune ticks along the outer brass border
	float tick_presence = smoothstep(0.4, 1.1, tier);
	float tick_count = mix(6.0, 26.0, tier / 4.0);
	float ticks = rune_ticks(ang, tick_count) * smoothstep(bw * 1.15, 0.01, abs(d_outer)) * tick_presence * quad_fade;

	// Tier 2+: Flowing ridge veins hugging the outer margin & spilling into the aura (not over card text)
	float vein_presence = smoothstep(1.3, 2.2, tier);
	float veins = ridge_veins(card_uv * 5.0 + vec2(t * 0.2, t * 0.32)) * smoothstep(0.14 + tier * 0.035, 0.0, abs(d_outer - 0.03)) * step(-0.04, d_outer) * vein_presence * quad_fade;

	// Tier 3+: Second crisp inner inked hairline seal
	float ring2_presence = smoothstep(2.4, 3.1, tier);
	float rim2 = smoothstep(0.022 * w_ink, 0.005, abs(d_inner)) * ring2_presence * in_card;

	// Tier 2..4: Rising ember sparks spilling freely past the card border
	float spark_presence = smoothstep(1.2, 2.2, tier);
	vec4 sp1 = ember_sparks(uv, 6.2, t, primary_color.rgb);
	vec4 sp2 = ember_sparks(uv + vec2(0.37, 0.21), 10.0, t * 1.25, primary_color.rgb) * smoothstep(2.5, 3.8, tier);
	float spark_zone = clamp(rim1 * 0.65 + outer_aura * 1.35, 0.0, 1.0) * step(-0.03, d_outer) * quad_fade;
	vec3 sparks_rgb = (sp1.rgb + sp2.rgb * 0.85) * spark_zone * spark_presence;

	// Tier 4: Brightening #FFF1D6 ember core + outer corner crown flares (stays clear of title)
	float core_boost = smoothstep(2.8, 4.0, tier);
	float corner_mask = smoothstep(0.42, 0.88, abs(p.x) * abs(p.y));
	float corners = corner_mask * (rim1 * 0.55 + outer_aura * 0.90) * step(-0.015, d_outer) * core_boost * quad_fade;
	float orbit = 0.55 + 0.45 * sin(ang * 2.0 - t * 2.4);

	float energy = rim1 * (0.48 + 0.36 * orbit * beat) + outer_aura * (0.42 + 0.26 * beat) + ticks * 0.65 + veins * 0.58 + rim2 * 0.48 + corners * 0.78;
	vec3 rim_col = mix(secondary_color.rgb, primary_color.rgb, clamp(energy * 0.85, 0.0, 1.0));
	vec3 hot_col = mix(rim_col, EMBER_CORE, clamp(smoothstep(0.65, 1.35, energy) * (0.35 + 0.50 * core_boost) + ticks * 0.40, 0.0, 1.0));
	vec3 out_rgb = base_tex.rgb + (hot_col * energy + sparks_rgb * 1.15) * intensity * f;
	float spill_a = (outer_aura * 0.84 + rim1 * 0.62 + corners * 0.48 + (sp1.a + sp2.a * 0.7) * spark_zone * spark_presence) * f;
	float out_a = clamp(max(base_tex.a, spill_a), 0.0, 1.0);
	COLOR = vec4(out_rgb, out_a);
}

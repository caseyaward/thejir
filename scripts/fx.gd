class_name Fx
extends RefCounted
## Helpers for the Roguelike UI FX shaders (shaders/*.gdshader, by Miacat Studios).
## Glows that sit around a card use the additive copies in shaders/overlay/, drawn on a
## black ColorRect, so only the glow shows and the card underneath stays untouched.

const OVERLAY_DIR := "res://shaders/overlay/"
const SHADER_DIR := "res://shaders/"

static func shader(path: String) -> Shader:
	return load(path)    # ResourceLoader caches it


static func material(name: String, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader(SHADER_DIR + name + ".gdshader")
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


## A glow ring around a card of card_size (child of the card, at its top-left).
## kind: card_select_glow, card_hover_pulse or card_rarity_glow. The shaders draw their
## frame at 85% x 89% of the quad, so the quad is enlarged to put the frame on the card edge.
static func ring(kind: String, card_size: Vector2, params := {}) -> ColorRect:
	var m := ShaderMaterial.new()
	m.shader = shader(OVERLAY_DIR + kind + "_add.gdshader")
	for k in params:
		m.set_shader_parameter(k, params[k])
	var inv := 1.0
	if kind == "card_rarity_glow":
		var pad: float = params.get("glow_pad", 0.1)
		inv = 1.0 / maxf(0.35, 1.0 - pad * 2.0)
	var osz := card_size * inv / Vector2(0.85, 0.89)
	var r := ColorRect.new()
	r.color = Color(0, 0, 0, 1)
	r.size = osz
	r.position = -(osz - card_size) / 2.0
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.material = m
	return r


static func set_ring_color(r: CanvasItem, col: Color) -> void:
	var m := r.material as ShaderMaterial
	m.set_shader_parameter("primary_color", col)
	m.set_shader_parameter("secondary_color", col.darkened(0.55))


## Rarity seal colours and tiers (form-driven: more runes, veins and sparks per tier).
static func rarity_params(rarity: String) -> Dictionary:
	match rarity:
		"Uncommon":
			return {"rarity_tier": 1.0, "primary_color": Color(0.24, 0.86, 0.54), "secondary_color": Color(0.1, 0.44, 0.32), "intensity": 1.12}
		"Rare":
			return {"rarity_tier": 2.0, "primary_color": Color(0.24, 0.68, 0.98), "secondary_color": Color(0.12, 0.3, 0.68), "intensity": 1.2}
		"Very Rare":
			return {"rarity_tier": 3.0, "primary_color": Color(0.76, 0.34, 0.98), "secondary_color": Color(0.42, 0.14, 0.68), "intensity": 1.26}
		"Legendary":
			return {"rarity_tier": 4.0, "primary_color": Color(0.98, 0.56, 0.14), "secondary_color": Color(0.76, 0.24, 0.08), "intensity": 1.32}
	return {}

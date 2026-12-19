class_name Aster
extends RefCounted
## The Aster currency mark: a gold "A" with a white outline and a sweeping shine.

const TEX := preload("res://assets/ui/aster.png")


## The icon on its own, sz pixels square.
static func icon(sz: float) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = TEX
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(sz, sz)
	tr.size = Vector2(sz, sz)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/aster_shine.gdshader")
	m.set_shader_parameter("offset", randf())
	tr.material = m
	return tr


## Icon followed by an amount, e.g. [A] 1,250. Returns the row; its label is child 1.
static func amount(text: String, font_size: int, col := Color.WHITE) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(font_size * 0.22))
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon(font_size * 1.15))
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", maxi(6, font_size / 6))
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(l)
	return row


## Text for the player's balance ("Unlimited" in Dev Mode).
static func balance_text() -> String:
	return "Unlimited" if Profile.dev_mode() else Profile.fmt(Profile.asters())

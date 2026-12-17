class_name CardView
extends Control
## Visual for one card. Works at 750x1050 (the art's size) and is scaled to fit.
##
## The card art has the Power number printed on the red axe (top right).
## When the card's current Power differs from the printed number, a new
## number is painted over the axe so the axe always shows the live Power.

signal clicked(view: CardView)
signal hovered(view: CardView)
signal unhovered(view: CardView)

const CARD_SIZE := Vector2(750, 1050)
## Where the printed number sits on the axe, in art pixels.
const AXE_NUMBER_RECT := Rect2(588, 16, 136, 134)
const AXE_RED := Color("a3161c")
const AXE_DARK := Color("4a0608")
const UP_COLOR := Color("c6ffb8")      # number tint when Power went up
const DOWN_COLOR := Color("ffc0b0")    # number tint when Power went down

var data: Dictionary = {}
var inst = null                        # the game's CardInst this view shows (optional)
var current_power: int = 0
var printed_power: int = 0
var conquered := false

var _art: TextureRect
var _fallback: Control
var _badge: Panel
var _badge_label: Label
var _back: TextureRect
var _highlight: Panel
var _protect_tag: Label
var _silver: Panel
var _plus_token: Panel
var _minus_token: Panel
var plus := 0
var minus := 0
var is_protected := false
var _has_art := false
var draggable := false                 # hand cards can be dragged onto the board
var lift_on_hover := true
var _shadow: Panel
var _glow: Panel
var _base_pos := Vector2.ZERO          # where fit_to put the card (before hover lift / shakes)
var _base_scale := Vector2.ONE
var _lifted := false
var _drag_dimmed := false
var _fx_busy := false                  # an animation owns position/scale right now

const SHIMMER := preload("res://shaders/shimmer.gdshader")


## Gives an outline Panel the shimmering gleam (used for highlights and outlines).
static func add_shimmer(panel: CanvasItem, rect_size: Vector2, strength := 0.75) -> void:
	var m := ShaderMaterial.new()
	m.shader = SHIMMER
	m.set_shader_parameter("rect_size", rect_size)
	m.set_shader_parameter("strength", strength)
	panel.material = m


func _init() -> void:
	size = CARD_SIZE
	custom_minimum_size = CARD_SIZE
	pivot_offset = CARD_SIZE / 2.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	mouse_entered.connect(func():
		_set_lift(true)
		hovered.emit(self))
	mouse_exited.connect(func():
		_set_lift(false)
		unhovered.emit(self))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		clicked.emit(self)
		accept_event()


## Fit the card inside a box (keeps the card's proportions, centered).
func fit_to(rect: Rect2) -> void:
	var s: float = min(rect.size.x / CARD_SIZE.x, rect.size.y / CARD_SIZE.y)
	scale = Vector2(s, s)
	# Pivot in the centre so flips, shakes and lifts happen around the middle.
	pivot_offset = CARD_SIZE / 2.0
	var top_left := rect.position + (rect.size - CARD_SIZE * s) / 2.0
	position = top_left - pivot_offset * (1.0 - s)
	_base_pos = position
	_base_scale = scale
	_lifted = false
	z_index = 0
	if _shadow:
		_shadow.visible = false


## The rectangle this card covers on screen (in its parent's space).
func screen_rect() -> Rect2:
	return Rect2(_base_pos + pivot_offset * (1.0 - _base_scale.x), CARD_SIZE * _base_scale.x)


# --- hover lift ----------------------------------------------------------------

func _set_lift(on: bool) -> void:
	if not lift_on_hover or mouse_filter == Control.MOUSE_FILTER_IGNORE or _fx_busy or not is_inside_tree():
		return
	if on == _lifted:
		return
	_lifted = on
	z_index = 5 if on else 0
	_shadow.visible = true
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var up := Vector2(0, -CARD_SIZE.y * _base_scale.y * 0.07)
	tw.tween_property(self, "position", _base_pos + (up if on else Vector2.ZERO), 0.14)
	tw.tween_property(self, "scale", _base_scale * (1.06 if on else 1.0), 0.14)
	tw.tween_property(_shadow, "modulate:a", 1.0 if on else 0.0, 0.14)


# --- drag from hand -------------------------------------------------------------------

func _get_drag_data(_at: Vector2) -> Variant:
	if not draggable:
		return null
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ghost := CardView.new()
	ghost.setup(data)
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.lift_on_hover = false
	var w := CARD_SIZE * _base_scale.x
	ghost.fit_to(Rect2(-w / 2.0, w))
	ghost.rotation = 0.06
	ghost.modulate = Color(1, 1, 1, 0.92)
	ghost._shadow.visible = true
	ghost._shadow.modulate.a = 1.0
	holder.add_child(ghost)
	set_drag_preview(holder)
	modulate.a = 0.35
	_drag_dimmed = true
	return {"card_view": self, "inst": inst}


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and _drag_dimmed:
		_drag_dimmed = false
		modulate.a = 1.0


# --- effects ---------------------------------------------------------------------

## Gold glow and a short shake (Power went up).
func fx_empower() -> void:
	_glow_flash(Color(1.0, 0.82, 0.25), Color(1.35, 1.25, 0.8))
	_shake(1.0, 7.0, 0.9)


## Red tint and a fast shiver (Power went down).
func fx_weaken() -> void:
	_glow_flash(Color(0.95, 0.15, 0.15), Color(1.35, 0.7, 0.7))
	_shake(0.7, 4.0, 2.2)


func _glow_flash(glow_col: Color, tint: Color) -> void:
	var sb := _glow.get_theme_stylebox("panel") as StyleBoxFlat
	sb.border_color = glow_col
	sb.shadow_color = Color(glow_col.r, glow_col.g, glow_col.b, 0.85)
	_glow.visible = true
	_glow.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_glow, "modulate:a", 1.0, 0.15)
	tw.parallel().tween_property(_art, "modulate", tint, 0.15)
	tw.parallel().tween_property(_back, "modulate", tint, 0.15)
	tw.tween_interval(0.6)
	tw.tween_property(_glow, "modulate:a", 0.0, 0.35)
	tw.parallel().tween_property(_art, "modulate", Color.WHITE, 0.35)
	tw.parallel().tween_property(_back, "modulate", Color.WHITE, 0.35)
	tw.tween_callback(func(): _glow.visible = false)


## Shakes around the card's resting spot. amp is in screen pixels.
func _shake(duration: float, amp: float, freq_scale: float) -> void:
	var steps := int(duration / 0.05)
	var tw := create_tween()
	var k: float = amp
	for i in steps:
		var fade := 1.0 - float(i) / steps
		var off: Vector2 = Vector2(randf_range(-1, 1), randf_range(-0.5, 0.5)) * k * fade
		tw.tween_property(self, "rotation", randf_range(-0.03, 0.03) * fade * freq_scale, 0.05 / freq_scale * 2.0)
		tw.parallel().tween_property(self, "position", _rest_pos() + off, 0.05 / freq_scale * 2.0)
	tw.tween_property(self, "rotation", 0.0, 0.05)
	tw.parallel().tween_property(self, "position", _rest_pos(), 0.05)


func _rest_pos() -> Vector2:
	return _base_pos + (Vector2(0, -CARD_SIZE.y * _base_scale.y * 0.07) if _lifted else Vector2.ZERO)


## Flips the card over (to its back when conquered, to its face when restored).
func flip_to(on: bool) -> void:
	if not is_inside_tree():
		set_conquered(on)
		return
	_fx_busy = true
	var sx := scale.x
	var tw := create_tween()
	tw.tween_property(self, "scale:x", 0.0, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(func(): set_conquered(on))
	tw.tween_property(self, "scale:x", sx, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw.finished
	_fx_busy = false


## Blinks red a few times (the card is being Slain).
func blink_red(times := 3) -> void:
	_fx_busy = true
	var tw := create_tween()
	for i in times:
		tw.tween_property(self, "modulate", Color(1.8, 0.25, 0.25), 0.09)
		tw.tween_property(self, "modulate", Color.WHITE, 0.09)
	await tw.finished


## Slides the card to a rectangle (e.g. the discard pile), shrinking to fit it.
func fly_to(rect: Rect2, duration := 0.45) -> void:
	_fx_busy = true
	z_index = 10
	var s: float = min(rect.size.x / CARD_SIZE.x, rect.size.y / CARD_SIZE.y)
	var top_left := rect.position + (rect.size - CARD_SIZE * s) / 2.0
	var dest := top_left - pivot_offset * (1.0 - s)
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(self, "position", dest, duration)
	tw.tween_property(self, "scale", Vector2(s, s), duration)
	tw.tween_property(self, "rotation", 0.0, duration)
	await tw.finished
	_fx_busy = false


func setup(card_data: Dictionary, power: int = -9999) -> void:
	data = card_data
	var tex: Texture2D = CardDB.get_art(data)
	_has_art = tex != null
	_art.texture = tex
	_art.visible = _has_art
	_fallback.visible = not _has_art
	if not _has_art:
		_fill_fallback()
	printed_power = int(data.get("printed_power", data.get("power", 0))) if _has_art else -9999
	set_power(int(data.get("power", 0)) if power == -9999 else power, false)


## Updates the number on the red axe. Shows the painted-over number only when it
## differs from what's printed on the art.
func set_power(value: int, animate: bool = true) -> void:
	var old := current_power
	current_power = value
	_badge_label.text = str(value)
	# Always paint the live number over the axe: some art prints a Power that
	# differs from the base value.
	_badge.visible = true
	if value > int(data.get("power", 0)):
		_badge_label.add_theme_color_override("font_color", UP_COLOR)
	elif value < int(data.get("power", 0)):
		_badge_label.add_theme_color_override("font_color", DOWN_COLOR)
	else:
		_badge_label.add_theme_color_override("font_color", Color.WHITE)
	if animate and old != value and is_inside_tree():
		_pop_badge()
		_float_delta(value - old)


func set_conquered(on: bool) -> void:
	conquered = on
	_back.visible = on
	_art.visible = _has_art and not on
	_fallback.visible = (not _has_art) and not on
	set_power(current_power, false)
	# Keep the axe and tokens on top of the card back so they stay readable.
	for n in [_silver, _protect_tag, _plus_token, _minus_token, _badge, _highlight]:
		move_child(n, get_child_count() - 1)


func set_highlight(color: Variant) -> void:
	if color == null:
		_highlight.visible = false
		return
	var sb := _highlight.get_theme_stylebox("panel") as StyleBoxFlat
	sb.border_color = color
	_highlight.visible = true


func set_protected(on: bool) -> void:
	is_protected = on
	_protect_tag.visible = on
	_silver.visible = on


## Yellow token = total Power added to this card, red token = total removed.
## They stay while the card is Conquered (it keeps its counters).
func set_tokens(p: int, m: int) -> void:
	plus = p
	minus = m
	_plus_token.visible = p > 0
	_minus_token.visible = m > 0
	(_plus_token.get_child(0) as Label).text = "+%d" % p
	(_minus_token.get_child(0) as Label).text = "-%d" % m


# --- building the node tree -------------------------------------------------

func _build() -> void:
	_shadow = Panel.new()
	_shadow.position = Vector2(40, 90)
	_shadow.size = CARD_SIZE
	_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shs := StyleBoxFlat.new()
	shs.bg_color = Color(0, 0, 0, 0.55)
	shs.set_corner_radius_all(40)
	shs.shadow_color = Color(0, 0, 0, 0.5)
	shs.shadow_size = 40
	_shadow.add_theme_stylebox_override("panel", shs)
	_shadow.visible = false
	_shadow.modulate.a = 0.0
	add_child(_shadow)

	_glow = Panel.new()
	_glow.size = CARD_SIZE
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gs := StyleBoxFlat.new()
	gs.draw_center = false
	gs.set_border_width_all(26)
	gs.set_corner_radius_all(40)
	gs.border_color = Color.GOLD
	gs.shadow_color = Color(1, 0.8, 0.2, 0.85)
	gs.shadow_size = 60
	_glow.add_theme_stylebox_override("panel", gs)
	_glow.visible = false
	add_child(_glow)

	_art = TextureRect.new()
	_art.size = CARD_SIZE
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_SCALE
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_art)

	_fallback = Control.new()
	_fallback.size = CARD_SIZE
	_fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fallback)

	_back = TextureRect.new()
	_back.texture = load("res://assets/board/card_back.png")
	_back.size = CARD_SIZE
	_back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_back.stretch_mode = TextureRect.STRETCH_SCALE
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.visible = false
	add_child(_back)

	_protect_tag = Label.new()
	_protect_tag.text = "PROTECTED"
	_protect_tag.position = Vector2(0, 960)
	_protect_tag.size = Vector2(CARD_SIZE.x, 80)
	_protect_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_protect_tag.add_theme_font_size_override("font_size", 64)
	_protect_tag.add_theme_color_override("font_color", Color("d8ecff"))
	_protect_tag.add_theme_color_override("font_outline_color", Color("10304f"))
	_protect_tag.add_theme_constant_override("outline_size", 18)
	_protect_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_protect_tag.visible = false
	add_child(_protect_tag)

	_silver = Panel.new()
	_silver.size = CARD_SIZE
	_silver.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ss := StyleBoxFlat.new()
	ss.draw_center = false
	ss.set_border_width_all(30)
	ss.set_corner_radius_all(40)
	ss.border_color = Color("dfe4ea")
	ss.shadow_color = Color(0.8, 0.85, 0.9, 0.5)
	ss.shadow_size = 10
	_silver.add_theme_stylebox_override("panel", ss)
	_silver.visible = false
	add_child(_silver)
	add_shimmer(_silver, CARD_SIZE, 0.6)
	move_child(_silver, _protect_tag.get_index())

	_plus_token = _token(Color("f2c81f"), Color("5a4300"), Vector2(30, 330))
	_minus_token = _token(Color("c8202a"), Color("3d0005"), Vector2(460, 330))

	_badge = Panel.new()
	_badge.position = AXE_NUMBER_RECT.position
	_badge.size = AXE_NUMBER_RECT.size
	_badge.pivot_offset = AXE_NUMBER_RECT.size / 2.0
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := _box(AXE_RED, AXE_DARK, 7, 26)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 6
	_badge.add_theme_stylebox_override("panel", sb)
	_badge_label = Label.new()
	_badge_label.size = AXE_NUMBER_RECT.size
	_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge_label.add_theme_font_size_override("font_size", 100)
	_badge_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_badge_label.add_theme_constant_override("outline_size", 26)
	_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.add_child(_badge_label)
	add_child(_badge)

	_highlight = Panel.new()
	_highlight.size = CARD_SIZE
	_highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hb := StyleBoxFlat.new()
	hb.draw_center = false
	hb.set_border_width_all(30)
	hb.set_corner_radius_all(40)
	hb.border_color = Color.GOLD
	_highlight.add_theme_stylebox_override("panel", hb)
	_highlight.visible = false
	add_child(_highlight)
	add_shimmer(_highlight, CARD_SIZE)


func _token(fill: Color, edge: Color, at: Vector2) -> Panel:
	var t := Panel.new()
	t.position = at
	t.size = Vector2(260, 260)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = edge
	sb.set_border_width_all(14)
	sb.set_corner_radius_all(130)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 12
	t.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.size = t.size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 130)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 24)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_child(l)
	t.visible = false
	add_child(t)
	return t


## Simple text card for catalog entries whose PNG isn't in assets/cards yet.
func _fill_fallback() -> void:
	for c in _fallback.get_children():
		c.queue_free()
	var bg := Panel.new()
	bg.size = CARD_SIZE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_theme_stylebox_override("panel", _box(Color("d9cfc4"), Color("3a3a3a"), 18, 40))
	_fallback.add_child(bg)

	var shield := Panel.new()
	shield.position = Vector2(30, 20)
	shield.size = Vector2(130, 140)
	shield.add_theme_stylebox_override("panel", _box(Color("e8d23a"), Color("4a3f00"), 7, 30))
	shield.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fallback.add_child(shield)
	var rl := _text(str(data.get("reinforcement", 0)), 96, Color.WHITE)
	rl.size = shield.size
	rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	shield.add_child(rl)

	var name_l := _text(str(data.get("name", "?")).to_upper(), 64, Color("1d1d1d"), false)
	name_l.position = Vector2(30, 560)
	name_l.size = Vector2(690, 90)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fallback.add_child(name_l)

	var type_l := _text("%s · %s" % [data.get("type", ""), data.get("rarity", "")], 40, Color("3b3b3b"), false)
	type_l.position = Vector2(30, 655)
	type_l.size = Vector2(690, 60)
	type_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fallback.add_child(type_l)

	var eff := _text("\n".join(data.get("effects", [])) if data.get("effects", []).size() > 0 else "-", 44, Color("1d1d1d"), false)
	eff.position = Vector2(70, 740)
	eff.size = Vector2(610, 280)
	eff.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fallback.add_child(eff)

	var note := _text("(art not added yet)", 34, Color("6b6b6b"), false)
	note.position = Vector2(30, 330)
	note.size = Vector2(690, 60)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fallback.add_child(note)


func _text(t: String, sz: int, col: Color, outline := true) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	if outline:
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 22)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _box(bg: Color, border: Color, border_w: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	return sb


func _pop_badge() -> void:
	_badge.scale = Vector2(1.45, 1.45)
	var tw := create_tween()
	tw.tween_property(_badge, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _float_delta(delta: int) -> void:
	if delta == 0:
		return
	var l := _text(("+%d" % delta) if delta > 0 else str(delta), 150, UP_COLOR if delta > 0 else DOWN_COLOR)
	l.position = Vector2(AXE_NUMBER_RECT.position.x - 160, 120)
	l.size = Vector2(400, 200)
	add_child(l)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - 140, 0.9)
	tw.tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.3)
	tw.chain().tween_callback(l.queue_free)

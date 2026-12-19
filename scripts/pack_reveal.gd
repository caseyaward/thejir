class_name PackReveal
extends Control
## A booster pack (the card back art with crimped foil ends) that tears open
## and deals its 6 cards face-down. Click a card to flip it, or call reveal_all().
## Used by the Shop and Draft Mode.

signal opened                          # the pack has torn open and the cards are dealt
signal card_pressed(index: int, device: int)
signal card_hovered(index: int)
signal all_revealed

const PACK_SIZE := Vector2(460, 700)
const CRIMP := 34.0
const RARITY_GLOW := {
	"Uncommon": Color("5fd36a"), "Rare": Color("4aa3ff"),
	"Very Rare": Color("c06bff"), "Legendary": Color("ffb02e"),
}

var cards: Array = []                  # card Dictionaries in this pack
var slots: Array = []                  # Rect2 for each card, in this control's space
var revealed: Array = []
var is_open := false
var click_to_open := true

var _pack: Control
var _top: Control
var _body: Control
var _hint: Label
var _cards: Array = []                 # RevealCard per card
var _wobble: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Shows a sealed pack centred at `center`. The cards will be dealt into `card_slots`.
func setup(pack_cards: Array, card_slots: Array, center: Vector2) -> void:
	if _wobble:
		_wobble.kill()
	for ch in get_children():
		ch.queue_free()
	cards = pack_cards
	slots = card_slots
	revealed = []
	revealed.resize(cards.size())
	revealed.fill(false)
	is_open = false
	_cards = []
	_build_pack(center)


func _build_pack(center: Vector2) -> void:
	var tex: Texture2D = load("res://assets/board/card_back.png")
	var ts := tex.get_size()
	_pack = Control.new()
	_pack.size = PACK_SIZE + Vector2(0, CRIMP * 2)
	_pack.position = center - _pack.size / 2.0
	_pack.pivot_offset = _pack.size / 2.0
	_pack.mouse_filter = Control.MOUSE_FILTER_STOP
	_pack.gui_input.connect(_on_pack_input)
	add_child(_pack)
	var tear_y := 0.13   # fraction of the art above the tear line
	_top = Control.new()
	_top.size = Vector2(PACK_SIZE.x, CRIMP + PACK_SIZE.y * tear_y)
	_top.pivot_offset = Vector2(PACK_SIZE.x, _top.size.y)
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pack.add_child(_top)
	_body = Control.new()
	_body.position = Vector2(0, _top.size.y)
	_body.size = Vector2(PACK_SIZE.x, PACK_SIZE.y * (1.0 - tear_y) + CRIMP)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pack.add_child(_body)
	# foil crimps
	_top.add_child(_crimp(Vector2.ZERO, true))
	_body.add_child(_crimp(Vector2(0, _body.size.y - CRIMP), false))
	# art, split at the tear line
	var a1 := AtlasTexture.new()
	a1.atlas = tex
	a1.region = Rect2(0, 0, ts.x, ts.y * tear_y)
	var t1 := TextureRect.new()
	t1.texture = a1
	t1.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t1.stretch_mode = TextureRect.STRETCH_SCALE
	t1.position = Vector2(0, CRIMP)
	t1.size = Vector2(PACK_SIZE.x, PACK_SIZE.y * tear_y)
	t1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.add_child(t1)
	var a2 := AtlasTexture.new()
	a2.atlas = tex
	a2.region = Rect2(0, ts.y * tear_y, ts.x, ts.y * (1.0 - tear_y))
	var t2 := TextureRect.new()
	t2.texture = a2
	t2.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t2.stretch_mode = TextureRect.STRETCH_SCALE
	t2.size = Vector2(PACK_SIZE.x, PACK_SIZE.y * (1.0 - tear_y))
	t2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(t2)
	# foil sheen + tear line + label
	var sheen := ColorRect.new()
	sheen.color = Color(1, 1, 1, 0.08)
	sheen.size = Vector2(PACK_SIZE.x, PACK_SIZE.y * (1.0 - tear_y))
	sheen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(sheen)
	var tear := _DashedLine.new()
	tear.size = Vector2(PACK_SIZE.x, 6)
	tear.position = Vector2(0, -3)
	_body.add_child(tear)
	var band := Label.new()
	band.text = "BOOSTER PACK  ·  6 CARDS"
	band.add_theme_font_size_override("font_size", 30)
	band.add_theme_color_override("font_color", Color("f1dca0"))
	band.add_theme_color_override("font_outline_color", Color.BLACK)
	band.add_theme_constant_override("outline_size", 10)
	band.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	band.position = Vector2(0, _body.size.y - CRIMP - 90)
	band.size = Vector2(PACK_SIZE.x, 50)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(band)
	_hint = Label.new()
	_hint.text = "Click the pack to tear it open"
	_hint.add_theme_font_size_override("font_size", 32)
	_hint.add_theme_color_override("font_color", Color.WHITE)
	_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_hint.add_theme_constant_override("outline_size", 10)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.position = Vector2(_pack.position.x - 200, _pack.position.y + _pack.size.y + 20)
	_hint.size = Vector2(_pack.size.x + 400, 50)
	_hint.visible = click_to_open
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)
	# idle wobble
	_wobble = create_tween().set_loops()
	_wobble.tween_property(_pack, "rotation", 0.025, 0.9).set_trans(Tween.TRANS_SINE)
	_wobble.tween_property(_pack, "rotation", -0.025, 0.9).set_trans(Tween.TRANS_SINE)


func _crimp(at: Vector2, top: bool) -> Control:
	var c := _Crimp.new()
	c.position = at
	c.size = Vector2(PACK_SIZE.x, CRIMP)
	c.teeth_up = top
	return c


func _on_pack_input(event: InputEvent) -> void:
	if click_to_open and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		open()


## Tears the pack open and deals the cards face-down.
func open() -> void:
	if is_open or _pack == null:
		return
	is_open = true
	_hint.visible = false
	_pack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _wobble:
		_wobble.kill()
	var tw := create_tween()
	_pack.rotation = 0
	for i in 4:
		tw.tween_property(_pack, "position:x", _pack.position.x + (12 if i % 2 == 0 else -12), 0.05)
	tw.tween_property(_pack, "position:x", _pack.position.x, 0.05)
	tw.tween_callback(func(): Sfx.play("card_shuffle"))
	tw.tween_property(_top, "rotation", -0.5, 0.25).set_trans(Tween.TRANS_BACK)
	tw.parallel().tween_property(_top, "position", _top.position + Vector2(140, -260), 0.35)
	tw.parallel().tween_property(_top, "modulate:a", 0.0, 0.35)
	await tw.finished
	var origin := _pack.position + Vector2(_pack.size.x / 2.0, _top.size.y + 40)
	for i in cards.size():
		var rc := _RevealCard.new(cards[i], RARITY_GLOW.get(cards[i]["rarity"], null))
		var di: int = i
		get_tree().create_timer(i * 0.08).timeout.connect(func(): Sfx.play("card_deal", -3.0, 1.0 + di * 0.02, 0))
		var r: Rect2 = slots[i]
		rc.place(r.size)
		rc.position = origin - r.size / 2.0
		rc.scale = Vector2(0.4, 0.4)
		rc.pressed.connect(func(dev): _on_card_pressed(i, dev))
		rc.mouse_entered.connect(func(): if revealed[i]: card_hovered.emit(i))
		add_child(rc)
		move_child(rc, _pack.get_index())
		_cards.append(rc)
		var t2 := create_tween()
		t2.tween_interval(i * 0.08)
		t2.tween_property(rc, "position", r.position, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t2.parallel().tween_property(rc, "scale", Vector2.ONE, 0.45)
	var fade := create_tween()
	fade.tween_property(_pack, "position:y", _pack.position.y + 500, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	fade.parallel().tween_property(_pack, "modulate:a", 0.0, 0.5)
	await get_tree().create_timer(0.45 + cards.size() * 0.08).timeout
	opened.emit()


func _on_card_pressed(i: int, device: int) -> void:
	if not revealed[i]:
		reveal(i)
		return
	card_pressed.emit(i, device)


func reveal(i: int) -> void:
	if i < 0 or i >= _cards.size() or revealed[i]:
		return
	revealed[i] = true
	_cards[i].flip()
	if not revealed.has(false):
		all_revealed.emit()


## Flips every face-down card, one after another.
func reveal_all(gap := 0.18) -> void:
	for i in _cards.size():
		if not revealed[i]:
			reveal(i)
			await get_tree().create_timer(gap).timeout


func view_of(i: int) -> Control:
	return _cards[i] if i >= 0 and i < _cards.size() else null


## Dims a card and writes a tag over it (used by the draft for picked cards).
func mark(i: int, text: String, col: Color) -> void:
	var rc: _RevealCard = _cards[i]
	rc.set_tag(text, col)


# --- inner helpers ---------------------------------------------------------------

class _Crimp extends Control:
	var teeth_up := true
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var foil := Color("c9ccd6")
		var dark := Color("7d808c")
		draw_rect(Rect2(Vector2(0, 6 if teeth_up else 0), Vector2(size.x, size.y - 6)), foil)
		for i in range(0, int(size.x), 8):
			draw_line(Vector2(i, 8 if teeth_up else 0), Vector2(i, size.y - (0 if teeth_up else 8)), dark, 2)
		var n := 23
		var w := size.x / n
		for i in n:
			var x := i * w
			if teeth_up:
				draw_colored_polygon(PackedVector2Array([Vector2(x, 8), Vector2(x + w / 2.0, 0), Vector2(x + w, 8)]), foil)
			else:
				draw_colored_polygon(PackedVector2Array([Vector2(x, size.y - 8), Vector2(x + w / 2.0, size.y), Vector2(x + w, size.y - 8)]), foil)


class _DashedLine extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		for x in range(0, int(size.x), 22):
			draw_line(Vector2(x, 3), Vector2(x + 12, 3), Color(1, 1, 1, 0.7), 3)


class _RevealCard extends Control:
	signal pressed(device: int)
	var data: Dictionary
	var glow_color
	var face: CardView
	var back: TextureRect
	var glow: Control
	var tag: Label
	var shade: ColorRect

	func _init(card: Dictionary, glow_col) -> void:
		data = card
		glow_color = glow_col
		mouse_filter = Control.MOUSE_FILTER_STOP

	func place(sz: Vector2) -> void:
		size = sz
		pivot_offset = sz / 2.0
		# Rarity seal from the FX pack: more runes, veins and sparks the rarer the card.
		var rp := Fx.rarity_params(String(data.get("rarity", "")))
		if rp.is_empty():
			glow = Control.new()
			glow_color = null
		else:
			glow = Fx.ring("card_rarity_glow", sz, rp)
		glow.visible = glow_color != null      # the seal hints at the rarity before the flip
		add_child(glow)
		face = CardView.new()
		face.setup(data)
		face.fit_to(Rect2(Vector2.ZERO, sz))
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.visible = false
		add_child(face)
		back = TextureRect.new()
		back.texture = load("res://assets/board/card_back.png")
		back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		back.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		back.size = sz
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(back)
		shade = ColorRect.new()
		shade.color = Color(0, 0, 0, 0.55)
		shade.size = sz
		shade.visible = false
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(shade)
		tag = Label.new()
		tag.add_theme_font_size_override("font_size", 40)
		tag.add_theme_color_override("font_outline_color", Color.BLACK)
		tag.add_theme_constant_override("outline_size", 12)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tag.size = sz
		tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tag.visible = false
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(tag)
		mouse_entered.connect(func(): if not shade.visible: scale = Vector2(1.06, 1.06))
		mouse_exited.connect(func(): scale = Vector2.ONE)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			pressed.emit(event.device)
			accept_event()

	func flip() -> void:
		var rarity := String(data.get("rarity", "Common"))
		Sfx.play("card_flip", -2.0, 1.0, 0)
		var tier := {"Uncommon": "uncommon", "Rare": "rare", "Very Rare": "epic", "Legendary": "legendary"}
		Sfx.play("rarity_reveal_" + tier.get(rarity, "common"), -3.0 if rarity != "Common" else -9.0, 1.0, 0)
		var art: Texture2D = CardDB.get_art(data)
		if art:
			# Two-sided beat flip from the FX pack: the back turns over to the face.
			var m := Fx.material("card_flip", {"back_texture": art, "progress": 0.0, "intensity": 1.0})
			back.material = m
			var tw := create_tween()
			tw.tween_method(func(v: float): m.set_shader_parameter("progress", v), 0.0, 1.0, 0.5)
			tw.tween_callback(func():
				back.visible = false
				back.material = null
				face.visible = true
				_after_flip(rarity))
		else:
			var tw := create_tween()
			tw.tween_property(self, "scale:x", 0.0, 0.14)
			tw.tween_callback(func():
				back.visible = false
				face.visible = true)
			tw.tween_property(self, "scale:x", 1.0, 0.14)
			tw.tween_callback(func(): _after_flip(rarity))

	func _after_flip(rarity: String) -> void:
		if glow_color != null:
			var tw := create_tween()
			tw.tween_property(glow, "modulate:a", 0.3, 0.15)
			tw.tween_property(glow, "modulate:a", 1.0, 0.35)
		if rarity == "Legendary":
			face.set_foil("card_holo", {"fill_amount": 0.55, "primary_color": Color(0.98, 0.6, 0.2), "secondary_color": Color(0.9, 0.3, 0.5)})

	func set_tag(text: String, col: Color) -> void:
		tag.text = text
		tag.add_theme_color_override("font_color", col)
		tag.visible = true
		shade.visible = true
		glow.visible = false
		scale = Vector2.ONE

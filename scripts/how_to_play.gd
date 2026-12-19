class_name HowToPlay
extends Control
## "How to Play": walks through the rules doc one section per page.

signal closed

const W := 2660.0
const H := 1470.0
const GOLD := Color("ffd34d")
const VIS := Rect2(1560, 180, 1000, 1040)   # area for the picture beside the text

var _pages: Array = []
var _page := 0
var _title: Label
var _counter: Label
var _text: RichTextLabel
var _visual: Control
var _prev: Button
var _next: Button
var _dots: HBoxContainer


func _ready() -> void:
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_pages = RulesText.pages()
	var table := TextureRect.new()
	table.texture = load("res://assets/board/table.png")
	table.size = Vector2(W, H)
	table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(table)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.62)
	shade.size = Vector2(W, H)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var head := _label("How to Play", 40, Color("e0d0c0"))
	head.position = Vector2(100, 40)
	add_child(head)
	_title = _label("", 80, Color("f1dca0"))
	_title.position = Vector2(100, 80)
	add_child(_title)
	_counter = _label("", 30, Color("e0d0c0"))
	_counter.position = Vector2(100, 1290)
	add_child(_counter)
	var back := _button("Back to menu", Vector2(2330, 40), Vector2(270, 70))
	back.pressed.connect(func(): closed.emit())
	add_child(back)

	var panel := Panel.new()
	panel.position = Vector2(80, 200)
	panel.size = Vector2(1440, 1060)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.04, 0.05, 0.85)
	sb.set_corner_radius_all(16)
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.position = Vector2(120, 230)
	_text.size = Vector2(1360, 1000)
	_text.add_theme_font_size_override("normal_font_size", 32)
	_text.add_theme_font_size_override("bold_font_size", 32)
	_text.add_theme_font_size_override("italics_font_size", 30)
	_text.add_theme_color_override("default_color", Color.WHITE)
	add_child(_text)

	_visual = Control.new()
	_visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_visual)

	_prev = _button("Previous", Vector2(1560, 1290), Vector2(320, 90))
	_prev.icon = preload("res://assets/menu/arrow_left.png")
	_prev.add_theme_constant_override("icon_max_width", 36)
	_prev.pressed.connect(func(): _show(_page - 1))
	add_child(_prev)
	_next = _button("Next", Vector2(2240, 1290), Vector2(320, 90))
	_next.icon = preload("res://assets/menu/arrow_right.png")
	_next.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_next.add_theme_constant_override("icon_max_width", 36)
	_next.pressed.connect(func(): _show(_page + 1))
	add_child(_next)
	_dots = HBoxContainer.new()
	_dots.position = Vector2(1900, 1310)
	_dots.size = Vector2(320, 50)
	_dots.alignment = BoxContainer.ALIGNMENT_CENTER
	_dots.add_theme_constant_override("separation", 10)
	add_child(_dots)
	for i in _pages.size():
		var d := Button.new()
		d.custom_minimum_size = Vector2(34, 34)
		d.tooltip_text = _pages[i]["title"]
		var ii: int = i
		d.pressed.connect(func(): _show(ii))
		_dots.add_child(d)
	_show(0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_RIGHT, KEY_PAGEDOWN]:
			_show(_page + 1)
		elif event.keycode in [KEY_LEFT, KEY_PAGEUP]:
			_show(_page - 1)
		elif event.keycode == KEY_ESCAPE:
			closed.emit()


func _show(i: int) -> void:
	if i >= _pages.size():
		closed.emit()
		return
	_page = clampi(i, 0, _pages.size() - 1)
	var pg: Dictionary = _pages[_page]
	_title.text = pg["title"]
	_counter.text = "Section %d of %d" % [_page + 1, _pages.size()]
	_text.text = pg["text"]
	_text.scroll_to_line(0)
	_prev.disabled = _page == 0
	var last := _page >= _pages.size() - 1
	_next.text = "Done" if last else "Next"
	_next.icon = null if last else preload("res://assets/menu/arrow_right.png")
	for k in _dots.get_child_count():
		(_dots.get_child(k) as Button).modulate = GOLD if k == _page else Color(1, 1, 1, 0.5)
	for ch in _visual.get_children():
		ch.queue_free()
	match pg["visual"]:
		"encounters": _vis_encounters(false)
		"across": _vis_encounters(true)
		"card": _vis_card()
		"end": _vis_end()
		"effects": _vis_effects()
		"rarity": _vis_rarity()


# --- pictures ----------------------------------------------------------------------

func _vis_card() -> void:
	var t := TextureRect.new()
	t.texture = load("res://assets/board/card_tutorial.png")
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.position = VIS.position
	t.size = VIS.size
	_visual.add_child(t)


## Two 3x3 grids, head to head. With `across`, shows a slot and its Across target.
func _vis_encounters(across: bool) -> void:
	var cell := Vector2(140, 125)
	var gap := 12.0
	var gw := cell.x * 3 + gap * 2
	var x0 := VIS.position.x + (VIS.size.x - gw) / 2.0
	var tops := [VIS.position.y + 500, VIS.position.y + 60]   # [you, opponent]
	var names := ["Your Encounter", "Opponent's Encounter"]
	var sample := ["Owlbear", "Goblin", "Ogre", "Kobold", "Wyrmling"]
	var pick := 1   # the slot used in the Across example (middle of the row nearest the centre)
	for p in 2:
		var lbl := _label(names[p], 30, GOLD)
		lbl.position = Vector2(x0, tops[p] - 48 if p == 1 else tops[p] + cell.y * 3 + gap * 2 + 8)
		_visual.add_child(lbl)
		for s in 9:
			var r := s / 3
			var c := s % 3
			# Your row 0 is nearest the middle; the opponent's row 0 is farthest away.
			var y: float = tops[p] + r * (cell.y + gap)
			var rect := Rect2(Vector2(x0 + c * (cell.x + gap), y), cell)
			var hl: Variant = null
			if across and s == pick:
				hl = Color("4fd2ff") if p == 0 else Color("ff5a4a")
			_visual.add_child(_slot_box(rect, hl))
			if not across and ((p == 0 and s in [0, 1, 4]) or (p == 1 and s in [2, 4])):
				var v := CardView.new()
				v.setup(CardDB.by_name.get(sample[(s + p) % sample.size()], CardDB.cards[0]))
				v.fit_to(rect.grow(-6))
				v.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_visual.add_child(v)
	if across:
		var you := _label("Played here", 26, Color("4fd2ff"))
		you.position = Vector2(x0 + gw + 20, tops[0] + 50)
		_visual.add_child(you)
		var them := _label("Across hits here\n(3 spaces forward)", 26, Color("ff5a4a"))
		them.position = Vector2(x0 + gw + 20, tops[1] + 40)
		_visual.add_child(them)
		var arrow := _Arrow.new()
		arrow.from = Vector2(x0 + cell.x * 1.5 + gap, tops[0] + 10)
		arrow.to = Vector2(x0 + cell.x * 1.5 + gap, tops[1] + cell.y - 10)
		arrow.size = Vector2(W, H)
		_visual.add_child(arrow)
		var tip := _label("In a game, select a card with Across and\nhover your slots to see the space it hits.", 26, Color("e0d0c0"))
		tip.position = Vector2(VIS.position.x, VIS.position.y + VIS.size.y - 60)
		_visual.add_child(tip)


func _vis_end() -> void:
	var y := VIS.position.y + 40
	var cell := Vector2(70, 98)
	for s in 9:
		var t := _back_tex(Rect2(VIS.position + Vector2(60 + (s % 3) * 78, 40 + (s / 3) * 106), cell))
		_visual.add_child(t)
	_caption("Full Encounter: 9 of 9 slots filled", Vector2(VIS.position.x + 330, y + 120))
	var deck := _back_tex(Rect2(VIS.position + Vector2(110, 430), Vector2(130, 182)))
	deck.modulate = Color(1, 1, 1, 0.35)
	_visual.add_child(deck)
	var zero := _label("0", 90, Color.WHITE)
	zero.position = VIS.position + Vector2(150, 460)
	_visual.add_child(zero)
	_caption("Empty Deck: no cards left to draw", Vector2(VIS.position.x + 330, VIS.position.y + 490))
	var rnd := _label("ROUND 10 / 10", 64, Color("f1dca0"))
	rnd.position = VIS.position + Vector2(40, 760)
	_visual.add_child(rnd)
	_caption("Complete Game: both players have played 10 rounds", Vector2(VIS.position.x + 40, VIS.position.y + 860))


func _vis_effects() -> void:
	var ex := ["Iron Golem", "Owlbear"]
	for i in ex.size():
		var c: Dictionary = CardDB.by_name.get(ex[i], {})
		if c.is_empty():
			continue
		var v := CardView.new()
		v.setup(c)
		v.fit_to(Rect2(VIS.position + Vector2(i * 500, 60), Vector2(480, 672)))
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_visual.add_child(v)
	var note := _label("Read an effect left to right: the effect first,\nthen its conditions. Iron Golem Empowers itself\n1d4 times for each other Construct, then Slays\nthat many Construct allies.", 28, Color("e0d0c0"))
	note.position = VIS.position + Vector2(20, 770)
	_visual.add_child(note)


func _vis_rarity() -> void:
	var rows := [["Rarity", "Coin", "Max copies"], ["Common", "Copper", "4"], ["Uncommon", "Silver", "3"],
		["Rare", "Gold", "2"], ["Very Rare", "Electrum", "1"], ["Legendary", "Platinum", "1 in the whole deck"]]
	var coins := [null, Color("b87333"), Color("c0c4cc"), Color("e8b923"), Color("9fd8c8"), Color("e5e4e2")]
	var xs := [0, 300, 560]
	for r in rows.size():
		var y := VIS.position.y + 80 + r * 120
		var bg := ColorRect.new()
		bg.color = Color(1, 1, 1, 0.08 if r % 2 == 0 else 0.03)
		bg.position = Vector2(VIS.position.x, y - 20)
		bg.size = Vector2(980, 110)
		_visual.add_child(bg)
		for k in 3:
			var l := _label(rows[r][k], 34 if r > 0 else 30, GOLD if r == 0 else Color.WHITE)
			l.position = Vector2(VIS.position.x + 30 + xs[k] + (60 if k == 1 and r > 0 else 0), y + 12)
			_visual.add_child(l)
		if coins[r] != null:
			var coin := Panel.new()
			var sb := StyleBoxFlat.new()
			sb.bg_color = coins[r]
			sb.border_color = Color(0, 0, 0, 0.6)
			sb.set_border_width_all(4)
			sb.set_corner_radius_all(30)
			coin.add_theme_stylebox_override("panel", sb)
			coin.position = Vector2(VIS.position.x + 30 + xs[1], y + 10)
			coin.size = Vector2(50, 50)
			_visual.add_child(coin)


func _slot_box(rect: Rect2, hl: Variant) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.07) if hl == null else Color(hl.r, hl.g, hl.b, 0.25)
	sb.border_color = Color(1, 1, 1, 0.3) if hl == null else hl
	sb.set_border_width_all(3 if hl == null else 7)
	sb.set_corner_radius_all(8)
	p.add_theme_stylebox_override("panel", sb)
	p.position = rect.position
	p.size = rect.size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _back_tex(rect: Rect2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load("res://assets/board/card_back.png")
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.position = rect.position
	t.size = rect.size
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func _caption(t: String, at: Vector2) -> void:
	var l := _label(t, 32, Color.WHITE)
	l.position = at
	_visual.add_child(l)


class _Arrow extends Control:
	var from := Vector2.ZERO
	var to := Vector2.ZERO
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var col := Color("ffd34d")
		draw_line(from, to, col, 8)
		var d := (to - from).normalized()
		var n := Vector2(-d.y, d.x)
		draw_colored_polygon(PackedVector2Array([to + d * 6, to - d * 34 + n * 22, to - d * 34 - n * 22]), col)


func _label(t: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(t: String, pos: Vector2, sz: Vector2) -> Button:
	var b := Button.new()
	b.text = t
	b.position = pos
	b.size = sz
	b.add_theme_font_size_override("font_size", 30)
	return b

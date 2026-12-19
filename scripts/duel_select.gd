class_name DuelSelect
extends Control
## Single Player > Single Game: pick your deck (left) and an opponent (right).
## Each opponent tile is a "Random <Type> deck"; "?" is a random deck of any type and
## Copycat plays one of your own saved decks against you.

signal start(deck_name: String, opponent: String)   # opponent: "" any, a type, or "copycat:<deck>"
signal closed

const W := 2660.0
const H := 1470.0
const GOLD := Color("ffd34d")
const TILE := Vector2(250, 250)
const COLS := 6
const RARITY_ORDER := {"Common": 0, "Uncommon": 1, "Rare": 2, "Very Rare": 3, "Legendary": 4}
const CAT_ID := 9

static var last_deck := ""
static var last_opponent := ""

var _deck_pick: OptionButton
var _deck_names: Array = []
var _preview: CardView
var _deck_label: Label
var _deck_note: Label
var _tiles := {}                       # opponent key -> tile Control
var _opponent := ""
var _opp_label: Label
var _copy_pick: OptionButton
var _msg: Label


func _ready() -> void:
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var table := TextureRect.new()
	table.texture = load("res://assets/board/table.png")
	table.size = Vector2(W, H)
	table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(table)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.size = Vector2(W, H)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var title := _label("Single Duel", 64, Color("f1dca0"))
	title.position = Vector2(70, 30)
	add_child(title)
	var back := _button("Back", Vector2(2330, 40), Vector2(270, 70))
	back.icon = preload("res://assets/menu/arrow_left.png")
	back.add_theme_constant_override("icon_max_width", 28)
	back.pressed.connect(func():
		Sfx.play("ui_back", -3.0)
		closed.emit())
	add_child(back)
	_build_left()
	_build_right()
	_select_opponent(last_opponent, false)


# --- your deck (left) ----------------------------------------------------------------

func _build_left() -> void:
	add_child(_panel(Rect2(70, 130, 720, 1300)))
	var t := _label("Your deck", 44, GOLD)
	t.position = Vector2(70, 145)
	t.size = Vector2(720, 60)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(t)
	_preview = CardView.new()
	_preview.fit_to(Rect2(130, 220, 600, 840))
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.lift_on_hover = false
	add_child(_preview)
	_deck_label = _label("", 44, Color.WHITE)
	_deck_label.position = Vector2(90, 1075)
	_deck_label.size = Vector2(680, 64)
	_deck_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_deck_label.clip_text = true
	add_child(_deck_label)
	_deck_pick = OptionButton.new()
	_deck_pick.position = Vector2(130, 1160)
	_deck_pick.size = Vector2(600, 70)
	_deck_pick.add_theme_font_size_override("font_size", 28)
	_deck_pick.get_popup().add_theme_font_size_override("font_size", 28)
	_deck_pick.item_selected.connect(func(i: int):
		Sfx.play("card_select", -6.0)
		_show_deck(i))
	add_child(_deck_pick)
	_deck_note = _label("", 26, Color("e0d0c0"))
	_deck_note.position = Vector2(100, 1245)
	_deck_note.size = Vector2(660, 170)
	_deck_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_deck_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_deck_note)
	_deck_names = DeckStore.playable_names()
	for n in _deck_names:
		_deck_pick.add_item(n)
	if _deck_names.is_empty():
		_deck_pick.add_item("No playable decks yet")
		_deck_pick.disabled = true
		_preview.visible = false
		_deck_label.text = ""
		_deck_note.text = "Build a legal deck from cards you own in Collection > Deck Builder."
		return
	var i := maxi(_deck_names.find(last_deck), 0)
	_deck_pick.select(i)
	_show_deck(i)


func _show_deck(i: int) -> void:
	if i < 0 or i >= _deck_names.size():
		return
	var d := DeckStore.get_deck(_deck_names[i])
	var best := star_card(d)
	_preview.visible = not best.is_empty()
	if not best.is_empty():
		_preview.setup(best)
	_deck_label.text = str(d["name"])
	_deck_note.text = "%d cards" % DeckStore.size_of(d)
	last_deck = str(d["name"])


## The deck's showcase card: rarest, then highest Power, then highest Power + Reinforcement.
static func star_card(deck: Dictionary) -> Dictionary:
	var best := {}
	for k in deck.get("cards", {}):
		var c := DeckStore.card_by_id(int(k))
		if c.is_empty():
			continue
		if best.is_empty() or _better(c, best):
			best = c
	return best


static func _better(a: Dictionary, b: Dictionary) -> bool:
	var ra: int = RARITY_ORDER.get(a["rarity"], 0)
	var rb: int = RARITY_ORDER.get(b["rarity"], 0)
	if ra != rb:
		return ra > rb
	if int(a["power"]) != int(b["power"]):
		return int(a["power"]) > int(b["power"])
	return int(a["power"]) + int(a["reinforcement"]) > int(b["power"]) + int(b["reinforcement"])


# --- opponents (right) ---------------------------------------------------------------

func _build_right() -> void:
	add_child(_panel(Rect2(830, 130, 1780, 1300)))
	var t := _label("Choose your opponent", 44, GOLD)
	t.position = Vector2(830, 145)
	t.size = Vector2(1780, 60)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(t)
	var keys: Array = [""]
	keys.append_array(DeckStore.DECK_TYPES)
	keys.append("copycat")
	var gap := Vector2(28, 22)
	var cell := TILE + Vector2(0, 46)
	var x0 := 830 + (1780 - (COLS * cell.x + (COLS - 1) * gap.x)) / 2.0
	for i in keys.size():
		var key: String = keys[i]
		var tile := _make_tile(key)
		tile.position = Vector2(x0 + (i % COLS) * (cell.x + gap.x), 225 + (i / COLS) * (cell.y + gap.y))
		add_child(tile)
		_tiles[key] = tile
	# Bottom: chosen opponent, Copycat deck picker, Start Duel
	_opp_label = _label("", 36, Color.WHITE)
	_opp_label.position = Vector2(870, 1225)
	_opp_label.size = Vector2(900, 60)
	_opp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_opp_label)
	_copy_pick = OptionButton.new()
	_copy_pick.position = Vector2(870, 1295)
	_copy_pick.size = Vector2(820, 70)
	_copy_pick.add_theme_font_size_override("font_size", 28)
	_copy_pick.get_popup().add_theme_font_size_override("font_size", 28)
	for n in DeckStore.names():
		if DeckStore.problems(DeckStore.get_deck(n)).is_empty():
			_copy_pick.add_item(n)
	if _copy_pick.item_count == 0:
		_copy_pick.add_item("No legal saved decks")
		_copy_pick.disabled = true
	_copy_pick.item_selected.connect(func(_i): _opponent = "copycat")
	add_child(_copy_pick)
	var go := _button("Start Duel", Vector2(2190, 1255), Vector2(380, 120))
	go.add_theme_font_size_override("font_size", 46)
	go.pressed.connect(_on_start)
	add_child(go)
	_msg = _label("", 28, Color("ffb3a0"))
	_msg.position = Vector2(1720, 1385)
	_msg.size = Vector2(850, 40)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_msg)


func _make_tile(key: String) -> Control:
	var tile := Control.new()
	tile.size = TILE + Vector2(0, 46)
	tile.pivot_offset = TILE / 2.0
	tile.mouse_filter = Control.MOUSE_FILTER_STOP
	tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var frame := Panel.new()
	frame.name = "Frame"
	frame.size = TILE
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.08, 0.1)
	sb.border_color = Color("6a5a48")
	sb.set_border_width_all(5)
	sb.set_corner_radius_all(10)
	frame.add_theme_stylebox_override("panel", sb)
	tile.add_child(frame)
	var art_id := -1
	var nm := "Random deck"
	match key:
		"":
			var q := _label("?", 190, GOLD)
			q.size = TILE
			q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			q.add_theme_constant_override("outline_size", 20)
			tile.add_child(q)
		"copycat":
			art_id = CAT_ID
			nm = "Copycat"
		_:
			art_id = int(type_face(key).get("id", -1))
			nm = key
	if art_id >= 0:
		var tr := TextureRect.new()
		tr.texture = Profile.portrait_texture(art_id)
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.position = Vector2(6, 6)
		tr.size = TILE - Vector2(12, 12)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(tr)
		tile.move_child(frame, -1)
		sb.bg_color = Color(0, 0, 0, 0)
	var l := _label(nm, 30, Color.WHITE)
	l.position = Vector2(-20, TILE.y + 4)
	l.size = Vector2(TILE.x + 40, 42)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tile.add_child(l)
	tile.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_select_opponent(key, true))
	tile.mouse_entered.connect(func():
		Sfx.play("card_hover", -12.0, 1.0, 60)
		tile.z_index = 2
		tile.create_tween().tween_property(tile, "scale", Vector2(1.06, 1.06), 0.12))
	tile.mouse_exited.connect(func():
		tile.z_index = 0
		tile.create_tween().tween_property(tile, "scale", Vector2.ONE, 0.12))
	return tile


## Placeholder face for a creature type: its best card below Legendary (Very Rare if it has one).
static func type_face(t: String) -> Dictionary:
	var best := {}
	for c in CardDB.cards:
		var ty := str(c["type"]).to_lower()
		if not ty.contains(t.to_lower()) or c["rarity"] == "Legendary":
			continue
		if t == "Humanoid" and ty.contains("goblinoid"):
			continue
		if best.is_empty() or _better(c, best):
			best = c
	return best


func _select_opponent(key: String, sound: bool) -> void:
	if sound:
		Sfx.play("card_select", -5.0)
	var base := "copycat" if key.begins_with("copycat") else key
	if key.begins_with("copycat:"):
		var want := key.substr(8)
		for i in _copy_pick.item_count:
			if _copy_pick.get_item_text(i) == want:
				_copy_pick.select(i)
	_opponent = base
	for k in _tiles:
		var frame: Panel = (_tiles[k] as Control).get_node("Frame")
		var sb := frame.get_theme_stylebox("panel") as StyleBoxFlat
		sb.border_color = GOLD if k == base else Color("6a5a48")
		sb.set_border_width_all(9 if k == base else 5)
	_copy_pick.visible = base == "copycat"
	match base:
		"":
			_opp_label.text = "Opponent: a random deck of any type"
		"copycat":
			_opp_label.text = "Copycat: plays one of your saved decks"
		_:
			_opp_label.text = "Opponent: a random %s deck" % base
	_msg.text = ""


func _on_start() -> void:
	if _deck_names.is_empty():
		Sfx.play("ui_error", -4.0)
		_msg.text = "You need a playable deck first."
		return
	var opp := _opponent
	if opp == "copycat":
		if _copy_pick.disabled:
			Sfx.play("ui_error", -4.0)
			_msg.text = "Copycat needs a legal saved deck."
			return
		opp = "copycat:" + _copy_pick.get_item_text(_copy_pick.selected)
	last_opponent = opp
	Sfx.play("ui_confirm", -3.0)
	start.emit(_deck_names[_deck_pick.selected], opp)


# --- helpers -------------------------------------------------------------------------

func _panel(r: Rect2) -> Panel:
	var panel := Panel.new()
	panel.position = r.position
	panel.size = r.size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.04, 0.05, 0.85)
	sb.set_corner_radius_all(14)
	panel.add_theme_stylebox_override("panel", sb)
	return panel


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

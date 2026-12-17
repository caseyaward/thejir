class_name PackScreen
extends Control
## "Open Packs": tear open booster packs and keep the cards in a collection.
## Collections can be exported/imported as codes and used to build restricted decks.

signal closed

const W := 2660.0
const H := 1470.0
const GOLD := Color("ffd34d")
const CARD := Vector2(296, 414)
const NEW_COLLECTION := "+ New collection..."

var _reveal: PackReveal
var _preview: CardView
var _target: OptionButton
var _new_name: LineEdit
var _add_btn: Button
var _open_btn: Button
var _reveal_btn: Button
var _list: ItemList
var _code_box: TextEdit
var _toast: Label
var _status: Label
var _pack: Array = []
var _added := true            # the current pack's cards are already in a collection
var _warned := false
var _opened := 0


func _ready() -> void:
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	_refresh_collections()
	_new_pack()


func _build() -> void:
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
	var title := _label("Open Packs", 64, Color("f1dca0"))
	title.position = Vector2(70, 30)
	add_child(title)
	_status = _label("", 30, Color("e0d0c0"))
	_status.position = Vector2(70, 120)
	add_child(_status)
	var back := _button("Back to menu", Vector2(2330, 40), Vector2(270, 70))
	back.pressed.connect(func(): closed.emit())
	add_child(back)

	_reveal = PackReveal.new()
	_reveal.size = Vector2(W, H)
	_reveal.opened.connect(_on_opened)
	_reveal.all_revealed.connect(_on_all_revealed)
	_reveal.card_hovered.connect(func(i): _show_preview(_pack[i]))
	add_child(_reveal)

	_reveal_btn = _button("Reveal all", Vector2(560, 1180), Vector2(380, 80))
	_reveal_btn.pressed.connect(func(): _reveal.reveal_all())
	_reveal_btn.visible = false
	add_child(_reveal_btn)
	_open_btn = _button("Open another pack", Vector2(980, 1180), Vector2(380, 80))
	_open_btn.pressed.connect(_on_open_another)
	_open_btn.visible = false
	add_child(_open_btn)

	# --- right panel
	var panel := Panel.new()
	panel.position = Vector2(1960, 130)
	panel.size = Vector2(650, 1310)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.04, 0.05, 0.85)
	sb.set_corner_radius_all(14)
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)
	_preview = CardView.new()
	_preview.fit_to(Rect2(2075, 150, 420, 588))
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.visible = false
	add_child(_preview)

	var t := _label("Add this pack to", 30, GOLD)
	t.position = Vector2(1985, 760)
	add_child(t)
	_target = _option(Vector2(1985, 805), Vector2(600, 60))
	_target.item_selected.connect(func(_i): _new_name.visible = _target.get_item_text(_target.selected) == NEW_COLLECTION)
	add_child(_target)
	_new_name = LineEdit.new()
	_new_name.position = Vector2(1985, 875)
	_new_name.size = Vector2(380, 60)
	_new_name.placeholder_text = "New collection name"
	_new_name.add_theme_font_size_override("font_size", 26)
	add_child(_new_name)
	_add_btn = _button("Add cards", Vector2(2380, 875), Vector2(205, 60))
	_add_btn.pressed.connect(_on_add)
	add_child(_add_btn)

	var t2 := _label("Your collections", 30, GOLD)
	t2.position = Vector2(1985, 955)
	add_child(t2)
	_list = ItemList.new()
	_list.position = Vector2(1985, 1000)
	_list.size = Vector2(600, 150)
	_list.add_theme_font_size_override("font_size", 24)
	add_child(_list)
	_code_box = TextEdit.new()
	_code_box.position = Vector2(1985, 1160)
	_code_box.size = Vector2(600, 100)
	_code_box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_code_box.add_theme_font_size_override("font_size", 20)
	_code_box.placeholder_text = "Pick a collection above and press Export, or paste a collection code and press Import."
	add_child(_code_box)
	var exp := _button("Export", Vector2(1985, 1270), Vector2(190, 60))
	exp.pressed.connect(_on_export)
	add_child(exp)
	var imp := _button("Import", Vector2(2190, 1270), Vector2(190, 60))
	imp.pressed.connect(_on_import)
	add_child(imp)
	var del := _button("Delete", Vector2(2395, 1270), Vector2(190, 60))
	del.pressed.connect(_on_delete)
	add_child(del)
	_toast = _label("", 26, GOLD)
	_toast.position = Vector2(1985, 1345)
	_toast.size = Vector2(600, 80)
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_toast)


func _slots() -> Array:
	var out: Array = []
	var gap := 16.0
	var x0 := (1940.0 - (CARD.x * 6 + gap * 5)) / 2.0
	for i in 6:
		out.append(Rect2(Vector2(x0 + i * (CARD.x + gap), 560), CARD))
	return out


func _new_pack() -> void:
	_pack = DeckStore.open_pack()
	_reveal.setup(_pack, _slots(), Vector2(970, 700))
	_added = false
	_warned = false
	_reveal_btn.visible = false
	_open_btn.visible = false
	_add_btn.disabled = true
	_update_status()


func _on_opened() -> void:
	_opened += 1
	_reveal_btn.visible = true
	_open_btn.visible = true
	_add_btn.disabled = false
	_update_status()
	_say("Click each card to flip it. Rarer cards glow: green Uncommon, blue Rare, purple Very Rare, gold Legendary.")


func _on_all_revealed() -> void:
	_reveal_btn.visible = false


func _update_status() -> void:
	_status.text = "Packs opened: %d   ·   6 cards per pack, at least 1 Uncommon or better" % _opened


func _on_open_another() -> void:
	if not _added and not _warned:
		_warned = true
		_say("This pack isn't in a collection yet. Press Add cards, or press Open another pack again to skip it.")
		return
	_new_pack()


func _target_name() -> String:
	if _target.selected < 0:
		return ""
	var t := _target.get_item_text(_target.selected)
	if t == NEW_COLLECTION:
		return _new_name.text.strip_edges()
	return t


func _on_add() -> void:
	if _added:
		_say("These cards are already in a collection.")
		return
	var nm := _target_name()
	if nm == "":
		_say("Type a name for the new collection.")
		return
	if not _reveal.revealed.has(false):
		pass
	else:
		_reveal.reveal_all(0.08)
	DeckStore.add_to_collection(nm, _pack)
	_added = true
	_add_btn.disabled = true
	_new_name.text = ""
	_refresh_collections(nm)
	_say("Added 6 cards to \"%s\"." % nm)


func _refresh_collections(select := "") -> void:
	var keep := select if select != "" else (_target_name() if _target.item_count > 0 else "")
	_target.clear()
	_list.clear()
	var names := DeckStore.collection_names()
	for n in names:
		_target.add_item(n)
		var col := DeckStore.get_collection(n)
		var idx := _list.add_item("%s   (%d cards)" % [n, DeckStore.size_of(col)])
		_list.set_item_metadata(idx, n)
	_target.add_item(NEW_COLLECTION)
	var at := names.find(keep)
	_target.select(at if at >= 0 else (0 if not names.is_empty() else names.size()))
	if at >= 0:
		_list.select(at)
	_new_name.visible = _target.get_item_text(_target.selected) == NEW_COLLECTION


func _selected_collection() -> String:
	var sel := _list.get_selected_items()
	return _list.get_item_metadata(sel[0]) if sel.size() > 0 else ""


func _on_export() -> void:
	var nm := _selected_collection()
	if nm == "":
		_say("Pick a collection in the list first.")
		return
	var code := DeckStore.export_collection_code(DeckStore.get_collection(nm))
	_code_box.text = code
	DisplayServer.clipboard_set(code)
	_say("Code for \"%s\" copied to the clipboard." % nm)


func _on_import() -> void:
	var text := _code_box.text
	if text.strip_edges() == "":
		text = DisplayServer.clipboard_get()
	var col := DeckStore.import_collection_code(text)
	if col.has("error"):
		_say(col["error"])
		return
	var nm: String = col["name"]
	var base := nm
	var n := 2
	while not DeckStore.get_collection(nm).is_empty():
		nm = "%s (%d)" % [base, n]
		n += 1
	col["name"] = nm
	DeckStore.save_collection(col)
	_refresh_collections(nm)
	_say("Imported \"%s\" (%d cards)." % [nm, DeckStore.size_of(col)])


func _on_delete() -> void:
	var nm := _selected_collection()
	if nm == "":
		_say("Pick a collection in the list first.")
		return
	var code := DeckStore.export_collection_code(DeckStore.get_collection(nm))
	DeckStore.delete_collection(nm)
	_code_box.text = code
	_refresh_collections()
	_say("Deleted \"%s\". Its code is in the box, so Import brings it back." % nm)


func _show_preview(c: Dictionary) -> void:
	_preview.setup(c)
	_preview.visible = true


func _say(t: String) -> void:
	_toast.text = t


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
	b.add_theme_font_size_override("font_size", 28)
	return b


func _option(pos: Vector2, sz: Vector2) -> OptionButton:
	var o := OptionButton.new()
	o.position = pos
	o.size = sz
	o.add_theme_font_size_override("font_size", 26)
	o.get_popup().add_theme_font_size_override("font_size", 26)
	return o

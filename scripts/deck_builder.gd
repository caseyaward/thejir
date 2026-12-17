class_name DeckBuilder
extends Control
## Deck builder screen: browse the catalog, build a deck, save/load/delete,
## generate random decks by creature type, and export/import deck codes.

signal closed

const W := 2660.0
const H := 1470.0
const CELL := Vector2(232, 325)       # one card in the collection grid
const GOLD := Color("ffd34d")

var deck := {"name": "New deck", "cards": {}}
var _dirty := false

var _grid: GridContainer
var _scroll: ScrollContainer
var _type_filter: OptionButton
var _rarity_filter: OptionButton
var _search: LineEdit
var _name_edit: LineEdit
var _list: ItemList
var _count_label: Label
var _problems_label: Label
var _saved: OptionButton
var _collection: OptionButton           # "All cards" or a collection from opened packs
var _random_type: OptionButton
var _code_box: TextEdit
var _toast: Label
var _preview: CardView
var _holders := {}                    # card id -> holder Control (for count badges)


func _ready() -> void:
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	_rebuild_grid()
	_refresh_deck()
	_refresh_saved()
	_say("Click a card to add it. Right-click to remove one.")


# --- layout -------------------------------------------------------------------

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

	var title := _label("Deck Builder", 64, Color("f1dca0"))
	title.position = Vector2(70, 30)
	add_child(title)
	var back := _button("Back to menu", Vector2(2330, 40), Vector2(270, 70))
	back.pressed.connect(_on_back)
	add_child(back)

	# --- filters
	_search = LineEdit.new()
	_search.placeholder_text = "Search cards or effects..."
	_search.position = Vector2(70, 130)
	_search.size = Vector2(520, 60)
	_search.add_theme_font_size_override("font_size", 28)
	_search.text_changed.connect(func(_t): _rebuild_grid())
	add_child(_search)
	_type_filter = _option(Vector2(610, 130), Vector2(330, 60))
	_type_filter.add_item("All types")
	for t in DeckStore.DECK_TYPES:
		_type_filter.add_item(t)
	_type_filter.item_selected.connect(func(_i): _rebuild_grid())
	add_child(_type_filter)
	_rarity_filter = _option(Vector2(960, 130), Vector2(300, 60))
	_rarity_filter.add_item("All rarities")
	for r in CardDB.RARITY_LIMITS.keys():
		_rarity_filter.add_item(r)
	_rarity_filter.item_selected.connect(func(_i): _rebuild_grid())
	add_child(_rarity_filter)
	_collection = _option(Vector2(1280, 130), Vector2(590, 60))
	_collection.item_selected.connect(_on_collection_selected)
	add_child(_collection)

	# --- collection grid
	_scroll = ScrollContainer.new()
	_scroll.position = Vector2(70, 210)
	_scroll.size = Vector2(1210, 1220)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_grid = GridContainer.new()
	_grid.columns = 5
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	_scroll.add_child(_grid)

	# --- preview
	_preview = CardView.new()
	_preview.fit_to(Rect2(1310, 210, 560, 784))
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.visible = false
	add_child(_preview)

	# --- random deck by type (under the preview)
	var rnd_title := _label("Quick random deck", 32, GOLD)
	rnd_title.position = Vector2(1310, 1020)
	add_child(rnd_title)
	_random_type = _option(Vector2(1310, 1070), Vector2(330, 64))
	_random_type.add_item("Any type")
	for t in DeckStore.DECK_TYPES:
		_random_type.add_item(t)
	add_child(_random_type)
	var gen := _button("Generate", Vector2(1660, 1070), Vector2(210, 64))
	gen.pressed.connect(_on_generate)
	add_child(gen)
	var gen_note := _label("Replaces the deck on the right\nwith 20 random legal cards.", 24, Color("e0d0c0"))
	gen_note.position = Vector2(1310, 1150)
	add_child(gen_note)

	# --- deck panel (right)
	var panel := Panel.new()
	panel.position = Vector2(1900, 130)
	panel.size = Vector2(700, 1300)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.04, 0.05, 0.85)
	sb.set_corner_radius_all(14)
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)

	_saved = _option(Vector2(1925, 150), Vector2(430, 60))
	_saved.item_selected.connect(_on_saved_selected)
	add_child(_saved)
	var new_btn := _button("New", Vector2(2370, 150), Vector2(205, 60))
	new_btn.pressed.connect(_on_new)
	add_child(new_btn)

	_name_edit = LineEdit.new()
	_name_edit.position = Vector2(1925, 225)
	_name_edit.size = Vector2(650, 60)
	_name_edit.add_theme_font_size_override("font_size", 30)
	_name_edit.placeholder_text = "Deck name"
	_name_edit.text_changed.connect(func(t):
		deck["name"] = t
		_dirty = true)
	add_child(_name_edit)

	_count_label = _label("", 30, Color.WHITE)
	_count_label.position = Vector2(1925, 300)
	add_child(_count_label)

	_list = ItemList.new()
	_list.position = Vector2(1925, 350)
	_list.size = Vector2(650, 560)
	_list.add_theme_font_size_override("font_size", 26)
	_list.item_clicked.connect(_on_list_clicked)
	add_child(_list)

	_problems_label = _label("", 24, Color("ffb3a0"))
	_problems_label.position = Vector2(1925, 920)
	_problems_label.size = Vector2(650, 100)
	_problems_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_problems_label)

	var save_btn := _button("Save", Vector2(1925, 1025), Vector2(205, 64))
	save_btn.pressed.connect(_on_save)
	add_child(save_btn)
	var del_btn := _button("Delete", Vector2(2148, 1025), Vector2(205, 64))
	del_btn.pressed.connect(_on_delete)
	add_child(del_btn)
	var clear_btn := _button("Clear", Vector2(2370, 1025), Vector2(205, 64))
	clear_btn.pressed.connect(func():
		deck["cards"] = {}
		_dirty = true
		_refresh_deck())
	add_child(clear_btn)

	var code_title := _label("Deck code", 28, GOLD)
	code_title.position = Vector2(1925, 1105)
	add_child(code_title)
	_code_box = TextEdit.new()
	_code_box.position = Vector2(1925, 1145)
	_code_box.size = Vector2(650, 120)
	_code_box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_code_box.add_theme_font_size_override("font_size", 22)
	_code_box.placeholder_text = "Press Export to get this deck's code, or paste a code here and press Import."
	add_child(_code_box)
	var exp := _button("Export (copy)", Vector2(1925, 1285), Vector2(315, 64))
	exp.pressed.connect(_on_export)
	add_child(exp)
	var imp := _button("Import", Vector2(2260, 1285), Vector2(315, 64))
	imp.pressed.connect(_on_import)
	add_child(imp)

	_toast = _label("", 30, GOLD)
	_toast.position = Vector2(1925, 1365)
	_toast.size = Vector2(650, 50)
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_toast)


func _rebuild_grid() -> void:
	for ch in _grid.get_children():
		ch.queue_free()
	_holders = {}
	var q := _search.text.strip_edges().to_lower()
	var t := "" if _type_filter.selected <= 0 else _type_filter.get_item_text(_type_filter.selected)
	var r := "" if _rarity_filter.selected <= 0 else _rarity_filter.get_item_text(_rarity_filter.selected)
	var owned = _owned()
	for c in CardDB.cards:
		if owned != null and int(owned.get(str(c["id"]), 0)) <= 0:
			continue
		if t != "" and not str(c["type"]).to_lower().contains(t.to_lower()):
			continue
		if r != "" and c["rarity"] != r:
			continue
		if q != "":
			var hay := (str(c["name"]) + " " + str(c["type"]) + " " + " ".join(c["effects"])).to_lower()
			if not hay.contains(q):
				continue
		_grid.add_child(_make_holder(c))
	_update_badges()


func _make_holder(c: Dictionary) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = CELL
	holder.mouse_filter = Control.MOUSE_FILTER_PASS
	var v := CardView.new()
	v.setup(c)
	v.fit_to(Rect2(Vector2.ZERO, CELL))
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	v.clicked.connect(func(_v): _add(c))
	v.gui_input.connect(_on_card_input.bind(c))
	v.hovered.connect(func(_v): _show_preview(c))
	holder.add_child(v)
	var badge := _label("", 34, GOLD)
	badge.name = "Badge"
	badge.position = Vector2(0, CELL.y - 60)
	badge.size = Vector2(CELL.x, 50)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_theme_constant_override("outline_size", 12)
	holder.add_child(badge)
	_holders[str(c["id"])] = holder
	return holder


func _update_badges() -> void:
	for k in _holders:
		var holder: Control = _holders[k]
		var c := DeckStore.card_by_id(int(k))
		var n := int(deck["cards"].get(k, 0))
		var lim := DeckStore.limit_for(c)
		var owned = _owned()
		if owned != null:
			lim = mini(lim, int(owned.get(k, 0)))
		var badge: Label = holder.get_node("Badge")
		if owned != null:
			badge.text = "%d / %d  (own %d)" % [n, lim, int(owned.get(k, 0))]
		else:
			badge.text = ("In deck: %d / %d" % [n, lim]) if n > 0 else ""
		holder.modulate = Color.WHITE if n < lim else Color(0.7, 0.7, 0.7)


# --- deck panel -----------------------------------------------------------------

## Card counts of the deck's collection, or null when the deck may use every card.
func _owned():
	var nm := str(deck.get("collection", ""))
	if nm == "":
		return null
	return DeckStore.get_collection(nm).get("cards", {})


func _refresh_collections() -> void:
	_collection.clear()
	_collection.add_item("All cards (no collection)")
	var nm := str(deck.get("collection", ""))
	var names := DeckStore.collection_names()
	if nm != "" and not names.has(nm):
		names.append(nm)
	for i in names.size():
		_collection.add_item("Collection: %s" % names[i])
		if names[i] == nm:
			_collection.select(i + 1)
	if nm == "":
		_collection.select(0)


func _on_collection_selected(i: int) -> void:
	deck["collection"] = "" if i <= 0 else _collection.get_item_text(i).trim_prefix("Collection: ")
	_dirty = true
	_rebuild_grid()
	_refresh_deck()
	_say("This deck can only use cards from \"%s\"." % deck["collection"] if deck["collection"] != "" else "This deck can use any card.")


func _refresh_deck() -> void:
	_name_edit.text = deck["name"]
	if _collection.item_count == 0 or str(deck.get("collection", "")) != ("" if _collection.selected <= 0 else _collection.get_item_text(_collection.selected).trim_prefix("Collection: ")):
		_refresh_collections()
		_rebuild_grid()
	_list.clear()
	var ids: Array = deck["cards"].keys()
	ids.sort_custom(func(a, b):
		var ca := DeckStore.card_by_id(int(a))
		var cb := DeckStore.card_by_id(int(b))
		if ca["type"] != cb["type"]:
			return str(ca["type"]) < str(cb["type"])
		return str(ca["name"]) < str(cb["name"]))
	for k in ids:
		var c := DeckStore.card_by_id(int(k))
		var idx := _list.add_item("%dx  %s   (%s, %s)" % [int(deck["cards"][k]), c["name"], c["type"], c["rarity"]])
		_list.set_item_metadata(idx, k)
	var n := DeckStore.size_of(deck)
	_count_label.text = "%d cards  (legal decks have %d-%d)" % [n, DeckStore.MIN_SIZE, DeckStore.MAX_SIZE]
	var probs := DeckStore.problems(deck)
	_problems_label.text = " ".join(probs) if not probs.is_empty() else "Deck is legal."
	_problems_label.add_theme_color_override("font_color", Color("ffb3a0") if not probs.is_empty() else Color("b8ffb0"))
	_update_badges()


func _refresh_saved(select: String = "") -> void:
	_saved.clear()
	_saved.add_item("Load a saved deck...")
	var names := DeckStore.names()
	for i in names.size():
		_saved.add_item(names[i])
		if names[i] == select:
			_saved.select(i + 1)
	if select == "":
		_saved.select(0)


func _add(c: Dictionary) -> void:
	var why := DeckStore.can_add(deck, c)
	if why != "":
		_say(why)
		return
	var k := str(c["id"])
	deck["cards"][k] = int(deck["cards"].get(k, 0)) + 1
	_dirty = true
	_refresh_deck()


func _remove(k: String) -> void:
	if not deck["cards"].has(k):
		return
	deck["cards"][k] = int(deck["cards"][k]) - 1
	if int(deck["cards"][k]) <= 0:
		deck["cards"].erase(k)
	_dirty = true
	_refresh_deck()


# --- events -------------------------------------------------------------------

func _on_card_input(event: InputEvent, c: Dictionary) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_remove(str(c["id"]))


func _on_list_clicked(index: int, _pos: Vector2, button: int) -> void:
	var k: String = _list.get_item_metadata(index)
	if button == MOUSE_BUTTON_LEFT or button == MOUSE_BUTTON_RIGHT:
		_remove(k)
	_show_preview(DeckStore.card_by_id(int(k)))


func _on_new() -> void:
	deck = {"name": "New deck", "cards": {}, "collection": deck.get("collection", "")}
	_dirty = false
	_refresh_deck()
	_refresh_saved()


func _on_saved_selected(i: int) -> void:
	if i <= 0:
		return
	var d := DeckStore.get_deck(_saved.get_item_text(i))
	if d.is_empty():
		return
	deck = {"name": d["name"], "cards": d["cards"].duplicate(), "collection": d.get("collection", ""), "draft": d.get("draft", false)}
	_dirty = false
	_refresh_deck()
	_say("Loaded \"%s\"." % d["name"])


func _on_save() -> void:
	var nm := str(deck["name"]).strip_edges()
	if nm == "":
		_say("Give the deck a name first.")
		return
	deck["name"] = nm
	DeckStore.save_deck(deck)
	_dirty = false
	_refresh_saved(nm)
	var probs := DeckStore.problems(deck)
	_say("Saved \"%s\"." % nm if probs.is_empty() else "Saved \"%s\" (not legal yet, so it can't be picked for a game)." % nm)


func _on_delete() -> void:
	var nm := str(deck["name"]).strip_edges()
	if DeckStore.get_deck(nm).is_empty():
		_say("\"%s\" isn't saved." % nm)
		return
	DeckStore.delete_deck(nm)
	_refresh_saved()
	_say("Deleted \"%s\". It's still open here, so press Save to undo." % nm)


func _on_generate() -> void:
	var t := "" if _random_type.selected <= 0 else _random_type.get_item_text(_random_type.selected)
	deck = DeckStore.random_deck(t, DeckStore.RANDOM_SIZE, false, str(deck.get("collection", "")))
	_dirty = true
	_refresh_deck()
	_refresh_saved()
	_say("Generated \"%s\". Rename it and Save to keep it." % deck["name"])


func _on_export() -> void:
	var code := DeckStore.export_code(deck)
	_code_box.text = code
	DisplayServer.clipboard_set(code)
	_say("Code copied to the clipboard.")


func _on_import() -> void:
	var text := _code_box.text
	if text.strip_edges() == "":
		text = DisplayServer.clipboard_get()
	var d := DeckStore.import_code(text)
	if d.has("error"):
		_say(d["error"])
		return
	deck = d
	_dirty = true
	_refresh_deck()
	_refresh_saved()
	_say("Imported \"%s\". Press Save to keep it." % d["name"])


func _on_back() -> void:
	if _dirty and DeckStore.size_of(deck) > 0:
		_say("Unsaved changes. Press Save, or Back again to leave without saving.")
		_dirty = false
		return
	closed.emit()


func _show_preview(c: Dictionary) -> void:
	if c.is_empty():
		return
	_preview.setup(c)
	_preview.visible = true


func _say(t: String) -> void:
	_toast.text = t


# --- helpers ------------------------------------------------------------------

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

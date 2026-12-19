class_name ShopScreen
extends Control
## Collection > Shop. Spend Asters on card packs (100) or on the 30 cards in stock
## (Common 50, Uncommon 200, Rare 500, Very Rare 1,000). The stock changes after every
## single player game. Sell your cards for a quarter of their price. Packs won in
## Survival are opened here for free.

signal closed

const W := 2660.0
const H := 1470.0
const GOLD := Color("ffd34d")
const CELL := Vector2(200, 280)
const CARD := Vector2(296, 414)

var _mode := "buy"                    # buy or sell
var _grid: GridContainer
var _scroll: ScrollContainer
var _balance: HBoxContainer
var _tabs: Array = []
var _grid_title: Label
var _preview: CardView
var _info: Label
var _action: Button
var _toast: Label
var _buy_pack: Button
var _open_pack: Button
var _selected := -1                   # buy: stock index; sell: card id
var _cells := {}                      # key -> cell Control
var _pack_layer: Control


func _ready() -> void:
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	_refresh()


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
	var title := _label("Shop", 64, Color("f1dca0"))
	title.position = Vector2(70, 30)
	add_child(title)
	_balance = Aster.amount("", 54, Color("ffe08a"))
	_balance.position = Vector2(1500, 36)
	_balance.size = Vector2(760, 80)
	_balance.alignment = BoxContainer.ALIGNMENT_END
	add_child(_balance)
	var back := _button("Back to menu", Vector2(2330, 40), Vector2(270, 70))
	back.icon = preload("res://assets/menu/arrow_left.png")
	back.add_theme_constant_override("icon_max_width", 28)
	back.pressed.connect(func():
		Sfx.play("ui_back", -3.0)
		closed.emit())
	add_child(back)

	# --- packs (left)
	var pp := _panel(Rect2(70, 140, 500, 1290))
	add_child(pp)
	var pt := _label("Card Pack", 44, GOLD)
	pt.position = Vector2(70, 160)
	pt.size = Vector2(500, 60)
	pt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(pt)
	var back_art := TextureRect.new()
	back_art.texture = load("res://assets/board/card_back.png")
	back_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	back_art.position = Vector2(140, 240)
	back_art.size = Vector2(360, 504)
	back_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back_art)
	var shimmer := Fx.ring("card_rarity_glow", back_art.size, Fx.rarity_params("Rare").merged({"intensity": 0.8}, true))
	back_art.add_child(shimmer)
	var pd := _label("6 cards, at least one Uncommon or better. Legendaries are only found in packs!", 26, Color("e0d0c0"))
	pd.position = Vector2(90, 760)
	pd.size = Vector2(460, 130)
	pd.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pd.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(pd)
	_buy_pack = _button("Buy a pack:  %d" % Profile.PACK_PRICE, Vector2(110, 925), Vector2(420, 90))
	_buy_pack.icon = Aster.TEX
	_buy_pack.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_buy_pack.add_theme_constant_override("icon_max_width", 52)
	_buy_pack.add_theme_font_size_override("font_size", 32)
	_buy_pack.pressed.connect(_on_buy_pack)
	add_child(_buy_pack)
	_open_pack = _button("", Vector2(110, 1030), Vector2(420, 90))
	_open_pack.add_theme_font_size_override("font_size", 30)
	_open_pack.pressed.connect(_on_open_owned_pack)
	add_child(_open_pack)
	var prices := _label("Card prices\nCommon 50  ·  Uncommon 200\nRare 500  ·  Very Rare 1,000\n\nSelling pays a quarter of the price.", 26, Color("c8b8a8"))
	prices.position = Vector2(90, 1150)
	prices.size = Vector2(460, 260)
	prices.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(prices)

	# --- cards (middle)
	for i in 2:
		var tb := _button(["Buy cards", "Sell cards"][i], Vector2(610 + i * 330, 140), Vector2(310, 70))
		tb.toggle_mode = true
		tb.add_theme_font_size_override("font_size", 32)
		var m: String = ["buy", "sell"][i]
		tb.pressed.connect(func(): _set_mode(m))
		add_child(tb)
		_tabs.append(tb)
	_grid_title = _label("", 28, Color("e0d0c0"))
	_grid_title.position = Vector2(1290, 150)
	_grid_title.size = Vector2(620, 60)
	_grid_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_grid_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_grid_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_grid_title)
	_scroll = ScrollContainer.new()
	_scroll.position = Vector2(610, 230)
	_scroll.size = Vector2(1310, 1200)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_grid = GridContainer.new()
	_grid.columns = 6
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 14)
	_scroll.add_child(_grid)

	# --- selected card (right)
	add_child(_panel(Rect2(1960, 140, 650, 1290)))
	_preview = CardView.new()
	_preview.fit_to(Rect2(2025, 165, 520, 728))
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.lift_on_hover = false
	_preview.visible = false
	add_child(_preview)
	_info = _label("Click a card to see it here.", 30, Color.WHITE)
	_info.position = Vector2(1990, 910)
	_info.size = Vector2(590, 200)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_info)
	_action = _button("", Vector2(2035, 1120), Vector2(500, 100))
	_action.add_theme_font_size_override("font_size", 36)
	_action.icon = Aster.TEX
	_action.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_action.add_theme_constant_override("icon_max_width", 56)
	_action.pressed.connect(_on_action)
	_action.visible = false
	add_child(_action)
	_toast = _label("", 28, GOLD)
	_toast.position = Vector2(1990, 1240)
	_toast.size = Vector2(590, 170)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_toast)


func _set_mode(m: String) -> void:
	if m != _mode:
		Sfx.play("ui_confirm", -6.0)
	_mode = m
	_selected = -1
	_preview.visible = false
	_toast.text = ""
	_refresh()


func _refresh() -> void:
	for i in _tabs.size():
		(_tabs[i] as Button).button_pressed = ["buy", "sell"][i] == _mode
	(_balance.get_child(1) as Label).text = Aster.balance_text()
	_buy_pack.disabled = not Profile.can_afford(Profile.PACK_PRICE)
	_open_pack.visible = Profile.packs() > 0
	_open_pack.text = "Open a won pack  (%d)" % Profile.packs()
	_rebuild_grid()
	_refresh_selected()


func _rebuild_grid() -> void:
	for ch in _grid.get_children():
		ch.queue_free()
	_cells = {}
	if _mode == "buy":
		_grid_title.text = "New cards after every single player game"
		var stock := Profile.shop_stock()
		for i in stock.size():
			var c := DeckStore.card_by_id(int(stock[i]["id"]))
			var sold: bool = stock[i]["sold"]
			_grid.add_child(_make_cell(c, i, "Sold" if sold else Profile.fmt(Profile.price(c)), not sold, sold))
	else:
		var n := 0
		var order := {"Common": 0, "Uncommon": 1, "Rare": 2, "Very Rare": 3, "Legendary": 4}
		var cards := CardDB.cards.filter(func(c): return Profile.really_owned(c["id"]) > 0)
		cards.sort_custom(func(a, b):
			if order[a["rarity"]] != order[b["rarity"]]:
				return order[a["rarity"]] < order[b["rarity"]]
			return str(a["name"]) < str(b["name"]))
		for c in cards:
			n += Profile.really_owned(c["id"])
			_grid.add_child(_make_cell(c, int(c["id"]), "%s  (own %d)" % [Profile.fmt(Profile.sell_price(c)), Profile.really_owned(c["id"])], true, false))
		_grid_title.text = "You own %d card%s. Click one to sell a copy." % [n, "" if n == 1 else "s"]
		if cards.is_empty():
			_grid_title.text = "You don't own any cards yet."


func _make_cell(c: Dictionary, key: int, tag: String, with_icon: bool, dim: bool) -> Control:
	var cell := Control.new()
	cell.custom_minimum_size = CELL + Vector2(0, 50)
	cell.mouse_filter = Control.MOUSE_FILTER_PASS
	var v := CardView.new()
	v.setup(c)
	v.fit_to(Rect2(Vector2.ZERO, CELL))
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	v.clicked.connect(func(_v): _select(key))
	cell.add_child(v)
	var row := Aster.amount(tag, 28, Color("ffe08a") if not dim else Color("aaaaaa"))
	if not with_icon:
		row.get_child(0).visible = false
	row.position = Vector2(0, CELL.y + 4)
	row.size = Vector2(CELL.x, 44)
	cell.add_child(row)
	if dim:
		v.modulate = Color(0.35, 0.35, 0.35)
	_cells[key] = cell
	return cell


func _select(key: int) -> void:
	Sfx.play("card_select", -6.0)
	_selected = key
	_toast.text = ""
	_refresh_selected()


func _selected_card() -> Dictionary:
	if _selected < 0:
		return {}
	if _mode == "buy":
		var stock := Profile.shop_stock()
		return DeckStore.card_by_id(int(stock[_selected]["id"])) if _selected < stock.size() else {}
	return DeckStore.card_by_id(_selected)


func _refresh_selected() -> void:
	for k in _cells:
		var cv: Control = (_cells[k] as Control).get_child(0)
		(cv as CardView).set_highlight(GOLD if k == _selected else null)
	var c := _selected_card()
	if c.is_empty():
		_preview.visible = false
		_action.visible = false
		_info.text = "Click a card to see it here." if _mode == "buy" else "Click one of your cards to sell it."
		return
	_preview.setup(c)
	_preview.visible = true
	var own := Profile.really_owned(c["id"])
	_info.text = "%s  ·  %s\nYou own %d." % [c["name"], c["rarity"], own]
	_action.visible = true
	if _mode == "buy":
		var sold: bool = Profile.shop_stock()[_selected]["sold"]
		_action.text = "Sold" if sold else "Buy for %s" % Profile.fmt(Profile.price(c))
		_action.disabled = sold or not Profile.can_afford(Profile.price(c))
		if not sold and not Profile.can_afford(Profile.price(c)):
			_info.text += "\nYou need %s more Asters." % Profile.fmt(Profile.price(c) - Profile.asters())
	else:
		_action.text = "Sell one for %s" % Profile.fmt(Profile.sell_price(c))
		_action.disabled = own <= 0
		var used := _decks_needing(c)
		if not used.is_empty():
			_info.text += "\nSelling one leaves too few for: %s" % ", ".join(used)


## Saved decks that would no longer have enough owned copies if one is sold.
func _decks_needing(c: Dictionary) -> Array:
	var out: Array = []
	var k := str(int(c["id"]))
	for d in DeckStore.decks:
		if int(d["cards"].get(k, 0)) > Profile.really_owned(c["id"]) - 1:
			out.append(d["name"])
	return out


func _on_action() -> void:
	var c := _selected_card()
	if c.is_empty():
		return
	if _mode == "buy":
		if Profile.shop_stock()[_selected]["sold"]:
			return
		if not Profile.spend(Profile.price(c)):
			Sfx.play("ui_error", -4.0)
			_toast.text = "Not enough Asters."
			return
		Profile.add_card(c)
		Profile.mark_sold(_selected)
		Sfx.play("multiplier_tick", -3.0)
		Sfx.play({"Common": "rarity_reveal_common", "Uncommon": "rarity_reveal_uncommon", "Rare": "rarity_reveal_rare"}.get(c["rarity"], "rarity_reveal_epic"), -4.0)
		_toast.text = "Bought %s. It's in your collection." % c["name"]
	else:
		if not Profile.remove_card(c):
			return
		Profile.add_asters(Profile.sell_price(c))
		Sfx.play("multiplier_tick", -3.0)
		_toast.text = "Sold %s for %s Asters." % [c["name"], Profile.fmt(Profile.sell_price(c))]
		if Profile.really_owned(c["id"]) <= 0:
			_selected = -1
	var keep := _scroll.scroll_vertical
	_refresh()
	await get_tree().process_frame
	_scroll.scroll_vertical = keep


# --- packs -------------------------------------------------------------------------

func _on_buy_pack() -> void:
	if not Profile.spend(Profile.PACK_PRICE):
		Sfx.play("ui_error", -4.0)
		_toast.text = "Not enough Asters."
		return
	Sfx.play("multiplier_tick", -3.0)
	_show_pack()


func _on_open_owned_pack() -> void:
	if Profile.use_pack():
		_show_pack()


## Full-screen pack opening. The cards join your collection as soon as it tears open.
func _show_pack() -> void:
	_refresh()
	if _pack_layer:
		_pack_layer.queue_free()
	var layer := ColorRect.new()
	layer.color = Color(0.02, 0.01, 0.02, 0.9)
	layer.size = Vector2(W, H)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(layer)
	_pack_layer = layer
	var pack := DeckStore.open_pack()
	var reveal := PackReveal.new()
	reveal.size = Vector2(W, H)
	layer.add_child(reveal)
	var gap := 20.0
	var x0 := (W - (CARD.x * 6 + gap * 5)) / 2.0
	var slots: Array = []
	for i in 6:
		slots.append(Rect2(Vector2(x0 + i * (CARD.x + gap), 470), CARD))
	reveal.setup(pack, slots, Vector2(W / 2.0, 680))
	var hint := _label("Click the pack to open it", 40, Color("f1dca0"))
	hint.position = Vector2(0, 120)
	hint.size = Vector2(W, 70)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layer.add_child(hint)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 30)
	row.position = Vector2(0, 1020)
	row.size = Vector2(W, 100)
	row.visible = false
	layer.add_child(row)
	var reveal_all := _button("Reveal all", Vector2.ZERO, Vector2(380, 90))
	reveal_all.custom_minimum_size = Vector2(380, 90)
	reveal_all.pressed.connect(func(): reveal.reveal_all())
	row.add_child(reveal_all)
	var another := _button("", Vector2.ZERO, Vector2(460, 90))
	another.custom_minimum_size = Vector2(460, 90)
	another.add_theme_constant_override("icon_max_width", 48)
	another.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	another.pressed.connect(func():
		if Profile.packs() > 0:
			_on_open_owned_pack()
		else:
			_on_buy_pack())
	row.add_child(another)
	var done := _button("Done", Vector2.ZERO, Vector2(300, 90))
	done.custom_minimum_size = Vector2(300, 90)
	done.pressed.connect(func():
		Sfx.play("ui_back", -3.0)
		layer.queue_free()
		_pack_layer = null
		_refresh())
	row.add_child(done)
	reveal.opened.connect(func():
		Profile.add_cards(pack)
		Records.record_pack()
		hint.text = "Added to your collection. Click each card to flip it."
		if Profile.packs() > 0:
			another.text = "Open another  (%d left)" % Profile.packs()
			another.icon = null
			another.disabled = false
		else:
			another.text = "Buy another:  %d" % Profile.PACK_PRICE
			another.icon = Aster.TEX
			another.disabled = not Profile.can_afford(Profile.PACK_PRICE)
		row.visible = true
		(_balance.get_child(1) as Label).text = Aster.balance_text())
	reveal.all_revealed.connect(func(): reveal_all.visible = false)


# --- helpers -----------------------------------------------------------------------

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

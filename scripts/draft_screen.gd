class_name DraftScreen
extends Control
## Draft Mode. 10 packs are opened one at a time. Players take turns picking
## one card each from the open pack; the first pick alternates between packs
## (Player 1 starts pack 1, Player 2 starts pack 2, ...). Each player ends with
## 30 cards, may then cut up to 10 of them, and the match starts.

signal closed
signal start_match(lists: Array, ai: bool, pad: bool)

const W := 2660.0
const H := 1470.0
const GOLD := Color("ffd34d")
const PACKS := 10
const MAX_CUT := 10
const CARD := Vector2(290, 406)
const THUMB := Vector2(104, 146)
const P_COLORS := [Color("7fc8ff"), Color("ff9a7f")]

var ai := false
var pad := false
var players := "all"                  # "single" (vs Computer only), "multi" (2 players only) or "all"
var gamepad: GamepadCursor            # the game's cursor, for Player 2 in pad mode
var names := ["Player 1", "Player 2"]

var _pack_no := 0
var _pack: Array = []
var _taken: Array = []                # per card in the pack: -1 or the player who took it
var _turn := 0                        # whose pick it is
var _picks := [[], []]                # card Dictionaries per player
var _cut := [[], []]                  # indexes into _picks removed per player
var _cutting := -1
var _busy := false

var _layer: Control                   # everything for the current phase
var _reveal: PackReveal
var _preview: CardView
var _banner: Label
var _msg: Label
var _stash_grids: Array = []
var _stash_labels: Array = []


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
	var title := _label("Draft Mode", 64, Color("f1dca0"))
	title.position = Vector2(70, 30)
	add_child(title)
	var back := _button("Quit draft", Vector2(2330, 40), Vector2(270, 70))
	back.pressed.connect(func():
		if gamepad:
			gamepad.set_active(false)
		closed.emit())
	add_child(back)
	_layer = Control.new()
	_layer.size = Vector2(W, H)
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layer)
	_show_mode_pick()


func _clear_layer() -> void:
	for ch in _layer.get_children():
		ch.queue_free()
	_stash_grids = []
	_stash_labels = []


# --- 1. choose players -------------------------------------------------------------

func _show_mode_pick() -> void:
	_clear_layer()
	var info := _label("10 packs of 6 cards. Take turns picking one card at a time until each player has 30.\nThe first pick alternates each pack. Then each player may cut up to 10 cards before the match.", 32, Color.WHITE)
	info.position = Vector2(0, 330)
	info.size = Vector2(W, 120)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layer.add_child(info)
	var modes := []
	if players != "multi":
		modes.append(["Start draft vs Computer", true, false])
	if players != "single":
		modes.append(["Draft: 2 Players (Share Mouse)", false, false])
		modes.append(["Draft: 2 Players (Mouse + Gamepad)", false, true])
	for i in modes.size():
		var m: Array = modes[i]
		var b := _button(m[0], Vector2(980, 540 + i * 120), Vector2(700, 95))
		b.pressed.connect(func(): _begin(m[1], m[2]))
		_layer.add_child(b)
	_msg = _label("", 30, Color("ffb3a0"))
	_msg.position = Vector2(0, 920)
	_msg.size = Vector2(W, 50)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layer.add_child(_msg)


func _begin(vs_ai: bool, use_pad: bool) -> void:
	if use_pad and gamepad and not gamepad.pad_connected() and not OS.get_cmdline_user_args().has("--fakepad"):
		_msg.text = "No gamepad found. Connect one, then try again."
		return
	ai = vs_ai
	pad = use_pad
	names = ["Player 1", "Computer" if ai else "Player 2"]
	if gamepad:
		gamepad.set_active(pad)
	_picks = [[], []]
	_pack_no = 0
	_build_pick_layout()
	_next_pack()


# --- 2. picking --------------------------------------------------------------------

func _build_pick_layout() -> void:
	_clear_layer()
	_banner = _label("", 46, GOLD)
	_banner.position = Vector2(0, 130)
	_banner.size = Vector2(1940, 70)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layer.add_child(_banner)
	_reveal = PackReveal.new()
	_reveal.size = Vector2(W, H)
	_reveal.click_to_open = false
	_reveal.card_pressed.connect(_on_card_pressed)
	_reveal.card_hovered.connect(func(i): _show_preview(_pack[i]))
	_layer.add_child(_reveal)
	_preview = CardView.new()
	_preview.fit_to(Rect2(1990, 130, 600, 760))
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.visible = false
	_layer.add_child(_preview)
	for p in 2:
		var x := 40.0 + p * 1310.0
		var panel := Panel.new()
		panel.position = Vector2(x, 905)
		panel.size = Vector2(1270, 535)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.07, 0.04, 0.05, 0.85)
		sb.border_color = P_COLORS[p]
		sb.set_border_width_all(4)
		sb.set_corner_radius_all(14)
		panel.add_theme_stylebox_override("panel", sb)
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_layer.add_child(panel)
		var l := _label("", 30, P_COLORS[p])
		l.position = Vector2(x + 20, 912)
		_layer.add_child(l)
		_stash_labels.append(l)
		var g := GridContainer.new()
		g.columns = 11
		g.position = Vector2(x + 20, 960)
		g.add_theme_constant_override("h_separation", 9)
		g.add_theme_constant_override("v_separation", 8)
		_layer.add_child(g)
		_stash_grids.append(g)
	_msg = _label("", 28, Color("e0d0c0"))
	_msg.position = Vector2(0, 840)
	_msg.size = Vector2(1940, 50)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layer.add_child(_msg)
	_refresh_stashes()


func _slots() -> Array:
	var out: Array = []
	var gap := 18.0
	var x0 := (1940.0 - (CARD.x * 6 + gap * 5)) / 2.0
	for i in 6:
		out.append(Rect2(Vector2(x0 + i * (CARD.x + gap), 225), CARD))
	return out


func _next_pack() -> void:
	if _pack_no >= PACKS:
		_start_cut(0)
		return
	_busy = true
	_pack = DeckStore.open_pack()
	_taken = []
	_taken.resize(_pack.size())
	_taken.fill(-1)
	_turn = _pack_no % 2
	_banner.text = "Pack %d of %d   ·   %s picks first" % [_pack_no + 1, PACKS, names[_turn]]
	_msg.text = ""
	_reveal.setup(_pack, _slots(), Vector2(970, 430))
	await get_tree().create_timer(0.7).timeout
	_reveal.open()
	await _reveal.opened
	await _reveal.reveal_all(0.12)
	await get_tree().create_timer(0.3).timeout
	_busy = false
	_prompt_pick()


func _prompt_pick() -> void:
	_banner.text = "Pack %d of %d   ·   %s, pick a card" % [_pack_no + 1, PACKS, names[_turn]]
	_banner.add_theme_color_override("font_color", P_COLORS[_turn])
	if pad:
		_msg.text = "%s uses the %s." % [names[_turn], "mouse" if _turn == 0 else "gamepad (A to pick)"]
	if _is_ai(_turn):
		_busy = true
		await get_tree().create_timer(0.6).timeout
		_busy = false
		_take(_ai_choice())


func _is_ai(p: int) -> bool:
	return ai and p == 1


func _on_card_pressed(i: int, device: int) -> void:
	if _busy or _cutting >= 0 or _taken[i] != -1 or _is_ai(_turn):
		return
	if pad:
		var who := 1 if device == GamepadCursor.VIRTUAL_DEVICE else 0
		if who != _turn:
			return
	_take(i)


func _take(i: int) -> void:
	_taken[i] = _turn
	Sfx.play("card_select", -3.0)
	_picks[_turn].append(_pack[i])
	_reveal.mark(i, names[_turn], P_COLORS[_turn])
	_refresh_stashes()
	if not _taken.has(-1):
		_pack_no += 1
		_busy = true
		await get_tree().create_timer(0.6).timeout
		_next_pack()
		return
	_turn = 1 - _turn
	_prompt_pick()


## Computer picks: highest Power, with a bump for rarer cards.
func _ai_choice() -> int:
	var best := -1
	var best_score := -1e9
	var bonus := {"Common": 0, "Uncommon": 1, "Rare": 3, "Very Rare": 5, "Legendary": 8}
	for i in _pack.size():
		if _taken[i] != -1:
			continue
		var c: Dictionary = _pack[i]
		var s: float = float(c["power"]) + float(c["reinforcement"]) * 1.5 + bonus.get(c["rarity"], 0) + randf()
		if s > best_score:
			best_score = s
			best = i
	return best


func _refresh_stashes() -> void:
	for p in 2:
		_stash_labels[p].text = "%s   ·   %d / %d cards" % [names[p], _picks[p].size(), PACKS * 3]
		var g: GridContainer = _stash_grids[p]
		for ch in g.get_children():
			ch.queue_free()
		for c in _picks[p]:
			g.add_child(_thumb(c, THUMB))


func _thumb(c: Dictionary, sz: Vector2) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = sz
	holder.mouse_filter = Control.MOUSE_FILTER_PASS
	var v := CardView.new()
	v.setup(c)
	v.fit_to(Rect2(Vector2.ZERO, sz))
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	v.hovered.connect(func(_v): _show_preview(c))
	holder.add_child(v)
	return holder


# --- 3. cutting ----------------------------------------------------------------------

func _start_cut(p: int) -> void:
	_cutting = p
	_cut[p] = []
	if _is_ai(p):
		# Computer cuts its weakest cards (lowest Power) to draw its best ones more often.
		var order: Array = range(_picks[p].size())
		order.sort_custom(func(a, b): return int(_picks[p][a]["power"]) < int(_picks[p][b]["power"]))
		for k in MAX_CUT:
			_cut[p].append(order[k])
		_finish_cut()
		return
	_clear_layer()
	_banner = _label("", 46, P_COLORS[p])
	_banner.position = Vector2(0, 120)
	_banner.size = Vector2(1940, 70)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layer.add_child(_banner)
	_preview = CardView.new()
	_preview.fit_to(Rect2(1990, 130, 600, 840))
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.visible = false
	_layer.add_child(_preview)
	var g := GridContainer.new()
	g.columns = 10
	g.position = Vector2(60, 210)
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 12)
	_layer.add_child(g)
	var sz := Vector2(176, 246)
	for i in _picks[p].size():
		var c: Dictionary = _picks[p][i]
		var h := _thumb(c, sz)
		var x := _label("CUT", 52, Color("ff5a4a"))
		x.name = "Cut"
		x.size = sz
		x.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		x.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		x.visible = false
		h.add_child(x)
		var idx: int = i
		(h.get_child(0) as CardView).gui_input.connect(func(ev): _on_cut_input(ev, idx, h))
		g.add_child(h)
	_msg = _label("", 32, Color.WHITE)
	_msg.position = Vector2(0, 1035)
	_msg.size = Vector2(1940, 50)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layer.add_child(_msg)
	var ok := _button("Confirm deck", Vector2(770, 1110), Vector2(400, 90))
	ok.pressed.connect(func():
		if pad and _last_device_owner() != _cutting:
			return
		_finish_cut())
	_layer.add_child(ok)
	if pad:
		var hint := _label("%s uses the %s." % [names[p], "mouse" if p == 0 else "gamepad (A to click)"], 28, Color("e0d0c0"))
		hint.position = Vector2(0, 1220)
		hint.size = Vector2(1940, 50)
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_layer.add_child(hint)
	_update_cut_text()


var _last_device := 0


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_last_device = event.device


func _last_device_owner() -> int:
	return 1 if _last_device == GamepadCursor.VIRTUAL_DEVICE else 0


func _on_cut_input(ev: InputEvent, idx: int, holder: Control) -> void:
	if not (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT):
		return
	if pad and (1 if ev.device == GamepadCursor.VIRTUAL_DEVICE else 0) != _cutting:
		return
	var p := _cutting
	if _cut[p].has(idx):
		_cut[p].erase(idx)
	elif _cut[p].size() < MAX_CUT:
		_cut[p].append(idx)
	else:
		_msg.text = "You can cut at most %d cards. Click a cut card to keep it." % MAX_CUT
		return
	var on: bool = _cut[p].has(idx)
	holder.get_node("Cut").visible = on
	(holder.get_child(0) as CanvasItem).modulate = Color(0.45, 0.45, 0.45) if on else Color.WHITE
	_update_cut_text()


func _update_cut_text() -> void:
	var p := _cutting
	_banner.text = "%s: cut up to %d cards, then confirm" % [names[p], MAX_CUT]
	_msg.text = "%d cut  ·  your deck will have %d cards. Click a card to cut it, click again to keep it." % [_cut[p].size(), _picks[p].size() - _cut[p].size()]


func _finish_cut() -> void:
	var p := _cutting
	if p == 0:
		_start_cut(1)
		return
	_cutting = -1
	var lists: Array = []
	for q in 2:
		var deck: Array = []
		for i in _picks[q].size():
			if not _cut[q].has(i):
				deck.append(_picks[q][i])
		deck.shuffle()
		lists.append(deck)
	start_match.emit(lists, ai, pad)


# --- helpers ----------------------------------------------------------------------------

func _show_preview(c: Dictionary) -> void:
	if _preview == null or not is_instance_valid(_preview):
		return
	_preview.setup(c)
	_preview.visible = true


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

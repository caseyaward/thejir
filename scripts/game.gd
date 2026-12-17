extends Control
## Thejir: the table, turns, and effect resolution.
##
## Coordinates are in the table art's pixels (2660 x 1470); the window scales it.
## Player 0 sits at the bottom, player 1 at the top.

const MAX_ROUNDS := 10
const START_HAND := 6
const DECK_SIZE := 20
const SLOT_SIZE := Vector2(113, 155)
const COL_X := [1101, 1217, 1333]
const ROW_Y := [[752, 911, 1070], [245, 404, 563]]   # [player][row]
const DECK_POS := [Vector2(1479, 1003), Vector2(955, 312)]
const DISCARD_POS := [Vector2(1479, 838), Vector2(955, 477)]
const PREVIEW_RECT := Rect2(250, 215, 600, 790)
const HAND_RECT := Rect2(1640, 690, 790, 590)
const AI_DELAY := 1.3            # pause before the computer plays (scaled by Computer speed)
const SPEEDS := [["Slow", 1.6], ["Normal", 1.0], ["Fast", 0.5], ["Very fast", 0.2]]
const SETTINGS_PATH := "user://settings.json"
const OPP_HAND_Y := 22.0         # Player 2's face-down hand along the top edge
const OPP_CARD := Vector2(92, 129)

const GOLD := Color("ffd34d")
const TARGET_COLOR := Color("ff5a4d")
const FRIEND_COLOR := Color("6dff8a")

signal choice_made(value)

var vs_ai := true
var player_names := ["Player 1", "Computer"]

var decks := [[], []]
var hands := [[], []]
var discards := [[], []]
var board := [[], []]          # board[p][slot] -> CardInst or null
var current := 0
var round_num := 1
var turns_this_round := 0
var game_over := true
var busy := false              # true while a card is resolving
var selected: CardInst = null

# choice state (when a human has to pick a target)
var _choice_mode := ""         # "", "board", "slot", "list"
var _choice_cands: Array = []
var _choice_player := 0

# UI
var _slots := [[], []]         # Control per slot, for clicks and highlights
var _slot_marks := [[], []]
var _preview: CardView
var _log: RichTextLabel
var _status: Label
var _prompt: Label
var _skip_btn: Button
var _hand_layer: Control
var _hand_title: Label
var _deck_labels := []
var _discard_views := [null, null]
var _score_names := []
var _score_values := []
var _score_hands := []
var _score_boxes := []
var _round_label: Label
var _menu: Control
var _curtain: Control
var _curtain_label: Label
var _list_overlay: Control
var _list_row: Control
var _list_title: Label
var _list_close: Button
var _hovered: CardView = null
var _random_pickers: Array = []   # per player: "Random deck" / "Random <Type> deck"
var _saved_pickers: Array = []    # per player: "No saved deck" / saved deck names
var _picked_random := [0, 0]      # 0 = nothing picked, else item index in the random picker
var _picked_saved := ["", ""]     # saved deck name, "" = none
var _lock_frames: Array = []      # per player, per picker: green rounded outline
var _back_buttons: Array = []     # per player: "← Change deck"
var _menu_msg: Label
var _draft_lists: Array = []     # the two drafted decks, kept for rematches and saving
var _draft_ai := false
var _draft_pad := false
var _draft_panel: Control
var _help_btn: Button
var _preview_tag: Label
var _speed := 1                  # index into SPEEDS
var _opp_hand_layer: Control
var _banner: ColorRect
var _banner_label: Label
var _drop_origin = null          # Rect2 where a dragged card was dropped, for the play animation
var _glossary: Control
var _across_mark: Panel
var _last_target: CardInst = null   # card hit by the last Empower/Weaken
var _acting := -1               # player making choices right now, if not the current player
var pad_mode := false          # 2 players: mouse = Player 1, gamepad cursor = Player 2
var _pad: GamepadCursor


## Test hooks (ignored in normal play): run with `-- --autoplay` to let the computer
## play both sides, and `-- --shot=/path/file.png` to save a screenshot.
var _autoplay := false


func _ready() -> void:
	randomize()
	_load_settings()
	_build_ui()
	_pad = GamepadCursor.new()
	add_child(_pad)
	_show_menu("Thejir")
	(_menu as MainMenu).play_intro()
	var args := OS.get_cmdline_user_args()
	if args.has("--autoplay"):
		_autoplay = true
		if not args.has("--keep"):
			Engine.time_scale = 25.0
		_start_game(true)
	for a in args:
		if a.begins_with("--shot="):
			_take_shots(a.substr(7))


func _take_shots(path: String) -> void:
	for i in 6:
		await get_tree().create_timer(4.0).timeout
		var img := get_viewport().get_texture().get_image()
		img.save_png(path.replace(".png", "_%d.png" % i))


# =============================================================================
# UI construction
# =============================================================================

func _build_ui() -> void:
	var table := TextureRect.new()
	table.texture = load("res://assets/board/table.png")
	table.size = Vector2(2660, 1470)
	table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(table)

	var grid := TextureRect.new()
	grid.texture = load("res://assets/board/grid_overlay.png")
	grid.size = Vector2(2660, 1470)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(grid)

	for p in 2:
		for s in 9:
			var r := s / 3
			var c := s % 3
			var slot := Control.new()
			slot.position = Vector2(COL_X[c], ROW_Y[p][r])
			slot.size = SLOT_SIZE
			slot.mouse_filter = Control.MOUSE_FILTER_STOP
			slot.gui_input.connect(_on_slot_input.bind(p, s))
			slot.mouse_entered.connect(_on_slot_hovered.bind(p, s))
			slot.mouse_exited.connect(_hide_across)
			add_child(slot)
			_slots[p].append(slot)
			var mark := Panel.new()
			mark.size = SLOT_SIZE
			mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(1, 1, 1, 0.12)
			sb.border_color = GOLD
			sb.set_border_width_all(5)
			sb.set_corner_radius_all(8)
			mark.add_theme_stylebox_override("panel", sb)
			mark.visible = false
			CardView.add_shimmer(mark, SLOT_SIZE, 0.6)
			slot.add_child(mark)
			slot.set_drag_forwarding(Callable(), _slot_can_drop.bind(p, s), _slot_drop.bind(p, s))
			_slot_marks[p].append(mark)

		# deck
		var deck := TextureRect.new()
		deck.texture = load("res://assets/board/card_back.png")
		deck.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		deck.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		deck.position = DECK_POS[p]
		deck.size = SLOT_SIZE
		deck.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(deck)
		# "Deck N" sits above the top player's deck and below the bottom player's.
		var dl := _label("", 30, Color("f1dca0"))
		dl.position = DECK_POS[p] + (Vector2(-40, SLOT_SIZE.y + 4) if p == 0 else Vector2(-40, -46))
		dl.size = Vector2(SLOT_SIZE.x + 80, 42)
		dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(dl)
		_deck_labels.append(dl)

		_build_score_box(p)

		# discard pile label (the top card is drawn on the slot)
		var disc := Control.new()
		disc.position = DISCARD_POS[p]
		disc.size = SLOT_SIZE
		disc.mouse_filter = Control.MOUSE_FILTER_STOP
		disc.gui_input.connect(_on_discard_input.bind(p))
		add_child(disc)

	_preview = CardView.new()
	_preview.fit_to(PREVIEW_RECT)
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.visible = false
	add_child(_preview)
	_preview_tag = _label("CONQUERED  ·  face-down on the table", 34, Color("ffb3a0"))
	_preview_tag.position = Vector2(PREVIEW_RECT.position.x, PREVIEW_RECT.position.y - 50)
	_preview_tag.size = Vector2(PREVIEW_RECT.size.x, 46)
	_preview_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_tag.visible = false
	add_child(_preview_tag)

	_log = RichTextLabel.new()
	_log.position = Vector2(250, 1020)
	_log.size = Vector2(650, 255)
	_log.scroll_following = true
	_log.bbcode_enabled = true
	_log.add_theme_font_size_override("normal_font_size", 22)
	_log.add_theme_font_size_override("bold_font_size", 22)
	_log.add_theme_color_override("default_color", Color("f3e6d8"))
	_log.add_theme_stylebox_override("normal", _panel_box(Color(0, 0, 0, 0.45)))
	add_child(_log)

	var info := Panel.new()
	info.position = Vector2(1640, 215)
	info.size = Vector2(790, 450)
	info.add_theme_stylebox_override("panel", _panel_box(Color(0, 0, 0, 0.45)))
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(info)
	_round_label = _label("", 84, Color("f1dca0"))
	_round_label.position = Vector2(1665, 225)
	_round_label.size = Vector2(740, 110)
	_round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_round_label.add_theme_constant_override("outline_size", 14)
	add_child(_round_label)
	_status = _label("", 34, Color("f7ecd8"))
	_status.position = Vector2(1665, 345)
	_status.size = Vector2(740, 60)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_status)
	_prompt = _label("", 30, GOLD)
	_prompt.position = Vector2(1665, 470)
	_prompt.size = Vector2(740, 110)
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_prompt)
	_skip_btn = _button("Skip", Vector2(1665, 595), Vector2(200, 56))
	_skip_btn.pressed.connect(func(): if _choice_mode != "": _finish_choice(null))
	_skip_btn.visible = false
	add_child(_skip_btn)
	var new_btn := _button("New game", Vector2(2205, 595), Vector2(200, 56))
	new_btn.pressed.connect(func(): if not busy: _show_menu("New game"))
	add_child(new_btn)

	_hand_title = _label("", 26, Color("f7ecd8"))
	_hand_title.position = HAND_RECT.position + Vector2(0, -2)
	add_child(_hand_title)
	_hand_layer = Control.new()
	_hand_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hand_layer)

	_opp_hand_layer = Control.new()
	_opp_hand_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_opp_hand_layer)

	_build_list_overlay()
	_build_banner()
	_build_glossary()
	_build_curtain()
	_build_menu()
	# Overlays sit above lifted / animating cards.
	_list_overlay.z_index = 40
	_glossary.z_index = 45
	_curtain.z_index = 50
	_menu.z_index = 60


func _build_menu() -> void:
	var mm := MainMenu.new()
	add_child(mm)
	_menu = mm
	mm.set_speeds(SPEEDS, _speed)
	mm.speed_changed.connect(func(i: int): _speed = i)
	mm.start_single_game.connect(func(ai: bool, pad: bool): _start_game(ai, pad))
	mm.open_draft.connect(_open_draft)
	mm.open_builder.connect(_open_builder)
	mm.open_packs.connect(_open_packs)
	mm.open_how_to_play.connect(_open_how_to_play)
	# Deck pickers for "Single Game" (laid out from y 460; the menu shifts the box down).
	var box: Control = mm.deck_box
	for p in 2:
		var x := 680 + p * 700
		var lbl := _label(["Player 1 deck", "Player 2 / Computer deck"][p], 32, GOLD)
		lbl.position = Vector2(x, 460)
		box.add_child(lbl)
		var pickers := []
		var frames := []
		for row in 2:
			var frame := Panel.new()
			var fs := StyleBoxFlat.new()
			fs.bg_color = Color(0, 0, 0, 0)
			fs.border_color = Color("3fd46a")
			fs.set_border_width_all(6)
			fs.set_corner_radius_all(22)
			frame.add_theme_stylebox_override("panel", fs)
			frame.position = Vector2(x - 12, 510 + row * 80 - 8)
			frame.size = Vector2(624, 82)
			frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
			frame.visible = false
			box.add_child(frame)
			frames.append(frame)
			var opt := OptionButton.new()
			opt.position = Vector2(x, 510 + row * 80)
			opt.size = Vector2(600, 66)
			opt.add_theme_font_size_override("font_size", 28)
			opt.add_theme_color_override("font_disabled_color", Color.WHITE)
			opt.get_popup().add_theme_font_size_override("font_size", 28)
			box.add_child(opt)
			pickers.append(opt)
			var pp: int = p
			var rr: int = row
			opt.item_selected.connect(func(i: int): _on_deck_picked(pp, rr, i))
		_random_pickers.append(pickers[0])
		_saved_pickers.append(pickers[1])
		_lock_frames.append(frames)
		var back := _button("←  Change deck", Vector2(x, 672), Vector2(600, 56))
		back.add_theme_font_size_override("font_size", 26)
		var bp: int = p
		back.pressed.connect(func(): _unlock_deck(bp))
		box.add_child(back)
		_back_buttons.append(back)
	_menu_msg = _label("", 30, Color("ffb3a0"))
	_menu_msg.position = Vector2(0, 760)
	_menu_msg.size = Vector2(2660, 50)
	_menu_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_menu_msg)


func _build_curtain() -> void:
	_curtain = ColorRect.new()
	(_curtain as ColorRect).color = Color(0.05, 0.02, 0.04, 0.93)
	_curtain.size = Vector2(2660, 1470)
	_curtain.visible = false
	add_child(_curtain)
	_curtain_label = _label("", 64, Color("f1dca0"))
	_curtain_label.size = Vector2(2660, 1470)
	_curtain_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_curtain_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_curtain.add_child(_curtain_label)
	_curtain.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed:
			_curtain.visible = false
			choice_made.emit("curtain"))


func _build_list_overlay() -> void:
	_list_overlay = ColorRect.new()
	(_list_overlay as ColorRect).color = Color(0, 0, 0, 0.8)
	_list_overlay.size = Vector2(2660, 1470)
	_list_overlay.visible = false
	add_child(_list_overlay)
	_list_title = _label("", 44, GOLD)
	_list_title.position = Vector2(0, 280)
	_list_title.size = Vector2(2660, 80)
	_list_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_list_overlay.add_child(_list_title)
	_list_row = Control.new()
	_list_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list_overlay.add_child(_list_row)
	_list_close = _button("Close", Vector2(1230, 1150), Vector2(200, 64))
	_list_close.pressed.connect(func():
		if _choice_mode == "list":
			_finish_choice(null)
		else:
			_list_overlay.visible = false)
	_list_overlay.add_child(_list_close)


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


func _panel_box(c: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


# =============================================================================
# Game setup and turn flow
# =============================================================================

func _show_menu(_title: String = "", page := "main") -> void:
	_refresh_deck_pickers()
	_menu_msg.text = ""
	(_menu as MainMenu).show_page(page)
	_menu.visible = true


## Fills the two deck pickers. Each starts on a "Choose..." line; picking a real
## deck locks it in (green outline, other picker greyed) until "Change deck".
func _refresh_deck_pickers() -> void:
	var names := DeckStore.names()
	for p in 2:
		var r: OptionButton = _random_pickers[p]
		r.clear()
		r.add_item("Choose a random deck...")
		r.add_item("Random deck (any type)")
		for t in DeckStore.DECK_TYPES:
			r.add_item("Random %s deck" % t)
		var sv: OptionButton = _saved_pickers[p]
		sv.clear()
		sv.add_item("Choose a saved deck..." if not names.is_empty() else "No saved decks yet")
		for n in names:
			sv.add_item("Saved: %s" % n)
		if _picked_saved[p] != "" and not names.has(_picked_saved[p]):
			_picked_saved[p] = ""
		if _picked_saved[p] != "":
			_picked_random[p] = 0
		r.select(clampi(_picked_random[p], 0, r.item_count - 1))
		sv.select(names.find(_picked_saved[p]) + 1 if _picked_saved[p] != "" else 0)
		_apply_lock(p)


func _on_deck_picked(p: int, row: int, i: int) -> void:
	if i <= 0:
		return
	if row == 0:
		_picked_random[p] = i
		_picked_saved[p] = ""
	else:
		_picked_saved[p] = (_saved_pickers[p] as OptionButton).get_item_text(i).trim_prefix("Saved: ")
		_picked_random[p] = 0
	_menu_msg.text = ""
	_apply_lock(p)


func _unlock_deck(p: int) -> void:
	_picked_random[p] = 0
	_picked_saved[p] = ""
	(_random_pickers[p] as OptionButton).select(0)
	(_saved_pickers[p] as OptionButton).select(0)
	_apply_lock(p)


## Greys out the picker that wasn't used and outlines the chosen one in green.
func _apply_lock(p: int) -> void:
	var chosen := -1
	if _picked_random[p] > 0:
		chosen = 0
	elif _picked_saved[p] != "":
		chosen = 1
	var opts := [_random_pickers[p], _saved_pickers[p]]
	for row in 2:
		var o: OptionButton = opts[row]
		o.disabled = chosen != -1
		o.modulate = Color(1, 1, 1, 0.35) if chosen != -1 and chosen != row else Color.WHITE
		(_lock_frames[p][row] as Panel).visible = chosen == row
	if chosen == -1 and (_saved_pickers[p] as OptionButton).item_count <= 1:
		(_saved_pickers[p] as OptionButton).disabled = true
	var back: Button = _back_buttons[p]
	back.disabled = chosen == -1
	back.modulate = Color.WHITE if chosen != -1 else Color(1, 1, 1, 0.35)


## Card list for a player's chosen deck, or [] with a message if it can't be used.
## With nothing locked in, the player gets a fully random deck.
func _deck_for(p: int) -> Array:
	if _picked_saved[p] != "":
		var d := DeckStore.get_deck(_picked_saved[p])
		var probs := DeckStore.problems(d)
		if not probs.is_empty():
			_menu_msg.text = "\"%s\" isn't a legal deck yet: %s Fix it in the Deck Builder." % [_picked_saved[p], probs[0]]
			return []
		return DeckStore.to_card_list(d)
	if _picked_random[p] > 1:
		return DeckStore.to_card_list(DeckStore.random_deck(DeckStore.DECK_TYPES[_picked_random[p] - 2]))
	return CardDB.build_random_deck(DECK_SIZE, not OS.get_cmdline_user_args().has("--allcards"))


## After a drafted match: save either drafted deck and/or rematch with the same decks.
func _show_draft_end(result: String, detail: String) -> void:
	if _draft_panel:
		_draft_panel.queue_free()
	var root := ColorRect.new()
	root.color = Color(0.03, 0.01, 0.02, 0.9)
	root.size = Vector2(2660, 1470)
	add_child(root)
	move_child(root, _pad.get_index())
	_draft_panel = root
	root.z_index = 60
	var t := _label(result, 110, Color("f1dca0"))
	t.position = Vector2(0, 220)
	t.size = Vector2(2660, 150)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(t)
	var sub := _label(detail + "\nDraft match over. Save a drafted deck, play again with the same decks, or go back to the menu.", 34, Color.WHITE)
	sub.position = Vector2(0, 380)
	sub.size = Vector2(2660, 110)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(sub)
	var note := _label("", 30, GOLD)
	note.position = Vector2(0, 1240)
	note.size = Vector2(2660, 50)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(note)
	var stamp := Time.get_date_string_from_system()
	for p in 2:
		var x := 680 + p * 700
		var lbl := _label("%s's deck  (%d cards)" % [player_names[p], _draft_lists[p].size()], 32, GOLD)
		lbl.position = Vector2(x, 540)
		root.add_child(lbl)
		var name_edit := LineEdit.new()
		name_edit.position = Vector2(x, 595)
		name_edit.size = Vector2(600, 66)
		name_edit.add_theme_font_size_override("font_size", 28)
		name_edit.text = "Draft %s %s" % [stamp, player_names[p]]
		root.add_child(name_edit)
		var save := _button("Save this deck", Vector2(x, 680), Vector2(600, 80))
		var pp: int = p
		save.pressed.connect(func():
			var nm := name_edit.text.strip_edges()
			if nm == "":
				note.text = "Give the deck a name first."
				return
			DeckStore.save_deck(DeckStore.deck_from_list(nm, _draft_lists[pp], true))
			save.disabled = true
			save.text = "Saved"
			note.text = "Saved \"%s\". Pick it from Saved deck on the main menu." % nm)
		root.add_child(save)
	var again := _button("Play again with the same decks", Vector2(1030, 880), Vector2(600, 95))
	again.pressed.connect(func():
		root.queue_free()
		_draft_panel = null
		_start_game(_draft_ai, _draft_pad, [_draft_lists[0].duplicate(), _draft_lists[1].duplicate()]))
	root.add_child(again)
	var menu := _button("Back to menu", Vector2(1030, 1000), Vector2(600, 95))
	menu.pressed.connect(func():
		root.queue_free()
		_draft_panel = null
		_draft_lists = []
		_show_menu("Thejir"))
	root.add_child(menu)


func _open_how_to_play() -> void:
	_menu.visible = false
	var h := HowToPlay.new()
	add_child(h)
	move_child(h, _pad.get_index())
	h.closed.connect(func():
		h.queue_free()
		_show_menu("Thejir"))


## The ? button: a glossary of card properties, effects, conditions and game terms.
func _build_glossary() -> void:
	_help_btn = Button.new()
	_help_btn.text = "?"
	_help_btn.tooltip_text = "Glossary"
	_help_btn.position = Vector2(2570, 18)
	_help_btn.size = Vector2(72, 72)
	_help_btn.add_theme_font_size_override("font_size", 46)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.06, 0.08, 0.9)
	sb.border_color = GOLD
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(36)
	_help_btn.add_theme_stylebox_override("normal", sb)
	var sbh := sb.duplicate() as StyleBoxFlat
	sbh.bg_color = Color(0.25, 0.15, 0.1, 0.95)
	_help_btn.add_theme_stylebox_override("hover", sbh)
	_help_btn.add_theme_stylebox_override("pressed", sbh)
	_help_btn.add_theme_color_override("font_color", GOLD)
	_help_btn.pressed.connect(func(): _glossary.visible = not _glossary.visible)
	add_child(_help_btn)
	_glossary = ColorRect.new()
	(_glossary as ColorRect).color = Color(0, 0, 0, 0.6)
	_glossary.size = Vector2(2660, 1470)
	_glossary.visible = false
	_glossary.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed:
			_glossary.visible = false)
	add_child(_glossary)
	var panel := Panel.new()
	panel.position = Vector2(1430, 110)
	panel.size = Vector2(1200, 1330)
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.07, 0.04, 0.05, 0.96)
	psb.border_color = GOLD
	psb.set_border_width_all(3)
	psb.set_corner_radius_all(16)
	panel.add_theme_stylebox_override("panel", psb)
	_glossary.add_child(panel)
	var txt := RichTextLabel.new()
	txt.bbcode_enabled = true
	txt.position = Vector2(30, 24)
	txt.size = Vector2(1140, 1210)
	txt.add_theme_font_size_override("normal_font_size", 28)
	txt.add_theme_font_size_override("bold_font_size", 28)
	txt.text = RulesText.glossary_bbcode()
	panel.add_child(txt)
	var close := _button("Close", Vector2(500, 1250), Vector2(200, 60))
	close.pressed.connect(func(): _glossary.visible = false)
	panel.add_child(close)


func _open_packs() -> void:
	_menu.visible = false
	var s := PackScreen.new()
	add_child(s)
	s.closed.connect(func():
		s.queue_free()
		_show_menu("", "collection"))


func _open_draft(players: String = "all") -> void:
	_menu.visible = false
	var d := DraftScreen.new()
	d.players = players
	d.gamepad = _pad
	add_child(d)
	move_child(d, _pad.get_index())
	d.closed.connect(func():
		d.queue_free()
		_show_menu("", players if players != "all" else "main"))
	d.start_match.connect(func(lists: Array, ai: bool, pad: bool):
		d.queue_free()
		_draft_lists = [lists[0].duplicate(), lists[1].duplicate()]
		_draft_ai = ai
		_draft_pad = pad
		_start_game(ai, pad, lists))


func _open_builder() -> void:
	_menu.visible = false
	var b := DeckBuilder.new()
	add_child(b)
	b.closed.connect(func():
		b.queue_free()
		_show_menu("", "collection"))


func _start_game(ai: bool, pad := false, given: Array = []) -> void:
	_menu_msg.text = ""
	if given.is_empty() and pad and not _pad.pad_connected() and not OS.get_cmdline_user_args().has("--fakepad"):
		_menu_msg.text = "No gamepad found. Connect one, then try again."
		return
	var lists := given if not given.is_empty() else [_deck_for(0), _deck_for(1)]
	if lists[0].is_empty() or lists[1].is_empty():
		return
	_menu.visible = false
	(_menu as MainMenu).set_result("", "")
	vs_ai = ai
	pad_mode = pad
	_pad.set_active(pad)
	player_names = ["Player 1", "Computer" if ai else "Player 2"]
	for p in 2:
		for c in board[p]:
			if c and c.view:
				c.view.queue_free()
		decks[p] = []
		for d in lists[p]:
			decks[p].append(CardInst.new(d, p))
		hands[p] = []
		discards[p] = []
		board[p] = []
		board[p].resize(9)
	_log.clear()
	round_num = 1
	turns_this_round = 0
	selected = null
	game_over = false
	for p in 2:
		_draw_cards(p, START_HAND, false)
	var r0 := randi_range(1, 20)
	var r1 := randi_range(1, 20)
	while r0 == r1:
		r1 = randi_range(1, 20)
	current = 0 if r0 > r1 else 1
	_say("[b]New game.[/b] %s rolls %d, %s rolls %d. %s goes first." % [player_names[0], r0, player_names[1], r1, player_names[current]])
	_refresh()
	_start_turn()


func _is_ai(p: int) -> bool:
	return _autoplay or (vs_ai and p == 1)


func _start_turn() -> void:
	if game_over:
		return
	var p := current
	if _count_filled(p) >= 9:
		_end_game("%s begins their turn with a full Encounter." % player_names[p])
		return
	if decks[p].is_empty():
		_end_game("%s begins their turn with an empty deck." % player_names[p])
		return
	if not vs_ai and not pad_mode and not _is_ai(p):
		_curtain_label.text = "%s's Turn\n\nClick to continue" % player_names[p]
		_curtain.visible = true
		_refresh()
		await choice_made
	else:
		await _show_banner("%s's Turn" % player_names[p])
	_draw_cards(p, 1)
	_refresh()
	var playable := _playable_cards(p)
	if playable.is_empty():
		_say("%s has no card they can play, so they draw a card and end their turn." % player_names[p])
		_draw_cards(p, 1)
		_end_turn()
		return
	if _is_ai(p):
		await _wait(AI_DELAY)
		await _ai_turn()
	else:
		_set_prompt(_turn_hint(p) + "Pick a card from your hand, then a glowing slot.")
		_refresh()


func _end_turn() -> void:
	selected = null
	_set_prompt("")
	turns_this_round += 1
	if turns_this_round >= 2:
		turns_this_round = 0
		round_num += 1
		if round_num > MAX_ROUNDS:
			_refresh()
			_end_game("Both players have played %d rounds." % MAX_ROUNDS)
			return
	current = 1 - current
	_refresh()
	_start_turn.call_deferred()


func _end_game(reason: String) -> void:
	game_over = true
	_refresh()
	var s0 := _score(0)
	var s1 := _score(1)
	var result := "It's a tie!"
	if s0 > s1:
		result = "%s wins!" % player_names[0]
	elif s1 > s0:
		result = "%s wins!" % player_names[1]
	_say("[b]Game over.[/b] %s %s %d, %s %d. %s" % [reason, player_names[0], s0, player_names[1], s1, result])
	_set_prompt(result)
	(_menu as MainMenu).set_result(result, "%s  ·  %s %d  –  %s %d" % [reason, player_names[0], s0, player_names[1], s1])
	await get_tree().create_timer(1.2).timeout
	if not _draft_lists.is_empty():
		_show_draft_end(result, "%s  ·  %s %d  –  %s %d" % [reason, player_names[0], s0, player_names[1], s1])
	else:
		_show_menu()
	if _autoplay and not OS.get_cmdline_user_args().has("--keep"):
		get_tree().quit()


func _draw_cards(p: int, n: int, announce := true) -> void:
	var got := 0
	for _i in n:
		if decks[p].is_empty():
			break
		hands[p].append(decks[p].pop_back())
		got += 1
	if announce and got > 0 and n > 1:
		_say("%s draws %d." % [player_names[p], got])


# --- playing cards ------------------------------------------------------------

## Cards in hand that have at least one legal slot.
func _playable_cards(p: int) -> Array:
	var out: Array = []
	for c in hands[p]:
		if not _legal_slots(p, c).is_empty():
			out.append(c)
	return out


## Empty slots where this card may be played (Restriction effects must be able to trigger).
func _legal_slots(p: int, card: CardInst) -> Array:
	var out: Array = []
	for s in 9:
		if board[p][s] != null:
			continue
		if _restrictions_ok(p, card, s):
			out.append(s)
	return out


func _restrictions_ok(p: int, card: CardInst, s: int) -> bool:
	var effects := Rules.parse_all(card.data)
	var any_restriction := false
	for e in effects:
		if e["restriction"]:
			any_restriction = true
	if not any_restriction:
		return true
	card.owner = p
	card.slot = s
	var ok := true
	for e in effects:
		if e["restriction"] and not _can_trigger(e, card):
			ok = false
			break
	card.slot = -1
	return ok


func _play_from_hand(p: int, card: CardInst, s: int) -> void:
	busy = true
	selected = null
	var from := _hand_rect_of(p, card)
	hands[p].erase(card)
	_say("%s plays [b]%s[/b]." % [player_names[p], card.card_name()])
	await _animate_play(card, p, s, from)
	await _play(card, p, s, false)
	busy = false
	_refresh()
	if not game_over:
		_end_turn()


## Puts a card on the table. quick = Quick Play (no effects, no Reinforcement).
func _play(card: CardInst, p: int, s: int, quick: bool) -> void:
	_place(card, p, s)
	# Boss is judged when the card is played, so allies it Conquers or Slays
	# during its own effects don't switch its later Boss effects off.
	card.boss_when_played = _boss_ok(card)
	_refresh()
	if quick:
		return
	await _wait(0.4)
	# Reinforcement first, then effects in the order printed on the card.
	_apply_reinforcement(card)
	await _resolve_effects(card, false)
	if card.on_table() and card.protects and not card.conquered:
		for a in Rules.adjacent(card.slot):
			var n: CardInst = board[card.owner][a]
			if n and card.protect_types.all(func(t): return n.is_type(t)):
				n.protector = card
				if n.view:
					n.view.set_protected(true)
		_say("%s now Protects its %sneighbours." % [card.card_name(), ("" if card.protect_types.is_empty() else ", ".join(card.protect_types) + " ")])
	_refresh()


func _place(card: CardInst, p: int, s: int) -> void:
	card.owner = p
	card.slot = s
	card.conquered = false
	board[p][s] = card
	if card.view == null:
		var v := CardView.new()
		v.inst = card
		v.setup(card.data, card.power())
		v.clicked.connect(_on_card_clicked)
		v.hovered.connect(_on_card_hovered)
		v.unhovered.connect(_on_card_unhovered)
		add_child(v)
		move_child(v, _preview.get_index())
		card.view = v
	card.view.get_parent().remove_child(card.view)
	add_child(card.view)
	move_child(card.view, _preview.get_index())
	card.view.fit_to(Rect2(_slots[p][s].position, SLOT_SIZE))
	card.view.set_conquered(false)
	card.view.set_protected(false)
	card.view.set_highlight(null)
	card.view.set_power(card.power(), false)
	card.view.set_tokens(card.plus, card.minus)


func _apply_reinforcement(card: CardInst) -> void:
	for a in Rules.adjacent(card.slot):
		var n: CardInst = board[card.owner][a]
		if n == null or n.conquered:
			continue
		var amount := int(card.data["reinforcement"])
		if amount > 0:
			_change_power(n, amount, "Reinforcement from %s" % card.card_name())


# =============================================================================
# Effects
# =============================================================================

## Resolves a card's effects in order. curse=true runs only Curse effects (on death).
func _resolve_effects(src: CardInst, curse: bool) -> void:
	for e in Rules.parse_all(src.data):
		if e["curse"] != curse:
			continue
		if not curse and (not src.on_table() or src.conquered):
			return   # Slain or Conquered mid-resolution: the rest fizzles.
		if game_over:
			return
		if e["boss"] and not src.boss_when_played:
			_say("%s: %s needs 4 adjacent unconquered allies when played, so it doesn't trigger." % [src.card_name(), e["raw"]])
			continue
		await _resolve_one(e, src)
		_refresh()
		await _wait(0.45)


func _resolve_one(e: Dictionary, src: CardInst) -> void:
	var p := src.owner
	match e["kw"]:
		"Empower", "Weaken":
			# "Empower / 3 / ... / 1d4": up to 3 different cards, rolling 1d4 for each.
			if e["num"] > 0 and not e["dice"].is_empty() and not e["self"] and not e.get("_one", false):
				var one := e.duplicate()
				one["_one"] = true
				var done: Array = []
				for _i in e["num"]:
					var left: Array = _targets(e, src).filter(func(c): return not done.has(c))
					if left.is_empty():
						break
					one["_exclude"] = done
					await _resolve_one(one, src)
					var hit: CardInst = _last_target
					if hit == null:
						break
					done.append(hit)
				return
			_last_target = null
			var sign := 1 if e["kw"] == "Empower" else -1
			var amount := _amount(e, src, 1)
			if amount <= 0:
				_say("%s: %s (0)." % [src.card_name(), e["raw"]])
				return
			var target: CardInst = null
			if e["self"]:
				target = src if (src.on_table() and not src.conquered) or src.dying else null
			else:
				var excl: Array = e.get("_exclude", [])
				var cands: Array = _targets(e, src).filter(func(c): return not excl.has(c))
				target = await _choose_board(p, cands, "%s: %s %d. Pick a card." % [src.card_name(), e["kw"], amount], sign < 0)
			if target:
				target = _redirect(target, src)
			if target == null:
				_say("%s: %s has no target." % [src.card_name(), e["kw"]])
				return
			_change_power(target, sign * amount, "%s from %s" % [e["kw"], src.card_name()])
			_last_target = target
		"Slay", "Conquer":
			var times := _amount(e, src, 1)
			var used: Array = []
			for _i in times:
				var cands: Array = _targets(e, src).filter(func(c): return not used.has(c))
				if e["kw"] == "Conquer":
					cands = cands.filter(func(c): return not c.conquered)
				var harmful := true   # Slay/Conquer: hit the strongest enemy, or your weakest ally
				var whose := "one of your cards" if cands.all(func(c): return c.owner == p) else "a card"
				var target: CardInst = await _choose_board(p, cands, "%s: %s %s. Click the glowing card you choose." % [src.card_name(), e["kw"], whose], harmful, not e["restriction"])
				if target == null:
					break
				used.append(target)
				var real := _redirect(target, src, e)
				if real == null:
					_say("%s's %s is blocked by a Protector." % [src.card_name(), e["kw"]])
					continue
				if e["kw"] == "Slay":
					await _slay(real, src)
				else:
					await _conquer(real, src)
				if not e["self"] and (not src.on_table() or src.conquered) and not e["curse"]:
					break
		"Restore":
			var times := _amount(e, src, 1)
			for _i in times:
				var cands: Array = _targets(e, src).filter(func(c): return c.conquered)
				var target: CardInst = await _choose_board(p, cands, "%s: Restore a Conquered card." % src.card_name(), false)
				if target == null:
					break
				target.conquered = false
				await target.view.flip_to(false)
				target.view.set_power(target.power())
				_say("%s Restores %s." % [src.card_name(), target.card_name()])
		"Summon":
			var times := _amount(e, src, 1)
			var dest := 1 - p if e["across"] else p
			for _i in times:
				var cands: Array = hands[p].filter(func(c): return _matches_data(c, src, e) and not Rules.has_restriction(c.data))
				var slots: Array = _empty_slots(dest)
				if e["across"]:
					slots = slots.filter(func(s): return s == Rules.across(src.pos()))
				if cands.is_empty() or slots.is_empty():
					if _i == 0:
						_say("%s: nothing to Summon." % src.card_name())
					break
				var pick: CardInst = await _choose_list(p, cands, "%s: Summon a card from your hand (Quick Play)." % src.card_name())
				if pick == null:
					break
				var s: int = await _choose_slot(p, dest, slots, "Pick a slot for %s." % pick.card_name())
				if s < 0:
					break
				hands[p].erase(pick)
				_say("%s Summons [b]%s[/b]." % [src.card_name(), pick.card_name()])
				await _play(pick, dest, s, true)
		"Revive":
			if e["across"] and not e["self"]:
				await _revive_across(e, src)
				return
			var times := _amount(e, src, 1)
			for _i in times:
				var pile: Array = discards[1 - p] if e["across"] else discards[p]
				var cands: Array
				if e["self"]:
					cands = [src] if pile.has(src) else []
				else:
					cands = pile.filter(func(c): return _matches_data(c, src, e))
				var slots: Array = _empty_slots(p)
				if cands.is_empty() or slots.is_empty():
					if _i == 0:
						_say("%s: nothing to Revive." % src.card_name())
					break
				var pick: CardInst = await _choose_list(p, cands, "%s: Revive a card from the discard pile." % src.card_name())
				if pick == null:
					break
				var s: int
				if e["self"] and slots.has(src.last_slot):
					s = src.last_slot
				else:
					s = await _choose_slot(p, p, slots, "Pick a slot for %s." % pick.card_name())
				if s < 0:
					break
				pile.erase(pick)
				_say("%s Revives [b]%s[/b]." % [src.card_name(), pick.card_name()])
				await _play(pick, p, s, false)
		"Advance":
			var n := _amount(e, src, 1)
			_draw_cards(p, n, false)
			_say("%s: Advance, %s draws %d." % [src.card_name(), player_names[p], n])
		"Support":
			# Reinforcement has already been given, so Support adds its extra
			# Power to the matching adjacent cards right away.
			var amount := _amount(e, src, 1)
			_say("%s: Support +%d%s." % [src.card_name(), amount, (" to " + ", ".join(e["types"])) if e["types"].size() > 0 else ""])
			if src.on_table() and amount > 0:
				for a in Rules.adjacent(src.slot):
					var n: CardInst = board[src.owner][a]
					if n and not n.conquered and _matches(n, src, e["types"], e["inferior"]):
						_change_power(n, amount, "Support from %s" % src.card_name())
		"Protect":
			src.protects = true
			src.protect_types = e["types"]
		_:
			_say("%s: '%s' isn't automated." % [src.card_name(), e["raw"]])


## How many times / how much. Dice are rolled; "x Condition" counts matches.
func _amount(e: Dictionary, src: CardInst, fallback: int) -> int:
	var base := fallback
	var rolled := false
	if e["dice"].size() == 2:
		base = Rules.roll(e["dice"])
		rolled = true
		_say("  rolled %dd%d: %d" % [e["dice"][0], e["dice"][1], base])
	elif e["num"] >= 0:
		base = e["num"]
		rolled = true
	if e["x"] != "":
		var n := _count_x(e["x"], src)
		return base * n if rolled else n
	return base


func _count_x(cond: String, src: CardInst) -> int:
	var n := 0
	for c in _allies(src):
		if cond == "ally":
			n += 1
		elif cond == "inferior":
			if c.power() < src.power():
				n += 1
		elif c.is_type(cond):
			n += 1
	return n


## Unconquered cards in this card's Encounter, not counting itself.
func _allies(src: CardInst) -> Array:
	var out: Array = []
	for c in board[src.owner]:
		if c and c != src and not c.conquered:
			out.append(c)
	return out


## Valid board targets for an effect.
func _targets(e: Dictionary, src: CardInst) -> Array:
	var p := src.owner
	var pool: Array = []
	if e["self"]:
		pool = [src] if src.on_table() or src.dying else []
	elif e["across"]:
		var c: CardInst = board[1 - p][Rules.across(src.pos())] if src.pos() >= 0 else null
		pool = [c] if c else []
	elif e["ally"]:
		for c in board[p]:
			if c and c != src:
				pool.append(c)
	else:
		var friendly: bool = e["kw"] in ["Empower", "Restore", "Support"]
		var side := p if friendly else 1 - p
		for c in board[side]:
			if c and c != src:
				pool.append(c)
	var out: Array = []
	for c in pool:
		if e["kw"] in ["Empower", "Weaken"] and c.conquered:
			continue      # Conquered cards can't be given Power.
		if e["kw"] != "Restore" and e["ally"] and c.conquered and e["kw"] != "Slay":
			continue      # Conquered cards don't count as allies.
		if not _matches(c, src, e["types"], e["inferior"]):
			continue
		out.append(c)
	return out


func _matches(c: CardInst, src: CardInst, types: Array, inferior: bool) -> bool:
	for t in types:
		if not c.is_type(t):
			return false
	if inferior and c.power() >= src.power():
		return false
	return true


## Same as _matches but for cards in hand / discard (uses printed Power).
func _matches_data(c: CardInst, src: CardInst, e: Dictionary) -> bool:
	for t in e["types"]:
		if not str(c.data["type"]).to_lower().contains(t.to_lower()):
			return false
	if e["inferior"] and int(c.data["power"]) >= src.power():
		return false
	return true


## Protected cards send harmful effects to their Protector.
## Returns null when a Slay/Conquer condition blocks it.
func _redirect(target: CardInst, src: CardInst, e: Dictionary = {}) -> CardInst:
	if target.owner == src.owner:
		return target
	var prot := target.protector
	if prot == null or not prot.on_table() or prot.conquered or prot.owner != target.owner:
		return target
	_say("%s is Protected by %s." % [target.card_name(), prot.card_name()])
	if e.get("kw", "") in ["Slay", "Conquer"] and not _matches(prot, src, e["types"], e["inferior"]):
		return null
	return prot


func _can_trigger(e: Dictionary, src: CardInst) -> bool:
	if e["boss"] and not _boss_ok(src):
		return false
	match e["kw"]:
		"Slay", "Conquer", "Empower", "Weaken", "Restore":
			var cands: Array = _targets(e, src)
			if e["kw"] == "Restore":
				cands = cands.filter(func(c): return c.conquered)
			if e["kw"] == "Conquer":
				cands = cands.filter(func(c): return not c.conquered)
			if e["kw"] in ["Empower", "Weaken"]:
				return not cands.is_empty()
			return cands.size() >= _required(e)
		"Revive":
			if e["across"] and not e["self"]:
				var opp := 1 - src.owner
				var a := Rules.across(src.pos()) if src.pos() >= 0 else -1
				if a < 0 or board[opp][a] != null:
					return false
				return discards[opp].filter(func(c): return _matches_data(c, src, e)).size() >= 1
			var pile: Array = discards[1 - src.owner] if e["across"] else discards[src.owner]
			return pile.filter(func(c): return _matches_data(c, src, e)).size() >= _required(e)
		"Summon":
			return hands[src.owner].filter(func(c): return c != src and _matches_data(c, src, e)).size() >= _required(e)
		"Protect":
			return true
	return true


## How many targets a Restriction effect needs: a fixed number must be met
## exactly ("Conquer / 8 / Ally / Restriction" needs 8 allies). Dice or
## "x Condition" counts only need one.
func _required(e: Dictionary) -> int:
	if e["num"] > 0 and e["dice"].is_empty() and e["x"] == "":
		return e["num"]
	return 1


func _boss_ok(src: CardInst) -> bool:
	if src.slot < 0:
		return false
	var n := 0
	for a in Rules.adjacent(src.slot):
		var c: CardInst = board[src.owner][a]
		if c and not c.conquered:
			n += 1
	return n >= 4


## "Revive / Across": the opponent may Revive one of their own discarded cards
## into their slot across from this card. They choose the card, and its
## effects resolve for them.
func _revive_across(e: Dictionary, src: CardInst) -> void:
	var opp := 1 - src.owner
	var a := Rules.across(src.pos()) if src.pos() >= 0 else -1
	if a < 0 or board[opp][a] != null:
		_say("%s: the slot across is taken, so nothing is Revived." % src.card_name())
		return
	var cands: Array = discards[opp].filter(func(c): return _matches_data(c, src, e))
	if cands.is_empty():
		_say("%s: %s has nothing to Revive." % [src.card_name(), player_names[opp]])
		return
	var prev := _acting
	_acting = opp
	if not _is_ai(opp) and not vs_ai and not pad_mode:
		_say("%s: [b]%s[/b], pick a card from your discard pile to Revive across from it." % [src.card_name(), player_names[opp]])
	# Not optional: the opponent must Revive one of their cards.
	var pick: CardInst = await _choose_list(opp, cands, "%s: %s, Revive one of your discarded cards into the slot across from %s." % [src.card_name(), player_names[opp], src.card_name()], false)
	if pick == null:
		pick = cands[0]
	if pick != null:
		discards[opp].erase(pick)
		_say("%s lets %s Revive [b]%s[/b] across from it." % [src.card_name(), player_names[opp], pick.card_name()])
		await _play(pick, opp, a, false)
	_acting = prev


func _change_power(c: CardInst, delta: int, why: String) -> void:
	if c.conquered or not (c.on_table() or c.dying):
		return
	var before := c.power()
	c.counters += delta
	if delta > 0:
		c.plus += delta
	else:
		c.minus -= delta
	var after := c.power()
	if c.view:
		c.view.set_power(after)
		c.view.set_tokens(c.plus, c.minus)
		if delta > 0:
			c.view.fx_empower()
		elif delta < 0:
			c.view.fx_weaken()
	_say("%s: %s %d → %d." % [why, c.card_name(), before, after])
	_refresh_scores()


func _slay(c: CardInst, by: CardInst) -> void:
	var p := c.owner
	board[p][c.slot] = null
	c.last_slot = c.slot
	c.slot = -1
	# Keep its Power counters until its Curse effects finish: a Slain card counts
	# as the total Power it had when it was destroyed (for Inferior and the like).
	c.conquered = false
	c.protector = null
	c.protects = false
	c.protect_types = []
	c.support = []
	for other in board[p]:
		if other and other.protector == c:
			other.protector = null
			if other.view:
				other.view.set_protected(false)
	if c.view:
		var v: CardView = c.view
		c.view = null
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.set_highlight(null)
		v.set_protected(false)
		await v.blink_red(3)
		await v.fly_to(Rect2(DISCARD_POS[p], SLOT_SIZE), 0.4)
		v.queue_free()
	discards[p].append(c)
	if by == c:
		_say("[b]%s[/b] Slays itself." % c.card_name())
	else:
		_say("[b]%s[/b] Slays %s." % [by.card_name(), c.card_name()])
	_refresh()
	# Curse effects use that total Power, and a Curse "Empower / Self" raises it
	# before a later Curse "Summon / Inferior". Counters are removed afterwards.
	c.dying = true
	await _resolve_effects(c, true)
	c.dying = false
	c.counters = 0
	c.plus = 0
	c.minus = 0


func _conquer(c: CardInst, by: CardInst) -> void:
	c.conquered = true
	if c.view:
		await c.view.flip_to(true)
		c.view.set_power(c.power(), false)
	_say("[b]%s[/b] Conquers %s." % [by.card_name(), "itself" if by == c else c.card_name()])
	_refresh_scores()


func _empty_slots(p: int) -> Array:
	var out: Array = []
	for s in 9:
		if board[p][s] == null:
			out.append(s)
	return out


func _count_filled(p: int) -> int:
	return 9 - _empty_slots(p).size()


func _score(p: int) -> int:
	var t := 0
	for c in board[p]:
		if c:
			t += c.power()
	return t


# =============================================================================
# Choices (human clicks; the computer picks by itself)
# =============================================================================

func _choose_board(p: int, cands: Array, prompt: String, harmful: bool, can_skip := true) -> CardInst:
	if cands.is_empty():
		return null
	if _is_ai(p) or cands.size() == 1:
		if cands.size() == 1:
			return cands[0]
		return _ai_pick_card(p, cands, harmful)
	_choice_mode = "board"
	_choice_cands = cands
	_choice_player = p
	for c in cands:
		c.view.set_highlight(TARGET_COLOR if c.owner != p else FRIEND_COLOR)
	_set_prompt(prompt)
	_skip_btn.visible = can_skip
	var v = await choice_made
	return v


func _choose_slot(p: int, dest: int, slots: Array, prompt: String) -> int:
	if slots.is_empty():
		return -1
	if _is_ai(p) or slots.size() == 1:
		if slots.size() == 1:
			return slots[0]
		return _ai_pick_slot(dest, slots)
	_choice_mode = "slot"
	_choice_cands = slots
	_choice_player = dest
	for s in slots:
		_slot_marks[dest][s].visible = true
	_set_prompt(prompt)
	_skip_btn.visible = true
	var v = await choice_made
	return -1 if v == null else int(v)


func _choose_list(p: int, cands: Array, prompt: String, can_skip := true) -> CardInst:
	if cands.is_empty():
		return null
	if _is_ai(p):
		var best: CardInst = cands[0]
		for c in cands:
			if int(c.data["power"]) > int(best.data["power"]):
				best = c
		return best
	_choice_mode = "list"
	_choice_cands = cands
	_show_list(cands, prompt, "Skip")
	_list_close.visible = can_skip
	var v = await choice_made
	_list_close.visible = true
	return v


func _finish_choice(value) -> void:
	for p in 2:
		for c in board[p]:
			if c and c.view:
				c.view.set_highlight(null)
		for m in _slot_marks[p]:
			m.visible = false
	_list_overlay.visible = false
	_skip_btn.visible = false
	_choice_mode = ""
	_choice_cands = []
	_set_prompt("")
	choice_made.emit(value)


func _show_list(cards: Array, title: String, close_text: String) -> void:
	for ch in _list_row.get_children():
		ch.queue_free()
	_list_title.text = title
	_list_close.text = close_text
	var n := cards.size()
	var w: float = min(300.0, 2400.0 / max(n, 1))
	var h := w * 1.4
	var start_x := (2660.0 - w * n) / 2.0
	for i in n:
		var c: CardInst = cards[i]
		var v := CardView.new()
		v.setup(c.data)
		v.inst = c
		v.fit_to(Rect2(start_x + i * w + 8, 420, w - 16, h))
		v.clicked.connect(_on_card_clicked)
		v.hovered.connect(_on_card_hovered)
		v.unhovered.connect(_on_card_unhovered)
		_list_row.add_child(v)
	_list_overlay.visible = true


# =============================================================================
# Computer player
# =============================================================================

func _ai_turn() -> void:
	var p := current
	var best_card: CardInst = null
	var best_slot := -1
	var best_score := -INF
	for c in _playable_cards(p):
		for s in _legal_slots(p, c):
			var score := float(c.data["power"]) + randf() * 2.0
			for a in Rules.adjacent(s):
				var n: CardInst = board[p][a]
				if n and not n.conquered:
					score += float(c.data["reinforcement"])
			var opp: CardInst = board[1 - p][s]
			if opp:
				score += 0.5
			if score > best_score:
				best_score = score
				best_card = c
				best_slot = s
	if best_card == null:
		_end_turn()
		return
	await _play_from_hand(p, best_card, best_slot)


func _ai_pick_card(p: int, cands: Array, harmful: bool) -> CardInst:
	var enemies := cands.filter(func(c): return c.owner != p)
	var friends := cands.filter(func(c): return c.owner == p)
	if harmful and not enemies.is_empty():
		var best: CardInst = enemies[0]
		for c in enemies:
			if c.power() > best.power():
				best = c
		return best
	if harmful:
		# Forced to hurt our own side: pick the weakest.
		var worst: CardInst = friends[0]
		for c in friends:
			if c.power() < worst.power():
				worst = c
		return worst
	return cands.pick_random()


func _ai_pick_slot(dest: int, slots: Array) -> int:
	var best: int = slots[0]
	var best_n := -1
	for s in slots:
		var n := 0
		for a in Rules.adjacent(s):
			if board[dest][a]:
				n += 1
		if n > best_n:
			best_n = n
			best = s
	return best


# =============================================================================
# Input
# =============================================================================

func _on_card_clicked(v: CardView) -> void:
	var c: CardInst = v.inst
	if c == null:
		return
	match _choice_mode:
		"board":
			if _choice_cands.has(c):
				_finish_choice(c)
			return
		"list":
			if _choice_cands.has(c):
				_finish_choice(c)
			return
		"slot":
			return
	if _list_overlay.visible:
		return
	if game_over or busy or _is_ai(current):
		return
	if hands[current].has(c):
		if selected == c:
			selected = null
			_set_prompt("Pick a card from your hand, then a glowing slot.")
		elif _legal_slots(current, c).is_empty():
			selected = null
			_set_prompt("%s can't be played right now (Restriction)." % c.card_name())
		else:
			selected = c
			_set_prompt("Now click a glowing slot to play %s." % c.card_name())
		_refresh()


func _on_slot_input(event: InputEvent, p: int, s: int) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if _choice_mode == "slot":
		if p == _choice_player and _choice_cands.has(s):
			_finish_choice(s)
		return
	if _choice_mode != "" or game_over or busy or selected == null or _is_ai(current):
		return
	if p == current and _legal_slots(p, selected).has(s):
		_play_from_hand(p, selected, s)


func _on_discard_input(event: InputEvent, p: int) -> void:
	if event is InputEventMouseButton and event.pressed and _choice_mode == "" and not discards[p].is_empty():
		_show_list(discards[p], "%s's discard pile" % player_names[p], "Close")


## Shows which opponent space an Across effect hits: when a card with Across is
## selected and you hover one of your empty slots, or when you hover a card on
## the table that has Across.
func _on_slot_hovered(p: int, s: int) -> void:
	if selected == null or game_over or p != selected.owner or board[p][s] != null:
		return
	if _has_across(selected.data):
		_show_across(p, s)


func _has_across(data: Dictionary) -> bool:
	for e in Rules.parse_all(data):
		if e["across"]:
			return true
	return false


func _show_across(p: int, s: int) -> void:
	if _across_mark == null:
		_across_mark = Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 0.35, 0.29, 0.22)
		sb.border_color = Color("ff5a4a")
		sb.set_border_width_all(8)
		sb.set_corner_radius_all(10)
		_across_mark.add_theme_stylebox_override("panel", sb)
		_across_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_across_mark.size = SLOT_SIZE + Vector2(16, 16)
		var l := _label("ACROSS", 24, Color.WHITE)
		l.position = Vector2(0, SLOT_SIZE.y / 2 - 10)
		l.size = Vector2(SLOT_SIZE.x + 16, 40)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_across_mark.add_child(l)
		CardView.add_shimmer(_across_mark, SLOT_SIZE + Vector2(16, 16))
		add_child(_across_mark)
	var target: Control = _slots[1 - p][Rules.across(s)]
	_across_mark.position = target.position - Vector2(8, 8)
	move_child(_across_mark, _preview.get_index())
	_across_mark.visible = true


func _hide_across() -> void:
	if _across_mark:
		_across_mark.visible = false


func _on_card_hovered(v: CardView) -> void:
	_hovered = v
	if v.inst != null and v.inst.on_table() and not v.inst.conquered and _has_across(v.data):
		_show_across(v.inst.owner, v.inst.slot)
	_preview.setup(v.data, v.current_power)
	# Conquered cards show their real face in the preview, marked as Conquered.
	_preview.set_conquered(false)
	_preview.set_power(v.current_power, false)
	_preview_tag.visible = v.conquered
	_preview.set_tokens(v.plus, v.minus)
	_preview.set_protected(v.is_protected)
	_preview.visible = true


func _on_card_unhovered(v: CardView) -> void:
	_hide_across()
	if _hovered == v:
		_hovered = null


func _turn_hint(p: int) -> String:
	if not pad_mode:
		return ""
	return "Player 1 (mouse): " if p == 0 else "Player 2 (gamepad): "


## In mouse + gamepad mode, each cursor can only act on its own player's turn.
## Menus and the game-over screen accept both.
func _input(event: InputEvent) -> void:
	if not pad_mode or game_over or _menu.visible:
		return
	if event is InputEventMouseButton and event.pressed:
		var who := 1 if event.device == GamepadCursor.VIRTUAL_DEVICE else 0
		if who != (_acting if _acting >= 0 else current):
			get_viewport().set_input_as_handled()


## Mouse wheel (or +/-) over a card on the table nudges its Power by 1,
## for house rules or fixing a mistake.
func _unhandled_input(event: InputEvent) -> void:
	if _hovered != null and not is_instance_valid(_hovered):
		_hovered = null
	if _hovered == null or _hovered.inst == null or not _hovered.inst.on_table() or busy:
		return
	var delta := 0
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			delta = 1
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			delta = -1
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD]:
			delta = 1
		elif event.keycode in [KEY_MINUS, KEY_KP_SUBTRACT]:
			delta = -1
	if delta != 0:
		_change_power(_hovered.inst, delta, "Manual adjust")
		_preview.set_power(_hovered.inst.power(), false)
		get_viewport().set_input_as_handled()


# =============================================================================
# Refreshing the screen
# =============================================================================

func _refresh() -> void:
	if selected == null and _hovered == null:
		_hide_across()
	_refresh_scores()
	for p in 2:
		_deck_labels[p].text = "Deck %d" % decks[p].size()
		if _discard_views[p]:
			_discard_views[p].queue_free()
			_discard_views[p] = null
		if not discards[p].is_empty():
			var top: CardInst = discards[p].back()
			var dv := CardView.new()
			dv.setup(top.data)
			dv.fit_to(Rect2(DISCARD_POS[p], SLOT_SIZE))
			dv.mouse_filter = Control.MOUSE_FILTER_IGNORE
			dv.modulate = Color(0.75, 0.75, 0.75)
			add_child(dv)
			move_child(dv, _preview.get_index())
			_discard_views[p] = dv
		# slot marks for the selected card
		for s in 9:
			_slot_marks[p][s].visible = false
	if selected and _choice_mode == "":
		for s in _legal_slots(current, selected):
			_slot_marks[current][s].visible = true
	_refresh_hand()


func _refresh_scores() -> void:
	_round_label.text = "ROUND %d / %d" % [min(round_num, MAX_ROUNDS), MAX_ROUNDS]
	_status.text = "Game over" if game_over else "%s's turn" % player_names[current]
	for p in 2:
		_score_names[p].text = player_names[p]
		_score_values[p].text = str(_score(p))
		_score_hands[p].text = "Hand %d" % hands[p].size()
		var sb := _score_boxes[p].get_theme_stylebox("panel") as StyleBoxFlat
		sb.border_color = GOLD if (p == current and not game_over) else Color(1, 1, 1, 0.15)


## Score box: right of the top player's board, left of the bottom player's board.
func _build_score_box(p: int) -> void:
	var box := Panel.new()
	box.size = Vector2(170, 250)
	box.position = Vector2(1460, ROW_Y[1][0] + 40) if p == 1 else Vector2(918, ROW_Y[0][1] + 40)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := _panel_box(Color(0, 0, 0, 0.5))
	sb.set_border_width_all(4)
	sb.border_color = Color(1, 1, 1, 0.15)
	box.add_theme_stylebox_override("panel", sb)
	add_child(box)
	var nm := _label("", 26, Color("f7ecd8"))
	nm.position = Vector2(0, 12)
	nm.size = Vector2(box.size.x, 36)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.clip_text = true
	box.add_child(nm)
	var val := _label("0", 96, Color.WHITE)
	val.position = Vector2(0, 46)
	val.size = Vector2(box.size.x, 120)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val.add_theme_constant_override("outline_size", 14)
	box.add_child(val)
	var pw := _label("Power", 26, Color("ffb3a0"))
	pw.position = Vector2(0, 162)
	pw.size = Vector2(box.size.x, 34)
	pw.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(pw)
	var hd := _label("", 22, Color("d8cfc4"))
	hd.position = Vector2(0, 204)
	hd.size = Vector2(box.size.x, 30)
	hd.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hd)
	_score_boxes.append(box)
	_score_names.append(nm)
	_score_values.append(val)
	_score_hands.append(hd)


func _refresh_hand() -> void:
	for ch in _hand_layer.get_children():
		ch.queue_free()
	var shown := 0 if vs_ai else current
	if _curtain.visible or game_over and hands[shown].is_empty():
		_hand_title.text = ""
		_refresh_opp_hand()
		return
	_hand_title.text = "%s's hand" % player_names[shown]
	var cards: Array = hands[shown]
	var n := cards.size()
	if n == 0:
		_refresh_opp_hand()
		return
	var cols := 4
	var rows := int(ceil(n / float(cols)))
	while rows > 2 and cols < 8:
		cols += 1
		rows = int(ceil(n / float(cols)))
	var cell := Vector2(HAND_RECT.size.x / cols, (HAND_RECT.size.y - 40) / max(rows, 2))
	var playable := _playable_cards(shown) if shown == current and not game_over else []
	for i in n:
		var c: CardInst = cards[i]
		var v := CardView.new()
		v.inst = c
		v.setup(c.data)
		var r := i / cols
		var col := i % cols
		v.fit_to(Rect2(HAND_RECT.position + Vector2(col * cell.x, 40 + r * cell.y), cell - Vector2(10, 10)))
		v.clicked.connect(_on_card_clicked)
		v.hovered.connect(_on_card_hovered)
		v.unhovered.connect(_on_card_unhovered)
		v.draggable = shown == current and not _is_ai(current) and playable.has(c) and _choice_mode == "" and not busy
		if c == selected:
			v.set_highlight(GOLD)
		elif not playable.has(c) and shown == current:
			v.modulate = Color(0.6, 0.6, 0.6)
		_hand_layer.add_child(v)
	_refresh_opp_hand()


## Player 2's hand, face-down along the top edge, so you can see how many cards they hold.
func _refresh_opp_hand() -> void:
	for ch in _opp_hand_layer.get_children():
		ch.queue_free()
	if game_over and _menu.visible:
		return
	var n: int = hands[1].size()
	for i in n:
		var t := TextureRect.new()
		t.texture = load("res://assets/board/card_back.png")
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var r := _opp_card_rect(i, n)
		t.position = r.position
		t.size = r.size
		t.pivot_offset = r.size / 2.0
		t.rotation = (i - (n - 1) / 2.0) * 0.035
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_opp_hand_layer.add_child(t)


func _opp_card_rect(i: int, n: int) -> Rect2:
	var step: float = min(OPP_CARD.x * 0.72, 760.0 / max(n, 1))
	var total := step * (n - 1) + OPP_CARD.x
	var cx := (COL_X[0] + COL_X[2] + SLOT_SIZE.x) / 2.0
	var x0 := cx - total / 2.0
	var dip: float = abs(i - (n - 1) / 2.0) * 3.0
	return Rect2(Vector2(x0 + i * step, OPP_HAND_Y + dip), OPP_CARD)


## Where a card in a player's hand is on screen, and whether it is face-down there.
func _hand_rect_of(p: int, card: CardInst) -> Dictionary:
	if _drop_origin != null:
		var r: Rect2 = _drop_origin
		_drop_origin = null
		return {"rect": r, "hidden": false}
	for v in _hand_layer.get_children():
		if v is CardView and v.inst == card:
			return {"rect": v.screen_rect(), "hidden": false}
	if p == 1:
		var i: int = hands[1].find(card)
		return {"rect": _opp_card_rect(max(i, 0), hands[1].size()), "hidden": true}
	return {"rect": Rect2(HAND_RECT.position + HAND_RECT.size / 2.0 - SLOT_SIZE / 2.0, SLOT_SIZE), "hidden": false}


## Slides a card from the hand to its slot (flipping it face-up if it came from a hidden hand).
func _animate_play(card: CardInst, p: int, s: int, from: Dictionary) -> void:
	_refresh_hand()
	var v := CardView.new()
	v.setup(card.data)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.lift_on_hover = false
	var r: Rect2 = from["rect"]
	add_child(v)
	move_child(v, _preview.get_index())
	v.fit_to(r)
	v.z_index = 10
	v._shadow.visible = true
	v._shadow.modulate.a = 1.0
	if from["hidden"]:
		v.set_conquered(true)
		v._badge.visible = false
	var dest := Rect2(_slots[p][s].position, SLOT_SIZE)
	var dist := r.get_center().distance_to(dest.get_center())
	var dur: float = clamp(dist / 1600.0, 0.18, 0.55)
	if from["hidden"]:
		var mid := Rect2(r.position.lerp(dest.position, 0.5) + Vector2(0, -30), dest.size * 1.15)
		await v.fly_to(mid, dur * 0.55)
		await v.flip_to(false)
		await v.fly_to(dest, dur * 0.45)
	else:
		var lift := Rect2(dest.position + Vector2(0, -24), dest.size * 1.08)
		await v.fly_to(lift, dur)
		await v.fly_to(dest, 0.1)
	v.queue_free()


func _slot_can_drop(_at: Vector2, data: Variant, p: int, s: int) -> bool:
	if typeof(data) != TYPE_DICTIONARY or not data.has("inst"):
		return false
	var c: CardInst = data["inst"]
	if c == null or busy or game_over or _choice_mode != "" or _is_ai(current) or p != current:
		return false
	if not hands[p].has(c):
		return false
	var ok := _legal_slots(p, c).has(s)
	if ok and _has_across(c.data):
		_show_across(p, s)
	return ok


func _slot_drop(at: Vector2, data: Variant, p: int, s: int) -> void:
	var c: CardInst = data["inst"]
	var v: CardView = data.get("card_view")
	var w := SLOT_SIZE * 1.1
	_drop_origin = Rect2(_slots[p][s].position + at - w / 2.0, w)
	if v and is_instance_valid(v):
		v.visible = false
	selected = c
	_hide_across()
	_play_from_hand(p, c, s)


func _build_banner() -> void:
	_banner = ColorRect.new()
	_banner.color = Color(0, 0, 0, 0.6)
	_banner.size = Vector2(2660, 1470)
	_banner.mouse_filter = Control.MOUSE_FILTER_STOP
	_banner.visible = false
	_banner.z_index = 50
	add_child(_banner)
	var band := ColorRect.new()
	band.color = Color(0.08, 0.03, 0.05, 0.85)
	band.position = Vector2(0, 600)
	band.size = Vector2(2660, 270)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_child(band)
	_banner_label = _label("", 120, Color("f1dca0"))
	_banner_label.position = Vector2(0, 600)
	_banner_label.size = Vector2(2660, 270)
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner_label.add_theme_constant_override("outline_size", 20)
	_banner.add_child(_banner_label)


## Darkens the table and shows whose turn it is for a moment.
func _show_banner(text: String) -> void:
	_banner_label.text = text
	_banner.visible = true
	_banner.modulate.a = 0.0
	_banner_label.position.x = -200
	var tw := create_tween()
	tw.tween_property(_banner, "modulate:a", 1.0, 0.25)
	tw.parallel().tween_property(_banner_label, "position:x", 0.0, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.8)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.3)
	tw.parallel().tween_property(_banner_label, "position:x", 200.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	await tw.finished
	_banner.visible = false


func _speed_mult() -> float:
	return float(SPEEDS[_speed][1])


## Pause that stretches on the computer's turns, per the Computer turn speed setting.
func _wait(t: float) -> void:
	var m := _speed_mult() if (vs_ai and current == 1) else 1.0
	await get_tree().create_timer(t * m).timeout


func _load_settings() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return
	var d = JSON.parse_string(FileAccess.open(SETTINGS_PATH, FileAccess.READ).get_as_text())
	if typeof(d) == TYPE_DICTIONARY:
		_speed = clampi(int(d.get("computer_speed", 1)), 0, SPEEDS.size() - 1)


func _set_prompt(t: String) -> void:
	_prompt.text = t


func _say(t: String) -> void:
	_log.append_text(t + "\n")
	if _autoplay:
		print(t)

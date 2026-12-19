class_name MainMenu
extends Control
## Title screen: a looping, muted video background with the Thejir title and four
## parchment buttons (Single Player, Multiplayer, Collection, Options). On launch
## the video shows at once and the rest flies in from the top and sides.
## Each button opens a small sub-page in the same spot; game.gd fills deck_box
## with the deck pickers used by "Single Game".

signal start_single_game(ai: bool, pad: bool)
signal open_draft(players: String)      # "single" or "multi"
signal open_builder
signal open_shop
signal open_profiles
signal open_duel                         # Single Player > Single Game
signal decks_opened(players: String)     # the Single Game deck page is about to show
signal open_how_to_play
signal speed_changed(index: int)
signal open_survival

const W := 2660.0
const H := 1470.0
const DIR := "res://assets/menu/"
const SETTINGS_PATH := "user://settings.json"
## The art was drawn on a 2974 px wide canvas; it's centred on the 2660 px screen.
const ART_X := -157.0
const S := 1.25                                # menu buttons are drawn 25% larger than the art
const BTN := Vector2(431, 227) * S             # parchment image size, shadow included
## The parchment sits inside the image's drop-shadow margin (x 36-414, y 18-194 of 431x227).
const VIS_L := 36.0 * S
const VIS_R := 414.0 * S
const VIS_T := 18.0 * S
const VIS_B := 194.0 * S
const GAP := 70.0                              # same visible gap between columns and rows
const COL_L := W / 2.0 - GAP / 2.0 - VIS_R     # image x so the parchment edges sit GAP apart
const COL_R := W / 2.0 + GAP / 2.0 - VIS_L
const ROW_T := 690.0
const ROW_B := ROW_T + (VIS_B - VIS_T) + GAP
const SLOT_TL := Vector2(COL_L, ROW_T)
const SLOT_TR := Vector2(COL_R, ROW_T)
const SLOT_BL := Vector2(COL_L, ROW_B)
const SLOT_BR := Vector2(COL_R, ROW_B)
const SLOT_BC := Vector2(W / 2.0 - (VIS_L + VIS_R) / 2.0, ROW_B)
const INK := Color("1d1712")
const ARROW := preload("res://assets/menu/arrow_left.png")

var deck_box: Control                  # game.gd puts the deck pickers here
var speeds: Array = []                 # [[name, mult], ...] from game.gd
var speed := 1
var fullscreen := false
var volume := 0.8

var _video: VideoStreamPlayer
var _title: TextureRect
var _pages := {}                       # name -> Control
var _page := ""
var deck_players := "single"
var _deck_start_single: Control
var _deck_start_multi: Control
var _result: Control
var _result_title: Label
var _result_detail: Label
var _howto: Control
var _options_holder: Control
var _records_holder: Control
var _parchment: Texture2D
var _intro_done := false
var _badge: Control


func _ready() -> void:
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_parchment = load(DIR + "parchment.png")
	_load_settings()
	_apply_window_settings()

	# Background video, muted and looping. A dark fill sits behind it in case it can't play.
	var fill := ColorRect.new()
	fill.color = Color(0.03, 0.02, 0.05)
	fill.size = Vector2(W, H)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fill)
	if ResourceLoader.exists(DIR + "menu_bg.ogv"):
		_video = VideoStreamPlayer.new()
		_video.stream = load(DIR + "menu_bg.ogv")
		_video.volume_db = -80.0
		_video.expand = true
		_video.loop = true
		# 16:9 video covering the wider screen: fill the width, trim top and bottom.
		var vh := W * 1080.0 / 1920.0
		_video.position = Vector2(0, (H - vh) / 2.0)
		_video.size = Vector2(W, vh)
		_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_video)
		var dim := ColorRect.new()   # darkens the video so the menu stands out
		dim.color = Color(0, 0, 0, 0.42)
		dim.size = Vector2(W, H)
		dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(dim)
		_video.finished.connect(func(): _video.play())   # fallback loop
		_video.play()

	_title = TextureRect.new()
	_title.texture = load(DIR + "title.png")
	_title.position = Vector2(ART_X, 40)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_title)

	_build_main()
	_build_four("single", "Single Game", "Draft Mode", "Survival",
		func(): open_duel.emit(), func(): open_draft.emit("single"), func(): open_survival.emit())
	_build_two_choice("multi", "Single Game", "Draft Mode",
		func(): _show_decks("multi"), func(): open_draft.emit("multi"))
	_build_four("collection", "Deck Builder", "Shop", "Records",
		func(): open_builder.emit(), func(): open_shop.emit(), func(): _show_page("records", true))
	_build_options()
	_build_records()
	_build_decks()
	_build_result()
	_build_badge()
	_show_page("main", false)
	visibility_changed.connect(func():
		if _video:
			_video.paused = not is_visible_in_tree())


## Plays the launch animation: title from the top, buttons from the sides, all fading in.
func play_intro() -> void:
	_intro_done = false
	_show_page("main", false)
	var main: Control = _pages["main"]
	_fly(_title, Vector2(0, -420), 0.0, 0.6)
	var i := 0
	for holder in main.get_children():
		var from: Vector2 = holder.get_meta("from", Vector2.ZERO)
		_fly(holder, from, 0.12 + i * 0.07, 0.55)
		i += 1
	_fly(_howto, Vector2(320, 0), 0.45, 0.5)
	await get_tree().create_timer(0.9).timeout
	_intro_done = true


func show_page(name: String = "main") -> void:
	_show_page(name if _pages.has(name) else "main", true)


## Big result line under the buttons after a game (empty title hides it).
func set_result(title: String, detail: String) -> void:
	_result.visible = title != ""
	_result_title.text = title
	_result_detail.text = detail


# --- pages --------------------------------------------------------------------------

func _show_page(name: String, animate: bool) -> void:
	_page = name
	refresh_badge()
	if name == "options":
		_refresh_options_box()
	elif name == "records":
		_refresh_records()
	for k in _pages:
		(_pages[k] as Control).visible = k == name
	_result.visible = name == "main" and _result_title.text != ""
	_howto.visible = name == "main"
	if not animate:
		return
	var page: Control = _pages[name]
	var i := 0
	for holder in page.get_children():
		var from: Vector2 = holder.get_meta("from", Vector2(0, 60))
		_fly(holder, from * 0.6, i * 0.05, 0.38)
		i += 1


func _fly(node: CanvasItem, offset: Vector2, delay: float, dur: float) -> void:
	var c := node as Control
	if not c.has_meta("home"):
		c.set_meta("home", c.position)
	var home: Vector2 = c.get_meta("home")
	c.position = home + offset
	c.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(c, "position", home, dur).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "modulate:a", 1.0, dur * 0.55).set_delay(delay)


func _new_page(name: String) -> Control:
	var p := Control.new()
	p.size = Vector2(W, H)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(p)
	_pages[name] = p
	return p


func _build_main() -> void:
	var p := _new_page("main")
	_art_button(p, "single_player.png", SLOT_TL, Vector2(-900, 0), func(): _show_page("single", true))
	_art_button(p, "multiplayer.png", SLOT_TR, Vector2(900, 0), func(): _show_page("multi", true))
	_art_button(p, "collection.png", SLOT_BL, Vector2(-900, 0), func(): _show_page("collection", true))
	_art_button(p, "options.png", SLOT_BR, Vector2(900, 0), func(): _show_page("options", true))
	# Small How to Play parchment in the corner (kept outside the four main items).
	_howto = _text_button(self, "How to Play", Vector2(W - BTN.x * 0.6 - 24, H - BTN.y * 0.6 - 16), 0.6, 40, Vector2(300, 0), func(): open_how_to_play.emit())


## Three choices plus Back on the 2x2 grid (Back bottom-right).
func _build_four(name: String, a: String, b: String, c: String, on_a: Callable, on_b: Callable, on_c: Callable) -> void:
	var p := _new_page(name)
	_text_button(p, a, SLOT_TL, 1.0, 54, Vector2(-500, 0), on_a)
	_text_button(p, b, SLOT_TR, 1.0, 54, Vector2(500, 0), on_b)
	_text_button(p, c, SLOT_BL, 1.0, 54, Vector2(-500, 0), on_c)
	_text_button(p, "←  Back", SLOT_BR, 1.0, 62, Vector2(500, 0), func(): _show_page("main", true))


func _build_two_choice(name: String, a: String, b: String, on_a: Callable, on_b: Callable) -> void:
	var p := _new_page(name)
	_text_button(p, a, SLOT_TL, 1.0, 54, Vector2(-500, 0), on_a)
	_text_button(p, b, SLOT_TR, 1.0, 54, Vector2(500, 0), on_b)
	_text_button(p, "←  Back", SLOT_BC, 1.0, 62, Vector2(0, 300), func(): _show_page("main", true))


func _build_options() -> void:
	var p := _new_page("options")
	_options_holder = Control.new()
	_options_holder.size = Vector2(1060, 520)
	_options_holder.scale = Vector2(1.05, 1.05)
	_options_holder.position = Vector2(W / 2.0 - 1060 * 1.05 / 2.0, ROW_T - 25)
	_options_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_options_holder.set_meta("from", Vector2(0, 200))
	p.add_child(_options_holder)
	_text_button(p, "←  Back", Vector2(W / 2.0 - (VIS_L + VIS_R) / 2.0 * 0.8, ROW_T - 25 + 520 * 1.05 + 2), 0.8, 62, Vector2(0, 300), func(): _show_page("main", true))


## The Options controls (Fullscreen, Computer turn speed, Volume) in a 1060x330 box.
## full (the title screen's Options) adds Change Profile and Dev Mode: 1060x520.
## Built fresh each time so the menu and the pause menu always show current values.
func make_options_box(full := false) -> Control:
	var box := Control.new()
	var h := 520.0 if full else 330.0
	box.size = Vector2(1060, h)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_dark_panel(Vector2(1060, h)))
	var rows := ["Fullscreen", "Computer turn speed", "Volume"]
	if full:
		rows.append_array(["Profile", "Dev Mode"])
	for i in rows.size():
		var l := _label(rows[i], 36, Color("f1dca0"))
		l.position = Vector2(50, 30 + i * 96)
		l.size = Vector2(420, 70)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		box.add_child(l)
	var fs := CheckButton.new()
	fs.position = Vector2(500, 36)
	fs.add_theme_font_size_override("font_size", 32)
	fs.text = "On" if fullscreen else "Off"
	fs.button_pressed = fullscreen
	fs.scale = Vector2(1.6, 1.6)
	fs.toggled.connect(func(on: bool):
		fs.text = "On" if on else "Off"
		set_fullscreen(on))
	box.add_child(fs)
	var sp := OptionButton.new()
	sp.position = Vector2(500, 128)
	sp.size = Vector2(500, 66)
	sp.add_theme_font_size_override("font_size", 30)
	sp.get_popup().add_theme_font_size_override("font_size", 30)
	for item in speeds:
		sp.add_item(item[0])
	if speeds.size() > 0:
		sp.select(clampi(speed, 0, speeds.size() - 1))
	sp.item_selected.connect(set_speed)
	box.add_child(sp)
	var vol := HSlider.new()
	vol.position = Vector2(500, 236)
	vol.size = Vector2(380, 50)
	vol.min_value = 0
	vol.max_value = 100
	vol.step = 1
	vol.value = round(volume * 100.0)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.25, 0.2, 0.15)
	track.content_margin_top = 8
	track.content_margin_bottom = 8
	track.set_corner_radius_all(8)
	vol.add_theme_stylebox_override("slider", track)
	var filled := track.duplicate() as StyleBoxFlat
	filled.bg_color = Color("d9a640")
	vol.add_theme_stylebox_override("grabber_area", filled)
	vol.add_theme_stylebox_override("grabber_area_highlight", filled)
	var val := _label("%d%%" % int(round(volume * 100.0)), 32, Color.WHITE)
	val.position = Vector2(900, 226)
	val.size = Vector2(120, 70)
	val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vol.value_changed.connect(func(v: float):
		val.text = "%d%%" % int(v)
		set_volume(v / 100.0))
	box.add_child(vol)
	box.add_child(val)
	if full:
		var prof := Button.new()
		prof.text = "Change Profile  (%s)" % Profile.display_name()
		prof.clip_text = true
		prof.position = Vector2(500, 318)
		prof.size = Vector2(500, 66)
		prof.add_theme_font_size_override("font_size", 28)
		prof.pressed.connect(func():
			Sfx.play("ui_confirm", -3.0)
			open_profiles.emit())
		box.add_child(prof)
		var dev := CheckButton.new()
		dev.position = Vector2(500, 420)
		dev.add_theme_font_size_override("font_size", 32)
		dev.text = "On" if Profile.dev_mode() else "Off"
		dev.button_pressed = Profile.dev_mode()
		dev.scale = Vector2(1.6, 1.6)
		dev.disabled = not Profile.has_profile()
		dev.toggled.connect(func(on: bool):
			dev.text = "On" if on else "Off"
			Profile.set_dev_mode(on)
			refresh_badge())
		box.add_child(dev)
		var dn := _label("All cards, unlimited Asters", 22, Color("c8b8a8"))
		dn.position = Vector2(640, 430)
		dn.size = Vector2(400, 50)
		dn.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		box.add_child(dn)
	return box


func set_fullscreen(on: bool) -> void:
	fullscreen = on
	_apply_window_settings()
	_save_settings()


func set_speed(i: int) -> void:
	speed = i
	speed_changed.emit(i)
	_save_settings()


func set_volume(v: float) -> void:
	volume = clampf(v, 0.0, 1.0)
	_apply_volume()
	_save_settings()


## Called by game.gd once SPEEDS is known.
func set_speeds(list: Array, current: int) -> void:
	speeds = list
	speed = current


func _refresh_options_box() -> void:
	for ch in _options_holder.get_children():
		ch.queue_free()
	_options_holder.add_child(make_options_box(true))


func _build_records() -> void:
	var p := _new_page("records")
	_records_holder = Control.new()
	_records_holder.size = Vector2(1060, 470)
	_records_holder.scale = Vector2(1.15, 1.15)
	_records_holder.position = Vector2(W / 2.0 - 1060 * 1.15 / 2.0, ROW_T - 40)
	_records_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_records_holder.set_meta("from", Vector2(0, 200))
	p.add_child(_records_holder)
	_text_button(p, "←  Back", Vector2(W / 2.0 - (VIS_L + VIS_R) / 2.0 * 0.8, ROW_T - 40 + 470 * 1.15 + 10), 0.8, 62, Vector2(0, 300), func(): _show_page("collection", true))


func _refresh_records() -> void:
	for ch in _records_holder.get_children():
		ch.queue_free()
	_records_holder.add_child(_dark_panel(Vector2(1060, 470)))
	var r: Dictionary = Records.data
	var games: int = int(r.get("games", 0))
	var wins: int = int(r.get("wins", 0))
	var rows := [
		["Games played", str(games)],
		["Games won", str(wins)],
		["Win percentage", ("%d%%" % int(round(100.0 * wins / games))) if games > 0 else "—"],
		["Total Power accrued", str(int(r.get("power_total", 0)))],
		["Highest score", str(int(r.get("high_score", 0))) if games > 0 else "—"],
		["Longest Survival run", "%d win%s" % [int(r.get("longest_survival", 0)), "" if int(r.get("longest_survival", 0)) == 1 else "s"]],
		["Packs opened", str(int(r.get("packs_opened", 0)))],
	]
	for i in rows.size():
		var l := _label(rows[i][0], 36, Color("f1dca0"))
		l.position = Vector2(60, 20 + i * 58)
		l.size = Vector2(560, 60)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_records_holder.add_child(l)
		var v := _label(rows[i][1], 38, Color.WHITE)
		v.position = Vector2(600, 20 + i * 58)
		v.size = Vector2(400, 60)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_records_holder.add_child(v)
	var note := _label("Games: Player 1's games against the Computer (Single Game, Draft and Survival).", 22, Color("c8b8a8"))
	note.position = Vector2(60, 432)
	note.size = Vector2(940, 28)
	_records_holder.add_child(note)


func _build_decks() -> void:
	var p := _new_page("decks")
	var holder := Control.new()
	holder.position = Vector2(0, 0)
	holder.size = Vector2(W, H)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_meta("from", Vector2(0, 160))
	p.add_child(holder)
	var panel := _dark_panel(Vector2(1460, 330))
	panel.position = Vector2(600, 700)
	holder.add_child(panel)
	deck_box = Control.new()
	deck_box.position = Vector2(0, 265)      # game.gd lays the pickers out from y 460
	deck_box.size = Vector2(W, 800)
	deck_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(deck_box)
	var sc := 0.8
	var bw := BTN.x * sc
	var y := 1060.0
	# Single player: Back + Start game.  Multiplayer: Back + the two 2-player modes.
	_deck_start_single = Control.new()
	_deck_start_single.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deck_start_single.size = Vector2(W, H)
	p.add_child(_deck_start_single)
	# Centre on the visible parchment, not the image (its shadow sits right and below).
	var shift := bw / 2.0 - (VIS_L + VIS_R) / 2.0 * sc
	var x0 := W / 2.0 - bw - 10 + shift
	_text_button(_deck_start_single, "←  Back", Vector2(x0, y), sc, 54, Vector2(-500, 0), func(): _show_page("single", true))
	_text_button(_deck_start_single, "Start Game", Vector2(x0 + bw + 20, y), sc, 54, Vector2(500, 0), func(): start_single_game.emit(true, false))
	_deck_start_multi = Control.new()
	_deck_start_multi.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deck_start_multi.size = Vector2(W, H)
	p.add_child(_deck_start_multi)
	x0 = W / 2.0 - bw * 1.5 - 20 + shift
	_text_button(_deck_start_multi, "←  Back", Vector2(x0, y), sc, 54, Vector2(-500, 0), func(): _show_page("multi", true))
	_text_button(_deck_start_multi, "2 Players\n(Share Mouse)", Vector2(x0 + bw + 20, y), sc, 40, Vector2(0, 300), func(): start_single_game.emit(false, false))
	_text_button(_deck_start_multi, "2 Players\n(Mouse + Gamepad)", Vector2(x0 + (bw + 20) * 2, y), sc, 34, Vector2(500, 0), func(): start_single_game.emit(false, true))


func _show_decks(players: String) -> void:
	deck_players = players
	decks_opened.emit(players)
	_deck_start_single.visible = players == "single"
	_deck_start_multi.visible = players == "multi"
	_show_page("decks", true)
	# _show_page animates the page's direct children; the button rows are wrappers,
	# so give their buttons a little slide of their own.
	var row := _deck_start_single if players == "single" else _deck_start_multi
	var i := 0
	for h in row.get_children():
		_fly(h, h.get_meta("from", Vector2.ZERO) * 0.5, 0.08 + i * 0.05, 0.4)
		i += 1


func _build_result() -> void:
	_result = Control.new()
	_result.position = Vector2(530, ROW_B + VIS_B + 16)
	_result.size = Vector2(1600, 190)
	_result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_result)
	_result.add_child(_dark_panel(Vector2(1600, 190)))
	_result_title = _label("", 64, Color("f1dca0"))
	_result_title.position = Vector2(0, 14)
	_result_title.size = Vector2(1600, 90)
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result.add_child(_result_title)
	_result_detail = _label("", 30, Color.WHITE)
	_result_detail.position = Vector2(20, 108)
	_result_detail.size = Vector2(1560, 70)
	_result_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result.add_child(_result_detail)
	_result.visible = false


# --- profile badge ------------------------------------------------------------------

## Top-left: the profile's portrait, name and Asters. Click it to change profile.
func _build_badge() -> void:
	_badge = Control.new()
	_badge.position = Vector2(36, 30)
	_badge.size = Vector2(620, 170)
	_badge.mouse_filter = Control.MOUSE_FILTER_STOP
	_badge.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_badge.tooltip_text = "Change Profile"
	_badge.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			Sfx.play("ui_confirm", -3.0)
			open_profiles.emit())
	add_child(_badge)
	refresh_badge()


func refresh_badge() -> void:
	if _badge == null:
		return
	for ch in _badge.get_children():
		ch.queue_free()
	_badge.visible = Profile.has_profile()
	if not Profile.has_profile():
		return
	var bg := _dark_panel(Vector2(620, 170))
	_badge.add_child(bg)
	var pic := Profile.portrait(Profile.avatar(), 140)
	pic.position = Vector2(15, 15)
	_badge.add_child(pic)
	var nm := _label(Profile.display_name(), 46, Color("f1dca0"))
	nm.position = Vector2(175, 18)
	nm.size = Vector2(430, 64)
	nm.clip_text = true
	_badge.add_child(nm)
	var amt := Aster.amount(Aster.balance_text(), 44, Color("ffe08a"))
	amt.alignment = BoxContainer.ALIGNMENT_BEGIN
	amt.position = Vector2(175, 88)
	amt.size = Vector2(430, 64)
	_badge.add_child(amt)
	if Profile.dev_mode():
		var dv := _label("DEV", 24, Color("8fe3ff"))
		dv.position = Vector2(540, 8)
		_badge.add_child(dv)


# --- buttons ------------------------------------------------------------------------

## One of the four title-screen images, in a holder so fly-ins and hover lifts don't fight.
func _art_button(parent: Control, file: String, pos: Vector2, from: Vector2, on_press: Callable) -> Control:
	var holder := Control.new()
	holder.position = pos
	holder.size = BTN
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_meta("from", from)
	parent.add_child(holder)
	var b := TextureButton.new()
	b.texture_normal = load(DIR + file)
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_SCALE
	b.size = BTN
	b.pivot_offset = BTN / 2.0
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	holder.add_child(b)
	b.pressed.connect(func(): Sfx.play("ui_confirm", -3.0))
	b.pressed.connect(on_press)
	_hover_lift(b)
	return holder


## A blank parchment with our own text, matching the title-screen buttons.
func _text_button(parent: Control, text: String, pos: Vector2, sc: float, font: int, from: Vector2, on_press: Callable) -> Control:
	var sz := BTN * sc
	var holder := Control.new()
	holder.position = pos
	holder.size = sz
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_meta("from", from)
	parent.add_child(holder)
	var b := TextureButton.new()
	b.texture_normal = _parchment
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_SCALE
	b.size = sz
	b.pivot_offset = sz / 2.0
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	holder.add_child(b)
	var is_back := text.begins_with("←")
	if is_back:
		text = text.trim_prefix("←").strip_edges()
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", int(font * sc * S))
	l.add_theme_color_override("font_color", INK)
	l.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.55))
	l.add_theme_constant_override("outline_size", 5)
	l.add_theme_constant_override("line_spacing", -6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# The parchment itself sits inside the image's drop-shadow margin.
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Text (and a drawn arrow for Back: the default font has no ← glyph on Windows)
	# centred on the parchment itself.
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", int(18 * sc * S))
	row.position = Vector2(VIS_L, VIS_T) * sc
	row.size = Vector2(VIS_R - VIS_L, VIS_B - VIS_T) * sc
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	if is_back:
		var arrow := TextureRect.new()
		arrow.texture = ARROW
		arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		arrow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		arrow.custom_minimum_size = Vector2(60, 40) * sc * S * font / 62.0
		arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		arrow.modulate = INK
		arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(arrow)
	l.size_flags_vertical = Control.SIZE_FILL
	row.add_child(l)
	b.pressed.connect(func(): Sfx.play("ui_back" if is_back else "ui_confirm", -3.0))
	b.pressed.connect(on_press)
	_hover_lift(b)
	return holder


## Raise and grow slightly on hover, like cards do.
func _hover_lift(b: Control) -> void:
	b.mouse_entered.connect(func():
		Sfx.play("card_hover", -12.0, 1.0, 60)
		var tw := b.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(b, "position", Vector2(0, -b.size.y * 0.07), 0.14)
		tw.tween_property(b, "scale", Vector2(1.06, 1.06), 0.14)
		b.z_index = 2)
	b.mouse_exited.connect(func():
		var tw := b.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(b, "position", Vector2.ZERO, 0.14)
		tw.tween_property(b, "scale", Vector2.ONE, 0.14)
		b.z_index = 0)


func _dark_panel(sz: Vector2) -> Panel:
	var panel := Panel.new()
	panel.size = sz
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.04, 0.05, 0.82)
	sb.border_color = Color("d9a640")
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(18)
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


# --- settings -----------------------------------------------------------------------

func _load_settings() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return
	var d = JSON.parse_string(FileAccess.open(SETTINGS_PATH, FileAccess.READ).get_as_text())
	if typeof(d) == TYPE_DICTIONARY:
		speed = int(d.get("computer_speed", 1))
		fullscreen = bool(d.get("fullscreen", false))
		volume = clampf(float(d.get("volume", 0.8)), 0.0, 1.0)


func _save_settings() -> void:
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"computer_speed": speed, "fullscreen": fullscreen, "volume": volume}))


func _apply_window_settings() -> void:
	_apply_volume()
	if DisplayServer.get_name() == "headless":
		return
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != want:
		DisplayServer.window_set_mode(want)


func _apply_volume() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(0, volume <= 0.0)

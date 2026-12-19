class_name SurvivalScreen
extends Control
## Survival (single player). Build a 20-card deck by taking 1 of 3 offered cards at a
## time, then beat the Computer match after match. After each win, take one of 3 new
## cards, or spend a Skip (3), Remove (2) or Swap (1). Every 3 wins restores one used
## option, never above those limits. The deck never goes over 30 cards; at 30 with no
## options left, the reward counts as a Skip. One loss ends the run.
##
## Bounty: each win's Asters (by its rank) go into the run's Total Bounty instead of
## being paid at once, and each win raises the multiplier (C/B +0.1, A +0.2, S +0.3).
## When the run ends, the bounty x multiplier is paid, plus cards: every 2 wins a
## Common/Uncommon, every 3 an Uncommon/Rare, every 5 a card pack, every 10 a Rare/Very Rare.
##
## game.gd owns the run's state Dictionary (see new_run) and shows this screen
## between matches with phase "build", "reward" or "over".

signal start_match(deck: Array)
signal finished                       # back to the menu (run over, quit or suspended)

const W := 2660.0
const H := 1470.0
const GOLD := Color("ffd34d")
const START_SIZE := 20
const MAX_DECK := 30
const MAX := {"skip": 3, "remove": 2, "swap": 1}
const OFFER := Vector2(330, 462)
const THUMB := Vector2(116, 162)

var run: Dictionary = {}

var _offers: Array = []               # 3 card Dictionaries
var _offer_views: Array = []
var _mode := "pick"                   # pick, remove, swap_offer, swap_deck, restore, wait
var _swap_pick := -1
var _layer: Control
var _header: Label
var _status: Label
var _msg: Label
var _preview: CardView
var _deck_grid: GridContainer
var _deck_label: Label
var _actions: Dictionary = {}         # skip/remove/swap -> Button
var _cancel: Button
var _tip: Panel
var _tip_label: RichTextLabel

const TIPS := {
	"skip": "[b]Skip[/b]\nGo straight to the next match without taking a card.\nYou can hold up to 3.",
	"remove": "[b]Remove[/b]\nTake one card out of your deck instead of adding one, then start the next match.\nYou can hold up to 2.",
	"swap": "[b]Swap[/b]\nReplace a card in your deck with one of the three offered cards, then start the next match.\nYou can hold up to 1.",
}


## The current profile's suspended run.
static func save_path() -> String:
	return Profile.path("survival_run.json")


## --- suspended runs -------------------------------------------------------------------

static func has_saved() -> bool:
	return FileAccess.file_exists(save_path())


static func load_saved() -> Dictionary:
	if not has_saved():
		return {}
	var d = JSON.parse_string(FileAccess.open(save_path(), FileAccess.READ).get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		return {}
	var run := new_run()
	for k in ["wins", "skip", "remove", "swap", "bounty"]:
		run[k] = int(d.get(k, run[k]))
	run["mult"] = float(d.get("mult", 1.0))
	run["phase"] = String(d.get("phase", "build"))
	run["restore_done"] = bool(d.get("restore_done", false))
	for id in d.get("deck", []):
		var c: Dictionary = DeckStore.card_by_id(int(id))
		if not c.is_empty():
			run["deck"].append(c)
	var offers: Array = []
	for id in d.get("offers", []):
		var c: Dictionary = DeckStore.card_by_id(int(id))
		if not c.is_empty():
			offers.append(c)
	if offers.size() == 3:
		run["offers"] = offers
	# Suspended mid-match: the Computer's deck for that match.
	var opp: Array = []
	for id in d.get("opponent", []):
		var c: Dictionary = DeckStore.card_by_id(int(id))
		if not c.is_empty():
			opp.append(c)
	if run["phase"] == "match":
		if opp.is_empty():
			run["phase"] = "reward" if int(run["wins"]) > 0 else "build"
		else:
			run["opponent"] = opp
	return run


## opponent: the Computer's deck when suspended during a match (the match restarts on return).
static func save_run(run: Dictionary, offers: Array, opponent: Array = []) -> void:
	var f := FileAccess.open(save_path(), FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({
		"wins": run["wins"], "skip": run["skip"], "remove": run["remove"], "swap": run["swap"],
		"phase": run["phase"], "restore_done": run.get("restore_done", false),
		"bounty": int(run.get("bounty", 0)), "mult": float(run.get("mult", 1.0)),
		"deck": (run["deck"] as Array).map(func(c): return int(c["id"])),
		"offers": offers.map(func(c): return int(c["id"])),
		"opponent": opponent.map(func(c): return int(c["id"])),
	}))


static func clear_saved() -> void:
	if has_saved():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path()))


static func new_run() -> Dictionary:
	return {"deck": [], "wins": 0, "skip": MAX["skip"], "remove": MAX["remove"], "swap": MAX["swap"], "phase": "build",
		"bounty": 0, "mult": 1.0}


## Pays out a finished run (once): bounty x multiplier in Asters, plus the win cards
## and packs. Returns {"asters", "cards", "packs"}; also kept in run["claimed"].
static func claim(run: Dictionary) -> Dictionary:
	if run.has("claimed"):
		return run["claimed"]
	var wins: int = int(run.get("wins", 0))
	var got := Rewards.survival_cards(wins)
	got["asters"] = int(round(int(run.get("bounty", 0)) * float(run.get("mult", 1.0))))
	if Profile.has_profile():
		Profile.add_asters(got["asters"])
		Profile.add_cards(got["cards"])
		if got["packs"] > 0:
			Profile.add_packs(got["packs"])
	run["claimed"] = got
	return got


## "x1.4"
static func mult_text(m: float) -> String:
	return "x" + (("%.1f" % m) if absf(m * 10.0 - round(m * 10.0)) < 0.001 else ("%.2f" % m))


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
	var title := _label("Survival", 64, Color("f1dca0"))
	title.position = Vector2(70, 30)
	add_child(title)
	_layer = Control.new()
	_layer.size = Vector2(W, H)
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layer)
	_preview = CardView.new()
	_preview.fit_to(Rect2(1990, 150, 600, 820))
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.lift_on_hover = false
	_preview.visible = false
	add_child(_preview)
	match String(run.get("phase", "build")):
		"over":
			_show_over()
		_:
			_show_offer_screen()


# --- offer screen (build and reward) -----------------------------------------------

func _show_offer_screen() -> void:
	var suspend := _button("Suspend run", Vector2(2040, 40), Vector2(270, 70))
	suspend.tooltip_text = "Save this run and return to it later from Single Player > Survival."
	suspend.pressed.connect(_suspend_run)
	_layer.add_child(suspend)
	var quit := _button("Quit run", Vector2(2330, 40), Vector2(270, 70))
	quit.tooltip_text = "End this run for good."
	quit.pressed.connect(_confirm_quit)
	_layer.add_child(quit)
	_header = _label("", 50, GOLD)
	_header.position = Vector2(0, 110)
	_header.size = Vector2(1960, 70)
	_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layer.add_child(_header)
	_status = _label("", 27, Color("e0d0c0"))
	_status.position = Vector2(0, 175)
	_status.size = Vector2(1960, 44)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layer.add_child(_status)
	_msg = _label("", 30, Color("ffb3a0"))
	_msg.position = Vector2(0, 806)
	_msg.size = Vector2(1960, 44)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layer.add_child(_msg)
	# Skip / Remove / Swap (reward phase only)
	var names := [["skip", "Skip"], ["remove", "Remove"], ["swap", "Swap"]]
	for i in names.size():
		var key: String = names[i][0]
		var b := _button("", Vector2(980 - 490 + i * 340, 712), Vector2(300, 84))
		b.add_theme_font_size_override("font_size", 32)
		b.pressed.connect(func(): _on_action(key))
		b.mouse_entered.connect(func(): _show_tip(key))
		b.mouse_exited.connect(func(): _tip.visible = false)
		_layer.add_child(b)
		_actions[key] = b
	_cancel = _button("Cancel", Vector2(830, 712), Vector2(300, 84))
	_cancel.add_theme_font_size_override("font_size", 32)
	_cancel.pressed.connect(func():
		_mode = "pick"
		_swap_pick = -1
		_update())
	_layer.add_child(_cancel)
	_deck_label = _label("", 32, GOLD)
	_deck_label.position = Vector2(60, 860)
	_layer.add_child(_deck_label)
	var copy := _button("Copy deck code", Vector2(1630, 852), Vector2(320, 56))
	copy.add_theme_font_size_override("font_size", 26)
	copy.tooltip_text = "Copy this deck as a code for the Deck Builder (only if it's legal in standard play)."
	copy.pressed.connect(func(): _msg.text = _copy_code())
	_layer.add_child(copy)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(50, 910)
	scroll.size = Vector2(1900, 520)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_layer.add_child(scroll)
	_deck_grid = GridContainer.new()
	_deck_grid.columns = 15
	_deck_grid.add_theme_constant_override("h_separation", 8)
	_deck_grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(_deck_grid)
	_build_tip()
	_new_offers()
	if run["phase"] == "reward" and int(run["wins"]) > 0 and int(run["wins"]) % 3 == 0 and _restorable() and not run.get("restore_done", false):
		_mode = "restore"
	_update()
	if run["phase"] == "reward" and _mode == "pick" and _deck_full() and _no_options():
		_auto_skip()


func _new_offers() -> void:
	for v in _offer_views:
		v.queue_free()
	_offer_views = []
	if run.has("offers"):
		_offers = run["offers"]
		run.erase("offers")
	else:
		_offers = _roll_offers()
	var x0 := 980.0 - (OFFER.x * 3 + 60 * 2) / 2.0
	for i in 3:
		var v := CardView.new()
		v.setup(_offers[i])
		v.fit_to(Rect2(Vector2(x0 + i * (OFFER.x + 60), 230), OFFER))
		var idx: int = i
		v.clicked.connect(func(_v): _on_offer(idx))
		v.hovered.connect(func(_v): _show_preview(_offers[idx]))
		_layer.add_child(v)
		_offer_views.append(v)


## Three different cards, rarer ones less often (same odds as packs, art preferred).
func _roll_offers() -> Array:
	var by_rarity := {}
	for c in CardDB.cards:
		if not CardDB.has_art(c):
			continue
		if not by_rarity.has(c["rarity"]):
			by_rarity[c["rarity"]] = []
		by_rarity[c["rarity"]].append(c)
	var out: Array = []
	var tries := 0
	while out.size() < 3 and tries < 200:
		tries += 1
		var pool: Array = by_rarity.get(DeckStore._roll_rarity(false), by_rarity.get("Common", CardDB.cards))
		var c: Dictionary = pool.pick_random()
		if not out.has(c):
			out.append(c)
	return out


func _update() -> void:
	var deck: Array = run["deck"]
	var building: bool = run["phase"] == "build"
	if building:
		_header.text = "Build your deck: take a card  (%d / %d)" % [deck.size(), START_SIZE]
	else:
		_header.text = "Win %d!  Take a card, or use an option below." % int(run["wins"])
	_status.text = "Deck %d / %d    ·    Wins %d    ·    Bounty %s (%s)    ·    Skips %d/%d    ·    Removes %d/%d    ·    Swaps %d/%d" % [
		deck.size(), MAX_DECK, int(run["wins"]), Profile.fmt(int(run.get("bounty", 0))), mult_text(float(run.get("mult", 1.0))),
		int(run["skip"]), MAX["skip"], int(run["remove"]), MAX["remove"], int(run["swap"]), MAX["swap"]]
	_msg.text = ""
	for key in _actions:
		var b: Button = _actions[key]
		b.visible = not building and _mode in ["pick", "restore"]
	_cancel.visible = _mode in ["remove", "swap_offer", "swap_deck"]
	if _mode == "restore":
		_msg.text = "3 more wins! Restore one used option (up to its limit)."
		for key in _actions:
			var b: Button = _actions[key]
			b.text = "+1 %s" % key.capitalize()
			b.disabled = int(run[key]) >= MAX[key]
	else:
		for key in _actions:
			var b: Button = _actions[key]
			b.text = "%s (%d)" % [key.capitalize(), int(run[key])]
			b.disabled = int(run[key]) <= 0 or (key == "remove" and deck.size() <= 1)
		match _mode:
			"remove":
				_msg.text = "Click a card in your deck to remove it."
			"swap_offer":
				_msg.text = "Swap: click the offered card you want."
			"swap_deck":
				_msg.text = "Swap: now click the card in your deck it replaces."
			"pick":
				if not building and _deck_full():
					_msg.text = "Your deck is full (30). Skip, Remove or Swap."
	for i in _offer_views.size():
		var v: CardView = _offer_views[i]
		var takeable := _mode == "pick" and not (not building and _deck_full())
		var on := takeable or _mode == "swap_offer" or (_mode == "swap_deck" and i == _swap_pick)
		v.modulate = Color.WHITE if on else Color(0.55, 0.55, 0.55)
		v.set_highlight(Color("6dff8a") if _mode == "swap_deck" and i == _swap_pick else null)
	_refresh_deck()


func _refresh_deck() -> void:
	for ch in _deck_grid.get_children():
		ch.queue_free()
	var deck: Array = run["deck"]
	_deck_label.text = "Your deck  (%d)" % deck.size()
	for i in deck.size():
		var c: Dictionary = deck[i]
		var holder := Control.new()
		holder.custom_minimum_size = THUMB
		holder.mouse_filter = Control.MOUSE_FILTER_PASS
		var v := CardView.new()
		v.setup(c)
		v.fit_to(Rect2(Vector2.ZERO, THUMB))
		v.mouse_filter = Control.MOUSE_FILTER_PASS
		var idx: int = i
		v.hovered.connect(func(_v): _show_preview(c))
		v.clicked.connect(func(_v): _on_deck_card(idx))
		if _mode in ["remove", "swap_deck"]:
			v.set_highlight(Color("ff5a4d"))
		holder.add_child(v)
		_deck_grid.add_child(holder)


func _deck_full() -> bool:
	return (run["deck"] as Array).size() >= MAX_DECK


func _no_options() -> bool:
	return int(run["skip"]) <= 0 and int(run["swap"]) <= 0 and (int(run["remove"]) <= 0)


func _restorable() -> bool:
	for key in MAX:
		if int(run[key]) < MAX[key]:
			return true
	return false


# --- choices -----------------------------------------------------------------------

func _on_offer(i: int) -> void:
	var deck: Array = run["deck"]
	match _mode:
		"pick":
			if run["phase"] == "reward" and _deck_full():
				Sfx.play("ui_error", -4.0)
				return
			Sfx.play("card_select", -3.0)
			deck.append(_offers[i])
			if run["phase"] == "build":
				if deck.size() >= START_SIZE:
					_begin_match()
				else:
					_new_offers()
					_update()
			else:
				_begin_match()
		"swap_offer":
			Sfx.play("card_select", -3.0)
			_swap_pick = i
			_mode = "swap_deck"
			_update()


func _on_deck_card(i: int) -> void:
	var deck: Array = run["deck"]
	match _mode:
		"remove":
			Sfx.play("card_discard", -3.0)
			deck.remove_at(i)
			run["remove"] = int(run["remove"]) - 1
			_begin_match()
		"swap_deck":
			Sfx.play("card_deal", -3.0)
			deck[i] = _offers[_swap_pick]
			run["swap"] = int(run["swap"]) - 1
			_begin_match()


func _on_action(key: String) -> void:
	if _mode == "restore":
		if int(run[key]) < MAX[key]:
			Sfx.play("buff_apply", -4.0)
			run[key] = int(run[key]) + 1
			run["restore_done"] = true
			_mode = "pick"
			_update()
			if _deck_full() and _no_options():
				_auto_skip()
		return
	match key:
		"skip":
			Sfx.play("ui_confirm", -3.0)
			run["skip"] = int(run["skip"]) - 1
			_begin_match()
		"remove":
			Sfx.play("ui_confirm", -3.0)
			_mode = "remove"
			_update()
		"swap":
			Sfx.play("ui_confirm", -3.0)
			_mode = "swap_offer"
			_update()


## Deck is full and nothing is left to spend: the reward counts as a Skip.
func _auto_skip() -> void:
	_mode = "wait"
	_update()
	_msg.text = "Your deck is full and no options are left, so this reward is skipped."
	await get_tree().create_timer(2.2).timeout
	_begin_match()


func _begin_match() -> void:
	_mode = "wait"
	run["phase"] = "match"
	run["restore_done"] = false
	start_match.emit((run["deck"] as Array).duplicate())


func _quit_run() -> void:
	Records.record_survival(int(run["wins"]))
	clear_saved()
	run["phase"] = "over"
	for ch in _layer.get_children():
		ch.queue_free()
	if _tip:
		_tip.visible = false
	_preview.visible = false
	_show_over()


func _suspend_run() -> void:
	if _mode in ["remove", "swap_offer", "swap_deck"]:
		_mode = "pick"
	save_run(run, _offers)
	Sfx.play("ui_confirm", -3.0)
	finished.emit()


## "End this run?" confirmation before quitting for good.
func _confirm_quit() -> void:
	Sfx.play("ui_confirm", -4.0)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.size = Vector2(W, H)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var panel := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.04, 0.05, 0.98)
	sb.border_color = GOLD
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(18)
	panel.add_theme_stylebox_override("panel", sb)
	panel.size = Vector2(1100, 440)
	panel.position = (Vector2(W, H) - panel.size) / 2.0
	dim.add_child(panel)
	var t := _label("End this run for good?", 56, Color("f1dca0"))
	t.size = Vector2(1100, 90)
	t.position = Vector2(0, 40)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(t)
	var wins: int = int(run["wins"])
	var sub := _label("It can't be resumed. Its bounty is paid out and its %d win%s still count toward your longest Survival run.\nTo keep playing later, use Suspend run instead." % [wins, "" if wins == 1 else "s"], 30, Color.WHITE)
	sub.size = Vector2(1020, 120)
	sub.position = Vector2(40, 150)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(sub)
	var end := _button("End run", Vector2(170, 320), Vector2(360, 84))
	end.add_theme_font_size_override("font_size", 34)
	end.add_theme_color_override("font_color", Color("ffb3a0"))
	end.pressed.connect(func():
		Sfx.play("ui_confirm", -3.0)
		dim.queue_free()
		_quit_run())
	panel.add_child(end)
	var keep := _button("Keep playing", Vector2(570, 320), Vector2(360, 84))
	keep.add_theme_font_size_override("font_size", 34)
	keep.pressed.connect(func():
		Sfx.play("ui_back", -3.0)
		dim.queue_free())
	panel.add_child(keep)


# --- run over --------------------------------------------------------------------------

func _show_over() -> void:
	var wins: int = int(run["wins"])
	var paid := claim(run)
	var t := _label("Run over", 110, Color("f1dca0"))
	t.position = Vector2(0, 150)
	t.size = Vector2(W, 150)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layer.add_child(t)
	var best: int = int(Records.data.get("longest_survival", 0))
	var sub := _label("You won %d match%s in a row.  Longest Survival run: %d win%s." % [wins, "" if wins == 1 else "es", best, "" if best == 1 else "s"], 42, Color.WHITE)
	sub.position = Vector2(0, 300)
	sub.size = Vector2(W, 70)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layer.add_child(sub)
	# Bounty payout
	var bounty: int = int(run.get("bounty", 0))
	var line := _label("Total Bounty %s  %s  =" % [Profile.fmt(bounty), mult_text(float(run.get("mult", 1.0)))], 48, Color("e0d0c0"))
	var amt := Aster.amount("%s Asters" % Profile.fmt(int(paid["asters"])), 64, Color("ffe08a"))
	var pay := HBoxContainer.new()
	pay.alignment = BoxContainer.ALIGNMENT_CENTER
	pay.add_theme_constant_override("separation", 24)
	pay.position = Vector2(0, 400)
	pay.size = Vector2(W, 100)
	pay.add_child(line)
	pay.add_child(amt)
	_layer.add_child(pay)
	# Cards and packs
	var cards: Array = paid["cards"]
	var packs: int = int(paid["packs"])
	var what := _label("", 34, Color.WHITE)
	what.position = Vector2(0, 520)
	what.size = Vector2(W, 50)
	what.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layer.add_child(what)
	if cards.is_empty() and packs == 0:
		what.text = "Win 2 or more matches in a run to earn cards as well."
	else:
		var bits: Array = []
		if not cards.is_empty():
			bits.append("%d card%s" % [cards.size(), "" if cards.size() == 1 else "s"])
		if packs > 0:
			bits.append("%d card pack%s (open %s in the Shop)" % [packs, "" if packs == 1 else "s", "it" if packs == 1 else "them"])
		what.text = "Added to your collection: " + " and ".join(bits)
		var sz := Vector2(180, 252) if cards.size() <= 10 else Vector2(130, 182)
		var per_row := mini(cards.size(), 12)
		var gap := 16.0
		var x0 := (W - (sz.x * per_row + gap * (per_row - 1))) / 2.0
		for i in cards.size():
			var v := CardView.new()
			v.setup(cards[i])
			var r := i / 12
			v.fit_to(Rect2(Vector2(x0 + (i % 12) * (sz.x + gap), 590 + r * (sz.y + 12)), sz))
			v.mouse_filter = Control.MOUSE_FILTER_PASS
			var ci: Dictionary = cards[i]
			_layer.add_child(v)
			if ci["rarity"] != "Common":
				v.add_child(Fx.ring("card_rarity_glow", v.size, Fx.rarity_params(ci["rarity"])))
		Sfx.play("rarity_reveal_rare", -4.0)
	var note := _label("", 30, Color("ffb3a0"))
	note.position = Vector2(0, 1390)
	note.size = Vector2(W, 50)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layer.add_child(note)
	var b := _button("Back to menu", Vector2(W / 2.0 - 620, 1260), Vector2(600, 100))
	b.add_theme_font_size_override("font_size", 36)
	b.pressed.connect(func():
		Sfx.play("ui_confirm", -3.0)
		finished.emit())
	_layer.add_child(b)
	var copy := _button("Copy deck code", Vector2(W / 2.0 + 20, 1260), Vector2(600, 100))
	copy.add_theme_font_size_override("font_size", 34)
	copy.pressed.connect(func(): note.text = _copy_code())
	_layer.add_child(copy)


# --- helpers ----------------------------------------------------------------------------

## Copies the run's deck as a standard deck code, if it's legal in standard play.
## Returns the message to show.
func _copy_code() -> String:
	var deck := DeckStore.deck_from_list("Survival run (%d wins)" % int(run["wins"]), run["deck"], false)
	var probs := DeckStore.problems(deck)
	if not probs.is_empty():
		Sfx.play("ui_error", -4.0)
		return "Not legal in standard play: %s" % probs[0]
	DisplayServer.clipboard_set(DeckStore.export_code(deck))
	Sfx.play("ui_confirm", -3.0)
	return "Deck code copied. Paste it into the Deck Builder's Import to play it in standard games."


## Tooltip box in the bottom-right corner for Skip / Remove / Swap.
func _build_tip() -> void:
	_tip = Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.04, 0.05, 0.96)
	sb.border_color = GOLD
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(14)
	_tip.add_theme_stylebox_override("panel", sb)
	_tip.position = Vector2(1990, 1225)
	_tip.size = Vector2(630, 215)
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.visible = false
	add_child(_tip)
	_tip_label = RichTextLabel.new()
	_tip_label.bbcode_enabled = true
	_tip_label.fit_content = true
	_tip_label.scroll_active = false
	_tip_label.position = Vector2(24, 18)
	_tip_label.size = Vector2(582, 214)
	_tip_label.add_theme_font_size_override("normal_font_size", 28)
	_tip_label.add_theme_font_size_override("bold_font_size", 34)
	_tip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.add_child(_tip_label)


func _show_tip(key: String) -> void:
	var text: String = TIPS[key]
	if _mode == "restore":
		text = "[b]+1 %s[/b]\nEvery 3 wins you get back one used option. This one restores a %s (you have %d of %d)." % [key.capitalize(), key.capitalize(), int(run[key]), MAX[key]]
	else:
		text += "  You have %d." % int(run[key])
	_tip_label.text = text
	_tip.visible = true


func _show_preview(c: Dictionary) -> void:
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

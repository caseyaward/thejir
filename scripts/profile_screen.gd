class_name ProfileScreen
extends Control
## Make a profile (name + a Legendary portrait), or switch between / delete profiles.
## first_launch: the very first profile; there's nothing to go back to.

signal closed

const W := 2660.0
const H := 1470.0
const GOLD := Color("ffd34d")
const PORTRAIT := 230.0

var first_launch := false

var _layer: Control
var _name_edit: LineEdit
var _avatar := -1
var _avatar_rings: Dictionary = {}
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
	shade.color = Color(0, 0, 0, 0.6)
	shade.size = Vector2(W, H)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	_layer = Control.new()
	_layer.size = Vector2(W, H)
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layer)
	if first_launch or not Profile.has_profile():
		first_launch = true
		_show_create()
	else:
		_show_list()


func _clear() -> void:
	for ch in _layer.get_children():
		ch.queue_free()
	_avatar_rings = {}


# --- create ------------------------------------------------------------------------

func _show_create() -> void:
	_clear()
	var title := _label("Welcome to Thejir!" if first_launch else "New profile", 96, Color("f1dca0"))
	title.position = Vector2(0, 90)
	title.size = Vector2(W, 130)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layer.add_child(title)
	var sub := _label("Create a profile. It keeps your cards, decks, Asters and records.", 38, Color.WHITE)
	sub.position = Vector2(0, 225)
	sub.size = Vector2(W, 60)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layer.add_child(sub)
	var nl := _label("Your name", 36, GOLD)
	nl.position = Vector2(0, 340)
	nl.size = Vector2(W, 50)
	nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layer.add_child(nl)
	_name_edit = LineEdit.new()
	_name_edit.position = Vector2(W / 2.0 - 400, 400)
	_name_edit.size = Vector2(800, 84)
	_name_edit.max_length = 20
	_name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_edit.add_theme_font_size_override("font_size", 44)
	_name_edit.placeholder_text = "Type a name"
	_name_edit.text_submitted.connect(func(_t): _on_create())
	_layer.add_child(_name_edit)
	var pl := _label("Choose your portrait", 36, GOLD)
	pl.position = Vector2(0, 540)
	pl.size = Vector2(W, 50)
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layer.add_child(pl)
	var ids: Array = Profile.LEGENDARY_IDS
	var gap := 70.0
	var x0 := (W - (PORTRAIT * ids.size() + gap * (ids.size() - 1))) / 2.0
	_avatar = -1
	for i in ids.size():
		var id: int = ids[i]
		var holder := Control.new()
		holder.position = Vector2(x0 + i * (PORTRAIT + gap), 610)
		holder.size = Vector2(PORTRAIT, PORTRAIT + 60)
		holder.mouse_filter = Control.MOUSE_FILTER_STOP
		holder.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		holder.pivot_offset = Vector2(PORTRAIT / 2.0, PORTRAIT / 2.0)
		_layer.add_child(holder)
		var ring := Fx.ring("card_select_glow", Vector2(PORTRAIT, PORTRAIT), {"primary_color": GOLD, "secondary_color": GOLD.darkened(0.5)})
		ring.visible = false
		holder.add_child(ring)
		_avatar_rings[id] = ring
		holder.add_child(Profile.portrait(id, PORTRAIT))
		var nm := _label(str(DeckStore.card_by_id(id).get("name", "")), 28, Color.WHITE)
		nm.position = Vector2(-40, PORTRAIT + 10)
		nm.size = Vector2(PORTRAIT + 80, 44)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		holder.add_child(nm)
		holder.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_pick_avatar(id))
		holder.mouse_entered.connect(func():
			Sfx.play("card_hover", -12.0, 1.0, 60)
			holder.create_tween().tween_property(holder, "scale", Vector2(1.06, 1.06), 0.12))
		holder.mouse_exited.connect(func():
			holder.create_tween().tween_property(holder, "scale", Vector2.ONE, 0.12))
	_pick_avatar(ids.pick_random(), false)
	_msg = _label("", 32, Color("ffb3a0"))
	_msg.position = Vector2(0, 950)
	_msg.size = Vector2(W, 50)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layer.add_child(_msg)
	var create := _button("Create profile", Vector2(W / 2.0 - 300, 1030), Vector2(600, 110))
	create.add_theme_font_size_override("font_size", 44)
	create.pressed.connect(_on_create)
	_layer.add_child(create)
	if not first_launch:
		create.position.x = W / 2.0 + 20
		var cancel := _button("Back", Vector2(W / 2.0 - 620, 1030), Vector2(600, 110))
		cancel.add_theme_font_size_override("font_size", 44)
		cancel.icon = preload("res://assets/menu/arrow_left.png")
		cancel.add_theme_constant_override("icon_max_width", 40)
		cancel.pressed.connect(func():
			Sfx.play("ui_back", -3.0)
			_show_list())
		_layer.add_child(cancel)
	else:
		var note := _label("New profiles start with a Starter Deck and %d Asters. Win games to earn more!" % Profile.STARTING_ASTERS, 30, Color("e0d0c0"))
		note.position = Vector2(0, 1180)
		note.size = Vector2(W, 50)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_layer.add_child(note)
	_name_edit.grab_focus.call_deferred()


func _pick_avatar(id: int, sound := true) -> void:
	if sound:
		Sfx.play("card_select", -5.0)
	_avatar = id
	for k in _avatar_rings:
		(_avatar_rings[k] as CanvasItem).visible = k == id


func _on_create() -> void:
	var nm := _name_edit.text.strip_edges()
	if nm == "":
		Sfx.play("ui_error", -4.0)
		_msg.text = "Type a name first."
		return
	for p in Profile.list:
		if str(p["name"]).to_lower() == nm.to_lower():
			Sfx.play("ui_error", -4.0)
			_msg.text = "There's already a profile called %s." % p["name"]
			return
	Sfx.play("rarity_reveal_rare", -4.0)
	Profile.create(nm, _avatar)
	closed.emit()


# --- switch / delete ---------------------------------------------------------------

func _show_list() -> void:
	_clear()
	var title := _label("Profiles", 96, Color("f1dca0"))
	title.position = Vector2(0, 80)
	title.size = Vector2(W, 130)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layer.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(W / 2.0 - 800, 240)
	scroll.size = Vector2(1600, 860)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_layer.add_child(scroll)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 20)
	col.custom_minimum_size = Vector2(1580, 0)
	scroll.add_child(col)
	for p in Profile.list:
		col.add_child(_profile_row(p))
	_msg = _label("", 32, GOLD)
	_msg.position = Vector2(0, 1110)
	_msg.size = Vector2(W, 50)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layer.add_child(_msg)
	var back := _button("Back", Vector2(W / 2.0 - 620, 1190), Vector2(600, 110))
	back.add_theme_font_size_override("font_size", 44)
	back.icon = preload("res://assets/menu/arrow_left.png")
	back.add_theme_constant_override("icon_max_width", 40)
	back.pressed.connect(func():
		Sfx.play("ui_back", -3.0)
		closed.emit())
	_layer.add_child(back)
	var new_btn := _button("New profile", Vector2(W / 2.0 + 20, 1190), Vector2(600, 110))
	new_btn.add_theme_font_size_override("font_size", 44)
	new_btn.pressed.connect(func():
		Sfx.play("ui_confirm", -3.0)
		_show_create())
	_layer.add_child(new_btn)


func _profile_row(p: Dictionary) -> Control:
	var current: bool = p["id"] == Profile.current_id
	var row := Panel.new()
	row.custom_minimum_size = Vector2(1580, 170)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.05, 0.06, 0.92)
	sb.border_color = GOLD if current else Color("6a5a48")
	sb.set_border_width_all(4 if current else 2)
	sb.set_corner_radius_all(18)
	row.add_theme_stylebox_override("panel", sb)
	var pic := Profile.portrait(int(p["avatar"]), 140)
	pic.position = Vector2(20, 15)
	row.add_child(pic)
	var nm := _label(str(p["name"]), 52, Color.WHITE)
	nm.position = Vector2(190, 22)
	nm.size = Vector2(760, 70)
	row.add_child(nm)
	var info := _profile_info(str(p["id"]))
	var sub := _label(info, 28, Color("e0d0c0"))
	sub.position = Vector2(190, 98)
	sub.size = Vector2(800, 50)
	row.add_child(sub)
	if current:
		var tag := _label("Playing now", 34, GOLD)
		tag.position = Vector2(1060, 50)
		tag.size = Vector2(480, 70)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(tag)
	else:
		var sw := _button("Play as %s" % p["name"], Vector2(1020, 20), Vector2(530, 64))
		sw.clip_text = true
		sw.pressed.connect(func():
			Sfx.play("ui_confirm", -3.0)
			Profile.switch_to(str(p["id"]))
			closed.emit())
		row.add_child(sw)
		var del := _button("Delete", Vector2(1020, 92), Vector2(530, 60))
		del.add_theme_font_size_override("font_size", 26)
		del.add_theme_color_override("font_color", Color("ffb3a0"))
		var armed := [false]
		del.pressed.connect(func():
			if not armed[0]:
				armed[0] = true
				Sfx.play("ui_error", -6.0)
				del.text = "Click again to delete forever"
				_msg.text = "Deleting %s removes its cards, decks, Asters and records. It can't be undone." % p["name"]
				return
			Profile.delete(str(p["id"]))
			Sfx.play("card_burn_dissolve", -4.0)
			_show_list()
			_msg.text = "Deleted %s." % p["name"])
		row.add_child(del)
	return row


## "1,250 Asters · 84 cards" for a profile, read from its save without switching to it.
func _profile_info(id: String) -> String:
	var d = Profile._read_json(Profile.DIR + id + "/profile.json")
	if typeof(d) != TYPE_DICTIONARY:
		return ""
	var cards := 0
	if typeof(d.get("collection")) == TYPE_DICTIONARY:
		for k in d["collection"]:
			cards += int(d["collection"][k])
	var dev := " · Dev Mode" if bool(d.get("dev", false)) else ""
	return "%s Asters  ·  %d cards%s" % [Profile.fmt(int(d.get("asters", 0))), cards, dev]


# --- helpers -----------------------------------------------------------------------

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
	b.add_theme_font_size_override("font_size", 32)
	return b

extends Node
## Player profiles (autoload "Profile", loaded before DeckStore and Records).
## Each profile is like a save file: its own name, Legendary portrait, Asters, owned
## cards, unopened packs, Shop stock, saved decks, Records and suspended Survival run.
##
##   user://profiles.json                  index: {"current": id, "list": [{id, name, avatar}]}
##   user://profiles/<id>/profile.json     name, avatar, asters, packs, collection, shop, dev
##   user://profiles/<id>/decks.json       saved decks (DeckStore)
##   user://profiles/<id>/records.json     Records
##   user://profiles/<id>/survival_run.json  suspended Survival run
##
## Saves from before profiles (user://decks.json etc.) move into the first profile made.

signal changed                          # switched profile (or created the first one)
signal asters_changed(amount: int)

const INDEX_PATH := "user://profiles.json"
const DIR := "user://profiles/"
const LEGACY := ["decks.json", "records.json", "survival_run.json"]
const PORTRAIT_DIR := "res://assets/portraits/"
const LEGENDARY_IDS:= [25, 43, 60, 68, 106, 130]
const STARTING_ASTERS := 100
## Shop prices in Asters. Legendaries aren't sold in the Shop; the price only sets their sell value.
const PRICES := {"Common": 50, "Uncommon": 200, "Rare": 500, "Very Rare": 1000, "Legendary": 2000}
const PACK_PRICE := 100
const SHOP_SIZE := 30
const DEV_COUNT := 99                   # "owned" copies of every card in Dev Mode

var list: Array = []                    # [{id, name, avatar}]
var current_id := ""
var data := {}
var _portraits := {}                    # card id -> cropped portrait texture


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var idx = _read_json(INDEX_PATH)
	if typeof(idx) == TYPE_DICTIONARY:
		for p in idx.get("list", []):
			if typeof(p) == TYPE_DICTIONARY and p.has("id"):
				list.append({"id": str(p["id"]), "name": str(p.get("name", "Player")), "avatar": int(p.get("avatar", LEGENDARY_IDS[0]))})
		var cur := str(idx.get("current", ""))
		if _find(cur) >= 0:
			_load(cur)
		elif not list.is_empty():
			_load(list[0]["id"])


func has_profile() -> bool:
	return current_id != ""


## Path of one of the current profile's save files.
func path(file: String) -> String:
	if current_id == "":
		return "user://" + file          # no profile yet (e.g. automated tests)
	return DIR + current_id + "/" + file


# --- profiles ----------------------------------------------------------------------

## Makes a new profile and switches to it. The first one also takes over any saves
## from before profiles existed. Every new profile gets a starter deck and some Asters.
func create(profile_name: String, avatar: int) -> void:
	var id := "p%d_%d" % [int(Time.get_unix_time_from_system()), randi() % 100000]
	var first := list.is_empty()
	list.append({"id": id, "name": profile_name.strip_edges(), "avatar": avatar})
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR + id))
	current_id = id
	data = _blank(profile_name.strip_edges(), avatar)
	if first:
		_migrate_legacy()
	_save_index()
	save()
	changed.emit()
	_give_starter()


func switch_to(id: String) -> void:
	if _find(id) < 0 or id == current_id:
		return
	_load(id)
	_save_index()
	changed.emit()


## Deletes a profile and everything saved in it. Can't delete the current one.
func delete(id: String) -> void:
	var i := _find(id)
	if i < 0 or id == current_id:
		return
	list.remove_at(i)
	var dir_path := ProjectSettings.globalize_path(DIR + id)
	var d := DirAccess.open(dir_path)
	if d:
		for f in d.get_files():
			d.remove(f)
	DirAccess.remove_absolute(dir_path)
	_save_index()


func rename(id: String, profile_name: String, avatar: int) -> void:
	var i := _find(id)
	if i < 0:
		return
	list[i]["name"] = profile_name.strip_edges()
	list[i]["avatar"] = avatar
	if id == current_id:
		data["name"] = list[i]["name"]
		data["avatar"] = avatar
		save()
	_save_index()


func display_name() -> String:
	return str(data.get("name", "Player 1")) if has_profile() else "Player 1"


func avatar() -> int:
	return int(data.get("avatar", LEGENDARY_IDS[0]))


func dev_mode() -> bool:
	return bool(data.get("dev", false))


func set_dev_mode(on: bool) -> void:
	data["dev"] = on
	save()
	changed.emit()
	asters_changed.emit(asters())


# --- Asters ----------------------------------------------------------------------------

func asters() -> int:
	return int(data.get("asters", 0))


func can_afford(cost: int) -> bool:
	return dev_mode() or asters() >= cost


func add_asters(n: int) -> void:
	data["asters"] = asters() + n
	save()
	asters_changed.emit(asters())


## Takes cost Asters (none in Dev Mode). False if there aren't enough.
func spend(cost: int) -> bool:
	if dev_mode():
		return true
	if asters() < cost:
		return false
	data["asters"] = asters() - cost
	save()
	asters_changed.emit(asters())
	return true


## "1,250" style text for an amount.
static func fmt(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


# --- owned cards -------------------------------------------------------------------

func collection() -> Dictionary:
	return data.get("collection", {})


func owned(id) -> int:
	if dev_mode():
		return DEV_COUNT
	return int(collection().get(str(int(id)), 0))


func really_owned(id) -> int:
	return int(collection().get(str(int(id)), 0))


func add_card(card: Dictionary, n := 1) -> void:
	var k := str(int(card["id"]))
	collection()[k] = int(collection().get(k, 0)) + n
	save()


func add_cards(cards: Array) -> void:
	for c in cards:
		var k := str(int(c["id"]))
		collection()[k] = int(collection().get(k, 0)) + 1
	save()


func remove_card(card: Dictionary) -> bool:
	var k := str(int(card["id"]))
	var n := int(collection().get(k, 0))
	if n <= 0:
		return false
	if n == 1:
		collection().erase(k)
	else:
		collection()[k] = n - 1
	save()
	return true


func total_owned() -> int:
	var n := 0
	for k in collection():
		n += int(collection()[k])
	return n


static func price(card: Dictionary) -> int:
	return int(PRICES.get(card.get("rarity", "Common"), 50))


static func sell_price(card: Dictionary) -> int:
	return price(card) / 4


# --- unopened packs (Survival rewards) -------------------------------------------

func packs() -> int:
	return int(data.get("packs", 0))


func add_packs(n: int) -> void:
	data["packs"] = packs() + n
	save()


func use_pack() -> bool:
	if packs() <= 0:
		return false
	data["packs"] = packs() - 1
	save()
	return true


# --- Shop stock --------------------------------------------------------------------

## The Shop's 30 cards: [{"id": int, "sold": bool}]. Rolled if there's none yet.
func shop_stock() -> Array:
	if (data.get("shop", []) as Array).is_empty():
		rotate_shop()
	return data["shop"]


## New Shop stock: 30 random cards (no Legendaries), commoner cards more often.
## Called whenever a single player game starts.
func rotate_shop() -> void:
	if not has_profile():
		return
	var weights := {"Common": 10, "Uncommon": 7, "Rare": 4, "Very Rare": 2}
	var pool: Array = []
	for c in CardDB.cards:
		if weights.has(c["rarity"]) and CardDB.has_art(c):
			for _i in weights[c["rarity"]]:
				pool.append(c)
	if pool.is_empty():
		for c in CardDB.cards:
			if c["rarity"] != "Legendary":
				pool.append(c)
	var picked := {}
	var out: Array = []
	var guard := 0
	while out.size() < SHOP_SIZE and guard < 5000:
		guard += 1
		var c: Dictionary = pool.pick_random()
		if picked.has(c["id"]):
			continue
		picked[c["id"]] = true
		out.append({"id": int(c["id"]), "sold": false})
	var order := {"Common": 0, "Uncommon": 1, "Rare": 2, "Very Rare": 3}
	out.sort_custom(func(a, b):
		var ca := _card(a["id"])
		var cb := _card(b["id"])
		if order[ca["rarity"]] != order[cb["rarity"]]:
			return order[ca["rarity"]] < order[cb["rarity"]]
		return str(ca["name"]) < str(cb["name"]))
	data["shop"] = out
	save()


func mark_sold(index: int) -> void:
	var stock := shop_stock()
	if index >= 0 and index < stock.size():
		stock[index]["sold"] = true
		save()


# --- portraits ---------------------------------------------------------------------

## A square portrait of a card's creature (profile pictures and Single Duel tiles).
## Uses assets/portraits/<art>.png, cropped from the PSD's own art layers. Cards without
## one fall back to the round window of the finished card art, zoomed in.
func portrait_texture(card_id: int) -> Texture2D:
	if _portraits.has(card_id):
		return _portraits[card_id]
	var clean := _clean_portrait(str(_card(card_id).get("art", "")))
	if clean != null:
		_portraits[card_id] = clean
		return clean
	var art := CardDB.get_art(_card(card_id))
	if art == null:
		return null
	var img := art.get_image()
	if img == null:
		return null
	if img.is_compressed():
		img.decompress()
	# The art's round portrait window, scaled to whatever size this art file is.
	var sx := img.get_width() / 750.0
	var sy := img.get_height() / 1050.0
	var crop := img.get_region(Rect2i(int(195 * sx), int(187 * sy), int(360 * sx), int(360 * sy)))
	var tex := ImageTexture.create_from_image(crop)
	_portraits[card_id] = tex
	return tex


## assets/portraits/<key>.png with mipmaps (it's shown much smaller than its 512 px), or null.
func _clean_portrait(key: String) -> Texture2D:
	if key == "":
		return null
	var p := PORTRAIT_DIR + key + ".png"
	var img: Image = null
	if ResourceLoader.exists(p):
		img = (load(p) as Texture2D).get_image()
	elif FileAccess.file_exists(p):
		# Not imported yet (PNG just dropped in): load it directly.
		img = Image.load_from_file(ProjectSettings.globalize_path(p))
	if img == null:
		return null
	if img.is_compressed():
		img.decompress()
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## A circular portrait control with a gold ring.
func portrait(card_id: int, diameter: float) -> Control:
	var holder := Control.new()
	holder.size = Vector2(diameter, diameter)
	holder.custom_minimum_size = holder.size
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tr := TextureRect.new()
	tr.texture = portrait_texture(card_id)
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.size = holder.size
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/circle_mask.gdshader")
	tr.material = m
	holder.add_child(tr)
	var ring := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = Color("e8b84a")
	sb.set_border_width_all(maxi(3, int(diameter * 0.035)))
	sb.set_corner_radius_all(int(diameter))
	sb.anti_aliasing_size = 1.5
	ring.add_theme_stylebox_override("panel", sb)
	ring.size = holder.size
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(ring)
	return holder


# --- saving ------------------------------------------------------------------------

func save() -> void:
	if current_id == "":
		return
	var f := FileAccess.open(path("profile.json"), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))


func _blank(profile_name: String, avatar_id: int) -> Dictionary:
	return {"name": profile_name, "avatar": avatar_id, "asters": STARTING_ASTERS, "packs": 0,
		"collection": {}, "shop": [], "dev": false}


func _load(id: String) -> void:
	current_id = id
	var i := _find(id)
	data = _blank(list[i]["name"], list[i]["avatar"])
	var d = _read_json(path("profile.json"))
	if typeof(d) == TYPE_DICTIONARY:
		for k in data:
			if d.has(k):
				data[k] = d[k]
		var col := {}
		if typeof(d.get("collection")) == TYPE_DICTIONARY:
			for k in d["collection"]:
				if int(d["collection"][k]) > 0:
					col[str(int(k))] = int(d["collection"][k])
		data["collection"] = col
		var stock: Array = []
		for s in d.get("shop", []):
			if typeof(s) == TYPE_DICTIONARY and not _card(int(s.get("id", -1))).is_empty():
				stock.append({"id": int(s["id"]), "sold": bool(s.get("sold", false))})
		data["shop"] = stock
	data["asters"] = int(data["asters"])
	data["packs"] = int(data["packs"])
	data["name"] = list[i]["name"]
	data["avatar"] = int(list[i]["avatar"])


func _save_index() -> void:
	var f := FileAccess.open(INDEX_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"current": current_id, "list": list}, "  "))


func _find(id: String) -> int:
	for i in list.size():
		if list[i]["id"] == id:
			return i
	return -1


## Moves saves from before profiles into the current profile: decks, records and a
## suspended Survival run, and every opened-pack collection merged into owned cards.
## Returns true if there was anything to move.
func _migrate_legacy() -> bool:
	var found := false
	for f in LEGACY:
		var old: String = "user://" + f
		if FileAccess.file_exists(old):
			found = true
			DirAccess.copy_absolute(ProjectSettings.globalize_path(old), ProjectSettings.globalize_path(path(f)))
			DirAccess.rename_absolute(ProjectSettings.globalize_path(old), ProjectSettings.globalize_path(old + ".old"))
	var cols = _read_json("user://collections.json")
	if typeof(cols) == TYPE_ARRAY:
		found = true
		for c in cols:
			if typeof(c) == TYPE_DICTIONARY and typeof(c.get("cards")) == TYPE_DICTIONARY:
				for k in c["cards"]:
					var key := str(int(k))
					collection()[key] = int(collection().get(key, 0)) + int(c["cards"][k])
		DirAccess.rename_absolute(ProjectSettings.globalize_path("user://collections.json"), ProjectSettings.globalize_path("user://collections.json.old"))
	return found


## A random legal 20-card deck of Commons and Uncommons: added to owned cards and saved
## as "Starter Deck", so a new profile can play Single Game right away.
func _give_starter() -> void:
	var pool: Array = []
	for c in CardDB.cards:
		if c["rarity"] in ["Common", "Uncommon"] and CardDB.has_art(c):
			pool.append(c)
	if pool.size() < 12:
		pool = CardDB.cards.filter(func(c): return c["rarity"] in ["Common", "Uncommon"])
	var deck := {"name": "Starter Deck", "cards": {}, "draft": false}
	DeckStore._fill(deck, pool, DeckStore.RANDOM_SIZE)
	for k in deck["cards"]:
		collection()[k] = int(collection().get(k, 0)) + int(deck["cards"][k])
	save()
	if DeckStore.get_deck("Starter Deck").is_empty():
		DeckStore.save_deck(deck)


static func _card(id: int) -> Dictionary:
	for c in CardDB.cards:
		if int(c["id"]) == id:
			return c
	return {}


static func _read_json(p: String):
	if not FileAccess.file_exists(p):
		return null
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return null
	return JSON.parse_string(f.get_as_text())

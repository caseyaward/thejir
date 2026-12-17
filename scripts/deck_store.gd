extends Node
## Saved decks, deck codes, deck rules and random deck generation.
## Autoloaded as "DeckStore". Decks are saved to user://decks.json
## (on Windows: %APPDATA%/Godot/app_userdata/Thejir/decks.json).
##
## A deck is a Dictionary: { "name": String, "cards": { "<card id>": count } }

const SAVE_PATH := "user://decks.json"
const CODE_PREFIX := "THJ1"
const MIN_SIZE := 20
const MAX_SIZE := 30
const RANDOM_SIZE := 20

## Types offered for "Random <Type> deck". Goblinoid is a Humanoid subtype.
const DECK_TYPES := ["Aberration", "Beast", "Celestial", "Construct", "Dragon", "Elemental",
	"Fey", "Fiend", "Giant", "Goblinoid", "Humanoid", "Monstrosity", "Ooze", "Plant", "Undead"]

const COLLECTION_PATH := "user://collections.json"
const COLLECTION_PREFIX := "THC1"

var decks: Array = []   # Array of deck Dictionaries, in save order
## Card collections from opened packs: { "name": String, "cards": { "<card id>": count } }.
## A deck with "collection" set may only use cards from that collection.
var collections: Array = []


func _ready() -> void:
	load_decks()
	load_collections()


# --- saving -------------------------------------------------------------------

func load_decks() -> void:
	decks = []
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) == TYPE_ARRAY:
		for d in parsed:
			if typeof(d) == TYPE_DICTIONARY and d.has("name") and d.has("cards"):
				decks.append({"name": str(d["name"]), "cards": _clean_counts(d["cards"]),
					"collection": str(d.get("collection", "")), "draft": bool(d.get("draft", false))})


func save_all() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		push_error("Could not write " + SAVE_PATH)
		return
	f.store_string(JSON.stringify(decks, "  "))


func names() -> Array:
	var out: Array = []
	for d in decks:
		out.append(d["name"])
	return out


func get_deck(deck_name: String) -> Dictionary:
	for d in decks:
		if d["name"] == deck_name:
			return d
	return {}


## Saves (or replaces) a deck by name.
func save_deck(deck: Dictionary) -> void:
	var copy := {"name": deck["name"].strip_edges(), "cards": _clean_counts(deck["cards"]),
		"collection": str(deck.get("collection", "")), "draft": bool(deck.get("draft", false))}
	for i in decks.size():
		if decks[i]["name"] == copy["name"]:
			decks[i] = copy
			save_all()
			return
	decks.append(copy)
	save_all()


func delete_deck(deck_name: String) -> void:
	for i in decks.size():
		if decks[i]["name"] == deck_name:
			decks.remove_at(i)
			save_all()
			return


# --- rules --------------------------------------------------------------------

func size_of(deck: Dictionary) -> int:
	var n := 0
	for k in deck["cards"]:
		n += int(deck["cards"][k])
	return n


## Most copies of this card a deck may hold, given what's already in it.
func limit_for(card: Dictionary) -> int:
	return CardDB.RARITY_LIMITS.get(card["rarity"], 1)


func legendary_count(deck: Dictionary) -> int:
	var n := 0
	for k in deck["cards"]:
		var c := card_by_id(int(k))
		if c and c["rarity"] == "Legendary":
			n += int(deck["cards"][k])
	return n


## Returns a list of problems. Empty list = legal deck.
func problems(deck: Dictionary) -> Array:
	var out: Array = []
	var n := size_of(deck)
	if n < MIN_SIZE:
		out.append("Needs at least %d cards (has %d)." % [MIN_SIZE, n])
	if n > MAX_SIZE:
		out.append("At most %d cards (has %d)." % [MAX_SIZE, n])
	for k in deck["cards"]:
		var c := card_by_id(int(k))
		if c.is_empty():
			out.append("Unknown card id %s." % k)
			continue
		if int(deck["cards"][k]) > limit_for(c) and not deck.get("draft", false):
			out.append("%s: max %d copies (%s)." % [c["name"], limit_for(c), c["rarity"]])
	if legendary_count(deck) > 1 and not deck.get("draft", false):
		out.append("Only 1 Legendary card per deck.")
	var col_name := str(deck.get("collection", ""))
	if col_name != "":
		var col := get_collection(col_name)
		if col.is_empty():
			out.append("Its collection \"%s\" no longer exists." % col_name)
		else:
			for k in deck["cards"]:
				if int(deck["cards"][k]) > int(col["cards"].get(k, 0)):
					var c := card_by_id(int(k))
					out.append("Collection \"%s\" only has %d %s." % [col_name, int(col["cards"].get(k, 0)), c.get("name", "?")])
	return out


func can_add(deck: Dictionary, card: Dictionary) -> String:
	if deck.get("draft", false):
		return "This is a drafted deck: you can remove cards, but not add new ones."
	var key := str(card["id"])
	var have := int(deck["cards"].get(key, 0))
	if have >= limit_for(card):
		return "%s is %s: max %d copies." % [card["name"], card["rarity"], limit_for(card)]
	if card["rarity"] == "Legendary" and legendary_count(deck) >= 1:
		return "Only 1 Legendary card per deck."
	if size_of(deck) >= MAX_SIZE:
		return "Decks hold at most %d cards." % MAX_SIZE
	var col_name := str(deck.get("collection", ""))
	if col_name != "":
		var owned := int(get_collection(col_name).get("cards", {}).get(key, 0))
		if have >= owned:
			return "Your collection \"%s\" has %d %s." % [col_name, owned, card["name"]]
	return ""


## Turns a list of card Dictionaries into a saveable deck.
func deck_from_list(deck_name: String, cards: Array, draft := false) -> Dictionary:
	var d := {"name": deck_name, "cards": {}, "collection": "", "draft": draft}
	for c in cards:
		var k := str(int(c["id"]))
		d["cards"][k] = int(d["cards"].get(k, 0)) + 1
	return d


## Expands a saved deck into a shuffled list of card data, ready to play.
func to_card_list(deck: Dictionary) -> Array:
	var out: Array = []
	for k in deck["cards"]:
		var c := card_by_id(int(k))
		if c.is_empty():
			continue
		for _i in int(deck["cards"][k]):
			out.append(c)
	out.shuffle()
	return out


func card_by_id(id: int) -> Dictionary:
	for c in CardDB.cards:
		if int(c["id"]) == id:
			return c
	return {}


# --- deck codes ---------------------------------------------------------------

## Deck code: THJ1.<base64 of "name|id*count,id*count,...">
func export_code(deck: Dictionary, prefix: String = CODE_PREFIX) -> String:
	var parts: Array = []
	var ids: Array = deck["cards"].keys()
	ids.sort_custom(func(a, b): return int(a) < int(b))
	for k in ids:
		var n := int(deck["cards"][k])
		parts.append(str(k) if n == 1 else "%s*%d" % [k, n])
	var body := "%s|%s" % [str(deck["name"]).replace("|", "/"), ",".join(parts)]
	return prefix + "." + Marshalls.utf8_to_base64(body)


## Returns a deck Dictionary, or {"error": "..."} if the code can't be read.
func import_code(code: String, prefix: String = CODE_PREFIX) -> Dictionary:
	code = code.strip_edges().replace(" ", "").replace("\n", "")
	var what := "deck" if prefix == CODE_PREFIX else "collection"
	if not code.begins_with(prefix + "."):
		return {"error": "That isn't a Thejir %s code (it should start with %s.)." % [what, prefix]}
	var body := Marshalls.base64_to_utf8(code.substr(prefix.length() + 1))
	var bar := body.find("|")
	if bar < 0:
		return {"error": "The deck code is damaged."}
	var deck := {"name": body.substr(0, bar).strip_edges(), "cards": {}}
	if deck["name"] == "":
		deck["name"] = "Imported %s" % what
	for part in body.substr(bar + 1).split(",", false):
		var bits := part.split("*")
		if not bits[0].is_valid_int():
			return {"error": "The deck code is damaged."}
		var id := int(bits[0])
		var n := int(bits[1]) if bits.size() > 1 and bits[1].is_valid_int() else 1
		if card_by_id(id).is_empty():
			return {"error": "The code has a card this version doesn't know (id %d)." % id}
		deck["cards"][str(id)] = int(deck["cards"].get(str(id), 0)) + n
	return deck


# --- collections and packs -----------------------------------------------------

func load_collections() -> void:
	collections = []
	if not FileAccess.file_exists(COLLECTION_PATH):
		return
	var parsed = JSON.parse_string(FileAccess.open(COLLECTION_PATH, FileAccess.READ).get_as_text())
	if typeof(parsed) == TYPE_ARRAY:
		for d in parsed:
			if typeof(d) == TYPE_DICTIONARY and d.has("name") and d.has("cards"):
				collections.append({"name": str(d["name"]), "cards": _clean_counts(d["cards"])})


func save_collections() -> void:
	var f := FileAccess.open(COLLECTION_PATH, FileAccess.WRITE)
	if f == null:
		push_error("Could not write " + COLLECTION_PATH)
		return
	f.store_string(JSON.stringify(collections, "  "))


func collection_names() -> Array:
	return collections.map(func(c): return c["name"])


func get_collection(col_name: String) -> Dictionary:
	for c in collections:
		if c["name"] == col_name:
			return c
	return {}


## Adds cards (Array of card Dictionaries) to a collection, creating it if needed.
func add_to_collection(col_name: String, cards: Array) -> void:
	var col := get_collection(col_name)
	if col.is_empty():
		col = {"name": col_name, "cards": {}}
		collections.append(col)
	for c in cards:
		var k := str(int(c["id"]))
		col["cards"][k] = int(col["cards"].get(k, 0)) + 1
	save_collections()


## Saves (or replaces) a whole collection, e.g. one imported from a code.
func save_collection(col: Dictionary) -> void:
	var copy := {"name": str(col["name"]).strip_edges(), "cards": _clean_counts(col["cards"])}
	for i in collections.size():
		if collections[i]["name"] == copy["name"]:
			collections[i] = copy
			save_collections()
			return
	collections.append(copy)
	save_collections()


func delete_collection(col_name: String) -> void:
	for i in collections.size():
		if collections[i]["name"] == col_name:
			collections.remove_at(i)
			save_collections()
			return


func export_collection_code(col: Dictionary) -> String:
	return export_code(col, COLLECTION_PREFIX)


func import_collection_code(code: String) -> Dictionary:
	return import_code(code, COLLECTION_PREFIX)


## Booster pack odds. Each pack has 6 cards: one is guaranteed Uncommon or
## better, the other 5 roll on these odds (the rest are Common).
const PACK_SIZE := 6
const PACK_ODDS := [["Legendary", 0.01], ["Very Rare", 0.05], ["Rare", 0.08], ["Uncommon", 0.20]]


func _roll_rarity(guaranteed: bool) -> String:
	var total := 0.0
	for o in PACK_ODDS:
		total += o[1]
	# The guaranteed slot uses the same odds, scaled so it is always Uncommon+.
	var r := randf() * (total if guaranteed else 1.0)
	for o in PACK_ODDS:
		if r < o[1]:
			return o[0]
		r -= o[1]
	return "Common"


## Opens one booster: an Array of 6 card Dictionaries, rarest last.
func open_pack() -> Array:
	var by_rarity := {}
	for c in CardDB.cards:
		if not by_rarity.has(c["rarity"]):
			by_rarity[c["rarity"]] = []
		by_rarity[c["rarity"]].append(c)
	var out: Array = []
	for i in PACK_SIZE:
		var rar := _roll_rarity(i == PACK_SIZE - 1)
		out.append((by_rarity.get(rar, CardDB.cards) as Array).pick_random())
	var order := {"Common": 0, "Uncommon": 1, "Rare": 2, "Very Rare": 3, "Legendary": 4}
	out.sort_custom(func(a, b): return order.get(a["rarity"], 0) < order.get(b["rarity"], 0))
	return out


# --- random decks -------------------------------------------------------------

## Random legal deck. creature_type "" = any type.
## Type decks use as many cards of that type as the rarity limits allow,
## topped up with other random cards if the type is too small to fill a deck.
func random_deck(creature_type: String = "", size: int = RANDOM_SIZE, prefer_art: bool = false, collection: String = "") -> Dictionary:
	var deck := {"name": ("Random %s" % creature_type) if creature_type != "" else "Random deck", "cards": {}, "collection": collection}
	var owned: Dictionary = get_collection(collection).get("cards", {}) if collection != "" else {}
	var on_type: Array = []
	var others: Array = []
	for c in CardDB.cards:
		if prefer_art and not CardDB.has_art(c):
			continue
		if collection != "" and int(owned.get(str(c["id"]), 0)) <= 0:
			continue
		if creature_type == "" or str(c["type"]).to_lower().contains(creature_type.to_lower()):
			on_type.append(c)
		else:
			others.append(c)
	_fill(deck, on_type, size)
	if size_of(deck) < size:
		_fill(deck, others, size)
	return deck


func _fill(deck: Dictionary, pool: Array, size: int) -> void:
	var guard := 0
	while size_of(deck) < size and guard < 4000 and not pool.is_empty():
		guard += 1
		var c: Dictionary = pool.pick_random()
		if can_add(deck, c) == "":
			var key := str(c["id"])
			deck["cards"][key] = int(deck["cards"].get(key, 0)) + 1


func _clean_counts(raw) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for k in raw:
		var n := int(raw[k])
		if n > 0:
			out[str(int(k))] = n
	return out

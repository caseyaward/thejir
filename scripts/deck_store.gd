extends Node
## Saved decks, deck codes, deck rules and random deck generation.
## Autoloaded as "DeckStore". Decks are saved in the current profile's folder
## (user://profiles/<id>/decks.json; on Windows %APPDATA%/Godot/app_userdata/Thejir/).
##
## A deck is a Dictionary: { "name": String, "cards": { "<card id>": count } }

const CODE_PREFIX := "THJ1"
const MIN_SIZE := 20
const MAX_SIZE := 30
const RANDOM_SIZE := 20

## Types offered for "Random <Type> deck". Goblinoid is a Humanoid subtype.
const DECK_TYPES := ["Aberration", "Beast", "Celestial", "Construct", "Dragon", "Elemental",
	"Fey", "Fiend", "Giant", "Goblinoid", "Humanoid", "Monstrosity", "Ooze", "Plant", "Undead"]

var decks: Array = []   # Array of deck Dictionaries, in save order


func _ready() -> void:
	load_decks()
	Profile.changed.connect(load_decks)


func save_path() -> String:
	return Profile.path("decks.json")


# --- saving -------------------------------------------------------------------

func load_decks() -> void:
	decks = []
	if not FileAccess.file_exists(save_path()):
		return
	var f := FileAccess.open(save_path(), FileAccess.READ)
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) == TYPE_ARRAY:
		for d in parsed:
			if typeof(d) == TYPE_DICTIONARY and d.has("name") and d.has("cards"):
				decks.append({"name": str(d["name"]), "cards": _clean_counts(d["cards"]),
					"draft": bool(d.get("draft", false))})


func save_all() -> void:
	var f := FileAccess.open(save_path(), FileAccess.WRITE)
	if f == null:
		push_error("Could not write " + save_path())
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
		"draft": bool(deck.get("draft", false))}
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
	return out


## Cards the deck uses more copies of than the current profile owns. Empty = all owned
## (always, in Dev Mode). Single Game needs this as well as a legal deck.
func ownership_problems(deck: Dictionary) -> Array:
	var out: Array = []
	for k in deck["cards"]:
		var have := Profile.owned(int(k))
		if int(deck["cards"][k]) > have:
			var c := card_by_id(int(k))
			out.append("You own %d %s (the deck uses %d)." % [have, c.get("name", "?"), int(deck["cards"][k])])
	return out


## Saved decks that are legal and use only owned cards: the decks Single Game allows.
func playable_names() -> Array:
	var out: Array = []
	for d in decks:
		if problems(d).is_empty() and ownership_problems(d).is_empty():
			out.append(d["name"])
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
	return ""


## Turns a list of card Dictionaries into a saveable deck.
func deck_from_list(deck_name: String, cards: Array, draft := false) -> Dictionary:
	var d := {"name": deck_name, "cards": {}, "draft": draft}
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
	var what := "deck"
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


# --- packs ---------------------------------------------------------------------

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
## owned_only: use only cards the current profile owns, up to the copies owned.
func random_deck(creature_type: String = "", size: int = RANDOM_SIZE, prefer_art: bool = false, owned_only: bool = false) -> Dictionary:
	var deck := {"name": ("Random %s" % creature_type) if creature_type != "" else "Random deck", "cards": {}, "owned_only": owned_only}
	var on_type: Array = []
	var others: Array = []
	for c in CardDB.cards:
		if prefer_art and not CardDB.has_art(c):
			continue
		if owned_only and Profile.owned(c["id"]) <= 0:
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
		if can_add(deck, c) == "" and (not deck.get("owned_only", false) or int(deck["cards"].get(str(c["id"]), 0)) < Profile.owned(c["id"])):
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

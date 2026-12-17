class_name Rules
extends RefCounted
## Parses card effect text ("Empower / Self / 1d6") and answers rules questions
## (adjacency, Across, targets). The game (game.gd) uses this to resolve effects.

const KEYWORDS := ["Slay", "Conquer", "Summon", "Support", "Advance", "Empower",
	"Protect", "Restore", "Revive", "Weaken"]
## Spelling slips in the catalog that should still work.
const ALIASES := {"waken": "weaken", "aross": "across"}


## Turns one line of effect text into a dictionary of its parts.
static func parse(text: String) -> Dictionary:
	var e := {
		"raw": text, "kw": "", "num": -1, "dice": [], "x": "",
		"ally": false, "self": false, "across": false, "inferior": false,
		"curse": false, "boss": false, "restriction": false, "types": [],
	}
	var clean := text.replace("(", " ").replace(")", " ").replace("/", " ")
	var words: Array = []
	for w in clean.split(" ", false):
		words.append(w.strip_edges())
	if words.is_empty():
		return e
	var kw: String = ALIASES.get(words[0].to_lower(), words[0].to_lower())
	e["kw"] = kw.capitalize()
	var dice_re := RegEx.new()
	dice_re.compile("^(\\d+)d(\\d+)$")
	var i := 1
	while i < words.size():
		var w: String = words[i]
		var lw: String = ALIASES.get(w.to_lower(), w.to_lower())
		var m := dice_re.search(lw)
		if m:
			e["dice"] = [int(m.get_string(1)), int(m.get_string(2))]
		elif lw.is_valid_int():
			e["num"] = int(lw)
		elif lw == "x" and i + 1 < words.size():
			var nxt: String = words[i + 1]
			if nxt.is_valid_int():
				e["num"] = int(nxt)
			else:
				e["x"] = nxt.to_lower()
			i += 1
		elif lw.begins_with("x") and lw.substr(1).is_valid_int():
			e["num"] = int(lw.substr(1))
		elif lw in ["ally", "self", "across", "inferior", "curse", "boss", "restriction"]:
			e[lw] = true
		else:
			for t in CardDB.CREATURE_TYPES:
				if t.to_lower() == lw:
					e["types"].append(t)
		i += 1
	return e


static func parse_all(card_data: Dictionary) -> Array:
	var out: Array = []
	for line in card_data.get("effects", []):
		var e := parse(str(line))
		if e["kw"] != "":
			out.append(e)
	return out


static func has_restriction(card_data: Dictionary) -> bool:
	for e in parse_all(card_data):
		if e["restriction"]:
			return true
	return false


## Orthogonal neighbours of a slot on a 3x3 grid (no diagonals).
static func adjacent(slot: int) -> Array:
	var r := slot / 3
	var c := slot % 3
	var out: Array = []
	if r > 0: out.append(slot - 3)
	if r < 2: out.append(slot + 3)
	if c > 0: out.append(slot - 1)
	if c < 2: out.append(slot + 1)
	return out


## "Three spaces forward": the same position on the opponent's grid.
static func across(slot: int) -> int:
	return slot


static func roll(dice: Array) -> int:
	var total := 0
	for _i in dice[0]:
		total += randi_range(1, dice[1])
	return total


static func effect_names(e: Dictionary) -> String:
	return e["raw"]

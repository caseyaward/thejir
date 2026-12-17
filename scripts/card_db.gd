extends Node
## Loads the card catalog (data/cards.json) and finds the art for each card.
## Autoloaded as "CardDB".

const DATA_PATH := "res://data/cards.json"
const ART_DIR := "res://assets/cards/"

## Max copies of a single card in a deck, by rarity (from the rules).
const RARITY_LIMITS := {
	"Common": 4, "Uncommon": 3, "Rare": 2, "Very Rare": 1, "Legendary": 1,
}

const CREATURE_TYPES := [
	"Aberration", "Beast", "Celestial", "Construct", "Dragon", "Elemental", "Fey",
	"Fiend", "Giant", "Humanoid", "Goblinoid", "Monstrosity", "Ooze", "Plant", "Undead",
]

var cards: Array = []            # Array of Dictionaries
var by_name: Dictionary = {}
var _art_cache: Dictionary = {}
var _art_files: Dictionary = {}   # normalised name -> file name in ART_DIR


func _ready() -> void:
	var f := FileAccess.open(DATA_PATH, FileAccess.READ)
	if f == null:
		push_error("Could not open " + DATA_PATH)
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("cards.json is not valid JSON")
		return
	for c in parsed["cards"]:
		c["id"] = int(c["id"])
		c["power"] = int(c["power"])
		c["reinforcement"] = int(c["reinforcement"])
		c["printed_power"] = int(c.get("printed_power", c["power"]))
		cards.append(c)
		by_name[c["name"]] = c
	_scan_art_dir()


## Lists the PNGs in assets/cards so art can be found by the card's file key
## ("dire_wolf") or by its original Drive file name ("Dire Wolf.png").
func _scan_art_dir() -> void:
	var dir := DirAccess.open(ART_DIR)
	if dir == null:
		return
	for f in dir.get_files():
		var file: String = f.trim_suffix(".import").trim_suffix(".remap")
		if file.get_extension().to_lower() != "png":
			continue
		_art_files[_norm(file.get_basename())] = file


static func _norm(s: String) -> String:
	var out := ""
	for ch in s.to_lower():
		if ch >= "a" and ch <= "z" or ch >= "0" and ch <= "9":
			out += ch
	return out


## Returns the card art texture, or null if the PNG isn't in assets/cards yet.
func get_art(card: Dictionary) -> Texture2D:
	var key: String = card.get("art", "")
	if _art_cache.has(key):
		return _art_cache[key]
	var tex: Texture2D = null
	var file: String = _art_files.get(_norm(key), _art_files.get(_norm(card.get("name", "")), key + ".png"))
	if card.get("name", "") == "Gelatinous Cube" and _art_files.has("gelatinousooze"):
		file = _art_files["gelatinousooze"]
	var path := ART_DIR + file
	if ResourceLoader.exists(path):
		tex = load(path)
	else:
		# Not imported yet (e.g. PNG dropped in while the game runs): load it directly.
		var abs_path := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_path):
			var img := Image.load_from_file(abs_path)
			if img:
				tex = ImageTexture.create_from_image(img)
	_art_cache[key] = tex
	return tex


func has_art(card: Dictionary) -> bool:
	return get_art(card) != null


## Builds a random legal deck: respects rarity copy limits and only one Legendary.
## Cards that have art are preferred so the table looks right.
func build_random_deck(size: int = 20, prefer_art: bool = true) -> Array:
	var pool: Array = []
	for c in cards:
		if not prefer_art or has_art(c):
			pool.append(c)
	if pool.size() < 8:
		pool = cards.duplicate()
	var deck: Array = []
	var counts := {}
	var legendary_used := false
	var guard := 0
	while deck.size() < size and guard < 5000:
		guard += 1
		var c: Dictionary = pool.pick_random()
		var n: int = counts.get(c["name"], 0)
		if n >= RARITY_LIMITS.get(c["rarity"], 1):
			continue
		if c["rarity"] == "Legendary":
			if legendary_used:
				continue
			legendary_used = true
		counts[c["name"]] = n + 1
		deck.append(c)
	deck.shuffle()
	return deck

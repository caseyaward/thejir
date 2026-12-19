extends Node
## The current profile's lifetime records (autoload "Records"), saved in the profile's
## folder (records.json). Reloaded when the profile changes.
## Game stats count finished games against the Computer: Single Game, Draft and Survival
## matches. Packs opened counts packs torn open in the Shop.

var data := {"games": 0, "wins": 0, "power_total": 0, "high_score": 0, "longest_survival": 0, "packs_opened": 0}


func _ready() -> void:
	load_records()
	Profile.changed.connect(load_records)


func load_records() -> void:
	for k in data:
		data[k] = 0
	var path := Profile.path("records.json")
	if FileAccess.file_exists(path):
		var d = JSON.parse_string(FileAccess.open(path, FileAccess.READ).get_as_text())
		if typeof(d) == TYPE_DICTIONARY:
			for k in data:
				data[k] = int(d.get(k, data[k]))


## A finished game. score is Player 1's total Power when the game ended.
func record_game(won: bool, score: int) -> void:
	data["games"] += 1
	if won:
		data["wins"] += 1
	data["power_total"] += score
	if int(data["games"]) == 1 or score > int(data["high_score"]):
		data["high_score"] = score
	_save()


## A pack was torn open in the Shop.
func record_pack() -> void:
	data["packs_opened"] += 1
	_save()


## A Survival run ended (lost or abandoned) after this many wins.
func record_survival(wins: int) -> void:
	if wins > int(data["longest_survival"]):
		data["longest_survival"] = wins
		_save()


func _save() -> void:
	var f := FileAccess.open(Profile.path("records.json"), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))

class_name CardInst
extends RefCounted
## One physical card during a game (in a deck, hand, discard pile or on the table).

## Game rule: no card's Power can go above or below these limits.
const MIN_POWER := -99
const MAX_POWER := 99

var data: Dictionary
var owner: int = 0
var slot: int = -1                 # 0..8 when on the table, -1 otherwise
var last_slot: int = -1            # where it was before being Slain (for Curse effects)
var counters: int = 0              # Power counters (+/-), = plus - minus
var plus: int = 0                  # total Power added (Reinforcement, Empower, Support...)
var minus: int = 0                 # total Power removed (Weaken...)
var conquered := false
var protector: CardInst = null     # set when a Protect card guards this one
var protects := false              # this card has Protect
var protect_types: Array = []      # "Protect / Dragon": only neighbours of these types
var support: Array = []            # bonuses added to this card's Reinforcement
var view: CardView = null
var boss_when_played := false     # had 4 adjacent unconquered allies at the moment it was played
var dying := false                 # true while its Curse effects resolve after being Slain


## The slot used for Across effects (the last slot while dying).
func pos() -> int:
	return slot if slot >= 0 else last_slot


func _init(card_data: Dictionary, owner_id: int) -> void:
	data = card_data
	owner = owner_id


## Current Power. A Conquered card has base Power 0 but keeps its counters.
func power() -> int:
	var base: int = 0 if conquered else int(data["power"])
	return clampi(base + counters, MIN_POWER, MAX_POWER)   # can go negative


## Creature type ("" when Conquered: it ignores its type).
func ctype() -> String:
	return "" if conquered else str(data["type"])


func card_name() -> String:
	return str(data["name"])


func is_type(t: String) -> bool:
	return ctype().to_lower().contains(t.to_lower())


func on_table() -> bool:
	return slot >= 0

class_name Rewards
extends RefCounted
## Win ranks (C, B, A, S), Aster payouts and card rewards for games against the Computer.
##
## A win is scored from 0 to 1:
##   55%  score margin: (your score - theirs) / the bigger score. Most important.
##   15%  rounds: fewer is better (a game lasts at most 10).
##   15%  your cards the Computer Slew or Conquered: fewer is better.
##   15%  the Computer's cards you Slew or Conquered: more is better.
## Cards a player Slays or Conquers on their own side don't count either way.

const WEIGHTS := {"margin": 0.55, "rounds": 0.15, "lost": 0.15, "taken": 0.15}
const BANDS := {"C": [0.0, 0.3], "B": [0.3, 0.48], "A": [0.48, 0.65], "S": [0.65, 1.0]}
const ASTERS := {"C": [5, 15], "B": [10, 20], "A": [20, 30], "S": [30, 40]}
const CARD_RARITIES := {"C": ["Common"], "B": ["Common"], "A": ["Common", "Uncommon"], "S": ["Uncommon", "Rare"]}
const MULT_STEP := {"C": 0.1, "B": 0.1, "A": 0.2, "S": 0.3}
const RANK_COLORS := {"C": Color("c9b48a"), "B": Color("6fd68f"), "A": Color("5fb4ff"), "S": Color("ffcf4a")}
const FAST_ROUNDS := 7       # most games run all 10 rounds; ending by round 7 gets the full rounds share
const MAX_ROUNDS := 10
const LOSS_CAP := 4          # losing this many cards to the Computer scores 0 for that part
const TAKE_CAP := 4          # taking this many of its cards scores full marks


## Everything about one win. rounds = rounds played (1-10).
static func evaluate(s0: int, s1: int, rounds: int, lost: int, taken: int) -> Dictionary:
	var big := maxf(maxf(absf(s0), absf(s1)), 1.0)
	var parts := {
		"margin": clampf(float(s0 - s1) / big, 0.0, 1.0),
		"rounds": clampf(float(MAX_ROUNDS - rounds) / float(MAX_ROUNDS - FAST_ROUNDS), 0.0, 1.0),
		"lost": 1.0 - clampf(float(lost) / LOSS_CAP, 0.0, 1.0),
		"taken": clampf(float(taken) / TAKE_CAP, 0.0, 1.0),
	}
	var score := 0.0
	for k in WEIGHTS:
		score += WEIGHTS[k] * parts[k]
	var rank := rank_for(score)
	return {"rank": rank, "score": score, "parts": parts, "asters": asters_for(rank, score),
		"rounds": rounds, "lost": lost, "taken": taken, "margin": s0 - s1}


static func rank_for(score: float) -> String:
	for r in ["S", "A", "B"]:
		if score >= BANDS[r][0]:
			return r
	return "C"


## Asters for a rank: the better the win within its rank, the more (with a little luck).
static func asters_for(rank: String, score: float) -> int:
	var band: Array = BANDS[rank]
	var t := clampf((score - band[0]) / (band[1] - band[0]), 0.0, 1.0)
	t = clampf(t + randf_range(-0.15, 0.15), 0.0, 1.0)
	var a: Array = ASTERS[rank]
	return int(round(lerpf(a[0], a[1], t)))


## A card from the Computer's deck for this rank (Common for C/B, Common or Uncommon
## for A, Uncommon or Rare for S). If its deck has none of those, the nearest rarity it
## has below that, then the catalog.
static func card_from_deck(deck: Array, rank: String) -> Dictionary:
	var want: Array = CARD_RARITIES[rank]
	var pool := deck.filter(func(c): return want.has(c["rarity"]))
	if pool.is_empty():
		var order := ["Rare", "Uncommon", "Common"]
		for r in order.slice(order.find(want[0])):
			pool = deck.filter(func(c): return c["rarity"] == r)
			if not pool.is_empty():
				break
	if pool.is_empty():
		return random_card(want)
	return pool.pick_random()


## A random card of one of these rarities from the whole catalog (cards with art first).
static func random_card(rarities: Array) -> Dictionary:
	var rar: String = rarities.pick_random()
	var pool := CardDB.cards.filter(func(c): return c["rarity"] == rar and CardDB.has_art(c))
	if pool.is_empty():
		pool = CardDB.cards.filter(func(c): return c["rarity"] == rar)
	if pool.is_empty():
		pool = CardDB.cards
	return pool.pick_random()


## End-of-run Survival cards for this many wins:
## every 2 wins a Common/Uncommon, every 3 an Uncommon/Rare, every 5 a pack,
## every 10 a Rare/Very Rare.
static func survival_cards(wins: int) -> Dictionary:
	var cards: Array = []
	for _i in wins / 2:
		cards.append(random_card(["Common", "Uncommon"]))
	for _i in wins / 3:
		cards.append(random_card(["Uncommon", "Rare"]))
	for _i in wins / 10:
		cards.append(random_card(["Rare", "Very Rare"]))
	return {"cards": cards, "packs": wins / 5}

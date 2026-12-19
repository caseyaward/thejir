class_name RulesText
extends RefCounted
## Rules text from the Thejir Rules doc, used by How to Play and the in-game glossary.
## Edit here if the rules doc changes.

const GOLD := "#ffd34d"

## How to Play pages, in the order of the rules doc. "visual" picks the picture
## shown beside the text (see how_to_play.gd).
static func pages() -> Array:
	return [
		{"title": "Game Overview", "visual": "encounters", "text":
			"Thejir is a game about building the strongest [b]Encounter[/b] of creatures on a 3x3 grid. Creatures have standalone Power, the ability to empower their allies, and special abilities that alter the battlefield.\n\n[color=%s][b]The goal is simple: the player with the most Power at the end of the game wins![/b][/color]\n\nAt the start of the game, both players draw [b]6 cards[/b], then roll a [b]d20[/b] to determine who goes first.\n\nAt the beginning of a player's turn they [b]draw one card[/b], then [b]play one card[/b]. After playing the card, resolving any effects, and placing any tokens, their turn ends and the next player's turn begins.\n\nIf a player cannot play any cards due to Restrictions, they draw a card and end their turn.\n\n[i]In this game: click a card in your hand, then click a glowing slot to play it.[/i]" % GOLD},
		{"title": "Card Overview", "visual": "card", "text":
			"All cards have five important properties.\n\n[color=%s][b]Power[/b][/color] (red axe): the point value of the card. When a Power counter is added to a card for any reason, its Power increases by that number. Whichever player has more total Power in their Encounter at the end of the game wins!\n\n[color=%s][b]Reinforcement[/b][/color] (yellow shield): when a creature is played, an amount of Power is added to [i]all[/i] adjacent cards equal to this card's Reinforcement.\n\n[color=%s][b]Effects and Conditions[/b][/color]: special abilities that change your or your opponent's Encounter. See Effects and Conditions.\n\n[color=%s][b]Creature Type[/b][/color]: a creature's Type impacts certain Effects. Creatures of the same type often synergize with each other especially well.\n\n[color=%s][b]Rarity[/b][/color] (coin): determines the chance of getting a card in a booster pack, and how many copies of a card can be added to a deck. See Building a Deck." % [GOLD, GOLD, GOLD, GOLD, GOLD]},
		{"title": "Ending the Game", "visual": "end", "text":
			"There are three conditions that can end a game of Thejir:\n\n[color=%s][b]Full Encounter[/b][/color]: if a player begins their turn with all 9 slots of their Encounter filled, the game ends.\n\n[color=%s][b]Empty Deck[/b][/color]: if a player begins their turn with no cards in their deck, the game ends.\n\n[color=%s][b]Complete Game[/b][/color]: if both players have played a total of 10 rounds, the game ends.\n\n[i]The round counter is shown large at the top of the table.[/i]" % [GOLD, GOLD, GOLD]},
		{"title": "Effects", "visual": "effects", "text":
			"Most cards have special effects that occur under specific conditions. These effects usually occur immediately after the card is played.\n\n" + _list(effects())},
		{"title": "Conditions", "visual": "across", "text":
			"Conditions change who or how often an effect hits.\n\n" + _list(conditions())},
		{"title": "Building a Deck", "visual": "rarity", "text":
			"When building a deck, you are [i]not[/i] limited to just one creature type, and can mix and match to create a deck all your own!\n\n[color=%s][b]A legal deck has 20-30 cards of appropriate rarities.[/b][/color]\n\nEach card's Rarity indicates how many times a copy of [i]that specific card[/i] can be placed in your deck. However, a deck can only have [b]one Legendary card total[/b], not just one copy of a Legendary card.\n\n[i]In this game: build decks from the cards you own in Collection > Deck Builder, and get more cards by winning games or in the Shop.[/i]" % GOLD},
		{"title": "Additional Rules", "visual": "", "text":
			"• Any effect or Reinforcement that affects \"adjacent\" creatures does not include diagonals.\n\n• Effects trigger in the order they appear on the card.\n\n• Turns resolve in this order: Turn begins > Player draws > Creature is played > Apply Reinforcement (if any) > Effects resolve > Apply Protected tokens (if any) > Turn ends.\n\n• If a card has \"Slay / [lb]Condition]\" or \"Conquer / [lb]Condition]\" and it targets a creature that is Protected, the effect does nothing if the Protecting creature does not meet the condition for the Slay or Conquer effect.\n\n• Effects with the Curse condition still apply on death when a creature is Quick Played.\n\n• If a creature is Slain or Conquered while its effect (that does not have the Curse condition) is resolving, the effect does not continue to resolve.\n\n• You can Slay a Conquered creature as long as it meets the conditions for the Slay effect."},
	]


static func effects() -> Array:
	return [
		["Slay", "Place a card in its player's discard pile and remove any Power counters on it."],
		["Conquer", "Flip a card face-down, reducing its base Power to 0 and ignoring its effects and creature type, but retaining its Power counters. Conquered creatures do not count as allies, and they cannot be given additional Power after they have been Conquered."],
		["Summon", "Quick Play a card from your hand without resolving its effects or reinforcements."],
		["Support", "Increase the Power bestowed by this card's Reinforcement."],
		["Advance", "Draw a card."],
		["Empower", "Increase a card's Power."],
		["Protect", "Adjacent cards gain a Protected counter pointing at this card when summoned. Any effects that would target those cards are redirected to this card."],
		["Restore", "Flip a Conquered card face-up."],
		["Revive", "Play a card from your discard pile and resolve its effect."],
		["Weaken", "Reduce a card's Power."],
	]


static func conditions() -> Array:
	return [
		["[Creature Type]", "The effect only applies to a specific creature type."],
		["Number", "This effect occurs up to this number of times. This can be a numeral (1, 4, 10, etc.) or a die (1d8, 2d6, etc.)."],
		["(X [Condition])", "This effect occurs a number of times equal to the number of times this condition is met. This creature is not included in calculating this number."],
		["Ally", "The effect occurs in your Encounter, but cannot target this card."],
		["Self", "This effect only applies to this card."],
		["Across", "This effect happens on your opponent's Encounter, mirroring the space this creature was played. You can envision this as being \"three spaces forward\" in a head-to-head grid."],
		["Inferior", "This effect can only target a card with less Power than this card."],
		["Curse", "This effect triggers when a card is Slain instead of when it is played."],
		["Boss", "This effect only triggers if this card is played adjacent to 4 unconquered allies."],
		["Restriction", "This card cannot be played unless this effect can trigger successfully. This card cannot be Quick Played."],
	]


## Game terms for the in-game ? glossary.
static func terms() -> Array:
	return [
		["Encounter", "Your 3x3 grid of creatures."],
		["Power", "The point value of a card, shown on the red axe. The player with the most total Power at the end wins. A card's Power can't go above 99 or below -99."],
		["Reinforcement", "Shown on the yellow shield. When the card is played, each adjacent card (no diagonals) gains this much Power."],
		["Creature Type", "Shown under the card's name. Some effects only hit certain types."],
		["Rarity", "Shown by the coin: Common (copper, 4 copies), Uncommon (silver, 3), Rare (gold, 2), Very Rare (electrum, 1), Legendary (platinum, 1 per deck)."],
		["Adjacent", "Directly above, below, left or right. Diagonals don't count."],
		["Ally", "Another unconquered card in your own Encounter."],
		["Power counter", "Added or removed Power. A yellow +N token shows the total added; a red -N token shows the total removed."],
		["Quick Play", "Playing a card without resolving its effects or Reinforcement (Summon does this)."],
		["Conquered", "Face-down card: base Power 0, no effects or type, keeps its Power counters."],
		["Slain", "Sent to the discard pile, losing its Power counters."],
		["Protected", "Silver outline. Enemy effects aimed at this card go to its Protector instead."],
		["Discard pile", "Where Slain cards go. Revive plays cards from here."],
		["Round", "Each player taking one turn. The game ends after 10 rounds."],
	]


static func _list(items: Array) -> String:
	var out := ""
	for it in items:
		out += "[color=%s][b]%s[/b][/color]: %s\n\n" % [GOLD, it[0].replace("[", "[lb]"), it[1].replace("[", "[lb]")]
	return out.strip_edges()


## Full glossary as BBCode.
static func glossary_bbcode() -> String:
	var t := "[font_size=44][color=%s]Game terms[/color][/font_size]\n\n" % GOLD
	t += _list(terms())
	t += "\n\n[font_size=44][color=%s]Effects[/color][/font_size]\n\n" % GOLD
	t += _list(effects())
	t += "\n\n[font_size=44][color=%s]Conditions[/color][/font_size]\n\n" % GOLD
	t += _list(conditions())
	return t

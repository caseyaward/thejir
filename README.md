# Thejir (Godot 4.8)

A local, same-screen version of the Thejir card game. Open `project.godot` in Godot 4.8 (4.5+ should also work) and press F5.

## Main menu

- A muted, looping video plays behind the title (`assets/menu/menu_bg.ogv`, made from the mp4 in the Thejir Menu folder; Godot only plays Ogg Theora video), slowed to 75% speed and darkened. On launch the title drops in and the buttons fly in from the sides.
- **Single Player** → Single Game (pick decks, then Start Game vs the Computer) or Draft Mode vs the Computer.
- **Multiplayer** → Single Game or Draft Mode, each with **2 Players (Share Mouse)** or **2 Players (Mouse + Gamepad)**.
- **Collection** → Deck Builder or Open Packs.
- **Options** → Fullscreen, Computer turn speed, Volume (no sound yet). Saved in `user://settings.json`.
- **How to Play** sits in the bottom-right corner. Menu buttons lift on hover like cards. Code: `scripts/main_menu.gd`; art in `assets/menu/` (cropped from the PSD/PNG layers; `parchment.png` is the blank button frame).

## Playing

- **Single Player** vs the Computer, **2 Players (Share Mouse)** (a "Player N's turn" screen hides the hand between turns so you can pass the mouse), or **2 Players (Mouse + Gamepad)**.
- **Mouse + gamepad:** Player 1 uses the mouse, Player 2 gets a blue "P2" cursor on a gamepad. Left stick or d-pad moves it, **A** clicks, **B** right-clicks, **LB / RB** nudge a card's Power like the mouse wheel. Each cursor only works on its own player's turn (both work on menus). Connect the gamepad before starting this mode. Code: `scripts/gamepad_cursor.gd`.
- Each player plays the deck picked on the main menu, draws 6, and a d20 roll decides who goes first.
- On your turn you draw 1. Click a card in your hand, then click a glowing slot to play it. Slots that a card's Restriction rules out don't glow.
- When an effect needs a target, the valid cards glow (red = enemy, green = yours). Click one, or press **Skip**. Summon / Revive show a row of cards to pick from.
- Hover any card to see it large on the left. Click a discard pile to look through it.
- **Mouse wheel (or + / -) over a card on the table** changes its Power by 1, for house rules or fixing a mistake.
- The game ends on a full Encounter, an empty deck, or after 10 rounds. Most total Power wins.

## Decks

- **Main menu:** each player has two dropdowns: **Random deck** (fully random or one creature type) and **Saved deck**. Picking from either locks that deck in: it gets a green rounded outline and the other dropdown greys out. Press **← Change deck** under the pair to choose again. A player with nothing locked in gets a fully random deck. Saved decks must be legal to play.
- **Deck Builder** (main menu): click a card to add it, right-click (or click it in the deck list) to remove one. Filter by type, rarity or search text. The panel shows the count and any rule problems (20-30 cards, copies per rarity, 1 Legendary).
  - **Save / Delete / Load** decks by name. They're stored in `user://decks.json` (on Windows: `%APPDATA%\Godot\app_userdata\Thejir\decks.json`).
  - **Export (copy)** puts the deck code in the box and on your clipboard, like `THJ1.VGVzdCBEcmFnb25z...`. **Import** reads the code in the box (or the clipboard if the box is empty). Press Save to keep an imported deck.
  - **Quick random deck**: pick a type and press Generate for 20 random legal cards of that type. Small types are topped up with other cards: Celestial only has 12 legal copies, Giant and Goblinoid 19.

## Power on the red axe

The card art has its Power printed on the red axe (top right). The game always paints the live Power over that number. Whenever a card's Power changes (Empower, Weaken, Reinforcement, Support, Conquer, manual nudge), the axe number is repainted with the new value, with a pop and a floating +N / -N. Green number = above the printed Power, pink = below. See `scripts/card_view.gd` (`AXE_NUMBER_RECT`, `set_power`).

## Tokens and outlines

- **Yellow token (+N):** total Power the card has gained from Reinforcement, Empower and Support.
- **Red token (-N):** total Power the card has lost from Weaken.
- Both tokens stay on the card when it is Conquered (shown over the card back) and are cleared when it is Slain.
- **Silver outline:** the card is protected. The PROTECTED label is still shown under it.

## Open Packs and collections

- **Open Packs** (main menu): click the booster to tear it open, then click each card to flip it (or Reveal all). Rarer cards glow before you flip them: green Uncommon, blue Rare, purple Very Rare, gold Legendary.
- A pack has 6 cards. One is always Uncommon or better; each of the other 5 is Uncommon 20%, Rare 8%, Very Rare 5%, Legendary 1%, otherwise Common. (Odds live in `DeckStore.PACK_ODDS`.)
- Add the pack to an existing collection or a new one. Collections are saved in `user://collections.json` and can be exported/imported as codes (`THC1.`...).
- **Deck Builder:** pick a collection in the dropdown above the cards. The deck can then only use cards (and copies) from that collection. Rarity limits still apply.

## Draft Mode

- Choose vs Computer, 2 players on one screen, or mouse + gamepad.
- 10 packs open one at a time. Players alternate picks within a pack; Player 1 picks first in pack 1, Player 2 in pack 2, and so on. Each player ends with 30 cards.
- Then Player 1 cuts 0-10 cards and confirms, then Player 2. The Computer cuts its 10 lowest-Power cards. The match starts with those decks.
- Draft decks skip the usual copy limits, since you can only play what you drafted.
- After a draft match you can save either drafted deck (it appears under Saved deck, marked as a draft so it keeps skipping copy limits; in the Deck Builder you can remove cards from it but not add new ones), play again with the same decks, or return to the menu.

## How to Play, glossary and Across

- **How to Play** (main menu) walks through the rules doc one section at a time (Game Overview, Card Overview, Ending the Game, Effects, Conditions, Building a Deck, Additional Rules). Arrow keys flip pages. Text lives in `scripts/rules_text.gd`.
- The **?** button in the top-right corner during a game opens a glossary of game terms, effects and conditions.
- **Across:** select a card with Across and hover one of your empty slots; the opponent's space it would hit is outlined in red. Hovering a card on the table that has Across shows the same.

## Animations and settings

- Cards lift with a drop shadow on hover. Highlight, Protected and Across outlines shimmer (`shaders/shimmer.gdshader`).
- Play a card by clicking it then a slot, or by dragging it onto a glowing slot. Played cards slide from the hand to the board; the Computer's / Player 2's face-down hand sits along the top edge.
- Power up: gold glow and shake. Power down: red tint and shiver. Conquer/Restore flip the card. Slain cards blink red, then slide to the discard pile.
- A "Player 1's Turn" / "Computer's Turn" banner darkens the table at the start of each turn.
- **Computer turn speed** (Options): Slow, Normal (default), Fast, Very fast. Saved in `user://settings.json`.

## Files

- `data/cards.json` – all 130 cards, from the Thejir Catalog spreadsheet corrected to match the card art wherever the two differ (the art wins). Changed from the catalog: Minotaur Power 10, Flying Sword Power 3 and no Slay / Self, Ki-Rin Empower 10, Nilbog Advance 1d4, Bugbear Chief Summons Goblinoids, Swarm of Bats and Vine Blight have no type condition, Mummy Lord Empowers 3 allies by 1d4 each, Young Dragon Restriction, Kobold Protect / Dragon, Tyrannosaurus no Inferior, Tiamat no Boss, Ancient Dragon effect order.
- `assets/cards/` – art for all 130 cards from the Drive folder. To swap or add art later, drop a PNG named after the card (the Drive name like `Dire Wolf.png` or `dire_wolf.png` both work) and reopen the project.
- `assets/board/card_back.png` – "01 Card Back", used for Conquered (face-down) cards and the draw piles.
- `assets/board/table.png` – the table background. `grid_overlay.png` is the 3x3 grid layout (`background.png`) with the fill made transparent so the felt shows through.
- `scripts/game.gd` – table, turns, effects. `scripts/rules.gd` – effect text parser. `scripts/card_view.gd` – card visuals. `scripts/card_db.gd` – card data. `scripts/deck_store.gd` – saved decks, deck codes, random decks. `scripts/deck_builder.gd` – the Deck Builder screen. `scripts/gamepad_cursor.gd` – Player 2's gamepad cursor.

## How effects are read (change these in `game.gd` if your table plays differently)

- **Empower / Weaken N**: one target gets N Power counters (Power can go below 0, and negative Power counts against your score) (N can be a number, dice, or `x Condition`). With no Self/Ally/Across, Empower picks one of your cards and Weaken picks an enemy card.
- **Slay / Conquer / Restore / Summon / Revive N**: happens up to N times, on different cards. With no Ally/Self/Across, Slay and Conquer target the opponent.
- **x Condition** counts your unconquered allies that match (`x Ally`, `x Inferior` = allies with less Power, `x Dragon`, ...), not counting the card itself.
- **Across** is the same position on the opponent's grid ("three spaces forward").
- **Order when a card is played:** Reinforcement first, then effects in the order printed on the card, then Protect tokens.
- **Support** gives its extra Power to the matching adjacent cards when it resolves (on top of the Reinforcement already given).
- **Revive / Across** (Solar): the opponent may Revive one of their own discarded cards into their slot across from this card; they must choose one (it can't be skipped) and its effects resolve for them. As a Restriction it needs that slot empty and a card in their discard pile.
- **Protect** sends enemy effects aimed at neighbours to the protector. A Slay/Conquer with a condition fizzles if the protector doesn't meet it.
- **Inferior** always compares against the card's current total Power (base + counters). A Slain card counts as the total Power it had when it was destroyed, and its Curse effects use that (a Curse Empower / Self raises it first). Its Power counters are removed once its Curse effects finish.
- **Curse** effects run when the card is Slain. **Boss** needs 4 adjacent unconquered allies at the moment the card is played; allies it Conquers or Slays with its own earlier effects don't switch its Boss effects off (Ancient Dragon). **Restriction** cards can't be played (or Quick Played) unless that effect can fully trigger: a fixed number must be met exactly (Tarrasque needs 8 allies to Conquer, Tyrannosaurus needs 3 to Slay). Restriction effects can't be skipped.
- Summon is a Quick Play: no effects and no Reinforcement. Revive plays the card normally (Reinforcement, then effects).
- The computer picks targets with simple rules: hurts your strongest card, helps a random ally.

## Play in the browser

The web version is at **https://caseyaward.github.io/thejir/**. Every push to `main` rebuilds it automatically (see `.github/workflows/pages.yml`): GitHub Actions downloads Godot 4.8, exports the `Web` preset in `export_presets.cfg` (single-threaded, so it runs on GitHub Pages without special server headers) and publishes it. In the browser, saved decks, collection and settings are kept in that browser only.

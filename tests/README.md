# Spell tests

`spell_tests.tscn` runs **every level of every spell** through the real game
code (a fresh copy of `scenes/main.tscn` per case, no window) and writes
`tests/output/spell_report.md` (readable) and `spell_report.json` (raw).

For each spell level the report shows:

1. **When it can be cast**: the game's own timing and validity checks
   (`_level_timing_allowed`, `_spell_extra_validation`, Attunement / free-cast)
   in seven standard situations: your turn before rolling, after rolling doubles (another roll to come), after your last roll, an opponent's
   turn, your roll in flight, an opponent's roll in flight, and an opponent's
   spell on the stack.
2. **What it can target**: every prompt the cast raises, with every option
   offered and what the test picked.
3. **What happens**: a before/after diff of money, properties, houses,
   positions, jail, hands, effects, landmarks, the roll in flight, the stack,
   and the game-log lines it wrote.
4. **Delayed effects** (landmarks, ongoing effects, "your next roll" spells):
   a follow-up that plays out the triggering event for real (a roll, an
   opponent landing or passing, a turn starting, an opponent casting).

## Running it

**On GitHub (no Godot needed):** Actions → **Spell tests** → **Run workflow**.
It also runs on its own whenever `scripts/`, `scenes/` or `tests/` change.
Download the report from the run's **spell-report** artifact. The run fails
(red X) if any spell crashes, hangs or logs a script error.

**Locally, with Godot 4.7:**

```
godot --headless --path . res://tests/spell_tests.tscn
godot --headless --path . res://tests/spell_tests.tscn -- --only="Cramped Cell,Landmine"
```

Your autosave is backed up before the run and restored afterwards.

## The test board

See `_setup_baseline()` in `spell_tests.gd`: 3 players, $1500 each, Free
Parking at $300. P1 (the caster) owns the Light Blue set with 2 houses each,
St. Charles Place and Reading Railroad; P2 owns the Orange set (1 house each),
Kentucky, Illinois (mortgaged), Pennsylvania RR and Electric Company; P3 owns
the Browns, Atlantic, Pacific and Water Works. Rolls in flight are 3 + 4.

Spells that need something else (someone in jail, all 4 railroads, a
particular landing square) or a follow-up event are set up in
`spell_scenarios.gd`. Add a new spell there if the standard board can't show
what it does.

## Adding a spell

Nothing to do for the basic checks: every spell in `SpellData.SPELLS` is
picked up automatically. Add an entry to `spell_scenarios.gd` only if it needs
a special board, scripted answers, or a follow-up.

The test only shows what the code does. Whether that matches the card
is for a person to judge, so read the report for a new or changed spell.

## Undo tests

`undo_tests.tscn` checks the Undo button (buying / selling houses,
mortgaging / unmortgaging): each action undoes exactly, several steps undo
in order, Haggling and Outland Settlements are put back, rolling / ending
the turn / casting a spell end the undo window, nothing else can be undone
once something else has changed, and only the player who acted can undo.
It runs in the same GitHub workflow, or locally:

```
godot --headless --path . res://tests/undo_tests.tscn
```

## Other rule tests

Each prints PASS / FAIL per check and exits 1 on a failure; all run in the
GitHub workflow.

- `buy_group_tests.tscn` -- browsing several properties to buy (Unclaimed
  Wilderness, Pilgrimage): ◀ ▶, buying / declining in any order, the last
  one as a plain buy prompt, Raise Money's Cancel returning to it.
- `jail_tests.tscn` -- being sent to jail while already there adds the new
  term (Knockout Punch, Cramped Cell, Bribe the Guards).
- `passing_tests.tscn` -- passing highlights: which tiles / players light up
  as a token passes them, for both kinds of walk.
- `panel_flash_tests.tscn` -- money changes burst on that player's portrait
  (red slam for a loss, green shockwave for a gain), separately per change,
  and not for Undo; property cards fade in / out, and the Unowned count
  ticks up halfway through a card going back to the bank.
- `hand_view_tests.tscn` -- your always-visible hand (bottom right): the
  right cards, a click casts, a click in a trade offers / takes back, the
  face-down pile on your row does nothing, name tabs with two humans at one
  screen; and clicking outside an optional card picker closes it and takes
  the blur down. Uses real mouse clicks.
- `hotkey_tests.tscn` -- Settings -> Hot Keys: rebinding moves an action to
  its new key (the old one stops), a key in use swaps, buttons / prompts /
  the tutorial relabel, pause keys follow, and the Hot Keys window binds,
  cancels (Esc, staying open), clears (Backspace) and resets on real key
  presses. Backs up and restores user://settings.cfg.
- `hero_tests.tscn` -- Hero Mode's heroes' start-of-game bonuses (batch 1:
  starting properties; batch 2: money, going first, spells), applied before
  Quickstart / BlitzStart's random properties without overlaps, and two
  players with the same hero.
- `hero_showcase.tscn` -- every hero played through the real game: real
  rolls and casts, clicks on the portrait, answers to the real prompts, with
  a check of each outcome. `-- --hero=<id> --record` (with a display) saves
  frames, captions and clicks to tests/output/showcase/<id>/ for a GIF.
- `expansion_view_tests.tscn` -- the setup screens: the expansion card
  viewer zooms on every click, and the game-mode options have no cursor
  tooltip. Needs a display (see the file's header for the xvfb command).

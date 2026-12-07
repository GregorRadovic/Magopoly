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

class_name Heroes
extends RefCounted

# Hero Mode's heroes. In Hero Mode every player picks a hero before the game
# starts; a hero adds special effects for that game and is unlocked by
# levelling up. This is the one place heroes are defined -- the selection
# screen, the game setup (main.gd) and the profile's unlock list read it.

# Unlocks: one hero per level in the order they were added, skipping the
# levels that unlock an expansion (5, 10, 15, 20, 25 -- see expansions.gd):
# heroes 1-4 at levels 1-4, 5-8 at 6-9, 9-12 at 11-14, and so on.
#
# Each: {"id": String (stable -- it's stored in saves), "name": String,
# "subtitle": String, "unlock_level": int, "description": String (the effect,
# shown to players), "picture": res:// path (portrait; "color" is the
# fallback placeholder), "effects": {...}}.
#
# Effects, all applied at the start of the game -- every hero's first, then
# Quickstart / BlitzStart's free random properties (main.gd's
# _grant_start_bonuses), so a hero's named properties are never taken first:
#   "starting_money": int -- extra money.
#   "properties": [space index, ...] -- these properties (skipping any another
#       player's hero already took).
#   "houses": {space index: count} -- houses on those properties.
#   "mortgaged": true -- the "properties" start mortgaged.
#   "random_from_colors": [colour, ...] -- one random unowned property of each.
#   "start_space": space index -- the token starts there instead of on Go.
#   "random_spells": int -- that many spells drawn from the deck.
#   "spells": {spell name: count} -- these spells (taken from the deck while
#       it has copies, so the deck's counts stay right).
#   "goes_first": true -- this player takes the first turn (the first such
#       player in seat order, if two have it).
#
# Played during the game (main.gd, by hero id):
#   "ultimate": true -- a once-per-game ability, used by clicking the hero's
#       portrait (main.gd's _try_ultimate). Not a spell: it never goes on the
#       stack, so nothing can respond to it or counter it.
#   "charges": int or {kind: count} -- how many uses (default 1 for an
#       "ultimate"). Felicie's are {"plus": 1, "minus": 1}: two different
#       abilities, once each.
#   "repeatable": true -- an "ultimate" with no limit on uses (each has a cost).
#   "trigger": true -- an ability that's always on and goes off by itself when
#       its condition is met (main.gd's _hero_has(pid, id) checks).
const LIST: Array[Dictionary] = [
	{
		"id": "nucky",
		"name": "Nucky Thomson",
		"subtitle": "Boardwalk Emperor",
		"unlock_level": 1,
		"description": "Start with Boardwalk.",
		"picture": "res://Magopoly Assets/Heroes/nucky.png",
		"color": Color(0.55, 0.42, 0.3),
		"effects": {"properties": [39]},
	},
	{
		"id": "kevin",
		"name": "Kevin McAllister",
		"subtitle": "Alone at Home",
		"unlock_level": 2,
		"description": "Start with Illinois Avenue with 1 house on it. Your token starts on that space.",
		"picture": "res://Magopoly Assets/Heroes/kevin.png",
		"color": Color(0.7, 0.2, 0.2),
		"effects": {"properties": [24], "houses": {24: 1}, "start_space": 24},
	},
	{
		"id": "aurora",
		"name": "Princess Aurora",
		"subtitle": "Pink or Blue?",
		"unlock_level": 3,
		"description": "Start with a random sky blue property and a random pink property.",
		"picture": "res://Magopoly Assets/Heroes/aurora.png",
		"color": Color(0.85, 0.45, 0.7),
		"effects": {"random_from_colors": ["sky_blue", "pink"]},
	},
	{
		"id": "thenardier",
		"name": "Thenardier",
		"subtitle": "Slum Lord",
		"unlock_level": 4,
		"description": "Start with both brown properties, mortgaged.",
		"picture": "res://Magopoly Assets/Heroes/thenardier.png",
		"color": Color(0.5, 0.38, 0.25),
		"effects": {"properties": [1, 3], "mortgaged": true},
	},
	# --- Batch 2: other starting bonuses ---
	{
		"id": "richie",
		"name": "Richie Rich",
		"subtitle": "World's Richest Boy",
		"unlock_level": 6,
		"description": "Start with an extra $500. You go first.",
		"picture": "res://Magopoly Assets/Heroes/richie.png",
		"color": Color(0.85, 0.7, 0.2),
		"effects": {"starting_money": 500, "goes_first": true},
	},
	{
		"id": "schmendrick",
		"name": "Schmendrick",
		"subtitle": "Hapless Sorcerer",
		"unlock_level": 7,
		"description": "Start with 6 random spells.",
		"picture": "res://Magopoly Assets/Heroes/schmendrick.png",
		"color": Color(0.35, 0.3, 0.6),
		"effects": {"random_spells": 6},
	},
	{
		"id": "electro",
		"name": "Electro",
		"subtitle": "Supercharged",
		"unlock_level": 8,
		"description": "Start with Electric Company and 2 Manastones.",
		"picture": "res://Magopoly Assets/Heroes/electro.png",
		"color": Color(0.25, 0.65, 0.35),
		"effects": {"properties": [12], "spells": {"Manastone": 2}},
	},
	{
		"id": "conductor",
		"name": "The Conductor",
		"subtitle": "Conducting the Polar Express",
		"unlock_level": 9,
		"description": "Start with a random railroad and 2 copies of The Cult of Terminus.",
		"picture": "res://Magopoly Assets/Heroes/conductor.png",
		"color": Color(0.3, 0.3, 0.36),
		"effects": {"random_from_colors": ["railroad"], "spells": {"The Cult of Terminus": 2}},
	},
	# --- Batch 3: once-per-game ultimates (click the portrait) ---
	{
		"id": "watcher",
		"name": "Watcher",
		"subtitle": "Divinity",
		"unlock_level": 11,
		"description": "Ultimate (once per game, on your turn): draw 3 spells and gain 3 Temporary Attunement to each color.",
		"picture": "res://Magopoly Assets/Heroes/watcher.png",
		"color": Color(0.6, 0.35, 0.75),
		"effects": {"ultimate": true},
	},
	{
		"id": "ivy",
		"name": "Poison Ivy",
		"subtitle": "Deadly Seductress",
		"unlock_level": 12,
		"description": "Ultimate (once per game, on your turn): an opponent gives you all the spells in their hand. Players can't respond to this ability.",
		"picture": "res://Magopoly Assets/Heroes/ivy.png",
		"color": Color(0.3, 0.6, 0.3),
		"effects": {"ultimate": true},
	},
	{
		"id": "oppenheimer",
		"name": "Oppenheimer",
		"subtitle": "Nuclear Deterrent",
		"unlock_level": 13,
		"description": "Ultimate (once per game): choose an opponent currently targeting you or one of your properties with a spell. They pay you $400.",
		"picture": "res://Magopoly Assets/Heroes/oppenheimer.png",
		"color": Color(0.45, 0.4, 0.35),
		"effects": {"ultimate": true},
	},
	{
		"id": "navigator",
		"name": "Edric",
		"subtitle": "Guild Navigator",
		"unlock_level": 14,
		"description": "Ultimate (once per game, before you roll): instead of rolling this turn, choose a number between 1 and 40 and move that many spaces.",
		"picture": "res://Magopoly Assets/Heroes/navigator.png",
		"color": Color(0.75, 0.7, 0.55),
		"effects": {"ultimate": true},
	},
	# --- Batch 4: triggered abilities (always on) ---
	{
		"id": "shaggy",
		"name": "Shaggy",
		"subtitle": "Preroll Connoisseur",
		"unlock_level": 16,
		"description": "Once per turn, when you cast a spell on your turn before rolling, draw a spell.",
		"picture": "res://Magopoly Assets/Heroes/shaggy.png",
		"color": Color(0.5, 0.6, 0.2),
		"effects": {"trigger": true},
	},
	{
		"id": "bob",
		"name": "Bob",
		"subtitle": "The Builder",
		"unlock_level": 17,
		"description": "When you buy a property, you may immediately buy a house on it for half the normal price.",
		"picture": "res://Magopoly Assets/Heroes/bob.png",
		"color": Color(0.9, 0.75, 0.2),
		"effects": {"trigger": true},
	},
	{
		"id": "norton",
		"name": "Samuel Norton",
		"subtitle": "Prison Warden",
		"unlock_level": 18,
		"description": "Whenever an opponent goes to Jail, they pay you $100.",
		"picture": "res://Magopoly Assets/Heroes/norton.png",
		"color": Color(0.3, 0.32, 0.5),
		"effects": {"trigger": true},
	},
	{
		"id": "chirrut",
		"name": "Chirrut Imwe",
		"subtitle": "One with the Force",
		"unlock_level": 19,
		"description": "When you land on an opponent's property with a roll of doubles, you don't pay anything.",
		"picture": "res://Magopoly Assets/Heroes/chirrut.png",
		"color": Color(0.25, 0.25, 0.28),
		"effects": {"trigger": true},
	},	# --- Batch 5: abilities used twice per game ---
	{
		"id": "felicie",
		"name": "Felicie Milliner",
		"subtitle": "Dancer",
		"unlock_level": 21,
		"description": "Once per game: +1 to your roll. Once per game: -1 to your roll. (Click your portrait while your roll is moving.)",
		"picture": "res://Magopoly Assets/Heroes/felicie.png",
		"color": Color(0.85, 0.35, 0.3),
		"effects": {"ultimate": true, "charges": {"plus": 1, "minus": 1}},
	},
	{
		"id": "strange",
		"name": "Doctor Strange",
		"subtitle": "Rewinding Fate",
		"unlock_level": 22,
		"description": "Twice per game: counter a spell. Its owner draws a spell.",
		"picture": "res://Magopoly Assets/Heroes/strange.png",
		"color": Color(0.7, 0.2, 0.2),
		"effects": {"ultimate": true, "charges": 2},
	},
	{
		"id": "columbus",
		"name": "Colombus",
		"subtitle": "Claiming Lands",
		"unlock_level": 23,
		"description": "Twice per game, while an opponent's roll is heading for an unowned property (click your portrait): they can't buy it; instead they pay you its base rent.",
		"picture": "res://Magopoly Assets/Heroes/columbus.png",
		"color": Color(0.4, 0.32, 0.25),
		"effects": {"ultimate": true, "charges": 2},
	},
	{
		"id": "phantom",
		"name": "Danny Phantom",
		"subtitle": "Intangible",
		"unlock_level": 24,
		"description": "Twice per game: the next time you pay money this turn, you pay only $1 instead.",
		"picture": "res://Magopoly Assets/Heroes/phantom.png",
		"color": Color(0.2, 0.65, 0.6),
		"effects": {"ultimate": true, "charges": 2},
	},	# --- Batch 6: static effects (always in play) ---
	{
		"id": "frank",
		"name": "Frank Gallagher",
		"subtitle": "Hobo",
		"unlock_level": 26,
		"description": "You don't pay when landing on properties without houses.",
		"picture": "res://Magopoly Assets/Heroes/frank.png",
		"color": Color(0.45, 0.4, 0.3),
		"effects": {"static": true},
	},
	{
		"id": "abed",
		"name": "Abed Nadir",
		"subtitle": "Hyperfocused",
		"unlock_level": 27,
		"description": "As long as all your unmortgaged properties are of a single color, you have +3 Attunement to that color. (Mortgaged properties don't count against it.)",
		"picture": "res://Magopoly Assets/Heroes/abed.png",
		"color": Color(0.55, 0.6, 0.65),
		"effects": {"static": true},
	},
	{
		"id": "smaug",
		"name": "Smaug",
		"subtitle": "Hoarder",
		"unlock_level": 28,
		"description": "Opponents can only collect a maximum of $200 when landing on Free Parking.",
		"picture": "res://Magopoly Assets/Heroes/smaug.png",
		"color": Color(0.7, 0.25, 0.15),
		"effects": {"static": true},
	},
	{
		"id": "tigger",
		"name": "Tigger",
		"subtitle": "Hyperactive",
		"unlock_level": 29,
		"description": "Your first roll each turn is treated as rolling doubles.",
		"picture": "res://Magopoly Assets/Heroes/tigger.png",
		"color": Color(0.95, 0.55, 0.15),
		"effects": {"static": true},
	},	# --- Batch 7: repeatable abilities, each with a cost ---
	{
		"id": "wimpy",
		"name": "J. Wellington Wimpy",
		"subtitle": "I'll Pay You Back",
		"unlock_level": 30,
		"description": "When you would pay an opponent, you may create an IOU instead: it keeps track of what you owe that player. Pay it back any time (click your portrait) to remove it. While you have an IOU, you can't use this ability.",
		"picture": "res://Magopoly Assets/Heroes/wimpy.png",
		"color": Color(0.55, 0.15, 0.15),
		"effects": {"ultimate": true, "repeatable": true},
	},
	{
		"id": "yusei",
		"name": "Yusei Fudo",
		"subtitle": "Synchro Summoner",
		"unlock_level": 31,
		"description": "On your turn: return 2 unmortgaged properties you own (with no houses) to the bank, then take a property from the bank worth no more than the two together.",
		"picture": "res://Magopoly Assets/Heroes/yusei.png",
		"color": Color(0.2, 0.3, 0.55),
		"effects": {"ultimate": true, "repeatable": true},
	},
	{
		"id": "legoshi",
		"name": "Legoshi",
		"subtitle": "Black Market Visitor",
		"unlock_level": 32,
		"description": "On your turn: pay $100 to enter the Black Market. Then, up to 10 times, pay $50 to draw a spell -- or stop.",
		"picture": "res://Magopoly Assets/Heroes/legoshi.png",
		"color": Color(0.45, 0.55, 0.55),
		"effects": {"ultimate": true, "repeatable": true},
	},
	{
		"id": "milo",
		"name": "Milo Thatch",
		"subtitle": "Translator",
		"unlock_level": 33,
		"description": "Discard a spell: gain 1 Temporary Attunement of any color. (On your turn, or in a response window.)",
		"picture": "res://Magopoly Assets/Heroes/milo.png",
		"color": Color(0.6, 0.5, 0.3),
		"effects": {"ultimate": true, "repeatable": true},
	},
]


static func get_hero(id: String) -> Dictionary:
	for h in LIST:
		if h["id"] == id:
			return h
	return {}


static func hero_name(id: String) -> String:
	return str(get_hero(id).get("name", ""))


# The unlock id a hero is registered under in Saves' unlock list.
static func unlock_id(id: String) -> String:
	return "hero_" + id


# What a Computer player gets in Hero Mode: a random hero nobody in `taken`
# has, preferring ones this machine's profile has unlocked (so new players
# don't meet heroes they haven't reached yet while unlocked ones are left).
static func default_ai_hero(taken: Array = []) -> String:
	var unlocked: Array = []
	var any: Array = []
	for h in LIST:
		if h["id"] in taken:
			continue
		any.append(h["id"])
		if Saves.is_hero_unlocked(h["id"]):
			unlocked.append(h["id"])
	if not unlocked.is_empty():
		return str(unlocked.pick_random())
	return str(any.pick_random()) if not any.is_empty() else ""


static func subtitle(id: String) -> String:
	return str(get_hero(id).get("subtitle", ""))


# The hero's portrait, or null (draw the placeholder silhouette instead).
static func picture(id: String) -> Texture2D:
	var path: String = str(get_hero(id).get("picture", ""))
	return load(path) if path != "" and ResourceLoader.exists(path) else null


# The effects that need nothing but the player (the rest are board effects,
# applied by main.gd's _apply_hero_start).
static func apply_start_effects(player: Node, hero_id: String) -> void:
	var effects: Dictionary = get_hero(hero_id).get("effects", {})
	if effects.has("starting_money"):
		player.money += int(effects["starting_money"])


static func has_ultimate(id: String) -> bool:
	return bool(get_hero(id).get("effects", {}).get("ultimate", false))


# Uses at the start of the game: {kind: count} ("ult" for a single ability).
static func charges(id: String) -> Dictionary:
	var effects: Dictionary = get_hero(id).get("effects", {})
	var c = effects.get("charges", null)
	if c is Dictionary:
		return (c as Dictionary).duplicate()
	if c != null:
		return {"ult": int(c)}
	if bool(effects.get("repeatable", false)):
		return {}
	return {"ult": 1} if bool(effects.get("ultimate", false)) else {}



static func is_repeatable(id: String) -> bool:
	return bool(get_hero(id).get("effects", {}).get("repeatable", false))

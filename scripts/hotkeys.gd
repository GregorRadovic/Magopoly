class_name Hotkeys
extends RefCounted

# The game's rebindable hotkeys: what each action is, its default key and
# the player's own choice, saved in user://settings.cfg under [hotkeys] and
# changed from Settings -> Hot Keys (hotkeys_menu.gd). Escape is not on the
# list: it always opens / closes the pause menu, so there's always a way out.
#
# No two actions share a key: binding one that's in use swaps the two
# (set_key returns the action that moved). An action can also be left with no
# key (KEY_NONE).

const CONFIG_PATH: String = "user://settings.cfg"
const SECTION: String = "hotkeys"

# In the order the Hot Keys menu lists them.
const ACTIONS: Array[Dictionary] = [
	{"id": "roll", "label": "Roll / End Turn", "default": KEY_R},
	{"id": "roll_alt", "label": "Roll / End Turn (second key)", "default": KEY_ENTER},
	{"id": "trade", "label": "Trade", "default": KEY_T},
	{"id": "buy", "label": "Buy Houses / Unmortgage", "default": KEY_B},
	{"id": "sell", "label": "Sell Houses / Mortgage", "default": KEY_S},
	{"id": "undo", "label": "Undo", "default": KEY_U},
	{"id": "yes", "label": "Yes / Offer / Accept Trade", "default": KEY_Y},
	{"id": "no", "label": "No / Decline", "default": KEY_N},
	{"id": "pause_1", "label": "Pause (Player 1)", "default": KEY_SPACE},
	{"id": "pause_1_alt", "label": "Pause (Player 1, second key)", "default": KEY_1},
	{"id": "pause_2", "label": "Pause (Player 2)", "default": KEY_2},
	{"id": "pause_3", "label": "Pause (Player 3)", "default": KEY_3},
	{"id": "pause_4", "label": "Pause (Player 4)", "default": KEY_4},
	{"id": "pause_5", "label": "Pause (Player 5)", "default": KEY_5},
	{"id": "pause_6", "label": "Pause (Player 6)", "default": KEY_6},
	{"id": "pause_7", "label": "Pause (Player 7)", "default": KEY_7},
	{"id": "pause_8", "label": "Pause (Player 8)", "default": KEY_8},
]

static var _keys: Dictionary = {}   # id -> keycode, loaded on first use


static func _ensure_loaded() -> void:
	if not _keys.is_empty():
		return
	var cfg := ConfigFile.new()
	var ok: bool = cfg.load(CONFIG_PATH) == OK
	for a in ACTIONS:
		_keys[a["id"]] = int(cfg.get_value(SECTION, a["id"], a["default"])) if ok else int(a["default"])


static func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(CONFIG_PATH)   # keep the other settings
	for a in ACTIONS:
		cfg.set_value(SECTION, a["id"], _keys[a["id"]])
	cfg.save(CONFIG_PATH)


static func key(id: String) -> int:
	_ensure_loaded()
	return int(_keys.get(id, KEY_NONE))


static func default_key(id: String) -> int:
	for a in ACTIONS:
		if a["id"] == id:
			return int(a["default"])
	return KEY_NONE


# Whether a key press is `id`'s key. The numpad's Enter counts as Enter.
static func matches(id: String, keycode: int) -> bool:
	var k: int = key(id)
	if k == KEY_NONE:
		return false
	if k == KEY_ENTER and keycode == KEY_KP_ENTER:
		return true
	return keycode == k


# The action bound to this key, or "".
static func action_for(keycode: int) -> String:
	_ensure_loaded()
	for a in ACTIONS:
		if matches(a["id"], keycode):
			return a["id"]
	return ""


# Which player a pause key is for (0 for Player 1's two keys), or -1.
static func pause_slot(keycode: int) -> int:
	var id: String = action_for(keycode)
	if not id.begins_with("pause_"):
		return -1
	return int(id.trim_prefix("pause_").trim_suffix("_alt")) - 1


# Binds `id` to `keycode`. If another action had that key, the two swap; the
# other action's id is returned ("" if nothing moved). KEY_NONE clears it.
static func set_key(id: String, keycode: int) -> String:
	_ensure_loaded()
	var moved: String = ""
	if keycode != KEY_NONE:
		for a in ACTIONS:
			if a["id"] != id and int(_keys[a["id"]]) == keycode:
				moved = a["id"]
				_keys[moved] = _keys[id]
	_keys[id] = keycode
	_save()
	return moved


static func reset_defaults() -> void:
	_ensure_loaded()
	for a in ACTIONS:
		_keys[a["id"]] = int(a["default"])
	_save()


static func label_of(id: String) -> String:
	for a in ACTIONS:
		if a["id"] == id:
			return a["label"]
	return id


# "R", "Space", "Enter"... ("--" with no key).
static func key_name(id: String) -> String:
	var k: int = key(id)
	return "--" if k == KEY_NONE else OS.get_keycode_string(k)


# " (R)" for a button label ("" with no key).
static func tag(id: String) -> String:
	return "" if key(id) == KEY_NONE else " (%s)" % key_name(id)


# For tests: forget the loaded keys so they're read from the file again.
static func reload() -> void:
	_keys = {}

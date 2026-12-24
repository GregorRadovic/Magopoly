extends "res://tests/spell_tests.gd"

# Hot key tests: the game's keys follow Settings -> Hot Keys (hotkeys.gd):
# rebinding moves an action to its new key (the old one stops working), a key
# in use swaps the two actions, buttons relabel, pause keys follow, and the
# Hot Keys menu rebinds / cancels (Esc) / clears (Backspace) / resets on real
# key presses. user://settings.cfg is backed up and put back.
# Run: godot --headless --path . res://tests/hotkey_tests.tscn  (exit 1 on failure)

var _fails: int = 0
var _passes: int = 0
var _m: Node


func _ready() -> void:
	_configure_game_state()
	var backup: PackedByteArray = _backup_autosave()
	var cfg_path: String = Hotkeys.CONFIG_PATH
	var had_cfg: bool = FileAccess.file_exists(cfg_path)
	var cfg_backup: PackedByteArray = FileAccess.get_file_as_bytes(cfg_path) if had_cfg else PackedByteArray()
	Hotkeys.reset_defaults()
	_m = await _new_main()
	_setup_baseline(_m, "Smite", 1)
	_set_context(_m, "own_turn", 1)
	_m.players[0].is_ai = false
	_m._update_player_panels()
	_m._refresh_action_buttons()
	await _frames(5)
	_t_defaults()
	await _t_rebind_roll()
	_t_swap()
	_t_pause_keys()
	await _t_menu()
	await _free_main(_m)
	Hotkeys.reset_defaults()
	if had_cfg:
		var f := FileAccess.open(cfg_path, FileAccess.WRITE)
		f.store_buffer(cfg_backup)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(cfg_path))
	Hotkeys.reload()
	_restore_autosave(backup)
	print("%d passed, %d failed." % [_passes, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func check(label: String, ok: bool) -> void:
	if ok:
		_passes += 1
		print("PASS  " + label)
	else:
		_fails += 1
		print("FAIL  " + label)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _press(m: Node, keycode: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	m._unhandled_input(ev)


# A real key press, the way a keyboard's arrives (for the Hot Keys menu).
func _type(keycode: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = true
	get_tree().root.push_input(ev)
	await _frames(2)
	var up := InputEventKey.new()
	up.keycode = keycode
	up.physical_keycode = keycode
	up.pressed = false
	get_tree().root.push_input(up)
	await _frames(2)


func _t_defaults() -> void:
	check("defaults: Roll is R, Trade is T, Player 1 pauses on Space and 1",
		Hotkeys.key("roll") == KEY_R and Hotkeys.key("trade") == KEY_T
		and Hotkeys.pause_slot(KEY_SPACE) == 0 and Hotkeys.pause_slot(KEY_1) == 0 and Hotkeys.pause_slot(KEY_3) == 2)
	check("defaults: the Roll button says (R)", _m.roll_button.text == "Roll (R)")


func _t_rebind_roll() -> void:
	Hotkeys.set_key("roll", KEY_G)
	_m._apply_hotkey_labels()
	check("rebind: the Roll button says (G)", _m.roll_button.text == "Roll (G)")
	_press(_m, KEY_R)
	await _frames(3)
	check("rebind: R no longer rolls", not _m._awaiting_end_turn and not _m.roll_button.disabled)
	_press(_m, KEY_G)
	await _frames(3)
	check("rebind: G rolls", _m.roll_button.disabled or _m._awaiting_end_turn)


func _t_swap() -> void:
	Hotkeys.reset_defaults()
	var moved: String = Hotkeys.set_key("trade", KEY_U)
	check("swap: taking Undo's U for Trade moves Undo", moved == "undo")
	check("swap: ...onto Trade's old T", Hotkeys.key("trade") == KEY_U and Hotkeys.key("undo") == KEY_T)
	_m._apply_hotkey_labels()
	check("swap: both buttons relabel", _m.trade_button.text == "Trade (U)" and _m.undo_button.text == "Undo (T)")
	Hotkeys.reset_defaults()
	_m._apply_hotkey_labels()


func _t_pause_keys() -> void:
	Hotkeys.set_key("pause_1", KEY_P)
	check("pause: P pauses for Player 1 once bound", _m._pause_key_slot(KEY_P) == 0)
	check("pause: Space does nothing then", _m._pause_key_slot(KEY_SPACE) == -1)
	check("pause: the tutorial says P, not Space Bar", _m._tutorial_key_text("Quick! Press Space Bar!") == "Quick! Press P!")
	Hotkeys.reset_defaults()


func _t_menu() -> void:
	var menu: HotkeysMenu = _m.pause_settings_menu.hotkeys_menu
	var relabels: Array = [0]
	_m.pause_settings_menu.hotkeys_changed.connect(func() -> void: relabels[0] += 1)
	menu.open()
	await _frames(5)
	check("menu: one row per action", menu._buttons.size() == Hotkeys.ACTIONS.size())
	check("menu: shows each key", menu.key_button("roll").text == "R" and menu.key_button("pause_1").text == "Space")
	menu.key_button("undo").pressed.emit()
	await _frames(2)
	check("menu: clicking a key waits for one", menu.key_button("undo").text == "Press a key...")
	await _type(KEY_Z)
	check("menu: pressing Z binds Undo to Z", Hotkeys.key("undo") == KEY_Z and menu.key_button("undo").text == "Z")
	check("menu: the game relabels", relabels[0] >= 1 and _m.undo_button.text == "Undo (Z)")
	menu.key_button("undo").pressed.emit()
	await _type(KEY_R)
	check("menu: taking Roll's R swaps (Roll gets Z)", Hotkeys.key("undo") == KEY_R and Hotkeys.key("roll") == KEY_Z)
	check("menu: ...and says so", menu._note.text.contains("Roll / End Turn"))
	menu.key_button("trade").pressed.emit()
	await _type(KEY_ESCAPE)
	await _frames(3)
	check("menu: Esc cancels (Trade keeps T)", Hotkeys.key("trade") == KEY_T and menu.key_button("trade").text == "T")
	check("menu: ...and the Hot Keys window stays open", menu.visible)
	check("menu: Esc there doesn't open the pause menu", not _m.pause_menu.visible)
	menu.key_button("trade").pressed.emit()
	await _type(KEY_BACKSPACE)
	check("menu: Backspace leaves Trade with no key", Hotkeys.key("trade") == KEY_NONE and _m.trade_button.text == "Trade")
	var reset: Button = null
	for b in menu.find_children("*", "Button", true, false):
		if (b as Button).text == "Reset to Defaults":
			reset = b
	reset.pressed.emit()
	await _frames(2)
	check("menu: Reset puts every key back", Hotkeys.key("trade") == KEY_T and Hotkeys.key("roll") == KEY_R and Hotkeys.key("undo") == KEY_U)
	check("menu: saved for next time", _saved("roll") == KEY_R and _saved("trade") == KEY_T)
	menu.hide()


func _saved(id: String) -> int:
	var cfg := ConfigFile.new()
	cfg.load(Hotkeys.CONFIG_PATH)
	return int(cfg.get_value(Hotkeys.SECTION, id, -1))

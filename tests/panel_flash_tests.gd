extends "res://tests/spell_tests.gd"

# Player panel flashes: money and property changes flash on that player's
# row -- "+$200" / "gained X" in green, "-$8" / "lost X" in red.
# Run: godot --headless --path . res://tests/panel_flash_tests.tscn  (exit 1 on failure)

var _fails: int = 0
var _passes: int = 0
var _m: Node = null


func _ready() -> void:
	_configure_game_state()
	var backup: PackedByteArray = _backup_autosave()
	_m = await _new_main()
	_setup_baseline(_m, "Smite", 1)
	await get_tree().process_frame
	await get_tree().process_frame
	_m._start_money_banner()
	_clear()
	_t_money()
	_t_same_frame_separate()
	_t_property_trade()
	_t_colors()
	_t_undo_quiet()
	await _free_main(_m)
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


func _clear() -> void:
	for row in _m._panel_flash_rows:
		for c in row.get_children():
			row.remove_child(c)
			c.queue_free()


# What's flashing on player `pid`'s row, then clears it.
func _flashes(pid: int) -> Array:
	var out: Array = []
	for c in _m._panel_flash_rows[pid].get_children():
		out.append((c as Label).text)
	return out


func _t_money() -> void:
	_m.players[0].money -= 70
	_m.players[1].money += 70
	_m._flush_panel_flashes()
	check("rent: P1 row shows -$70", _flashes(0) == ["-$70"])
	check("rent: P2 row shows +$70", _flashes(1) == ["+$70"])
	check("rent: P3 row shows nothing", _flashes(2).is_empty())
	_clear()


func _t_same_frame_separate() -> void:
	_m.players[0].money += 200
	_m.players[0].money -= 8
	_m._flush_panel_flashes()
	check("Go + rent in one frame: +$200 and -$8, not +$192", _flashes(0) == ["+$200", "-$8"])
	_clear()


func _t_property_trade() -> void:
	# P2 hands Kentucky Avenue (21) to P3.
	_m.players[1].owned_property_indices.erase(21)
	_m.players[2].owned_property_indices.append(21)
	_m.board.spaces[21].owner_id = 2
	_m._flush_panel_flashes()
	check("property: P2 row shows 'lost Kentucky Avenue'", _flashes(1) == ["lost Kentucky Avenue"])
	check("property: P3 row shows 'gained Kentucky Avenue'", _flashes(2) == ["gained Kentucky Avenue"])
	_clear()


func _t_colors() -> void:
	_m.players[0].money += 10
	_m.players[1].money -= 10
	_m._flush_panel_flashes()
	var g: Label = _m._panel_flash_rows[0].get_child(0)
	var r: Label = _m._panel_flash_rows[1].get_child(0)
	check("colors: gains are green", g.get_theme_color("font_color") == _m.PANEL_FLASH_GAIN)
	check("colors: losses are red", r.get_theme_color("font_color") == _m.PANEL_FLASH_LOSS)
	_clear()


func _t_undo_quiet() -> void:
	_m.players[0].is_ai = false
	_set_context(_m, "own_turn", 1)
	_m._buy_house_or_unmortgage(6)
	_m._flush_panel_flashes()
	_clear()
	_m._on_undo_pressed()
	_m._flush_panel_flashes()
	check("undo: putting money back doesn't flash", _flashes(0).is_empty())

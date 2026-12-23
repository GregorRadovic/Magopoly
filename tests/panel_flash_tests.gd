extends "res://tests/spell_tests.gd"

# Player panel animations: money changes burst on that player's portrait (a
# red slam for "-$8", a green shockwave for "+$200"); property cards fade into
# or out of their hand. No text pops up on the row.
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
	await _t_card_fades()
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
	_m.money_burst_log.clear()


# Any text label popping up on player `pid`'s row (there shouldn't be any).
func _flashes(pid: int) -> Array:
	var out: Array = []
	for c in _m.player_row_frames[pid].find_children("*", "Label", true, false):
		if c.get_parent() != null and c.get_parent().name == "FlashStack":
			out.append((c as Label).text)
	return out


# The money bursts queued for player `pid`, in order.
func _bursts(pid: int) -> Array:
	var out: Array = []
	for e in _m.money_burst_log:
		if int(e[0]) == pid:
			out.append(str(e[1]))
	return out


func _portrait_layers(pid: int) -> int:
	var n: int = 0
	for c in _m.player_portraits[pid].get_children():
		if c.name.begins_with("MoneyBurst"):
			n += 1
	return n


func _t_money() -> void:
	_m.players[0].money -= 70
	_m.players[1].money += 70
	_m._flush_panel_flashes()
	check("rent: P1 portrait bursts -$70", _bursts(0) == ["-$70"])
	check("rent: P2 portrait bursts +$70", _bursts(1) == ["+$70"])
	check("rent: P3 gets nothing", _bursts(2).is_empty() and _flashes(2).is_empty())
	check("rent: money no longer flashes on the row", _flashes(0).is_empty() and _flashes(1).is_empty())
	check("rent: the burst is drawn on the portraits", _portrait_layers(0) == 1 and _portrait_layers(1) == 1)
	_clear()


func _t_same_frame_separate() -> void:
	_m.players[0].money += 200
	_m.players[0].money -= 8
	_m._flush_panel_flashes()
	check("Go + rent in one frame: +$200 and -$8, not +$192", _bursts(0) == ["+$200", "-$8"])
	_clear()


func _t_property_trade() -> void:
	# P2 hands Kentucky Avenue (21) to P3.
	_m.players[1].owned_property_indices.erase(21)
	_m.players[2].owned_property_indices.append(21)
	_m.board.spaces[21].owner_id = 2
	_m._flush_panel_flashes()
	check("property: no 'lost' text on P2's row", _flashes(1).is_empty())
	check("property: no 'gained' text on P3's row", _flashes(2).is_empty())
	check("property: P2's card fades out, P3's fades in", not _m._card_ghost(1, 21).is_empty() and _m._card_fade_in.has("2:21"))
	_clear()


func _t_colors() -> void:
	_m.players[0].money += 10
	_m.players[1].money -= 10
	_m._flush_panel_flashes()
	var gain_kind: bool = false
	var loss_kind: bool = true
	for e in _m.money_burst_log:
		if int(e[0]) == 0:
			gain_kind = bool(e[2])
		if int(e[0]) == 1:
			loss_kind = bool(e[2])
	check("kinds: a gain is a shockwave (gain burst)", gain_kind)
	check("kinds: a loss is a slam (loss burst)", not loss_kind)
	_clear()


func _t_undo_quiet() -> void:
	_m.players[0].is_ai = false
	_set_context(_m, "own_turn", 1)
	_m._buy_house_or_unmortgage(6)
	_m._flush_panel_flashes()
	_clear()
	_m._on_undo_pressed()
	_m._flush_panel_flashes()
	check("undo: putting money back doesn't burst", _bursts(0).is_empty())


func _t_card_fades() -> void:
	_m._card_ghosts.clear()
	_m._card_fade_in.clear()
	_m._flush_panel_flashes()
	var before: String = _m._unowned_deck_count.text
	# P3 hands Kentucky Avenue (21, P3's since _t_property_trade) back to P2.
	_m.players[2].owned_property_indices.erase(21)
	_m.players[1].owned_property_indices.append(21)
	_m.board.spaces[21].owner_id = 1
	_m._flush_panel_flashes()
	check("fade: the loser keeps a fading ghost card", not _m._card_ghost(2, 21).is_empty())
	check("fade: the gainer's card fades in", _m._card_fade_in.has("1:21"))
	var ghost_shown: bool = false
	for g in _m._panel_property_groups(2):
		if (g as Array).has(21):
			ghost_shown = true
	check("fade: the ghost still sits in the loser's stacks", ghost_shown)
	# P2 returns Kentucky Avenue to the bank.
	_m.players[1].owned_property_indices.erase(21)
	_m.board.spaces[21].owner_id = -1
	_m._flush_panel_flashes()
	check("bank: the Unowned count waits while the card starts fading", _m._unowned_deck_count.text == before)
	# Up by the time the card's halfway faded (allowing for a slow machine),
	# while the faded card is still there.
	var up_at: float = -1.0
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(_m.CARD_FADE_SEC * 1000.0) - 50:
		if _m._unowned_deck_count.text == str(int(before) + 1):
			up_at = (Time.get_ticks_msec() - t0) / 1000.0
			break
		await get_tree().process_frame
	check("bank: the Unowned count goes up halfway through (at %.2fs)" % up_at,
		up_at >= _m.CARD_FADE_SEC * 0.45 and up_at < _m.CARD_FADE_SEC * 0.75)
	await get_tree().create_timer(_m.CARD_FADE_SEC * 0.5 + 0.2).timeout
	check("bank: the ghost is gone once faded", _m._card_ghost(1, 21).is_empty() and _m._card_ghost(2, 21).is_empty())
	_clear()

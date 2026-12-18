extends "res://tests/spell_tests.gd"

# Undo button tests (house buying / selling, mortgaging / unmortgaging).
# Run: godot --headless --path . res://tests/undo_tests.tscn
# Prints PASS / FAIL per check; exits 1 if any check fails.
#
# Reuses the spell tests' standard board (see _setup_baseline in
# spell_tests.gd): P1 owns the Light Blue set (6, 8, 9) with 2 houses each,
# St. Charles Place (11) and Reading Railroad (5); everyone has $1500.

var _fails: int = 0
var _passes: int = 0


func _ready() -> void:
	_configure_game_state()
	var backup: PackedByteArray = _backup_autosave()
	for t in [
		"_t_buy_then_undo", "_t_multi_step", "_t_sell_mortgage_unmortgage",
		"_t_haggling_restored", "_t_outland_restored", "_t_roll_closes_window",
		"_t_cast_closes_window", "_t_end_turn_closes_window", "_t_other_change_blocks",
		"_t_only_own_seat", "_t_cancel_purchase_still_undoable", "_t_ai_not_recorded",
		"_t_failed_action_not_recorded", "_t_outland_last_trigger_restored",
	]:
		var m: Node = await _fresh()
		await call(t, m)
		await _free_main(m)
	_restore_autosave(backup)
	print("%d passed, %d failed." % [_passes, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _fresh() -> Node:
	var m: Node = await _new_main()
	_setup_baseline(m, "Smite", 1)
	_set_context(m, "own_turn", 1)
	for i in SEATS:
		m.players[i].is_ai = false
	m._refresh_action_buttons()
	return m


func check(label: String, ok: bool) -> void:
	if ok:
		_passes += 1
		print("PASS  " + label)
	else:
		_fails += 1
		print("FAIL  " + label)


func _undo_live(m: Node) -> bool:
	m._refresh_action_buttons()
	return not m.undo_button.disabled


# --- Tests ------------------------------------------------------------------

func _t_buy_then_undo(m: Node) -> void:
	var p: Node2D = m.players[0]
	check("buy: Undo disabled before anything happens", not _undo_live(m))
	m._buy_house_or_unmortgage(6)
	check("buy: house built ($50)", m.board.spaces[6].house_count == 3 and p.money == 1450)
	check("buy: Undo enabled", _undo_live(m))
	m._on_undo_pressed()
	check("buy: undone -- 2 houses, $1500", m.board.spaces[6].house_count == 2 and p.money == 1500)
	check("buy: Undo disabled again", not _undo_live(m))
	check("buy: undo logged", "Player 1 undid: built a house on Oriental Avenue." in "\n".join(_log_lines(m, 0)))


func _t_multi_step(m: Node) -> void:
	var p: Node2D = m.players[0]
	m._buy_house_or_unmortgage(6)
	m._buy_house_or_unmortgage(8)
	m._sell_house_or_mortgage(5)  # mortgage Reading Railroad
	check("multi: 3 actions applied", m.board.spaces[6].house_count == 3 and m.board.spaces[8].house_count == 3 and m.board.spaces[5].is_mortgaged)
	m._on_undo_pressed()
	check("multi: undo 1 -> railroad unmortgaged", not m.board.spaces[5].is_mortgaged and m.board.spaces[8].house_count == 3)
	m._on_undo_pressed()
	check("multi: undo 2 -> Vermont back to 2", m.board.spaces[8].house_count == 2 and m.board.spaces[6].house_count == 3)
	m._on_undo_pressed()
	check("multi: undo 3 -> all back, $1500", m.board.spaces[6].house_count == 2 and p.money == 1500)
	check("multi: nothing left to undo", not _undo_live(m))


func _t_sell_mortgage_unmortgage(m: Node) -> void:
	var p: Node2D = m.players[0]
	m._sell_house_or_mortgage(9)
	check("sell: house sold for $25", m.board.spaces[9].house_count == 1 and p.money == 1525)
	m._on_undo_pressed()
	check("sell: undone", m.board.spaces[9].house_count == 2 and p.money == 1500)
	m.board.spaces[11].is_mortgaged = true
	m._buy_house_or_unmortgage(11)  # unmortgage St. Charles ($77 or similar)
	var paid: int = 1500 - p.money
	check("unmortgage: St. Charles unmortgaged", not m.board.spaces[11].is_mortgaged and paid > 0)
	m._on_undo_pressed()
	check("unmortgage: undone -- mortgaged again, money back", m.board.spaces[11].is_mortgaged and p.money == 1500)


func _t_haggling_restored(m: Node) -> void:
	var p: Node2D = m.players[0]
	p.haggling_discount_percent = 100
	p.haggling_bank_bonus = true
	m._buy_house_or_unmortgage(6)
	check("haggling: free house + bank pays $50", p.money == 1550 and p.haggling_discount_percent == 0)
	m._on_undo_pressed()
	check("haggling: undo restores money and the unused discount", p.money == 1500 and p.haggling_discount_percent == 100 and p.haggling_bank_bonus)


func _t_outland_restored(m: Node) -> void:
	var p: Node2D = m.players[0]
	m._resolve_simple_landmark(p, "Outland Settlements", 2, 11)  # Level 2: 2 triggers
	var start_triggers: int = int(m._landmarks[0]["triggers"])
	m._buy_house_or_unmortgage(11)
	check("outland: house built on St. Charles, trigger used", m.board.spaces[11].house_count == 1 and int(m._landmarks[0]["triggers"]) == start_triggers - 1)
	m._on_undo_pressed()
	check("outland: undo restores the trigger and the house", m.board.spaces[11].house_count == 0 and int(m._landmarks[0]["triggers"]) == start_triggers and int(m._landmarks[0]["space"]) == 11 and p.money == 1500)


func _t_roll_closes_window(m: Node) -> void:
	m._buy_house_or_unmortgage(6)
	check("roll: Undo live before rolling", _undo_live(m))
	m._perform_roll(3, 4)  # not awaited: the window closes on the first line
	check("roll: rolling ends the undo window", m._undo_stack.is_empty())


func _t_cast_closes_window(m: Node) -> void:
	m._buy_house_or_unmortgage(6)
	m.players[0].spell_hand.assign(["Smite"])
	m._finish_cast(m.players[0], "Smite", 1, func() -> void: pass)
	check("cast: casting a spell ends the undo window", m._undo_stack.is_empty())


func _t_end_turn_closes_window(m: Node) -> void:
	m._buy_house_or_unmortgage(6)
	m._awaiting_end_turn = true
	m._end_turn()
	check("end turn: ending the turn ends the undo window", m._undo_stack.is_empty())


func _t_other_change_blocks(m: Node) -> void:
	m._buy_house_or_unmortgage(6)
	m.players[0].money -= 70  # e.g. paid rent / a trade / a purchase
	m.players[1].money += 70
	check("other change: Undo disabled once anything else changes", not _undo_live(m))
	m._on_undo_pressed()
	check("other change: pressing anyway does nothing", m.board.spaces[6].house_count == 3)


func _t_only_own_seat(m: Node) -> void:
	m._buy_house_or_unmortgage(6)
	m.current_player = 1  # someone else is now the acting seat
	check("seat: another player can't undo P1's change", not _undo_live(m))
	m._on_undo_pressed()
	check("seat: pressing anyway does nothing", m.board.spaces[6].house_count == 3)


func _t_cancel_purchase_still_undoable(m: Node) -> void:
	# P1 sells to afford a purchase, then cancels it: the sale can be undone.
	m._debt_stack.append({"amount": 2000, "creditor": null, "player_id": 0, "cancellable": true, "auto_pay": false, "outcome": ""})
	m._sync_current_debt()
	m._sell_house_or_mortgage(9)
	m._debt_stack.clear()
	m._sync_current_debt()
	check("cancel purchase: sale still undoable", _undo_live(m))
	m._on_undo_pressed()
	check("cancel purchase: undone", m.board.spaces[9].house_count == 2 and m.players[0].money == 1500)


func _t_ai_not_recorded(m: Node) -> void:
	m.players[0].is_ai = true
	m._buy_house_or_unmortgage(6)
	check("ai: Computer players' actions aren't recorded", m._undo_stack.is_empty())


func _t_failed_action_not_recorded(m: Node) -> void:
	m._buy_house_or_unmortgage(26)  # Atlantic Avenue: P3's, not P1's
	check("failed action: nothing recorded", m._undo_stack.is_empty())


func _t_outland_last_trigger_restored(m: Node) -> void:
	var p: Node2D = m.players[0]
	m._resolve_simple_landmark(p, "Outland Settlements", 1, 11)
	m._landmarks[0]["triggers"] = 1  # its last trigger
	var deck_before: int = m._spell_deck.size()
	var hand_before: Array = p.spell_hand.duplicate()
	m._buy_house_or_unmortgage(11)
	check("outland last trigger: landmark used up and removed", m._landmarks.is_empty())
	m._on_undo_pressed()
	check("outland last trigger: undo brings the landmark back", m._landmarks.size() == 1 and int(m._landmarks[0]["triggers"]) == 1 and m.board.spaces[11].house_count == 0)
	check("outland last trigger: deck and hand as before", m._spell_deck.size() == deck_before and p.spell_hand == hand_before)

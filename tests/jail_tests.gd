extends "res://tests/spell_tests.gd"

# Jail rule tests: being sent to jail while already there ADDS the new term.
# Run: godot --headless --path . res://tests/jail_tests.tscn  (exit 1 on failure)

var _fails: int = 0
var _passes: int = 0


func _ready() -> void:
	_configure_game_state()
	var backup: PackedByteArray = _backup_autosave()
	for t in ["_t_knockout_adds", "_t_cramped_cell_adds", "_t_cramped_cell_fresh", "_t_bribe_l2_targets_jailed", "_t_plain_jail_fresh", "_t_debts_kept_when_added"]:
		var m: Node = await _new_main()
		_setup_baseline(m, "Smite", 1)
		_set_context(m, "own_turn", 1)
		await call(t, m)
		await _free_main(m)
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


func _jail(m: Node, pid: int, turns: int) -> void:
	m._send_to_jail(m.players[pid])
	m.players[pid].jail_turns_left = turns


func _t_knockout_adds(m: Node) -> void:
	_jail(m, 1, 2)
	await m._resolve_knockout_punch(m.players[0], 1, 1, 50)
	check("knockout: 2 turns left + 3 = 5", m.players[1].in_jail and m.players[1].jail_turns_left == 5)
	check("knockout: still pays", m.players[1].money == 1450)


func _t_cramped_cell_adds(m: Node) -> void:
	_jail(m, 1, 2)
	await m._resolve_cramped_cell(m.players[0], 2, 1, 50, 4)
	check("cramped cell L2 on jailed: 2 + 4 = 6", m.players[1].jail_turns_left == 6)
	check("cramped cell L2 on jailed: payment attached", m.players[1].cramped_cell_debts.size() == 1)


func _t_cramped_cell_fresh(m: Node) -> void:
	await m._resolve_cramped_cell(m.players[0], 1, 1, 50, 2)
	check("cramped cell L1 on free player: exactly 2", m.players[1].in_jail and m.players[1].jail_turns_left == 2)


func _t_bribe_l2_targets_jailed(m: Node) -> void:
	for pid in [0, 1, 2]:
		_jail(m, pid, 1)
	check("bribe L2: castable even with everyone jailed", m._spell_extra_validation(m.players[0], "Bribe the Guards", 2) == "")
	check("bribe L1: castable when someone is jailed", m._spell_extra_validation(m.players[0], "Bribe the Guards", 1) == "")
	m._resolve_bribe_the_guards(m.players[0], 2, 1)
	check("bribe L2 on jailed: 1 + 3 = 4", m.players[1].jail_turns_left == 4)


func _t_plain_jail_fresh(m: Node) -> void:
	m._send_to_jail(m.players[2])
	check("go to jail: normal 3-turn sentence", m.players[2].in_jail and m.players[2].jail_turns_left == 3)


func _t_debts_kept_when_added(m: Node) -> void:
	await m._resolve_cramped_cell(m.players[0], 1, 1, 50, 2)
	await m._resolve_knockout_punch(m.players[0], 1, 1, 50)
	check("added term keeps the Cramped Cell payment", m.players[1].cramped_cell_debts.size() == 1 and m.players[1].jail_turns_left == 5)

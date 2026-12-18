extends "res://tests/spell_tests.gd"

# Passing highlights: tiles / players whose effect a move triggers by passing
# them light up as the token goes by (main.gd's _pass_targets_for).
# Run: godot --headless --path . res://tests/passing_tests.tscn  (exit 1 on failure)

var _fails: int = 0
var _passes: int = 0


func _ready() -> void:
	_configure_game_state()
	var backup: PackedByteArray = _backup_autosave()
	for t in ["_t_targets", "_t_no_effects_no_flash", "_t_hop_walk_flashes", "_t_roll_walk_flashes", "_t_siren_no_go"]:
		var m: Node = await _new_main()
		_setup_baseline(m, "Smite", 1)
		_set_context(m, "own_turn", 1)
		for i in SEATS:
			m.players[i].is_ai = false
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


# P1 on North Carolina (34) with Go For the Kill; P3 on Park Place (37); P2's
# Toll Road on Mediterranean (1), Ensnaring Roots on Oriental (6); P2 on Spell Shop (2).
func _scene(m: Node) -> Node2D:
	var p1: Node2D = m.players[0]
	p1.current_space = 34
	p1.go_for_the_kill_amount = 100
	m.players[2].current_space = 37
	m._resolve_simple_landmark(m.players[1], "Toll Road", 1, 1)
	m._resolve_simple_landmark(m.players[1], "Ensnaring Roots", 1, 6)
	for i in SEATS:
		m._snap_to_space(m.players[i])
	return p1


func _flashed(m: Node, space: int) -> bool:
	return m.board.spaces[space]._pass_flash != null


func _t_targets(m: Node) -> void:
	var p1: Node2D = _scene(m)
	var t: Array = m._pass_targets_for(p1, 14)
	t.sort()
	check("targets: P3 @3, Go @6, Toll @7, P2 @8, Roots @12", t == [[3, 1, 2], [6, 0, 0], [7, 0, 1], [8, 1, 1], [12, 0, 6]])


func _t_no_effects_no_flash(m: Node) -> void:
	var p1: Node2D = m.players[0]  # on Connecticut (9), no effects
	check("no effects: nothing to highlight", m._pass_targets_for(p1, 7).is_empty())


func _t_hop_walk_flashes(m: Node) -> void:
	var p1: Node2D = _scene(m)
	var base: Vector2 = m.players[2].scale
	var saw_pulse: Array = [false]
	var walking: Array = [true]
	var watch: Callable = func() -> void:
		while walking[0]:
			await get_tree().process_frame
			if walking[0] and m.players[2].scale.x > base.x * 1.05:
				saw_pulse[0] = true
	watch.call()
	await m._move_player(p1, 14)
	walking[0] = false
	check("hop walk: Go, Toll Road and Roots tiles lit", _flashed(m, 0) and _flashed(m, 1) and _flashed(m, 6))
	check("hop walk: tiles with nothing on them stay dark", not _flashed(m, 3) and not _flashed(m, 5))
	check("hop walk: passed player P3 pulsed", saw_pulse[0])


func _t_roll_walk_flashes(m: Node) -> void:
	var p1: Node2D = _scene(m)
	await roll(m, 0, 3, 4, 34)  # 7: passes P3 (37), Go, the Toll Road; lands on Spell Shop... (41 -> 1)
	check("roll walk: Go lit", _flashed(m, 0))
	check("roll walk: Toll Road lit", _flashed(m, 1))
	check("roll walk: Roots out of reach, not lit", not _flashed(m, 6))


func _t_siren_no_go(m: Node) -> void:
	var p1: Node2D = _scene(m)
	m._siren_roll = true
	var t: Array = m._pass_targets_for(p1, 7)
	var has_go: bool = false
	for x in t:
		if x[1] == 0 and x[2] == 0:
			has_go = true
	check("siren's song move: passing Go pays nothing, so Go isn't lit", not has_go)

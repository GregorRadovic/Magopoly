extends "res://tests/spell_tests.gd"

# Browsing buy prompt tests (Unclaimed Wilderness, Pilgrimage -- see
# _offer_property_group in main.gd). Presses the prompt's own buttons the
# way a player would. Run: godot --headless --path . res://tests/buy_group_tests.tscn
# Exits 1 if any check fails.

var _fails: int = 0
var _passes: int = 0


func _ready() -> void:
	_configure_game_state()
	var backup: PackedByteArray = _backup_autosave()
	for t in ["_t_browse_and_buy_any_order", "_t_last_one_is_plain_prompt", "_t_raise_money_cancel_returns", "_t_unclaimed_wilderness_uses_it", "_t_ai_still_sequential"]:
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
	return m


func check(label: String, ok: bool) -> void:
	if ok:
		_passes += 1
		print("PASS  " + label)
	else:
		_fails += 1
		print("FAIL  " + label)


func _frames(n: int = 3) -> void:
	for i in n:
		await get_tree().process_frame


# What the open prompt shows: [property text, "x of y" or ""].
func _shown(m: Node) -> Array:
	var cp = m.confirm_prompt
	return [cp.prompt_label.text, cp._nav_label.text if cp._nav_label.visible else ""]


func _start_group(m: Node, spaces: Array[int]) -> Dictionary:
	var state: Dictionary = {"done": false}
	var buyer: Node2D = m.players[0]
	var run: Callable = func() -> void:
		await m._offer_property_group(buyer, spaces,
			func(sp: int, price: int) -> String: return "Buy %s for $%d?" % [m._property_name(sp), price],
			func(sp: int, price: int) -> void:
				await m._buy_property_via_spell(buyer, sp, price, -1))
		state["done"] = true
	run.call()
	await _frames()
	return state


func _t_browse_and_buy_any_order(m: Node) -> void:
	var cp = m.confirm_prompt
	var st: Dictionary = await _start_group(m, [13, 14, 23])  # States, Virginia, Indiana
	check("browse: prompt open on the first property, 1 of 3", cp.visible and "States Avenue" in _shown(m)[0] and _shown(m)[1] == "1 of 3")
	check("browse: arrows shown", cp._prev_button.visible and cp._next_button.visible)
	cp._on_nav(1)
	await _frames()
	check("browse: ▶ moves to Virginia, 2 of 3", "Virginia Avenue" in _shown(m)[0] and _shown(m)[1] == "2 of 3")
	cp._on_nav(-1)
	await _frames()
	cp._on_nav(-1)
	await _frames()
	check("browse: ◀ wraps round to Indiana, 3 of 3", "Indiana Avenue" in _shown(m)[0] and _shown(m)[1] == "3 of 3")
	cp._on_yes()  # buy Indiana first
	await _frames()
	check("browse: bought Indiana out of order", m.board.spaces[23].owner_id == 0 and m.players[0].money == 1500 - 220)
	check("browse: 2 left, still browsing", _shown(m)[1].ends_with("of 2"))
	cp._on_no()  # decline whichever is showing
	await _frames()
	check("browse: one left -- no arrows, plain prompt", cp.visible and not cp._prev_button.visible and _shown(m)[1] == "")
	cp._on_yes()
	await _frames()
	check("browse: done", st["done"] and not cp.visible)
	var owned: int = 0
	for sp in [13, 14]:
		if m.board.spaces[sp].owner_id == 0:
			owned += 1
	check("browse: exactly one of the other two bought", owned == 1)


func _t_last_one_is_plain_prompt(m: Node) -> void:
	var cp = m.confirm_prompt
	var st: Dictionary = await _start_group(m, [13])
	check("single: plain buy prompt, no arrows", cp.visible and not cp._prev_button.visible)
	check("single: Sell Houses / Mortgage usable meanwhile", m._awaiting_buy_decision and not m.sell_house_mortgage_button.disabled)
	cp._on_no()
	await _frames()
	check("single: declined, nothing bought", st["done"] and m.board.spaces[13].owner_id == -1)


func _t_raise_money_cancel_returns(m: Node) -> void:
	var cp = m.confirm_prompt
	m.players[0].money = 100
	var st: Dictionary = await _start_group(m, [13, 39])  # States $140, Boardwalk $400
	cp._on_nav(1)
	await _frames()
	check("raise: on Boardwalk, 2 of 2", "Boardwalk" in _shown(m)[0])
	cp._on_yes()  # can't afford -> Raise Money
	await _frames()
	check("raise: Raise Money opened", m._in_debt and m._debt_cancellable)
	m._cancel_raise_money()
	await _frames()
	check("raise: Cancel goes back to the same property, still 2 of 2", cp.visible and "Boardwalk" in _shown(m)[0] and _shown(m)[1] == "2 of 2")
	cp._on_no()
	await _frames()
	cp._on_no()
	await _frames()
	check("raise: finished, nothing bought", st["done"] and m.board.spaces[39].owner_id == -1 and m.board.spaces[13].owner_id == -1)


func _t_unclaimed_wilderness_uses_it(m: Node) -> void:
	var cp = m.confirm_prompt
	var st: Dictionary = {"done": false}
	var run: Callable = func() -> void:
		await m._resolve_unclaimed_wilderness(m.players[0], 3, 3)
		st["done"] = true
	run.call()
	await _frames()
	check("wilderness: browsing prompt, 1 of 3, Free Parking note", cp.visible and _shown(m)[1] == "1 of 3" and "Free Parking" in _shown(m)[0])
	var fp: int = m.free_parking_amount
	cp._on_yes()
	await _frames()
	check("wilderness: purchase paid into Free Parking", m.free_parking_amount > fp)
	cp._on_no()
	await _frames()
	cp._on_no()
	await _frames()
	check("wilderness: done", st["done"])


func _t_ai_still_sequential(m: Node) -> void:
	m.players[0].is_ai = true
	var answerer = m.ai_spells
	answerer.reset()
	answerer.scripted = {"confirm": [false, true]}
	var spaces: Array[int] = [13, 14]
	await m._offer_property_group(m.players[0], spaces,
		func(sp: int, price: int) -> String: return "Buy %s?" % m._property_name(sp),
		func(sp: int, price: int) -> void:
			await m._buy_property_via_spell(m.players[0], sp, price, -1))
	check("ai: asked about each in turn, no browsing", answerer.prompts.size() == 2 and m.board.spaces[13].owner_id == -1 and m.board.spaces[14].owner_id == 0)

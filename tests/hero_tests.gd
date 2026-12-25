extends "res://tests/spell_tests.gd"

# Hero tests (heroes.gd). Batch 1, starting properties:
#   Nucky Thomson: Boardwalk.  Kevin McAllister: Illinois Avenue with 1 house,
#   token starts there.  Princess Aurora: a random sky blue and a random pink.
#   Thenardier: both browns, mortgaged.
# Batch 2, other starting bonuses: Richie Rich +$500 and goes first;
#   Schmendrick 6 random spells; Electro Electric Company + 2 Manastones;
#   The Conductor a random railroad + 2 The Cult of Terminus.
# Heroes' bonuses come before Quickstart / BlitzStart's free random
# properties, which never take a hero's property; two players with the same
# hero don't both get the same property.
# Run: godot --headless --path . res://tests/hero_tests.tscn  (exit 1 on failure)

var _fails: int = 0
var _passes: int = 0


func _ready() -> void:
	var backup: PackedByteArray = _backup_autosave()
	for round_i in 5:   # random parts (Aurora, Quickstart): a few games
		await _t_batch1(round_i == 0)
	await _t_blitz()
	await _t_same_hero()
	await _t_batch2(false)
	await _t_batch2(true)
	await _t_no_richie()
	await _t_batch3()
	await _t_batch4()
	await _t_batch5()
	await _t_batch6()
	await _t_batch7()
	await _t_select()
	await _t_ai()
	_configure_game_state()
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


# A fresh game with these heroes in seats 0.., Hero Mode on.
func _game(heroes: Array, quick: bool, blitz: bool = false) -> Node:
	_configure_game_state()
	for i in GameState.player_types.size():
		GameState.player_types[i] = GameState.PlayerType.HUMAN if i < heroes.size() else GameState.PlayerType.DISABLED
	GameState.hero_mode = true
	GameState.quickstart_mode = quick
	GameState.blitzstart_mode = blitz
	var picks: Array[String] = ["", "", "", "", "", "", "", ""]
	for i in heroes.size():
		picks[i] = heroes[i]
	GameState.player_heroes = picks
	var m: Node = MAIN_SCENE.instantiate()
	add_child(m)
	await get_tree().process_frame
	return m


func _owned(m: Node, pid: int) -> Array:
	return m.players[pid].owned_property_indices


func _color_of(m: Node, idx: int) -> String:
	return str(m.board.get_space_info(idx).get("color", ""))


func _no_overlap(m: Node) -> bool:
	var seen: Dictionary = {}
	for p in m.players:
		for idx in p.owned_property_indices:
			if seen.has(idx) or m.board.spaces[idx].owner_id != p.player_id:
				return false
			seen[idx] = true
	return true


func _t_batch1(verbose: bool) -> void:
	var m: Node = await _game(["nucky", "kevin", "aurora", "thenardier"], true)
	var tag: String = "" if verbose else " (again)"
	check("Nucky: owns Boardwalk" + tag, _owned(m, 0).has(39))
	check("Kevin: owns Illinois Avenue with 1 house" + tag, _owned(m, 1).has(24) and m.board.spaces[24].house_count == 1)
	check("Kevin: his token starts on Illinois Avenue" + tag, m.players[1].current_space == 24)
	var sky: int = 0
	var pink: int = 0
	for idx in _owned(m, 2):
		if _color_of(m, idx) == "sky_blue":
			sky += 1
		if _color_of(m, idx) == "pink":
			pink += 1
	check("Aurora: at least a sky blue and a pink" + tag, sky >= 1 and pink >= 1)
	check("Thenardier: both browns, mortgaged" + tag, _owned(m, 3).has(1) and _owned(m, 3).has(3)
		and m.board.spaces[1].is_mortgaged and m.board.spaces[3].is_mortgaged)
	check("Quickstart: 3 random properties on top of each hero's" + tag,
		_owned(m, 0).size() == 1 + 3 and _owned(m, 1).size() == 1 + 3 and _owned(m, 2).size() == 2 + 3 and _owned(m, 3).size() == 2 + 3)
	check("Quickstart: nobody's property is anyone else's" + tag, _no_overlap(m))
	check("others start on Go" + tag, m.players[0].current_space == 0 and m.players[2].current_space == 0)
	await _free_main(m)


func _t_blitz() -> void:
	var m: Node = await _game(["nucky", "kevin", "aurora", "thenardier"], false, true)
	# 4 x 6 random + 6 from these heroes = 30, but the board has 28: the
	# last player dealt comes up short, and everything gets handed out.
	var total: int = 0
	for i in 4:
		total += _owned(m, i).size()
	check("BlitzStart: 6 random properties on top of each hero's, until they run out",
		_owned(m, 0).size() == 7 and _owned(m, 1).size() == 7 and _owned(m, 2).size() == 8
		and total == m._unowned_property_indices().size() + total and m._unowned_property_indices().is_empty())
	check("BlitzStart: heroes keep theirs", _owned(m, 0).has(39) and _owned(m, 1).has(24) and _owned(m, 3).has(1))
	check("BlitzStart: no overlaps", _no_overlap(m))
	await _free_main(m)


func _t_same_hero() -> void:
	var m: Node = await _game(["nucky", "nucky"], false)
	check("same hero: the first Nucky gets Boardwalk", _owned(m, 0).has(39))
	check("same hero: the second doesn't get it too", not _owned(m, 1).has(39) and m.board.spaces[39].owner_id == 0)
	await _free_main(m)


func _count(arr: Array, v: String) -> int:
	var n: int = 0
	for x in arr:
		if x == v:
			n += 1
	return n


func _t_batch2(quick: bool) -> void:
	# Richie in seat 3 (index 2), so "goes first" really moves the start.
	var m: Node = await _game(["schmendrick", "electro", "richie", "conductor"], quick)
	var q: String = " (with Quickstart)" if quick else ""
	var extra_spells: int = 2 if quick else 0
	check("Richie: $500 extra" + q, m.players[2].money == 2000)
	check("Richie: goes first" + q, m.current_player == 2)
	check("Schmendrick: 6 random spells" + q, m.players[0].spell_hand.size() == 6 + extra_spells)
	check("Electro: owns Electric Company" + q, _owned(m, 1).has(12))
	check("Electro: 2 Manastones" + q, _count(m.players[1].spell_hand, "Manastone") >= 2
		and m.players[1].spell_hand.size() == 2 + extra_spells)
	var rr: int = 0
	for idx in _owned(m, 3):
		if idx in [5, 15, 25, 35]:
			rr += 1
	check("Conductor: a railroad" + q, rr >= 1)
	check("Conductor: 2 The Cult of Terminus" + q, _count(m.players[3].spell_hand, "The Cult of Terminus") >= 2
		and m.players[3].spell_hand.size() == 2 + extra_spells)
	# Named spells come out of the deck: all copies are still accounted for.
	var counts: Dictionary = Expansions.deck_counts(GameState.expansions)
	for spell_name in ["Manastone", "The Cult of Terminus"]:
		var held: int = 0
		for p in m.players:
			held += _count(p.spell_hand, spell_name)
		check("deck: %s copies add up%s" % [spell_name, q], held + _count(m._spell_deck, spell_name) == int(counts[spell_name]))
	check("no overlaps" + q, _no_overlap(m))
	await _free_main(m)


func _t_no_richie() -> void:
	var m: Node = await _game(["nucky", "kevin"], false)
	check("no Richie: Player 1 goes first as usual", m.current_player == 0)
	await _free_main(m)


# A clean Hero Mode game at the start of seat 0's turn, everyone on $1500
# with no properties or spells (unless `quick`).
func _clean(heroes: Array) -> Node:
	var m: Node = await _game(heroes, false)
	for p in m.players:
		p.money = 1500
		p.spell_hand.clear()
		p.temp_attunement = {}
		p.current_space = 0
		for idx in p.owned_property_indices:
			m.board.spaces[idx].owner_id = -1
			m.board.spaces[idx].house_count = 0
			m.board.spaces[idx].is_mortgaged = false
		p.owned_property_indices.clear()
	m.current_player = 0
	m._awaiting_end_turn = false
	return m


func _give(m: Node, pid: int, idx: int, houses: int = 0) -> void:
	m.board.spaces[idx].owner_id = pid
	m.board.spaces[idx].house_count = houses
	m.players[pid].owned_property_indices.append(idx)


func _t_batch3() -> void:
	var m: Node = await _clean(["watcher", "ivy", "oppenheimer", "navigator"])
	check("ultimates: one use each to start", m._charges_left(0) == 1 and m._ultimate_state(3) == "ready")
	check("Watcher: not on someone else's turn", m._ultimate_block_reason(1) != "" and m.current_player == 0 and m._ultimate_block_reason(0) == "")
	await m._execute_ultimate(m.players[0], "watcher", 0)
	check("Watcher: drew 3 spells", m.players[0].spell_hand.size() == 3)
	var all3: bool = true
	for c in m.ATTUNABLE_COLORS:
		all3 = all3 and int(m.players[0].temp_attunement.get(c, 0)) == 3
	check("Watcher: +3 Temporary Attunement to every color", all3)
	check("Watcher: used up", m._ultimate_state(0) == "used" and m._ultimate_block_reason(0) == "-")

	m.current_player = 1
	check("Ivy: needs an opponent with spells", m._ultimate_block_reason(1) == "")
	m.players[2].spell_hand.assign(["Smite", "Migraine", "Haggling"])
	await m._execute_ultimate(m.players[1], "ivy", 2)
	check("Ivy: takes the opponent's whole hand", m.players[1].spell_hand.size() == 3 and m.players[2].spell_hand.is_empty())

	check("Oppenheimer: nobody targeting him -> can't use it", m._ultimate_block_reason(2) != "")
	m._spell_stack.append({"id": 77, "caster_id": 3, "spell_name": "Smite", "level": 1, "display_name": "Smite (Level 1)",
		"resolve": Callable(), "target_marks": [{"kind": "player", "id": 2}], "target_text": "", "caster_was_paused": false})
	check("Oppenheimer: a spell on the stack targeting him counts", m._oppenheimer_targets(2) == [3])
	m._spell_stack.clear()
	_give(m, 2, 39)
	m._spell_stack.append({"id": 78, "caster_id": 0, "spell_name": "Smite", "level": 1, "display_name": "Smite (Level 1)",
		"resolve": Callable(), "target_marks": [{"kind": "property", "id": 39}], "target_text": "", "caster_was_paused": false})
	check("Oppenheimer: ... and one targeting his property", m._oppenheimer_targets(2) == [0])
	m._spell_stack.clear()
	m._ongoing.append({"id": 5, "spell": "Lethargy", "level": 1, "caster": 1, "target": 2, "rotations": 1, "rotation_player": 2, "triggers": -1, "data": {}})
	check("Oppenheimer: ... and an ongoing spell on him", m._oppenheimer_targets(2) == [1])
	await m._execute_ultimate(m.players[2], "oppenheimer", 1)
	check("Oppenheimer: they pay him $400", m.players[1].money == 1100 and m.players[2].money == 1900)
	m._ongoing.clear()

	m.current_player = 3
	m.players[3].current_space = 10   # Just Visiting: nothing to decide on landing
	m._awaiting_end_turn = true
	check("Navigator: not after rolling", m._ultimate_block_reason(3) != "")
	m._awaiting_end_turn = false
	check("Navigator: before rolling is fine", m._ultimate_block_reason(3) == "")
	await m._execute_ultimate(m.players[3], "navigator", 10)   # own space = 40
	check("Navigator: own space = 40 spaces, round past Go", m.players[3].current_space == 10 and m.players[3].money == 1700)
	check("Navigator: that was the turn's move (End Turn next)", m._awaiting_end_turn)
	await _free_main(m)


func _t_batch4() -> void:
	var m: Node = await _clean(["shaggy", "bob", "norton", "chirrut"])
	m._spell_deck.assign(["Smite", "Smite", "Smite", "Smite"])
	m._shaggy_check(m.players[0])
	check("Shaggy: a cast before rolling draws a spell", m.players[0].spell_hand.size() == 1)
	m._shaggy_check(m.players[0])
	check("Shaggy: only once per turn", m.players[0].spell_hand.size() == 1)
	m.players[0].shaggy_drew_this_turn = false
	m._awaiting_end_turn = true
	m._shaggy_check(m.players[0])
	check("Shaggy: not after rolling", m.players[0].spell_hand.size() == 1)
	m._awaiting_end_turn = false
	m.players[0].shaggy_drew_this_turn = false
	m.current_player = 1
	m._shaggy_check(m.players[0])
	check("Shaggy: not on someone else's turn", m.players[0].spell_hand.size() == 1)

	m.players[1].is_ai = true
	var ok: bool = await m._buy_property_via_spell(m.players[1], 6, 100, -1)
	check("Bob: buys a property and a half-price house on it", ok and m.board.spaces[6].house_count == 1 and m.players[1].money == 1500 - 100 - 25)
	m.players[1].is_ai = false

	m._send_to_jail(m.players[0])
	await m._process_norton_fees()
	check("Norton: an opponent going to Jail pays him $100", m.players[0].money == 1400 and m.players[2].money == 1600)
	m._send_to_jail(m.players[0])
	await m._process_norton_fees()
	check("Norton: more time for someone already in Jail doesn't count", m.players[0].money == 1400)
	m._send_to_jail(m.players[2])
	await m._process_norton_fees()
	check("Norton: he doesn't pay himself", m.players[2].money == 1600)

	_give(m, 0, 13)
	await roll(m, 3, 2, 2, 9)   # doubles -> 13
	check("Chirrut: no rent landing on an opponent's property with doubles", m.players[3].current_space == 13 and m.players[3].money == 1500)
	await roll(m, 3, 1, 2, 10)   # 3, not doubles -> 13
	check("Chirrut: rent as usual without doubles", m.players[3].money < 1500)
	await _free_main(m)


func _t_batch5() -> void:
	var m: Node = await _clean(["felicie", "strange", "columbus", "phantom"])
	check("Felicie: one +1 and one -1", m._charges_left(0, "plus") == 1 and m._charges_left(0, "minus") == 1)
	check("Felicie: not outside her roll", m._ultimate_block_reason(0) != "")
	m._die1 = 3
	m._die2 = 4
	m._current_roll = 7
	m._roll_in_flight = true
	m._response_window_open = true
	check("Felicie: during her roll", m._ultimate_block_reason(0) == "")
	await m._execute_ultimate(m.players[0], "felicie", 1)
	check("Felicie: +1 to the roll", m._current_roll == 8 and m._charges_left(0, "plus") == 0 and m._ultimate_state(0) == "ready")
	await m._execute_ultimate(m.players[0], "felicie", 2)
	check("Felicie: -1 to the roll, then both used", m._current_roll == 7 and m._ultimate_state(0) == "used")
	m._roll_in_flight = false

	check("Strange: twice", m._charges_left(1) == 2)
	m._spell_stack.append({"id": 90, "caster_id": 3, "spell_name": "Smite", "level": 1, "display_name": "Smite (Level 1)",
		"resolve": Callable(), "target_marks": [], "target_text": "", "caster_was_paused": false})
	check("Strange: a spell on the stack can be countered", m._ultimate_block_reason(1) == "")
	m._spell_deck.assign(["Haggling", "Haggling"])
	await m._execute_ultimate(m.players[1], "strange", 90)
	check("Strange: counters it, its owner draws", m._spell_stack.is_empty() and m.players[3].spell_hand.size() == 1 and m._charges_left(1) == 1)
	m._response_window_open = false

	m.current_player = 0
	m.players[0].current_space = 35
	m._die1 = 1
	m._die2 = 3
	m._current_roll = 4
	m._roll_in_flight = true
	m._response_window_open = true
	check("Colombus: an opponent's roll heading for unowned Boardwalk", m._columbus_target() == 39 and m._ultimate_block_reason(2) == "")
	await m._execute_ultimate(m.players[2], "columbus", 39)
	check("Colombus: claimed (1 use left)", m._columbus_claim.get("space", -1) == 39 and m._charges_left(2) == 1)
	var claimed: bool = await m._columbus_apply(m.players[0], 39, 4)
	check("Colombus: landing there -- no sale, base rent $50 to him", claimed and m.players[0].money == 1450 and m.players[2].money == 1550 and m.board.spaces[39].owner_id == -1)
	await m._execute_ultimate(m.players[2], "columbus", 39)
	m._columbus_refund()
	check("Colombus: a claim the roll doesn't land on gives the use back", m._columbus_claim.is_empty() and m._charges_left(2) == 1)
	m._roll_in_flight = false
	m._response_window_open = false
	m.current_player = 3

	await m._execute_ultimate(m.players[3], "phantom", 0)
	await m._charge_spell_payment(m.players[3], 300, m.players[0], "paid", "owes", true)
	check("Danny: the next payment is $1", m.players[3].money == 1499 and m._charges_left(3) == 1)
	await m._charge_spell_payment(m.players[3], 300, m.players[0], "paid", "owes", true)
	check("Danny: only the next one", m.players[3].money == 1199)
	await _free_main(m)


func _t_batch6() -> void:
	var m: Node = await _clean(["frank", "abed", "smaug", "tigger"])
	_give(m, 1, 6)
	_give(m, 1, 8, 2)
	await roll(m, 0, 1, 2, 3)   # -> 6, no houses
	check("Frank: no rent on a property without houses", m.players[0].current_space == 6 and m.players[0].money == 1500)
	await roll(m, 0, 1, 1, 6)   # doubles -> 8, 2 houses
	check("Frank: rent as usual with houses", m.players[0].money < 1500)

	check("Abed: one color -> +3 to it", m._color_attunement(m.players[1], "sky_blue") == 2 + 3)
	_give(m, 1, 5)
	check("Abed: a second color -> no bonus", m._color_attunement(m.players[1], "sky_blue") == 2)
	m.board.spaces[5].is_mortgaged = true
	check("Abed: mortgaged ones don't count", m._color_attunement(m.players[1], "sky_blue") == 2 + 3)
	for idx in [5, 6, 8]:
		m.board.spaces[idx].owner_id = -1
		m.board.spaces[idx].is_mortgaged = false
	m.players[1].owned_property_indices.clear()
	_give(m, 1, 1)
	_give(m, 1, 11)
	check("Abed: a brown and a pink -> no bonus", m._color_attunement(m.players[1], "brown") == 1)
	m.board.spaces[11].is_mortgaged = true
	check("Abed: mortgage the pink -> +3 Brown", m._color_attunement(m.players[1], "brown") == 1 + 3)

	m.free_parking_amount = 500
	m.players[3].money = 1500
	await roll(m, 3, 4, 6, 10)   # -> Free Parking
	check("Smaug: an opponent takes $200 of the pot, $300 stays", m.players[3].current_space == 20 and m.free_parking_amount == 300)
	m.free_parking_amount = 500
	m.players[2].current_space = 17
	await roll(m, 2, 1, 2, 17)
	check("Smaug: he takes it all himself", m.free_parking_amount == 0)

	m._rolls_this_turn = 0
	m.players[3].consecutive_doubles = 0
	await roll(m, 3, 1, 2, 7)   # -> Just Visiting
	check("Tigger: his first roll counts as doubles (another roll)", not m._awaiting_end_turn and m.players[3].consecutive_doubles == 1)
	await roll(m, 3, 1, 2, 17)   # -> Free Parking
	check("Tigger: the second roll doesn't", m._awaiting_end_turn)
	await _free_main(m)


func _t_batch7() -> void:
	var m: Node = await _clean(["wimpy", "yusei", "legoshi", "milo"])
	m.players[0].is_ai = true
	await m._charge_spell_payment(m.players[0], 300, m.players[1], "paid", "owes", true)
	check("Wimpy: an IOU instead of paying", m.players[0].money == 1500 and m.players[0].iou == {"to": 1, "amount": 300})
	await m._charge_spell_payment(m.players[0], 200, m.players[1], "paid", "owes", true)
	check("Wimpy: with an IOU out, he pays as usual", m.players[0].money == 1300 and m.players[1].money == 1700)
	m._wimpy_repay(m.players[0])
	check("Wimpy: paying it back clears the IOU", m.players[0].money == 1000 and m.players[1].money == 2000 and m.players[0].iou.is_empty())
	m.players[0].is_ai = false

	m.current_player = 1
	_give(m, 1, 1)
	_give(m, 1, 3)
	check("Yusei: two returnable properties", m._ultimate_block_reason(1) == "")
	m._yusei_summon(m.players[1], 1, 3, 6)
	check("Yusei: browns back to the bank, Oriental Avenue taken", m.board.spaces[1].owner_id == -1 and m.board.spaces[3].owner_id == -1
		and m.board.spaces[6].owner_id == 1 and m.players[1].owned_property_indices == [6])

	m.current_player = 2
	m._spell_deck.assign(["Smite", "Smite", "Smite", "Smite"])
	await m._legoshi_buy(m.players[2], 3)
	check("Legoshi: $100 + 3 x $50 for 3 spells", m.players[2].money == 1250 and m.players[2].spell_hand.size() == 3)

	m.players[3].spell_hand.assign(["Haggling"])
	m._milo_translate(m.players[3], 0, "red")
	check("Milo: a spell for +1 Temporary Attunement", m.players[3].spell_hand.is_empty() and int(m.players[3].temp_attunement.get("red", 0)) == 1)
	await _free_main(m)


# The hero screen: no two players with the same hero, Random, unlock order.
func _t_select() -> void:
	check("unlocks: one per level, skipping expansion levels 5, 10, 15...",
		int(Heroes.get_hero("nucky")["unlock_level"]) == 1 and int(Heroes.get_hero("thenardier")["unlock_level"]) == 4
		and int(Heroes.get_hero("richie")["unlock_level"]) == 6 and int(Heroes.get_hero("conductor")["unlock_level"]) == 9
		and int(Heroes.get_hero("watcher")["unlock_level"]) == 11 and int(Heroes.get_hero("milo")["unlock_level"]) == 33)
	check("Edric, Guild Navigator", Heroes.hero_name("navigator") == "Edric" and Heroes.subtitle("navigator") == "Guild Navigator")
	_configure_game_state()
	for i in GameState.player_types.size():
		GameState.player_types[i] = GameState.PlayerType.DISABLED
	GameState.player_types[0] = GameState.PlayerType.HUMAN
	GameState.player_types[1] = GameState.PlayerType.HUMAN
	GameState.player_types[2] = GameState.PlayerType.COMPUTER
	GameState.hero_mode = true
	var hs: Node = load("res://scenes/hero_select.tscn").instantiate()
	add_child(hs)
	await get_tree().process_frame
	check("hero screen: no Coming Soon tiles", hs._boxes.size() == Heroes.LIST.size())
	check("hero screen: the Computer's hero waits for the start", hs._local_picks[2] == "")
	var first: String = ""
	for h in Heroes.LIST:
		if hs._can_pick(h["id"]):
			first = h["id"]
			break
	hs._pick(first)
	check("hero screen: Player 1 picks, then it's Player 2's turn", hs._local_picks[0] == first and hs._active_seat == 1)
	check("hero screen: Player 2 can't take Player 1's hero", not hs._can_pick(first) and hs._boxes[Heroes.LIST.find(Heroes.get_hero(first))].taken_by != "")
	hs._on_random()
	check("hero screen: Random gives Player 2 a different hero", hs._local_picks[1] != "" and hs._local_picks[1] != first)
	var second: String = hs._local_picks[1]
	var other: String = ""
	for h in Heroes.LIST:
		if hs._can_pick(h["id"]) and h["id"] != second:
			other = h["id"]
			break
	hs._pick(other)
	check("hero screen: once everyone has picked, clicking another hero changes the pick", hs._local_picks[1] == other and hs._local_picks[0] == first)
	check("hero screen: Random sits in the grid after the last hero", hs.random_button.get_parent().get_parent() == hs.grid)
	var ai: String = Heroes.default_ai_hero(hs._local_picks)
	check("the Computer gets a hero nobody has", ai != "" and not ai in hs._local_picks)
	var all_but_one: Array = []
	for h in Heroes.LIST:
		all_but_one.append(h["id"])
	var left: String = all_but_one.pop_back()
	check("the Computer gets the last free hero", Heroes.default_ai_hero(all_but_one) == left)
	hs.queue_free()
	await get_tree().process_frame


# Computer players use their heroes' abilities when it's worth it.
func _t_ai() -> void:
	var m: Node = await _clean(["watcher", "ivy", "navigator", "legoshi"])
	for p in m.players:
		p.is_ai = true
	m._spell_deck.assign(["Smite", "Smite", "Smite", "Smite", "Smite", "Smite", "Smite"])
	await m._ai_use_ultimate(m.players[0], "pre_roll")
	check("AI Watcher: uses it before rolling with a small hand", m.players[0].spell_hand.size() == 3 and m._ultimate_state(0) == "used")
	m.current_player = 1
	m.players[0].spell_hand.clear()
	m.players[3].spell_hand.assign(["Smite", "Haggling", "Migraine"])
	await m._ai_use_ultimate(m.players[1], "pre_roll")
	check("AI Ivy: takes a 3-card hand", m.players[1].spell_hand.size() == 3 and m.players[3].spell_hand.is_empty())
	m.current_player = 2
	_give(m, 2, 37)
	m.players[2].current_space = 30
	await m._ai_use_ultimate(m.players[2], "pre_roll")
	check("AI Edric: moves to the property that finishes a set (Boardwalk)", m.players[2].current_space == 39 and m._awaiting_end_turn)
	m._awaiting_end_turn = false
	m.current_player = 3
	m.players[3].money = 1500
	await m._ai_use_ultimate(m.players[3], "pre_roll")
	check("AI Legoshi: buys 2 spells when rich and short of spells", m.players[3].spell_hand.size() == 2 and m.players[3].money == 1300)
	await _free_main(m)

	m = await _clean(["strange", "oppenheimer", "felicie", "columbus", "phantom", "wimpy"])
	for p in m.players:
		p.is_ai = true
	m.current_player = 5
	m._response_window_open = true
	m._spell_stack.append({"id": 50, "caster_id": 5, "spell_name": "Smite", "level": 1, "display_name": "Smite (Level 1)",
		"resolve": Callable(), "target_marks": [{"kind": "player", "id": 0}], "target_text": "", "caster_was_paused": false})
	await m._ai_use_ultimate(m.players[0], "react")
	check("AI Strange: counters a spell aimed at him", m._spell_stack.is_empty() and m._charges_left(0) == 1)
	m._spell_stack.append({"id": 51, "caster_id": 4, "spell_name": "Smite", "level": 1, "display_name": "Smite (Level 1)",
		"resolve": Callable(), "target_marks": [{"kind": "player", "id": 1}], "target_text": "", "caster_was_paused": false})
	await m._ai_use_ultimate(m.players[1], "react")
	check("AI Oppenheimer: charges the player targeting him", m.players[1].money == 1900 and m.players[4].money == 1100)
	m._spell_stack.clear()
	m._response_window_open = false

	m.current_player = 2
	_give(m, 5, 9, 3)
	m.players[2].current_space = 3
	m._die1 = 3
	m._die2 = 3
	m._current_roll = 6
	m._roll_in_flight = true
	m._response_window_open = true
	await m._ai_use_ultimate(m.players[2], "react")
	check("AI Felicie: dodges $300 rent with +1 or -1", m._current_roll != 6 and m._charges_left(2) == 1)
	m._roll_in_flight = false
	m._response_window_open = false

	m.current_player = 0
	m.players[0].current_space = 35
	m._current_roll = 4
	m._roll_in_flight = true
	m._response_window_open = true
	await m._ai_use_ultimate(m.players[3], "react")
	check("AI Colombus: claims Boardwalk as an opponent heads for it", m._columbus_claim.get("space", -1) == 39)
	m._columbus_refund()
	m._roll_in_flight = false
	m._response_window_open = false

	m.players[5].iou = {}
	await m._charge_spell_payment(m.players[5], 300, m.players[0], "paid", "owes", true)
	check("AI Wimpy: writes an IOU for a big payment", m.players[5].iou.get("amount", 0) == 300)
	m.current_player = 5
	m.players[5].money = 1500
	await m._ai_use_ultimate(m.players[5], "pre_roll")
	check("AI Wimpy: pays it back when he can spare it", m.players[5].iou.is_empty() and m.players[5].money == 1200)
	await _free_main(m)

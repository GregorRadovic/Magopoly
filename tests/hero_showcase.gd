extends "res://tests/spell_tests.gd"

# Every hero, played through the real game: real rolls, real spell casts,
# real clicks on the portrait and answers to the real prompts (buttons
# pressed, board tiles clicked). Each hero's scenario checks the outcome.
#
#   godot --headless --path . res://tests/hero_showcase.tscn
#       runs every hero's scenario (exit 1 on failure).
#   godot --path . res://tests/hero_showcase.tscn -- --hero=felicie --record
#       one hero, saving frames, captions and clicks to
#       tests/output/showcase/<hero>/ (tools: make a GIF from them).

const OUT: String = "res://tests/output/showcase/"

var m: Node
var _fails: int = 0
var _passes: int = 0
var _results: Dictionary = {}     # hero -> [[label, ok], ...]
var _hero: String = ""

# Recording.
var _record: bool = false
var _frame: int = 0
var _acc: float = 0.0
var _caption: String = ""
var _frames_meta: Array = []      # per frame: {"c": caption, "p": [x, y] or null, "k": clicked this frame}
var _pointer = null
var _clicked: bool = false
var _rec_on: bool = false


func _ready() -> void:
	var only: String = ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hero="):
			only = a.substr(7)
		elif a == "--record":
			_record = true
	var backup: PackedByteArray = _backup_autosave()
	for h in Heroes.LIST:
		if only != "" and h["id"] != only:
			continue
		_hero = h["id"]
		_results[_hero] = []
		_frame = 0
		_frames_meta = []
		_pointer = null
		if _record:
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + _hero))
		await call("_s_" + _hero)
		if _record:
			var f := FileAccess.open(OUT + _hero + "/meta.json", FileAccess.WRITE)
			f.store_string(JSON.stringify({"frames": _frames_meta, "checks": _results[_hero]}))
			f.close()
		if m != null and is_instance_valid(m):
			await _free_main(m)
		m = null
	_configure_game_state()
	_restore_autosave(backup)
	var f2 := FileAccess.open("res://tests/output/hero_showcase.json", FileAccess.WRITE)
	f2.store_string(JSON.stringify(_results))
	f2.close()
	print("%d passed, %d failed." % [_passes, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func check(label: String, ok: bool) -> void:
	_results[_hero].append([label, ok])
	if ok:
		_passes += 1
		print("PASS  %s: %s" % [_hero, label])
	else:
		_fails += 1
		print("FAIL  %s: %s" % [_hero, label])


func _process(delta: float) -> void:
	if not _record or m == null or not _rec_on:
		return
	_acc += delta
	if _acc < 0.1:
		return
	_acc = 0.0
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png(OUT + "%s/f%04d.png" % [_hero, _frame])
	_frames_meta.append({"c": _caption, "p": _pointer, "k": _clicked})
	_clicked = false
	_frame += 1


# --- helpers -------------------------------------------------------------

func say(text: String, hold: float = 0.0) -> void:
	_caption = text
	if hold > 0.0:
		await wait(hold)


func wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func wait_for(c: Callable, limit: float = 12.0) -> bool:
	var t: float = 0.0
	while not c.call():
		if t > limit:
			return false
		await get_tree().process_frame
		t += get_process_delta_time()
	return true


func point(pos: Vector2) -> void:
	_pointer = [pos.x, pos.y]


func click_mark(pos: Vector2) -> void:
	point(pos)
	_clicked = true


func portrait_pos(pid: int) -> Vector2:
	return m.player_portraits[pid].get_global_rect().position + Vector2(70, 70)


func space_pos(idx: int) -> Vector2:
	return m.board.get_global_transform_with_canvas() * m.board.get_space_center(idx)


func screen_center(c: Control) -> Vector2:
	return c.get_screen_position() + c.size / 2.0


# A fresh game: `heroes` in seats 0.., Hero Mode on. Seats in `ai` are
# Computer players. `clean`: no starting properties/spells, everyone $1500
# on Go (the hero's start bonuses undone) -- for heroes whose ability is
# played during the game.
func setup(heroes: Array, clean: bool = true, ai: Array = []) -> void:
	_configure_game_state()
	for i in GameState.player_types.size():
		GameState.player_types[i] = GameState.PlayerType.DISABLED
	for i in heroes.size():
		GameState.player_types[i] = GameState.PlayerType.COMPUTER if i in ai else GameState.PlayerType.HUMAN
	GameState.hero_mode = true
	var picks: Array[String] = ["", "", "", "", "", "", "", ""]
	for i in heroes.size():
		picks[i] = heroes[i]
	GameState.player_heroes = picks
	_rec_on = false
	m = MAIN_SCENE.instantiate()
	add_child(m)
	await wait(0.4)
	if clean:
		for p in m.players:
			p.money = 1500
			p.spell_hand.clear()
			p.temp_attunement = {}
			for idx in p.owned_property_indices:
				m.board.spaces[idx].owner_id = -1
				m.board.spaces[idx].house_count = 0
				m.board.spaces[idx].is_mortgaged = false
			p.owned_property_indices.clear()
			place(p.player_id, 0)
		m.current_player = 0
		m._awaiting_end_turn = false
	m._update_player_panels()
	# Let the undone start bonuses finish fading before anything is filmed.
	await wait(1.5 if clean else 0.2)
	_rec_on = true


func place(pid: int, idx: int) -> void:
	var p: Node2D = m.players[pid]
	p.current_space = idx
	p.position = m.board.get_space_center(idx) + m.MARKER_OFFSETS[pid]


func give(pid: int, idx: int, houses: int = 0) -> void:
	m.board.spaces[idx].owner_id = pid
	m.board.spaces[idx].house_count = houses
	m.players[pid].owned_property_indices.append(idx)
	m._sort_owned_properties(m.players[pid])
	m._update_player_panels()


func hover_hero(pid: int, on: bool = true) -> void:
	point(portrait_pos(pid))
	m._on_portrait_symbol_hovered("hero", on, Rect2(), pid)


# Starts a roll (not awaited) for whoever's turn it is set to `pid`.
func start_roll(pid: int, d1: int, d2: int) -> void:
	m.current_player = pid
	m._awaiting_end_turn = false
	m._perform_roll(d1, d2)


func roll_done() -> bool:
	return m._awaiting_end_turn or (not m._roll_in_flight and not m._response_window_open and m._current_roll == 0)


func click_portrait(pid: int) -> void:
	click_mark(portrait_pos(pid))
	await wait(0.35)
	m._on_portrait_clicked(pid)
	await wait(0.6)


# Presses the open list picker's button whose text starts with `prefix`.
func press_list(prefix: String) -> bool:
	for b in m.player_picker.button_container.get_children():
		if b is Button and b.text.begins_with(prefix):
			click_mark(screen_center(b))
			await wait(0.6)
			b.pressed.emit()
			return true
	return false


func press_yes() -> void:
	var btn: Control = m.confirm_prompt.get_node_or_null("%YesButton")
	if btn == null:
		for c in m.confirm_prompt.find_children("*", "Button", true, false):
			if (c as Button).text.begins_with("Yes"):
				btn = c
				break
	if btn != null:
		click_mark(screen_center(btn))
	await wait(0.6)
	m.confirm_prompt._on_yes()


func press_no() -> void:
	for c in m.confirm_prompt.find_children("*", "Button", true, false):
		if (c as Button).text.begins_with("No"):
			click_mark(screen_center(c))
			break
	await wait(0.6)
	m.confirm_prompt._on_no()


func pick_player_panel(pid: int) -> void:
	click_mark(portrait_pos(pid))
	await wait(0.6)
	m._player_pick_end(pid)


func click_space(idx: int) -> void:
	click_mark(space_pos(idx))
	await wait(0.6)
	m._on_space_clicked(idx)
	await wait(0.2)


func log_has(start: int, text: String) -> bool:
	for line in _log_lines(m, start):
		if text in line:
			return true
	return false


# --- Batch 1 & 2: start-of-game bonuses ------------------------------------

func _show_start(pid: int, text: String) -> void:
	await say(text, 1.6)
	hover_hero(pid)
	await wait(2.6)
	hover_hero(pid, false)
	await wait(0.6)


func _s_nucky() -> void:
	await setup(["nucky", "kevin"], false)
	await _show_start(0, "Nucky Thomson starts the game owning Boardwalk")
	check("owns Boardwalk at the start", m.board.spaces[39].owner_id == 0 and m.players[0].owned_property_indices == [39])


func _s_kevin() -> void:
	await setup(["nucky", "kevin"], false)
	point(space_pos(24))
	await _show_start(1, "Kevin McAllister: Illinois Avenue with a house -- and his token starts there")
	check("owns Illinois Avenue with 1 house", m.board.spaces[24].owner_id == 1 and m.board.spaces[24].house_count == 1)
	check("his token starts on Illinois Avenue", m.players[1].current_space == 24)


func _s_aurora() -> void:
	await setup(["aurora", "nucky"], false)
	await _show_start(0, "Princess Aurora: a random sky blue and a random pink property")
	var colors: Array = []
	for idx in m.players[0].owned_property_indices:
		colors.append(str(m.board.get_space_info(idx).get("color", "")))
	check("one sky blue and one pink", colors.size() == 2 and "sky_blue" in colors and "pink" in colors)


func _s_thenardier() -> void:
	await setup(["thenardier", "nucky"], false)
	await _show_start(0, "Thenardier: both brown properties, mortgaged")
	check("owns both browns, mortgaged", m.players[0].owned_property_indices == [1, 3]
		and m.board.spaces[1].is_mortgaged and m.board.spaces[3].is_mortgaged)


func _s_richie() -> void:
	await setup(["nucky", "kevin", "richie"], false)
	await _show_start(2, "Richie Rich (Player 3): $2,000 to start -- and he takes the first turn")
	check("starts with $500 extra ($2000)", m.players[2].money == 2000)
	check("goes first", m.current_player == 2)


func _s_schmendrick() -> void:
	await setup(["schmendrick", "nucky"], false)
	await _show_start(0, "Schmendrick starts with 6 random spells (his hand, bottom right)")
	check("starts with 6 spells", m.players[0].spell_hand.size() == 6)


func _s_electro() -> void:
	await setup(["electro", "nucky"], false)
	await _show_start(0, "Electro: Electric Company and 2 Manastones")
	check("owns Electric Company", m.players[0].owned_property_indices == [12])
	check("has 2 Manastones", m.players[0].spell_hand.count("Manastone") == 2)


func _s_conductor() -> void:
	await setup(["conductor", "nucky"], false)
	await _show_start(0, "The Conductor: a random railroad and 2 copies of The Cult of Terminus")
	var idx: int = m.players[0].owned_property_indices[0] if m.players[0].owned_property_indices.size() == 1 else -1
	check("owns one railroad", idx in [5, 15, 25, 35])
	check("has 2 The Cult of Terminus", m.players[0].spell_hand.count("The Cult of Terminus") == 2)


# --- Batch 3: ultimates ------------------------------------------------------

func _s_watcher() -> void:
	await setup(["watcher", "smaug"])
	m._spell_deck.assign(["Smite", "Haggling", "Divination", "Migraine", "Threaten"])
	await say("Watcher's turn. The gold star: her ultimate is ready", 1.5)
	await say("She clicks her portrait...")
	await click_portrait(0)
	await say("...and confirms Divinity")
	await press_yes()
	await say("3 spells drawn, +3 Temporary Attunement to every color (the spiral)", 1.0)
	point(m.player_portraits[0].symbol_rect("attunement").get_center())
	m._on_portrait_symbol_hovered("attunement", true, Rect2(), 0)
	await wait(2.4)
	m._on_portrait_symbol_hovered("attunement", false, Rect2(), 0)
	check("drew 3 spells", m.players[0].spell_hand.size() == 3)
	var ok: bool = true
	for c in m.ATTUNABLE_COLORS:
		ok = ok and int(m.players[0].temp_attunement.get(c, 0)) == 3
	check("+3 Temporary Attunement to every color", ok)
	check("used up (once per game)", m._ultimate_state(0) == "used")
	await say("Once per game: the star is gone", 1.5)


func _s_ivy() -> void:
	await setup(["ivy", "smaug"])
	m.players[1].spell_hand.assign(["Smite", "Threaten", "Divination", "Haggling"])
	m._update_player_panels()
	await say("Player 2 holds 4 spells (x4)", 1.5)
	await say("Poison Ivy clicks her portrait on her turn")
	await click_portrait(0)
	await say("Deadly Seductress: she picks Player 2")
	await pick_player_panel(1)
	await say("Player 2 hands over their whole hand -- nobody can respond", 2.5)
	check("took all 4 spells", m.players[0].spell_hand.size() == 4 and m.players[1].spell_hand.is_empty())
	check("used up", m._ultimate_state(0) == "used")


func _s_oppenheimer() -> void:
	await setup(["oppenheimer", "smaug"])
	m.players[1].is_ai = true
	m.players[0].spell_hand.assign(["Haggling", "Smite"])
	m.players[1].spell_hand.assign(["Snatch Purse"])
	m.players[1].temp_attunement = {"orange": 3}
	m.current_player = 1
	m._update_player_panels()
	await say("Player 2's turn: they cast Snatch Purse at Oppenheimer", 0.5)
	var p2: Node2D = m.players[1]
	var color: String = str(SpellData.SPELLS["Snatch Purse"]["color"])
	p2.temp_attunement[color] = 3
	m._ai_cast_spell(p2, 0, 1, {"answers": {"pick": [0]}}, false)
	await wait_for(func() -> bool: return m._response_window_open and not m._spell_stack.is_empty(), 8.0)
	await wait(0.4)
	await say("While it's on the stack, he clicks his portrait")
	await click_portrait(0)
	await say("Nuclear Deterrent: he picks the player targeting him")
	await pick_player_panel(1)
	await say("Player 2 pays him $400", 1.5)
	check("Player 2 paid $400", m.players[1].money == 1100 and m.players[0].money == 1900)
	await wait_for(func() -> bool: return m._spell_stack.is_empty() and not m._response_window_open, 10.0)
	await say("(Then the Snatch Purse goes ahead -- the ultimate doesn't counter it)", 1.5)
	check("used up", m._ultimate_state(0) == "used")


func _s_navigator() -> void:
	await setup(["navigator", "smaug"])
	place(0, 10)
	await say("Edric's turn, before rolling. He clicks his portrait", 0.8)
	await click_portrait(0)
	await say("Guild Navigator: instead of rolling, he clicks where to go -- Free Parking, 10 spaces")
	await click_space(20)
	await wait_for(func() -> bool: return m._awaiting_end_turn, 10.0)
	await say("He moves exactly there. That was his move: End Turn next", 2.0)
	check("moved 10 spaces to Free Parking", m.players[0].current_space == 20)
	check("no roll this turn (End Turn)", m._awaiting_end_turn)
	check("used up", m._ultimate_state(0) == "used")


# --- Batch 4: triggered ------------------------------------------------------

func _s_shaggy() -> void:
	await setup(["shaggy", "smaug"])
	m._spell_deck.assign(["Smite", "Haggling", "Threaten", "Migraine"])
	m.players[0].spell_hand.assign(["Divination"])
	m.players[0].temp_attunement = {"sky_blue": 1}
	m._update_player_panels()
	await say("Shaggy's turn, before rolling: he casts Divination from his hand", 0.8)
	var card: Control = null
	var fan = m.get("_hand_fan")
	if fan != null and fan.has_method("card_holders") and not fan.card_holders().is_empty():
		card = fan.card_holders()[0]
		click_mark(screen_center(card))
	await wait(0.5)
	var start: int = m._log_buffer.length()
	m._begin_spell_cast(0, 0)
	await wait(0.9)
	await say("Level 1")
	click_mark(Vector2(960, 540))
	await wait(0.4)
	m.spell_level_picker.level_chosen.emit(1)
	m.spell_level_picker.hide()
	await wait(0.3)
	await say("Preroll Connoisseur: casting before the roll draws him a spell", 0.5)
	await wait_for(func() -> bool: return m._spell_stack.is_empty() and not m._response_window_open, 10.0)
	await wait(1.4)
	check("drew a spell for casting before rolling", log_has(start, "Preroll Connoisseur") and m.players[0].shaggy_drew_this_turn)
	m.players[0].spell_hand.append("Divination")
	m.players[0].temp_attunement["sky_blue"] = 1
	var before: int = m.players[0].spell_hand.size()
	await say("A second cast the same turn: no extra draw (once per turn)", 0.3)
	await m._ai_cast_spell(m.players[0], m.players[0].spell_hand.find("Divination"), 1, {}, false)
	await wait_for(func() -> bool: return m._spell_stack.is_empty() and not m._response_window_open, 10.0)
	await wait(1.0)
	check("only once per turn", m._log_buffer.count("Preroll Connoisseur") == 1)


func _s_bob() -> void:
	await setup(["bob", "smaug"])
	place(0, 3)
	await say("Bob rolls 3 -- onto Oriental Avenue, unowned", 0.2)
	start_roll(0, 1, 2)
	await wait_for(func() -> bool: return m.confirm_prompt.visible, 12.0)
	await wait(0.5)
	await say("He buys it ($100)...")
	await press_yes()
	await wait_for(func() -> bool: return m.confirm_prompt.visible, 5.0)
	await wait(0.6)
	await say("...and the Builder offers a house on it for half price ($25)")
	await press_yes()
	await wait_for(func() -> bool: return m._awaiting_end_turn, 8.0)
	await say("A house right away -- no color set needed", 2.0)
	check("bought Oriental Avenue", m.board.spaces[6].owner_id == 0)
	check("a house on it for $25", m.board.spaces[6].house_count == 1 and m.players[0].money == 1500 - 100 - 25)


func _s_norton() -> void:
	await setup(["norton", "smaug"])
	place(1, 27)
	await say("Player 2 rolls 3 -- straight onto Go To Jail", 0.2)
	start_roll(1, 1, 2)
	await wait_for(func() -> bool: return m._awaiting_end_turn, 12.0)
	await say("Prison Warden: they pay Samuel Norton $100", 2.2)
	check("jailed opponent paid him $100", m.players[1].in_jail and m.players[1].money == 1400 and m.players[0].money == 1600)


func _s_chirrut() -> void:
	await setup(["chirrut", "smaug"])
	give(1, 16, 3)
	place(0, 12)
	await say("Player 2 owns St. James Place with 3 houses ($550 rent)", 1.2)
	await say("Chirrut rolls double 2s -- right onto it")
	start_roll(0, 2, 2)
	await wait_for(func() -> bool: return m.players[0].current_space == 16 and (m._awaiting_end_turn or not m._roll_in_flight), 12.0)
	await wait(0.6)
	await say("One with the Force: doubles, so he pays nothing", 2.2)
	check("paid no rent landing with doubles", m.players[0].money == 1500 and m.players[0].current_space == 16)


# --- Batch 5: two uses -------------------------------------------------------

func _s_felicie() -> void:
	await setup(["felicie", "smaug"])
	give(1, 15)
	give(1, 16, 3)
	place(0, 4)
	await say("Felicie: x2 on her star -- a +1 and a -1, once each", 1.6)
	await say("She rolls 5 -- heading for Connecticut Avenue")
	start_roll(0, 2, 3)
	await wait_for(func() -> bool: return m._response_window_open, 8.0)
	await wait(0.3)
	await say("While the roll is moving she clicks her portrait")
	await click_portrait(0)
	await say("+1: the roll becomes 6")
	await press_list("+1")
	await wait_for(func() -> bool: return m._awaiting_end_turn, 12.0)
	await say("Just Visiting instead. One use left (no x2)", 1.8)
	check("+1 changed the roll (landed on 10)", m.players[0].current_space == 10)
	m._rolls_this_turn = 0
	await say("Later: she rolls 6 -- into St. James Place, 3 houses ($550)")
	start_roll(0, 2, 4)
	await wait_for(func() -> bool: return m._response_window_open, 8.0)
	await wait(0.3)
	await say("Portrait again: only -1 is left")
	await click_portrait(0)
	await press_list("-1")
	await wait_for(func() -> bool: return m._awaiting_end_turn, 12.0)
	await say("-1: Pennsylvania Railroad, $25 instead. Both used", 2.0)
	check("-1 changed the roll (landed on 15)", m.players[0].current_space == 15 and m.players[0].money == 1475)
	check("both used", m._ultimate_state(0) == "used")


func _s_strange() -> void:
	await setup(["strange", "smaug"])
	m.players[1].is_ai = true
	m.players[0].spell_hand.assign(["Haggling", "Smite"])
	m.players[1].spell_hand.assign(["Snatch Purse"])
	m._spell_deck.assign(["Threaten", "Migraine"])
	var p2: Node2D = m.players[1]
	p2.temp_attunement[str(SpellData.SPELLS["Snatch Purse"]["color"])] = 3
	m.current_player = 1
	m._update_player_panels()
	await say("Doctor Strange: two uses (x2). Player 2 casts Snatch Purse at him", 0.3)
	m._ai_cast_spell(p2, 0, 1, {"answers": {"pick": [0]}}, false)
	await wait_for(func() -> bool: return m._response_window_open and not m._spell_stack.is_empty(), 8.0)
	await wait(0.4)
	await say("He clicks his portrait")
	await click_portrait(0)
	await say("Rewinding Fate: he counters the Snatch Purse")
	await press_list("Player 2")
	await say("Countered -- and its owner, Player 2, draws a spell. One use left", 2.4)
	check("Snatch Purse countered (his spells are safe)", m._spell_stack.is_empty() and m.players[0].spell_hand.size() == 2)
	check("Player 2 drew a spell", m.players[1].spell_hand.size() == 1)
	check("one use left", m._charges_left(0) == 1)


func _s_columbus() -> void:
	await setup(["columbus", "smaug"])
	place(1, 35)
	await say("Colombus: two uses (x2). Player 2 rolls 4 -- toward Boardwalk, unowned", 0.2)
	start_roll(1, 1, 3)
	await wait_for(func() -> bool: return m._response_window_open, 8.0)
	await wait(0.3)
	await say("As the roll moves, he clicks his portrait")
	await click_portrait(0)
	await say("Claiming Lands: he claims Boardwalk")
	await press_yes()
	await wait_for(func() -> bool: return m._awaiting_end_turn, 12.0)
	check("no buy prompt for Player 2", not m.confirm_prompt.visible)
	await say("Player 2 can't buy it -- they pay him its base rent, $50", 2.2)
	check("no purchase", m.board.spaces[39].owner_id == -1 and m.players[1].owned_property_indices.is_empty())
	check("paid $50 base rent", m.players[1].money == 1450 and m.players[0].money == 1550)
	check("one use left", m._charges_left(0) == 1)


func _s_phantom() -> void:
	await setup(["phantom", "smaug"])
	give(1, 39, 4)
	place(0, 33)
	await say("Player 2's Boardwalk has 4 houses ($1,700 rent). Danny is 6 away", 1.4)
	await say("He clicks his portrait: Intangible")
	await click_portrait(0)
	await press_yes()
	await say("Now he rolls 6...")
	start_roll(0, 2, 4)
	await wait_for(func() -> bool: return m._awaiting_end_turn, 12.0)
	await say("...lands on Boardwalk and pays just $1", 2.2)
	check("paid $1 instead of $1700", m.players[0].money == 1499 and m.players[1].money == 1501)
	check("one use left", m._charges_left(0) == 1)


# --- Batch 6: static -----------------------------------------------------------

func _s_frank() -> void:
	await setup(["frank", "smaug"])
	give(1, 6)
	give(1, 8)
	give(1, 9)
	give(1, 16, 2)
	place(0, 4)
	await say("Player 2 owns all three sky blues (no houses). Frank rolls 5", 0.2)
	start_roll(0, 2, 3)
	await wait_for(func() -> bool: return m._awaiting_end_turn, 12.0)
	await say("Hobo: no houses there, so he pays nothing", 1.8)
	check("no rent without houses", m.players[0].current_space == 9 and m.players[0].money == 1500)
	m._rolls_this_turn = 0
	await say("St. James Place has 2 houses -- he rolls 7 onto it")
	start_roll(0, 3, 4)
	await wait_for(func() -> bool: return m._awaiting_end_turn, 12.0)
	await say("Houses: he pays the rent as usual ($200)", 1.8)
	check("rent as usual with houses", m.players[0].money == 1300)


func _s_abed() -> void:
	await setup(["abed", "smaug"])
	give(0, 6)
	give(0, 8)
	m.players[0].spell_hand.assign(["Divination"])
	m._spell_deck.assign(["Smite", "Haggling", "Threaten", "Migraine", "Taxes"])
	m._update_player_panels()
	await say("Abed owns only sky blues: 2 Attunement from them, +3 Hyperfocused = 5", 1.6)
	check("5 Sky Blue Attunement", m._color_attunement(m.players[0], "sky_blue") == 5)
	await say("So he can cast Divination at Level 3")
	var start: int = m._log_buffer.length()
	m._begin_spell_cast(0, 0)
	await wait(0.9)
	click_mark(Vector2(960, 540))
	await wait(0.4)
	m.spell_level_picker.level_chosen.emit(3)
	m.spell_level_picker.hide()
	await wait_for(func() -> bool: return m._spell_stack.is_empty() and not m._response_window_open, 10.0)
	await wait(1.0)
	check("cast Divination at Level 3", log_has(start, "Divination at Level 3"))
	await say("He also owns a pink: two colors, no bonus", 0.3)
	give(0, 11)
	await wait(1.4)
	check("a second color: no bonus", m._color_attunement(m.players[0], "sky_blue") == 2)
	await say("He mortgages the pink -- mortgaged properties don't count", 0.3)
	m.board.spaces[11].is_mortgaged = true
	m._update_player_panels()
	await wait(1.6)
	check("mortgaged pink ignored: +3 Sky Blue again", m._color_attunement(m.players[0], "sky_blue") == 5)


func _s_smaug() -> void:
	await setup(["smaug", "nucky"])
	m.free_parking_amount = 500
	place(1, 17)
	m._update_player_panels()
	await say("Free Parking holds $500. Player 2 rolls 3 onto it", 0.2)
	start_roll(1, 1, 2)
	await wait_for(func() -> bool: return m._awaiting_end_turn, 12.0)
	await say("Hoarder: they only get $200 -- $300 stays in the pot", 2.0)
	check("opponent took only $200", m.players[1].money == 1700 and m.free_parking_amount == 300)
	m._rolls_this_turn = 0
	place(0, 17)
	await say("Smaug himself takes all of it")
	start_roll(0, 1, 2)
	await wait_for(func() -> bool: return m._awaiting_end_turn, 12.0)
	await wait(1.0)
	check("Smaug takes the whole pot", m.players[0].money == 1800 and m.free_parking_amount == 0)


func _s_tigger() -> void:
	await setup(["tigger", "nucky"])
	place(0, 7)
	m._rolls_this_turn = 0
	await say("Tigger rolls 1 + 2 -- not doubles...", 0.2)
	start_roll(0, 1, 2)
	await wait_for(func() -> bool: return not m._roll_in_flight and m._current_roll == 0 or m._awaiting_end_turn, 12.0)
	await wait(0.8)
	await say("...but Hyperactive: his first roll counts as doubles. Roll again!", 1.6)
	check("first roll counts as doubles (no End Turn yet)", not m._awaiting_end_turn and m.players[0].current_space == 10)
	await say("Second roll (4 + 6): a normal roll")
	start_roll(0, 4, 6)
	await wait_for(func() -> bool: return m._awaiting_end_turn, 12.0)
	await say("Now it's End Turn", 1.5)
	check("second roll is normal", m._awaiting_end_turn and m.players[0].current_space == 20)


# --- Batch 7: repeatable --------------------------------------------------------

func _s_wimpy() -> void:
	await setup(["wimpy", "smaug"])
	give(1, 37, 2)
	place(0, 33)
	await say("Player 2's Park Place has 2 houses ($500). Wimpy rolls 4 onto it", 0.2)
	start_roll(0, 1, 3)
	await wait_for(func() -> bool: return m.confirm_prompt.visible, 12.0)
	await wait(0.5)
	await say("I'll Pay You Back: an IOU instead of paying now")
	await press_yes()
	await wait_for(func() -> bool: return m._awaiting_end_turn, 8.0)
	check("IOU for $500, nothing paid", m.players[0].money == 1500 and m.players[0].iou == {"to": 1, "amount": 500})
	await say("His portrait shows the IOU (and no gold star until it's paid)", 0.3)
	hover_hero(0)
	await wait(2.6)
	hover_hero(0, false)
	await say("Later he clicks his portrait to pay it back")
	await click_portrait(0)
	await press_yes()
	await say("Paid: the IOU is gone and the ability is back", 2.0)
	check("paid back, IOU cleared", m.players[0].money == 1000 and m.players[1].money == 2000 and m.players[0].iou.is_empty())


func _s_yusei() -> void:
	await setup(["yusei", "smaug"])
	give(0, 1)
	give(0, 3)
	give(0, 6)
	await say("Yusei owns Mediterranean ($60), Baltic ($60) and Oriental ($100)", 1.4)
	await say("Synchro Summoner: he clicks his portrait")
	await click_portrait(0)
	await say("He returns Oriental and Baltic to the bank ($160 together)...")
	await click_space(6)
	await wait(0.4)
	await click_space(3)
	await wait(0.4)
	await say("...and takes a property worth up to $160: St. Charles Place ($140)")
	await click_space(11)
	await wait(1.6)
	check("Oriental and Baltic back to the bank", m.board.spaces[6].owner_id == -1 and m.board.spaces[3].owner_id == -1)
	check("took St. Charles Place", m.board.spaces[11].owner_id == 0 and m.players[0].owned_property_indices.size() == 2)
	await say("No limit on uses -- the star stays", 1.2)


func _s_legoshi() -> void:
	await setup(["legoshi", "smaug"])
	m._spell_deck.assign(["Smite", "Haggling", "Threaten", "Migraine", "Taxes", "Divination"])
	await say("Legoshi clicks his portrait: Black Market", 0.3)
	await click_portrait(0)
	await say("$100 to get in")
	await press_yes()
	for k in 3:
		await wait(0.5)
		await say("Pay $50 for a spell? (%d of 10) -- yes" % (k + 1))
		await press_yes()
	await wait(0.5)
	await say("Pay $50 for a spell? (4 of 10) -- he stops here")
	await press_no()
	await say("Paid $100 + 3 x $50 = $250 for 3 spells", 2.2)
	check("paid $250 for 3 spells", m.players[0].money == 1250 and m.players[0].spell_hand.size() == 3)


func _s_milo() -> void:
	await setup(["milo", "smaug"])
	m.players[0].spell_hand.assign(["Haggling", "Smite"])
	m._update_player_panels()
	await say("Milo clicks his portrait: Translator", 0.3)
	await click_portrait(0)
	await say("He discards Haggling...")
	click_mark(Vector2(900, 540))
	await wait(0.6)
	m.card_picker.card_chosen.emit(0)
	m.card_picker.hide()
	await wait(0.6)
	await say("...for 1 Temporary Attunement of his choice: Red")
	await press_list("Red")
	await wait(0.4)
	point(m.player_portraits[0].symbol_rect("attunement").get_center())
	m._on_portrait_symbol_hovered("attunement", true, Rect2(), 0)
	await say("+1 Red Temporary Attunement", 2.2)
	check("discarded a spell for +1 Red", m.players[0].spell_hand == ["Smite"] and int(m.players[0].temp_attunement.get("red", 0)) == 1)

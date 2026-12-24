extends "res://tests/spell_tests.gd"

# Hand tests:
#  - your hand is always on show, fanned, in the hand panel at the bottom
#    right (main.gd's "Spell hands"): it shows the right cards, a click on a
#    card starts casting it, and in a trade a click adds it to the offer /
#    takes it back out; the face-down pile on your Players row does nothing;
#    with two humans at one screen, name tabs switch between their hands.
#  - clicking outside an optional full-screen card picker closes it and takes
#    the blur down, so the game takes clicks again (it used to stay blurred
#    and unclickable).
# Clicks are real mouse events, sent the way a mouse's are.
# Run: godot --headless --path . res://tests/hand_view_tests.tscn  (exit 1 on failure)

var _fails: int = 0
var _passes: int = 0
var _m: Node


func _ready() -> void:
	_configure_game_state()
	var backup: PackedByteArray = _backup_autosave()
	_m = await _new_main()
	_setup_baseline(_m, "Smite", 1)
	_set_context(_m, "own_turn", 1)
	_m.players[0].is_ai = false
	_m.players[0].spell_hand.assign(["Smite", "Divination", "Haggling"])
	_m._update_player_panels()
	await _frames(10)
	await _t_hand_shown()
	await _t_hover_stays_under_popups()
	await _t_pile_not_clickable()
	await _t_click_casts()
	await _t_trade_click_offers()
	await _t_two_humans_tabs()
	await _t_picker_outside_click()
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


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


# A real left click (press + release) at a spot in the game's 1920x1080
# layout. The window may be scaled (headless runs use a tiny one), so the
# spot goes through the window's transform first, as a real mouse's would.
func _click_at(pos: Vector2) -> void:
	var w: Vector2 = get_tree().root.get_final_transform() * pos
	var move := InputEventMouseMotion.new()
	move.position = w
	move.global_position = w
	get_tree().root.push_input(move)
	await _frames(2)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = w
		ev.global_position = w
		get_tree().root.push_input(ev)
		await _frames(2)


# The middle of the visible part of card k in the hand (its left edge is
# covered by nothing; its right part by the next card).
func _card_spot(k: int) -> Vector2:
	var holder: Control = _m._hand_fan.card_holders()[k]
	var r: Rect2 = holder.get_global_rect()
	return Vector2(r.position.x + r.size.x * 0.35, r.position.y + r.size.y * 0.5)


func _t_hand_shown() -> void:
	check("hand: the panel shows player 1's hand", _m._hand_owner == 0)
	check("hand: one card per spell", _m._hand_fan.card_holders().size() == 3)
	check("hand: the panel sits below the Players panel",
		_m.hand_panel.get_global_rect().position.y >= ($"/root".get_node(str(_m.get_path())).get_node("UI/PlayersPanel") as Control).get_global_rect().end.y)


func _t_hover_stays_under_popups() -> void:
	var holder: Control = _m._hand_fan.card_holders()[0]
	var w: Vector2 = get_tree().root.get_final_transform() * _card_spot(0)
	var move := InputEventMouseMotion.new()
	move.position = w
	move.global_position = w
	get_tree().root.push_input(move)
	await _frames(10)
	check("hover: the hovered card is drawn in front of its neighbours", holder.get_index() == holder.get_parent().get_child_count() - 1)
	check("hover: ...but not lifted over popups (no z_index boost)", holder.z_index == 0 and holder.scale.x > 1.0)
	var away: Vector2 = get_tree().root.get_final_transform() * Vector2(400, 400)
	move = InputEventMouseMotion.new()
	move.position = away
	move.global_position = away
	get_tree().root.push_input(move)
	await get_tree().create_timer(0.2).timeout   # the shrink takes 0.1s
	check("hover: moving off puts it back in its place", holder.get_index() == 0 and is_equal_approx(holder.scale.x, 1.0))


func _t_pile_not_clickable() -> void:
	var pile: Control = _m.player_row_frames[0].find_child("HandCard", true, false)
	check("pile: the face-down card is still on the row", pile != null)
	check("pile: clicking it does nothing", pile != null and pile.mouse_filter == Control.MOUSE_FILTER_IGNORE)


func _t_click_casts() -> void:
	await _click_at(_card_spot(0))
	await _frames(5)
	# Casting starts with the level picker (the card and a button per level).
	check("click: clicking a card in your hand starts casting it", _m.spell_level_picker.visible)
	if _m.spell_level_picker.visible:
		_m.spell_level_picker.hide()   # backs out of the cast
	await _frames(10)
	check("click: backing out keeps the card in hand", _m.players[0].spell_hand.size() == 3)


func _t_trade_click_offers() -> void:
	_m._trading = true
	_m._trader1 = 0
	_m._trader2 = 1
	_m._trade_proposer = 0
	_m._trade1_spells_offered.clear()
	_m._update_player_panels()
	await _frames(5)
	await _click_at(_card_spot(1))
	await _frames(3)
	check("trade: clicking a card offers it", _m._trade1_spells_offered.has(1))
	_m._update_player_panels()
	await _frames(3)
	check("trade: an offered card is outlined", _m._hand_fan._shown[1][2] == true)
	await _click_at(_card_spot(1))
	await _frames(3)
	check("trade: clicking it again takes it back", not _m._trade1_spells_offered.has(1))
	_m._trading = false
	_m._update_player_panels()
	await _frames(3)


func _t_two_humans_tabs() -> void:
	_m.players[2].is_ai = false
	_m.players[2].spell_hand.assign(["Taxes", "Sinkhole"])
	_m._update_player_panels()
	await _frames(5)
	check("tabs: two humans here -> two name tabs", _m._hand_tabs.get_child_count() == 2)
	var tab: Button = _m._hand_tabs.get_child(1)
	tab.pressed.emit()
	await _frames(3)
	check("tabs: switching shows player 3's hand", _m._hand_owner == 2 and _m._hand_fan.card_holders().size() == 2)
	_m.players[2].is_ai = true
	_m._update_player_panels()
	await _frames(3)
	check("tabs: back to one human -> no tabs, their hand", _m._hand_tabs.get_child_count() == 0 and _m._hand_owner == 0)


func _t_picker_outside_click() -> void:
	var picker: PopupPanel = _m.card_picker
	var icon: Texture2D = load(SpellData.SPELLS["Smite"]["icon"])
	picker.open("Pick one", [{"index": 0, "icon": icon}, {"index": 1, "icon": icon}], false, "", -2, false, true)
	await _frames(10)
	var b: Variant = picker._backdrop
	check("picker: open and blurring the game", picker.visible and b != null and (b as Control).visible)
	var r := Rect2(Vector2(picker.position), Vector2(picker.size))
	var outside := Vector2(20, 20) if not r.has_point(Vector2(20, 20)) else Vector2(r.position.x - 20, r.position.y - 20)
	await _click_at(outside)
	await _frames(5)
	check("picker: an outside click closes it", not picker.visible)
	check("picker: ...and the blur goes away", not (picker._backdrop as Control).visible)

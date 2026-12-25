extends Node

# The setup screens: an expansion's card viewer zooms a card on every click
# (not only the first), clicking outside the zoom closes just the zoom; the
# game-mode options show their description in the line below only (no
# cursor tooltip). Needs a display (popups don't lay out headless):
#   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . \
#       --rendering-driver opengl3 res://tests/expansion_view_tests.tscn

var _fails: int = 0
var _passes: int = 0


func check(label: String, ok: bool) -> void:
	if ok:
		_passes += 1
		print("PASS  " + label)
	else:
		_fails += 1
		print("FAIL  " + label)


func click(pos: Vector2) -> void:
	var t: Transform2D = get_tree().root.get_final_transform()
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = t * pos
		ev.global_position = t * pos
		get_tree().root.push_input(ev)
		await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout


func _ready() -> void:
	var g := ExpansionGrid.new()
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(c)
	c.add_child(g)
	await get_tree().process_frame
	g._open_viewer(Expansions.LIST[0])
	await get_tree().create_timer(0.4).timeout
	var cards: Array = []
	for col in g._viewer_flow.get_children():
		cards.append(col.get_child(0))
	var p0: Vector2 = cards[0].get_screen_position() + cards[0].size / 2
	var p1: Vector2 = cards[1].get_screen_position() + cards[1].size / 2
	var away: Vector2 = g._viewer_title.get_screen_position() + Vector2(20, 10)
	await click(p0)
	check("viewer: clicking a card zooms it", g._spell_card.visible and g._viewer.visible)
	await click(away)
	check("viewer: clicking outside the zoom closes only the zoom", not g._spell_card.visible and g._viewer.visible)
	await click(p1)
	check("viewer: a second card zooms too", g._spell_card.visible)
	await click(away)
	await click(p0)
	check("viewer: and a third", g._spell_card.visible)
	var box := CheckBox.new()
	box.name = "HeroModeCheckBox"
	var info := Label.new()
	c.add_child(box)
	ModeOptions.wire([box], info)
	box.mouse_entered.emit()
	check("options: hover shows the description below", info.text.begins_with("Hero Mode"))
	check("options: no cursor tooltip", box.tooltip_text == "")
	print("%d passed, %d failed." % [_passes, _fails])
	get_tree().quit(1 if _fails > 0 else 0)

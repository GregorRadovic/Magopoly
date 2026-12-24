class_name HotkeysMenu
extends PopupPanel

# Settings -> Hot Keys: every rebindable action (hotkeys.gd) with its key.
# Click a key, then press the new one: Escape cancels, Backspace leaves the
# action with no key. A key already in use swaps with it (the line at the
# bottom says what moved). "Reset to Defaults" puts every key back.
# Emits `changed` after any change so the game can relabel its buttons.

signal changed

const MUTED: Color = Color(0.62, 0.66, 0.74)
const LISTENING: Color = Color(1.0, 0.82, 0.25)

var _buttons: Dictionary = {}   # action id -> Button
var _listening: String = ""     # the action waiting for a key, or ""
var _keep_open: bool = false    # an Escape just cancelled a rebind
var _note: Label


func _init() -> void:
	name = "HotkeysMenu"
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.12, 0.12, 0.14)
	st.border_color = Color(0.32, 0.32, 0.38)
	st.set_border_width_all(2)
	st.set_corner_radius_all(10)
	add_theme_stylebox_override("panel", st)
	popup_hide.connect(_on_popup_hide)


func _ready() -> void:
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)
	var title := Label.new()
	title.text = "Hot Keys"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	box.add_child(title)
	var hint := Label.new()
	hint.text = "Click a key, then press the new one.  Esc cancels, Backspace clears.\nEsc always opens the pause menu."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", MUTED)
	box.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(grid)
	for a in Hotkeys.ACTIONS:
		var label := Label.new()
		label.text = a["label"]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.add_theme_font_size_override("font_size", 20)
		grid.add_child(label)
		var b := Button.new()
		b.name = "Key_" + a["id"]
		b.custom_minimum_size = Vector2(170, 38)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 20)
		var id: String = a["id"]
		b.pressed.connect(func() -> void: _listen(id))
		grid.add_child(b)
		_buttons[id] = b
	_note = Label.new()
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size = Vector2(0, 24)
	_note.add_theme_font_size_override("font_size", 17)
	_note.add_theme_color_override("font_color", LISTENING)
	box.add_child(_note)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	box.add_child(row)
	var reset := Button.new()
	reset.text = "Reset to Defaults"
	reset.custom_minimum_size = Vector2(220, 48)
	reset.add_theme_font_size_override("font_size", 20)
	reset.pressed.connect(func() -> void:
		_stop_listening()
		Hotkeys.reset_defaults()
		_note.text = "All keys are back to their defaults."
		_refresh()
		changed.emit())
	row.add_child(reset)
	var close := Button.new()
	close.text = "Close"
	close.custom_minimum_size = Vector2(160, 48)
	close.add_theme_font_size_override("font_size", 20)
	close.pressed.connect(hide)
	row.add_child(close)
	_refresh()


func open() -> void:
	_note.text = ""
	_refresh()
	popup_centered(Vector2i(640, 760))


func _refresh() -> void:
	for id in _buttons:
		var b: Button = _buttons[id]
		if id == _listening:
			b.text = "Press a key..."
			b.add_theme_color_override("font_color", LISTENING)
		else:
			b.text = Hotkeys.key_name(id)
			b.remove_theme_color_override("font_color")


func _listen(id: String) -> void:
	_listening = id
	_note.text = "Press the new key for \"%s\"." % Hotkeys.label_of(id)
	_refresh()


# Escape while waiting for a key cancels the rebind (_input) -- but the
# window then closes itself on that same Escape. It means "cancel", not
# "close", so put the window straight back.
func _on_popup_hide() -> void:
	if _keep_open:
		_keep_open = false
		(func() -> void: popup()).call_deferred()
		return
	_stop_listening()


func _stop_listening() -> void:
	if _listening != "":
		_listening = ""
		_refresh()


# While waiting for a key, the next key press is the new binding.
func _input(event: InputEvent) -> void:
	if _listening == "" or not (event is InputEventKey and event.pressed and not event.echo):
		return
	get_viewport().set_input_as_handled()
	var id: String = _listening
	var k: int = (event as InputEventKey).keycode
	_listening = ""
	if k == KEY_ESCAPE:
		_note.text = "Cancelled."
		_keep_open = true
		(func() -> void: _keep_open = false).call_deferred()   # if it didn't close after all
	elif k == KEY_BACKSPACE:
		Hotkeys.set_key(id, KEY_NONE)
		_note.text = "\"%s\" has no key now." % Hotkeys.label_of(id)
		changed.emit()
	else:
		if k == KEY_KP_ENTER:
			k = KEY_ENTER
		var moved: String = Hotkeys.set_key(id, k)
		if moved != "":
			_note.text = "%s was on \"%s\", which now has %s." % [OS.get_keycode_string(k), Hotkeys.label_of(moved), Hotkeys.key_name(moved)]
		else:
			_note.text = "\"%s\" is now %s." % [Hotkeys.label_of(id), OS.get_keycode_string(k)]
		changed.emit()
	_refresh()


# The key button for an action (tests and screenshots).
func key_button(id: String) -> Button:
	return _buttons.get(id)

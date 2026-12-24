extends PopupPanel

signal answered(yes: bool)
# A browsing buy prompt (several properties to choose from -- Unclaimed
# Wilderness, Pilgrimage): the ◀ / ▶ arrows. -1 = previous, +1 = next.
signal browsed(direction: int)
# Every way this prompt can end, as one signal: "yes", "no", "prev", "next".
signal responded(choice: String)

const POPUP_SIZE: Vector2i = Vector2i(460, 230)

var _answered: bool = false

# When true, a dismissal that isn't an explicit Yes/No press (e.g. clicking
# outside the popup) does NOT count as "No" -- it's just silently ignored.
# Used when some other button is meant to stay clickable while this prompt
# is up (Godot closes popups on any outside click, including presses on that
# other button); the caller is expected to reopen this prompt afterward.
var suppress_auto_decline: bool = false

# When true, ANY dismissal other than an explicit Yes/No press is undone --
# the popup reopens itself as soon as the game window has focus again.
# Godot auto-hides popups when the application loses focus (alt-tab), which
# would otherwise fire popup_hide and resolve the prompt as "No" behind the
# player's back. Set for prompts driven remotely over the network, where the
# player who owns the decision may well be looking at another window.
var sticky: bool = false

# Optional validator (Tutorial mode): called with the Yes/No answer; if it
# returns false the press is rejected and the prompt stays open (the gate
# handles any feedback).
var _gate: Callable = Callable()

@onready var vbox: VBoxContainer = $VBox
@onready var prompt_label: Label = $VBox/PromptLabel
@onready var buttons_row: HBoxContainer = $VBox/Buttons
@onready var yes_button: Button = $VBox/Buttons/YesButton
@onready var no_button: Button = $VBox/Buttons/NoButton

# Card layout (the buy prompt): a picture of the property on top, the
# question under it, then a green Yes over a red No.
const CARD_BUTTON_SIZE: Vector2 = Vector2(340, 60)
const CARD_LAYOUT_MIN_WIDTH: float = 440.0
const CARD_LAYOUT_MARGIN: float = 24.0
var _card_holder: CenterContainer
var _card_buttons: VBoxContainer
# Browsing: ◀ card ▶ in one row, and "2 of 3" under the card.
const NAV_BUTTON_SIZE: Vector2 = Vector2(56, 96)
const NAV_GAP: float = 14.0
var _card_row: HBoxContainer
var _prev_button: Button
var _next_button: Button
var _nav_label: Label
var _size: Vector2i = POPUP_SIZE


func _ready() -> void:
	yes_button.pressed.connect(_on_yes)
	no_button.pressed.connect(_on_no)
	# Y / N answer the prompt while it has the keyboard.
	yes_button.shortcut_in_tooltip = false
	no_button.shortcut_in_tooltip = false
	apply_hotkeys()
	popup_hide.connect(_on_popup_hide)
	set_process(false)
	_card_row = HBoxContainer.new()
	_card_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_card_row.add_theme_constant_override("separation", int(NAV_GAP))
	_card_row.visible = false
	vbox.add_child(_card_row)
	vbox.move_child(_card_row, 0)
	_prev_button = _make_nav_button("◀", -1, KEY_LEFT, "Previous property (Left arrow)")
	_card_holder = CenterContainer.new()
	_next_button = _make_nav_button("▶", 1, KEY_RIGHT, "Next property (Right arrow)")
	_card_row.add_child(_prev_button)
	_card_row.add_child(_card_holder)
	_card_row.add_child(_next_button)
	_nav_label = Label.new()
	_nav_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nav_label.add_theme_font_size_override("font_size", 18)
	_nav_label.add_theme_color_override("font_color", Color(0.78, 0.8, 0.86))
	_nav_label.visible = false
	vbox.add_child(_nav_label)
	vbox.move_child(_nav_label, 1)
	_card_buttons = VBoxContainer.new()
	_card_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_card_buttons.add_theme_constant_override("separation", 12)
	_card_buttons.visible = false
	vbox.add_child(_card_buttons)


func _make_nav_button(text: String, direction: int, key: Key, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = NAV_BUTTON_SIZE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 30)
	b.shortcut = _key_shortcut(key)
	b.shortcut_in_tooltip = false
	for state in ["normal", "hover", "pressed"]:
		var box := StyleBoxFlat.new()
		box.set_corner_radius_all(8)
		box.bg_color = Color(0.26, 0.27, 0.32)
		if state == "hover":
			box.bg_color = Color(0.34, 0.35, 0.41)
		elif state == "pressed":
			box.bg_color = Color(0.2, 0.21, 0.25)
		b.add_theme_stylebox_override(state, box)
	b.pressed.connect(_on_nav.bind(direction))
	return b


# card: an optional picture shown above the question (see the buy prompt);
# without one this is the plain two-button prompt.
# nav: browsing between several properties -- x = which one this is
# (1-based), y = how many. With y > 1 the card gets ◀ / ▶ arrows (and the
# Left / Right keys) that answer "prev" / "next" via browsed / responded.
func open(prompt: String, gate: Callable = Callable(), card: Control = null, nav: Vector2i = Vector2i.ZERO) -> void:
	prompt_label.text = prompt
	_answered = false
	_gate = gate
	_set_card(card)
	var browsing: bool = card != null and nav.y > 1
	_prev_button.visible = browsing
	_next_button.visible = browsing
	_nav_label.visible = browsing
	_nav_label.text = "%d of %d" % [nav.x, nav.y] if browsing else ""
	if browsing:
		_size.x += roundi(2.0 * (NAV_BUTTON_SIZE.x + NAV_GAP))
	popup_centered(_size)
	if card != null:
		_fit_height()
	set_process(sticky or gate.is_valid())


func _set_card(card: Control) -> void:
	for child in _card_holder.get_children():
		_card_holder.remove_child(child)
		child.queue_free()
	var with_card: bool = card != null
	_card_row.visible = with_card
	_card_holder.visible = with_card
	_card_buttons.visible = with_card
	buttons_row.visible = not with_card
	var target: Container = _card_buttons if with_card else buttons_row
	for btn in [yes_button, no_button]:
		if btn.get_parent() != target:
			btn.get_parent().remove_child(btn)
			target.add_child(btn)
	_style_button(yes_button, Color(0.16, 0.56, 0.26) if with_card else Color.TRANSPARENT)
	_style_button(no_button, Color(0.74, 0.2, 0.2) if with_card else Color.TRANSPARENT)
	if not with_card:
		prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		prompt_label.remove_theme_font_size_override("font_size")
		vbox.remove_theme_constant_override("separation")
		remove_theme_stylebox_override("panel")
		for btn in [yes_button, no_button]:
			btn.size_flags_horizontal = Control.SIZE_FILL
		vbox.position = Vector2(24, 24)
		vbox.size = Vector2(412, 182)
		_size = POPUP_SIZE
		return
	_card_holder.add_child(card)
	# Solid, so the board doesn't show through behind the card.
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.13, 0.13, 0.15, 0.98)
	bg.border_color = Color(0.35, 0.36, 0.42)
	bg.set_border_width_all(2)
	bg.set_corner_radius_all(10)
	bg.set_content_margin_all(CARD_LAYOUT_MARGIN)
	add_theme_stylebox_override("panel", bg)
	for btn in [yes_button, no_button]:
		btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.add_theme_font_size_override("font_size", 24)
	vbox.add_theme_constant_override("separation", 16)
	var card_size: Vector2 = card.custom_minimum_size
	var width: float = maxf(CARD_LAYOUT_MIN_WIDTH, maxf(card_size.x, CARD_BUTTON_SIZE.x) + 2.0 * CARD_LAYOUT_MARGIN)
	# Height 0: the popup grows to fit what's in it.
	_size = Vector2i(roundi(width), 0)


# The card layout grows to fit what's in it, but its wrapped question is first
# measured before the popup has its final width -- so the popup can come up
# far taller than its contents. Once laid out, shrink it to fit and re-centre.
func _fit_height() -> void:
	for i in 2:
		await get_tree().process_frame
	if not visible or not _card_row.visible:
		return
	var h: int = roundi(vbox.get_combined_minimum_size().y + 2.0 * CARD_LAYOUT_MARGIN)
	if h < size.y:
		popup_centered(Vector2i(size.x, h))


# Yes / No follow the Yes and No hot keys (Settings -> Hot Keys), in their
# shortcuts and their labels: "Yes (Y)", "No (N)" by default.
func apply_hotkeys() -> void:
	yes_button.shortcut = _key_shortcut(Hotkeys.key("yes")) if Hotkeys.key("yes") != KEY_NONE else null
	no_button.shortcut = _key_shortcut(Hotkeys.key("no")) if Hotkeys.key("no") != KEY_NONE else null
	yes_button.text = "Yes" + Hotkeys.tag("yes")
	no_button.text = "No" + Hotkeys.tag("no")


func _key_shortcut(key: Key) -> Shortcut:
	var ev := InputEventKey.new()
	ev.keycode = key
	var sc := Shortcut.new()
	sc.events = [ev]
	return sc


# A coloured, rounded button (card layout), or back to the theme's default.
func _style_button(btn: Button, color: Color) -> void:
	if color == Color.TRANSPARENT:
		for state in ["normal", "hover", "pressed", "focus"]:
			btn.remove_theme_stylebox_override(state)
		btn.remove_theme_font_size_override("font_size")
		btn.remove_theme_color_override("font_color")
		btn.remove_theme_color_override("font_hover_color")
		btn.custom_minimum_size = Vector2(168, 58)
		return
	for state in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.set_corner_radius_all(8)
		match state:
			"hover": box.bg_color = color.lightened(0.15)
			"pressed": box.bg_color = color.darkened(0.15)
			"focus":
				box.bg_color = Color(0, 0, 0, 0)
				box.border_color = Color(1, 1, 1, 0.6)
				box.set_border_width_all(2)
			_: box.bg_color = color
		btn.add_theme_stylebox_override(state, box)
	btn.add_theme_font_size_override("font_size", 26)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.custom_minimum_size = CARD_BUTTON_SIZE


func _on_yes() -> void:
	if _gate.is_valid() and not _gate.call(true):
		return
	_answered = true
	sticky = false
	set_process(false)
	hide()
	answered.emit(true)
	responded.emit("yes")


func _on_no() -> void:
	if _gate.is_valid() and not _gate.call(false):
		return
	_answered = true
	sticky = false
	set_process(false)
	hide()
	answered.emit(false)
	responded.emit("no")


func _on_nav(direction: int) -> void:
	if not _prev_button.visible:
		return
	_answered = true
	sticky = false
	set_process(false)
	hide()
	browsed.emit(direction)
	responded.emit("prev" if direction < 0 else "next")


# The popup was dismissed some other way (e.g. clicking outside it, or the
# application losing focus, both of which Godot uses to close popups). A
# sticky prompt ignores it -- _process reopens the popup once the window is
# focused again. Otherwise treat it as "No" so callers awaiting `answered`
# never hang -- unless suppress_auto_decline says some other button was
# meant to be pressed instead and the caller will reopen this itself.
func _on_popup_hide() -> void:
	if _answered or sticky:
		return
	if not suppress_auto_decline:
		answered.emit(false)
		responded.emit("no")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and sticky and not _answered and not visible:
		popup_centered(_size)


func _process(_delta: float) -> void:
	if sticky and not _answered and not visible and DisplayServer.window_is_focused():
		popup_centered(_size)

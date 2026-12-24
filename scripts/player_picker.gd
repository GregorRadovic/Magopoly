extends PopupPanel

# -1 means no player was chosen (Cancel, or dismissed some other way --
# never emitted for a mandatory picker, see open()).
signal player_chosen(index: int)
# The mouse moved onto (true) / off (false) an entry's button -- the whole
# entry dictionary is passed, so callers can preview what it refers to
# (main.gd highlights an entry's "spaces" on the board).
signal entry_hovered(entry: Dictionary, on: bool)

# Points at the current session's own one-element "answered" box (see open()
# for why it's a boxed value rather than a plain bool).
var _answered_box: Array = [false]
# True for the current session if it must be answered -- no Cancel button,
# and any other way of dismissing it (clicking outside, Escape) just
# reopens it instead of counting as a cancel. Set by open().
var _mandatory: bool = false
# Like _mandatory for dismissal handling (any non-button close reopens
# rather than cancelling), but the Cancel button stays available. Set for
# network-driven pickers: Godot auto-hides popups when the app loses focus
# (alt-tab), which must not silently resolve the picker as a cancel.
var _sticky: bool = false
# Optional validator (Tutorial mode): called with the picked index; if it
# returns false the pick is rejected and the picker stays open (the gate is
# responsible for any feedback). A gated picker also hides its Cancel button
# and reopens on any stray dismissal, like a mandatory one.
var _gate: Callable = Callable()

const POPUP_SIZE: Vector2i = Vector2i(420, 320)

@onready var prompt_label: Label = $VBox/PromptLabel
@onready var button_container: VBoxContainer = $VBox/ButtonContainer
@onready var cancel_button: Button = $VBox/CancelButton
# Wraps button_container so a long list (e.g. every unowned property for
# Pilgrimage) scrolls instead of running off the bottom of the screen.
var _scroll: ScrollContainer

const ENTRY_HEIGHT: int = 50
const ENTRY_SEPARATION: int = 8


func _ready() -> void:
	cancel_button.pressed.connect(_on_cancel)
	set_process(false)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var vbox: Node = button_container.get_parent()
	var at: int = button_container.get_index()
	vbox.remove_child(button_container)
	vbox.add_child(_scroll)
	vbox.move_child(_scroll, at)
	_scroll.add_child(button_container)
	button_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL


# entries: Array of {"index": int, "name": String, "color": Color}
# mandatory: if true, there's no Cancel button and the picker can't be
# dismissed without picking one of `entries` -- used for a forced choice
# like landing on Magic Forest or Spell Shop, where the game can't proceed
# until the player answers.
# sticky: keeps the Cancel button but still reopens on any non-button
# dismissal (used for network-routed pickers -- see _sticky).
#
# Deferred rather than done immediately: a caller may turn straight around
# and call open() again in direct response to its own player_chosen (e.g. a
# spell chaining from picking a level straight into picking a target). A
# same-frame hide() -> open() on the same popup races Window's own internal
# close bookkeeping (itself deferred) -- reopening immediately can get
# silently clobbered back to hidden once that bookkeeping finally runs, or
# have its own popup_hide notification wrongly read as an instant cancel of
# the *new* session. Deferring this work queues it after that bookkeeping.
func open(prompt: String, entries: Array, mandatory: bool = false, sticky: bool = false, gate: Callable = Callable()) -> void:
	call_deferred("_do_open", prompt, entries, mandatory, sticky, gate)


func _do_open(prompt: String, entries: Array, mandatory: bool, sticky: bool, gate: Callable = Callable()) -> void:
	_mandatory = mandatory
	_sticky = sticky
	_gate = gate
	cancel_button.visible = not mandatory and not gate.is_valid()
	prompt_label.text = prompt
	var answered_box: Array = [false]
	_answered_box = answered_box
	for child in button_container.get_children():
		child.queue_free()
	for entry in entries:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, ENTRY_HEIGHT)
		btn.text = entry["name"]
		btn.add_theme_color_override("font_color", entry.get("color", Color(0.95, 0.95, 0.97)))
		btn.pressed.connect(_on_pick.bind(entry["index"], answered_box))
		btn.mouse_entered.connect(func() -> void: entry_hovered.emit(entry, true))
		btn.mouse_exited.connect(func() -> void: entry_hovered.emit(entry, false))
		button_container.add_child(btn)
	# As tall as the list needs, up to what fits on screen with the prompt
	# and Cancel button; past that it scrolls.
	var list_height: int = entries.size() * ENTRY_HEIGHT + maxi(0, entries.size() - 1) * ENTRY_SEPARATION
	var max_height: int = int(get_parent().get_viewport().get_visible_rect().size.y) - 260
	_scroll.custom_minimum_size = Vector2(0, mini(list_height, maxi(max_height, ENTRY_HEIGHT * 3)))
	_scroll.scroll_vertical = 0
	popup_centered(POPUP_SIZE)
	# Entries that light up board spaces when hovered (see entry_hovered):
	# open over the right-hand players panel instead, so the list doesn't
	# cover the board it's previewing.
	var previews_board: bool = false
	for entry in entries:
		if entry.has("spaces"):
			previews_board = true
			break
	if previews_board:
		var view: Vector2 = get_parent().get_viewport().get_visible_rect().size
		position = Vector2i(int(view.x * 0.72 - size.x / 2.0), int((view.y - size.y) / 2.0))
	set_process(_mandatory or _sticky or _gate.is_valid())
	popup_hide.connect(_on_popup_hide.bind(answered_box), CONNECT_ONE_SHOT)


func _on_pick(index: int, answered_box: Array) -> void:
	if _gate.is_valid() and not _gate.call(index):
		return
	answered_box[0] = true
	set_process(false)
	hide()
	player_chosen.emit(index)


func _on_cancel() -> void:
	_answered_box[0] = true
	set_process(false)
	hide()
	player_chosen.emit(-1)


# Dismissed some other way (e.g. clicking outside it, Escape, or the app
# losing focus). For a mandatory or sticky picker this doesn't count --
# _process reopens it once the window has focus again. Otherwise, treat it
# the same as Cancel so callers awaiting `player_chosen` never hang.
func _on_popup_hide(answered_box: Array) -> void:
	if answered_box[0]:
		return
	if _mandatory or _sticky or _gate.is_valid():
		return
	player_chosen.emit(-1)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_reshow_if_needed()


func _process(_delta: float) -> void:
	if DisplayServer.window_is_focused():
		_reshow_if_needed()


func _reshow_if_needed() -> void:
	# The previous popup_hide fired its one-shot and disconnected before we
	# got here (that's what hid us), so reconnecting for the next hide is safe.
	if (_mandatory or _sticky or _gate.is_valid()) and not _answered_box[0] and not visible:
		popup_centered(POPUP_SIZE)
		popup_hide.connect(_on_popup_hide.bind(_answered_box), CONNECT_ONE_SHOT)

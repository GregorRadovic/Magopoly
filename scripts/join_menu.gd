extends Control

# Join menu: enter the host's IP and connect. Once connected, this screen
# becomes a read-only copy of the host's lobby pages (see host_lobby.gd),
# following the host from page to page (Net.lobby_view_updated):
#   1  Players & Options -- who's in which seat, our own playing piece (the
#      one thing we choose here), and the host's mode options,
#   2  Expansions -- the host's expansions, with the ones switched on lit up
#      (each can be Viewed, but not changed),
#   3  Heroes -- in Hero Mode everyone picks on the hero screen, which the
#      host opens (Net._recv_hero_state).
# Net._recv_start swaps us into main.tscn when the game starts. See net.gd.

@onready var address_edit: LineEdit = $VBox/AddressEdit
@onready var status_label: Label = $VBox/StatusLabel
@onready var join_button: Button = $VBox/ButtonRow/JoinButton
@onready var back_button: Button = $VBox/ButtonRow/BackButton

# Once we have a seat in the lobby: our playing piece. Picks go to the host
# (Net.pick_marker), which refuses one another seat already has.
var marker_row: HBoxContainer
var marker_option: OptionButton

# The lobby view, shown once we're in.
var lobby: VBoxContainer
var lobby_steps: Label
var lobby_pages: Array[Control] = []
var seats_box: VBoxContainer
var option_boxes: Dictionary = {}   # "admin"/"quick"/"blitz"/"hero" -> CheckBox
var mode_info: Label
var lobby_grid: ExpansionGrid
var lobby_status: Label
const SLOT_COLORS: Array[Color] = [
	Color(0.929, 0.106, 0.141), Color(0.2, 0.4, 0.85), Color(0.2, 0.75, 0.3), Color(0.9, 0.8, 0.15),
	Color(0.6, 0.3, 0.8), Color(0.95, 0.55, 0.1), Color(0.15, 0.75, 0.8), Color(0.95, 0.45, 0.65),
]


func _ready() -> void:
	Net.join_succeeded.connect(_on_join_succeeded)
	Net.join_failed.connect(_on_join_failed)
	Net.kicked.connect(_on_kicked)

	Net.lobby_updated.connect(_refresh_marker)
	_build_marker_row()
	_build_lobby()
	Net.lobby_updated.connect(_refresh_lobby)
	Net.lobby_view_updated.connect(_refresh_lobby)

	join_button.pressed.connect(_on_join_pressed)
	back_button.pressed.connect(_on_back)
	address_edit.text_submitted.connect(func(_t): _on_join_pressed())

	# Back from the hero screen (the host went back): straight to the lobby.
	if Net.online and not Net.hosting and Net.my_slot() > 0:
		_show_lobby(true)
		_refresh_marker()
		_refresh_lobby()
		return

	# Pre-fill the last host we connected to, so reconnecting after a drop is
	# just Join Game -> Join.
	if Net.last_join_address != "":
		address_edit.text = Net.last_join_address
		status_label.text = "Reconnecting to a game in progress? Just press Join."

	# Start Menu -> Rejoin Game: the game we were in before the app closed.
	# Connect right away with the saved address (net.gd picks up the saved
	# reconnect token for it).
	if Saves.auto_rejoin:
		Saves.auto_rejoin = false
		var session: Dictionary = Saves.load_session()
		if not session.is_empty():
			address_edit.text = str(session["address"])
			_on_join_pressed()
			if join_button.disabled:
				status_label.text = "Rejoining your game at %s…" % session["address"]


func _build_marker_row() -> void:
	marker_row = HBoxContainer.new()
	marker_row.alignment = BoxContainer.ALIGNMENT_CENTER
	marker_row.add_theme_constant_override("separation", 16)
	var label := Label.new()
	label.text = "Your marker:"
	label.add_theme_font_size_override("font_size", 24)
	marker_row.add_child(label)
	marker_option = PlayerMarkers.make_option(PlayerMarkers.LIST[0])
	marker_option.item_selected.connect(func(i: int) -> void: Net.pick_marker(PlayerMarkers.LIST[i]))
	marker_row.add_child(marker_option)
	marker_row.visible = false
	$VBox.add_child(marker_row)
	$VBox.move_child(marker_row, status_label.get_index() + 1)


func _refresh_marker() -> void:
	var slot: int = Net.my_slot()
	marker_row.visible = Net.online and not Net.hosting and not Net.game_started and slot > 0
	if not marker_row.visible:
		return
	PlayerMarkers.select(marker_option, Net.marker_picks[slot])
	PlayerMarkers.set_taken(marker_option, Net.markers_taken_by_others(slot))


func _on_join_pressed() -> void:
	var addr: String = address_edit.text.strip_edges()
	if addr == "":
		status_label.text = "Enter the host's IP address."
		return
	status_label.text = "Connecting to %s…" % addr
	if not Net.join_game(addr, Net.DEFAULT_PORT):
		status_label.text = "Couldn't start the client."
		return
	_set_busy(true)


func _on_join_succeeded() -> void:
	status_label.text = "Connected. Waiting for the host to start the game…"
	_show_lobby(true)
	_refresh_lobby()


func _on_join_failed(reason: String) -> void:
	status_label.text = reason
	if not Saves.load_session().is_empty():
		status_label.text += " If you're rejoining, the host may not have resumed the game yet -- try again in a moment."
	_set_busy(false)


func _on_kicked(reason: String) -> void:
	_show_lobby(false)
	status_label.text = reason
	_set_busy(false)


func _on_back() -> void:
	Net.leave()
	get_tree().change_scene_to_file("res://scenes/start_menu.tscn")


func _set_busy(busy: bool) -> void:
	join_button.disabled = busy
	address_edit.editable = not busy


# --- The lobby view -----------------------------------------------------------

func _build_lobby() -> void:
	lobby = VBoxContainer.new()
	lobby.name = "Lobby"
	lobby.visible = false
	lobby.add_theme_constant_override("separation", 16)
	lobby.set_anchors_preset(Control.PRESET_FULL_RECT)
	lobby.offset_left = 120
	lobby.offset_right = -120
	lobby.offset_top = 40
	lobby.offset_bottom = -40
	add_child(lobby)
	var header := Label.new()
	header.text = "Game Lobby"
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_theme_font_size_override("font_size", 56)
	lobby.add_child(header)
	lobby_steps = Label.new()
	lobby_steps.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lobby_steps.add_theme_font_size_override("font_size", 22)
	lobby.add_child(lobby_steps)
	var holder := Control.new()
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lobby.add_child(holder)

	# Page 1: seats, our piece, the host's options.
	var p1 := VBoxContainer.new()
	p1.set_anchors_preset(Control.PRESET_FULL_RECT)
	p1.add_theme_constant_override("separation", 14)
	holder.add_child(p1)
	seats_box = VBoxContainer.new()
	seats_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	seats_box.custom_minimum_size = Vector2(700, 0)
	seats_box.add_theme_constant_override("separation", 8)
	p1.add_child(seats_box)
	marker_row.get_parent().remove_child(marker_row)
	p1.add_child(marker_row)
	var divider := HBoxContainer.new()
	divider.custom_minimum_size = Vector2(900, 0)
	divider.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	divider.add_theme_constant_override("separation", 16)
	var l1 := HSeparator.new()
	l1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l1.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	divider.add_child(l1)
	var dl := Label.new()
	dl.text = "Options"
	dl.add_theme_font_size_override("font_size", 24)
	dl.add_theme_color_override("font_color", Color(0.75, 0.78, 0.86))
	divider.add_child(dl)
	var l2 := HSeparator.new()
	l2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l2.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	divider.add_child(l2)
	p1.add_child(divider)
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	row.add_theme_constant_override("separation", 30)
	p1.add_child(row)
	for pair in [["admin", "AdminModeCheckBox", "Admin Mode"], ["quick", "QuickstartModeCheckBox", "Quickstart Mode"],
			["blitz", "BlitzstartModeCheckBox", "BlitzStart Mode"], ["hero", "HeroModeCheckBox", "Hero Mode"]]:
		var box := CheckBox.new()
		box.name = pair[1]
		box.text = pair[2]
		box.disabled = true   # the host's choice
		box.add_theme_font_size_override("font_size", 24)
		row.add_child(box)
		option_boxes[pair[0]] = box
	mode_info = Label.new()
	mode_info.text = ModeOptions.IDLE
	mode_info.custom_minimum_size = Vector2(900, 56)
	mode_info.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mode_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mode_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mode_info.add_theme_font_size_override("font_size", 20)
	mode_info.add_theme_color_override("font_color", Color(0.7, 0.74, 0.82))
	p1.add_child(mode_info)
	ModeOptions.wire(option_boxes.values(), mode_info)

	# Page 2: the host's expansions, read-only.
	var p2 := VBoxContainer.new()
	p2.set_anchors_preset(Control.PRESET_FULL_RECT)
	p2.visible = false
	holder.add_child(p2)
	lobby_grid = ExpansionGrid.new()
	lobby_grid.read_only = true
	lobby_grid.show_ids([])
	p2.add_child(lobby_grid)
	lobby_pages = [p1, p2]

	lobby_status = Label.new()
	lobby_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lobby_status.add_theme_font_size_override("font_size", 22)
	lobby_status.add_theme_color_override("font_color", Color(0.7, 0.74, 0.82))
	lobby.add_child(lobby_status)
	var leave := Button.new()
	leave.text = "Leave"
	leave.custom_minimum_size = Vector2(200, 68)
	leave.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	leave.add_theme_font_size_override("font_size", 28)
	leave.pressed.connect(_on_back)
	lobby.add_child(leave)


# The lobby view in place of the address box, or back again.
func _show_lobby(on: bool) -> void:
	lobby.visible = on
	$VBox.visible = not on


func _refresh_lobby() -> void:
	if not lobby.visible:
		return
	var page: int = clampi(Net.lobby_page, 0, lobby_pages.size() - 1)
	for k in lobby_pages.size():
		lobby_pages[k].visible = k == page
	var opts: Dictionary = Net.lobby_options
	for key in option_boxes:
		(option_boxes[key] as CheckBox).button_pressed = bool(opts.get(key, false))
	var names: Array[String] = ["Players & Options", "Expansions"]
	if bool(opts.get("hero", false)):
		names.append("Heroes")
	var parts: Array[String] = []
	for k in names.size():
		var part: String = "%d  %s" % [k + 1, names[k]]
		parts.append("[ %s ]" % part if k == page else part)
	lobby_steps.text = "   ·   ".join(parts)
	lobby_grid.show_ids(Net.lobby_available)
	lobby_grid.set_selected(Net.lobby_expansions)
	lobby_status.text = "Waiting for the host to choose expansions…" if page == 1 \
		else "Waiting for the host to start…"
	_refresh_seats()


func _refresh_seats() -> void:
	for c in seats_box.get_children():
		seats_box.remove_child(c)
		c.queue_free()
	var mine: int = Net.my_slot()
	for i in Net.SLOT_COUNT:
		var kind: int = Net.slots[i]
		if kind == Net.Slot.DISABLED:
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		var who := Label.new()
		who.custom_minimum_size = Vector2(150, 0)
		who.text = "Player %d" % (i + 1)
		who.add_theme_font_size_override("font_size", 24)
		who.add_theme_color_override("font_color", SLOT_COLORS[i])
		row.add_child(who)
		var what := Label.new()
		what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		what.add_theme_font_size_override("font_size", 22)
		var name_of: String = str(Net.peer_names.get(Net.slot_peer[i], ""))
		match kind:
			Net.Slot.HOST:
				what.text = "Host" if name_of == "" else "%s (host)" % name_of
			Net.Slot.TAKEN:
				what.text = ("You" if name_of == "" else "%s (you)" % name_of) if i == mine else ("Joined" if name_of == "" else name_of)
			Net.Slot.OPEN:
				what.text = "Open -- waiting for a player"
			Net.Slot.COMPUTER:
				what.text = "Computer"
		row.add_child(what)
		var piece := Label.new()
		piece.text = Net.marker_picks[i] if Net.seat_in_play(i) else ""
		piece.add_theme_font_size_override("font_size", 20)
		piece.add_theme_color_override("font_color", Color(0.7, 0.74, 0.82))
		row.add_child(piece)
		seats_box.add_child(row)

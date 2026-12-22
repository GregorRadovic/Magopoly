extends Control

# Host lobby: opens a server on entry and, like local_setup.gd, runs in pages:
#   1  Players & Options -- the join address, the seats (Open for a remote
#      player / Computer / Disabled) and the mode options under an "Options"
#      divider (hover one for what it does). Players can join only here.
#   2  Expansions -- the host's unlocked expansions as large tiles.
#   3  Heroes -- only in Hero Mode: everyone picks on the hero screen; its
#      Back brings everyone back to page 2 (Net.cancel_hero_select).
# Joined players see the same pages read-only (join_menu.gd): the page, the
# options and the expansions are sent to them as they change
# (Net.set_lobby_view). See net.gd.

const KIND_LABELS: Array[String] = ["Open", "Computer", "Disabled"]
const KIND_VALUES: Array[int] = [Net.Slot.OPEN, Net.Slot.COMPUTER, Net.Slot.DISABLED]
const SLOT_COLORS: Array[Color] = [
	Color(0.929, 0.106, 0.141), Color(0.2, 0.4, 0.85), Color(0.2, 0.75, 0.3), Color(0.9, 0.8, 0.15),
	Color(0.6, 0.3, 0.8), Color(0.95, 0.55, 0.1), Color(0.15, 0.75, 0.8), Color(0.95, 0.45, 0.65),
]
# Players past this can't use BlitzStart (not enough properties / spell cards
# to deal everyone a full opening hand).
const BLITZSTART_MAX_PLAYERS: int = 4

# Services that echo back the caller's public IP as plain text, tried in
# order until one returns a valid IPv4. The "Others join with" box is meant
# for a friend on a different network, so it shows this -- not the LAN address.
const PUBLIC_IP_SERVICES: Array[String] = [
	"https://api.ipify.org",
	"https://icanhazip.com",
	"https://ifconfig.me/ip",
]

# Kept across Host Game visits in one app run, so re-opening this screen
# fills the box instantly instead of looking the address up again.
static var _cached_public_ip: String = ""

@onready var pages: Array[Control] = [$VBox/Pages/Page1, $VBox/Pages/Page2]
@onready var steps_label: Label = $VBox/Steps
@onready var status_label: Label = $VBox/Pages/Page1/StatusLabel
@onready var address_value: LineEdit = $VBox/Pages/Page1/AddressRow/AddressValue
@onready var copy_button: Button = $VBox/Pages/Page1/AddressRow/CopyButton
@onready var slots_box: VBoxContainer = $VBox/Pages/Page1/SlotsScroll/Slots
@onready var start_button: Button = $VBox/ButtonRow/NextButton
@onready var back_button: Button = $VBox/ButtonRow/BackButton
@onready var admin_checkbox: CheckBox = $VBox/Pages/Page1/OptionsRow/AdminModeCheckBox
@onready var quickstart_checkbox: CheckBox = $VBox/Pages/Page1/OptionsRow/QuickstartModeCheckBox
@onready var blitzstart_checkbox: CheckBox = $VBox/Pages/Page1/OptionsRow/BlitzstartModeCheckBox
@onready var hero_mode_checkbox: CheckBox = $VBox/Pages/Page1/OptionsRow/HeroModeCheckBox
@onready var mode_info: Label = $VBox/Pages/Page1/ModeInfo
@onready var not_enough_players_dialog: AcceptDialog = $NotEnoughPlayersDialog
@onready var blitzstart_limit_dialog: AcceptDialog = $BlitzStartLimitDialog

# Per slot: {status: Label, option: OptionButton, marker: OptionButton}
var slot_widgets: Array[Dictionary] = []

var _host_ok: bool = false

# This machine's LAN address (for same-network friends), and the state of the
# public-IP lookup: "loading" -> "ok" (box shows the public IP) or "failed"
# (box falls back to the LAN address).
var _lan_ip: String = ""
var _public_ip_state: String = "loading"
var _ip_request: HTTPRequest
var _ip_service_index: int = 0


var expansion_picker: ExpansionGrid
var _page: int = 0


func _ready() -> void:
	Net.lobby_updated.connect(_refresh)

	back_button.pressed.connect(_on_back)
	copy_button.pressed.connect(_on_copy_pressed)
	start_button.pressed.connect(_on_next_pressed)

	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ip_request = HTTPRequest.new()
	_ip_request.timeout = 8.0
	_ip_request.request_completed.connect(_on_ip_request_completed)
	add_child(_ip_request)

	ModeOptions.wire([admin_checkbox, quickstart_checkbox, blitzstart_checkbox, hero_mode_checkbox], mode_info)
	for box in [admin_checkbox, quickstart_checkbox, blitzstart_checkbox, hero_mode_checkbox]:
		box.toggled.connect(func(_on: bool) -> void: _show_page(_page))
	expansion_picker = ExpansionGrid.new()
	pages[1].add_child(expansion_picker)
	expansion_picker.selection_changed.connect(_share_view)

	for i in Net.SLOT_COUNT:
		slot_widgets.append(_build_slot_row(i))

	# Back from the hero screen: the server is still up and everyone's still
	# here -- carry on from the Expansions page as it was.
	var returning: bool = Net.hosting and not Net.game_started
	if returning:
		_host_ok = true
		var opts: Dictionary = Net.lobby_options
		admin_checkbox.set_pressed_no_signal(bool(opts.get("admin", false)))
		quickstart_checkbox.set_pressed_no_signal(bool(opts.get("quick", false)))
		blitzstart_checkbox.set_pressed_no_signal(bool(opts.get("blitz", false)))
		hero_mode_checkbox.set_pressed_no_signal(bool(opts.get("hero", false)))
		expansion_picker.set_selected(Net.lobby_expansions)
	else:
		_host_ok = Net.host_game(Net.DEFAULT_PORT)
	if not _host_ok:
		status_label.text = "Couldn't start a server on port %d." % Net.DEFAULT_PORT
		start_button.disabled = true
		address_value.text = ""
		copy_button.disabled = true
		for w in slot_widgets:
			(w["option"] as OptionButton).disabled = true
		return

	_lan_ip = _local_ip()
	_show_page(1 if returning else 0)
	if _cached_public_ip != "":
		_public_ip_state = "ok"
		address_value.text = _cached_public_ip
	else:
		_public_ip_state = "loading"
		address_value.text = "Looking up…"
		copy_button.disabled = true
		_request_next_ip_service()
	_refresh()


# --- Public-IP lookup --------------------------------------------------

func _request_next_ip_service() -> void:
	if _ip_service_index >= PUBLIC_IP_SERVICES.size():
		# Nothing reachable -- fall back to the LAN address (same-network only).
		_public_ip_state = "failed"
		address_value.text = _lan_ip
		copy_button.disabled = false
		_refresh()
		return
	var err: int = _ip_request.request(PUBLIC_IP_SERVICES[_ip_service_index])
	if err != OK:
		_ip_service_index += 1
		_request_next_ip_service()


func _on_ip_request_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var ip: String = body.get_string_from_utf8().strip_edges()
	if result == HTTPRequest.RESULT_SUCCESS and code == 200 and _is_ipv4(ip):
		_cached_public_ip = ip
		_public_ip_state = "ok"
		address_value.text = ip
		copy_button.disabled = false
		_refresh()
		return
	# That service was unreachable / gave something odd -- try the next one.
	_ip_service_index += 1
	_request_next_ip_service()


# True for "ddd.ddd.ddd.ddd" with every octet in 0..255.
func _is_ipv4(s: String) -> bool:
	var parts: PackedStringArray = s.split(".")
	if parts.size() != 4:
		return false
	for p in parts:
		if not p.is_valid_int() or int(p) < 0 or int(p) > 255:
			return false
	return true


func _build_slot_row(index: int) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	slots_box.add_child(row)

	var label := Label.new()
	label.custom_minimum_size = Vector2(150, 0)
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_color", SLOT_COLORS[index])
	label.text = "Player %d" % (index + 1)
	row.add_child(label)

	var status := Label.new()
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.add_theme_font_size_override("font_size", 22)
	status.text = "-"
	row.add_child(status)

	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(220, 44)
	opt.add_theme_font_size_override("font_size", 20)
	if index == 0:
		opt.visible = false  # slot 0 is always the host
	else:
		for kind_label in KIND_LABELS:
			opt.add_item(kind_label)
		opt.item_selected.connect(_on_slot_kind_selected.bind(index))
	row.add_child(opt)

	# The seat's playing piece: the host picks its own and the Computers';
	# a joined player picks theirs on their own screen (shown here).
	var marker_opt: OptionButton = PlayerMarkers.make_option(Net.marker_picks[index])
	marker_opt.item_selected.connect(func(i: int) -> void: Net.set_slot_marker(index, PlayerMarkers.LIST[i]))
	row.add_child(marker_opt)

	return {"status": status, "option": opt, "marker": marker_opt}


func _refresh() -> void:
	if not _host_ok:
		return
	for i in slot_widgets.size():
		var kind: int = Net.slots[i]
		(slot_widgets[i]["status"] as Label).text = _slot_status_text(kind, i)
		var marker_opt: OptionButton = slot_widgets[i]["marker"]
		PlayerMarkers.select(marker_opt, Net.marker_picks[i])
		PlayerMarkers.set_taken(marker_opt, Net.markers_taken_by_others(i))
		# Seats not in play keep the column's space (so the rows line up) but
		# show no piece.
		marker_opt.modulate.a = 1.0 if Net.seat_in_play(i) else 0.0
		marker_opt.disabled = not (kind == Net.Slot.HOST or kind == Net.Slot.COMPUTER)
		if i == 0:
			continue
		var opt: OptionButton = slot_widgets[i]["option"]
		var editable: bool = kind != Net.Slot.TAKEN
		opt.disabled = not editable
		if editable:
			var sel: int = KIND_VALUES.find(kind)
			opt.selected = sel if sel != -1 else 0

	start_button.disabled = _page == 0 and Net.active_slot_count() < 2
	status_label.text = _address_help_text()


func _address_help_text() -> String:
	var lan_note: String = ""
	if _lan_ip != "" and _lan_ip != "your IP address":
		lan_note = " On the same network, join with %s instead." % _lan_ip
	var head: String
	match _public_ip_state:
		"loading":
			head = "Finding the address for players on other networks…"
		"failed":
			head = "Couldn't look up your public address — the box shows your local address (same-network play only)."
		_:
			head = "Players on another network join with the address above — you may need to forward UDP %d on your router." % Net.DEFAULT_PORT
	return "%s%s Start when your players have joined." % [head, lan_note]


func _show_page(page: int) -> void:
	_page = page
	for k in pages.size():
		pages[k].visible = k == page
	var names: Array[String] = ["Players & Options", "Expansions"]
	if hero_mode_checkbox.button_pressed:
		names.append("Heroes")
	var parts: Array[String] = []
	for k in names.size():
		var part: String = "%d  %s" % [k + 1, names[k]]
		parts.append("[ %s ]" % part if k == page else part)
	steps_label.text = "   ·   ".join(parts)
	if page == 0:
		start_button.text = "Next"
	else:
		start_button.text = "Next" if hero_mode_checkbox.button_pressed else "Start Game"
	if _host_ok:
		start_button.disabled = page == 0 and Net.active_slot_count() < 2
		_share_view()


# Shows every joined player the page, options and expansions as they are now.
func _share_view() -> void:
	if not _host_ok or not is_instance_valid(expansion_picker):
		return
	Net.set_lobby_view(_page, expansion_picker.shown_ids(), expansion_picker.selected_ids(), _options())


func _options() -> Dictionary:
	return {
		"admin": admin_checkbox.button_pressed, "quick": quickstart_checkbox.button_pressed,
		"blitz": blitzstart_checkbox.button_pressed, "hero": hero_mode_checkbox.button_pressed,
	}


func _on_next_pressed() -> void:
	if _page == 0:
		if Net.active_slot_count() < 2:
			not_enough_players_dialog.popup_centered()
			return
		if blitzstart_checkbox.button_pressed and Net.active_slot_count() > BLITZSTART_MAX_PLAYERS:
			blitzstart_limit_dialog.popup_centered()
			return
		_show_page(1)
		return
	_on_start_pressed()


func _on_start_pressed() -> void:
	if blitzstart_checkbox.button_pressed and Net.active_slot_count() > BLITZSTART_MAX_PLAYERS:
		blitzstart_limit_dialog.popup_centered()
		_show_page(0)
		return
	# The host's unlocked expansions decide the deck for everyone.
	GameState.expansions = expansion_picker.selected_ids()
	if hero_mode_checkbox.button_pressed:
		# Everyone picks a hero first; the hero screen starts the game.
		Net.begin_hero_select(admin_checkbox.button_pressed, quickstart_checkbox.button_pressed,
			blitzstart_checkbox.button_pressed)
		return
	Net.start_game(admin_checkbox.button_pressed, quickstart_checkbox.button_pressed,
		blitzstart_checkbox.button_pressed)


func _on_copy_pressed() -> void:
	DisplayServer.clipboard_set(address_value.text)
	copy_button.text = "Copied!"
	await get_tree().create_timer(1.5).timeout
	if is_instance_valid(copy_button):
		copy_button.text = "Copy"


func _slot_status_text(kind: int, slot: int) -> String:
	match kind:
		Net.Slot.HOST:
			var me: String = Net.profile_name()
			return "You (host)" if me == "" else "%s (you, host)" % me
		Net.Slot.TAKEN:
			var who: String = str(Net.peer_names.get(Net.slot_peer[slot], ""))
			return "Joined" if who == "" else "Joined — %s" % who
		Net.Slot.OPEN:
			return "Open — waiting for a player"
		Net.Slot.COMPUTER:
			return "Computer"
		Net.Slot.DISABLED:
			return "Disabled"
	return "-"


func _on_slot_kind_selected(choice: int, slot: int) -> void:
	Net.set_slot_kind(slot, KIND_VALUES[choice])


func _on_back() -> void:
	if _page > 0:
		_show_page(_page - 1)
		return
	Net.leave()
	get_tree().change_scene_to_file("res://scenes/start_menu.tscn")


# Best guess at this machine's LAN address, skipping loopback, IPv6, and the
# link-local 169.254.x addresses Windows auto-assigns to dead / unplugged
# adapters (Bluetooth PAN, Wi-Fi Direct, a disconnected Ethernet port) --
# those aren't routable and can't be joined.
func _local_ip() -> String:
	for addr in IP.get_local_addresses():
		if ":" in addr or addr.begins_with("127.") or addr.begins_with("169.254."):
			continue
		return addr
	return "your IP address"

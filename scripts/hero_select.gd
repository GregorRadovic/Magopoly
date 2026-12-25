extends Control

# Hero Mode's hero selection, between game setup and the game itself.
#
# The roster shows every hero (locked ones as padlocked tiles saying what
# level unlocks them). Each human picks a hero they've unlocked that nobody
# else has (a hero another seat has is shown with their name on it); Random
# picks one for them. Computer seats get a random hero nobody picked when the
# game starts (Heroes.default_ai_hero). A player with no unlocked hero left
# may take any hero that's free.
#
# Local game: humans pick in turn on this screen (click a seat to change its
# pick); Start begins the game. Online: each player picks for their own seat
# with their own unlocks (net.gd relays picks through the host); everyone
# sees all picks, and the host starts once every human has picked.

const HERO_BOX := preload("res://scripts/hero_box.gd")
const PLAYER_COLORS: Array[Color] = [
	Color(0.929, 0.106, 0.141), Color(0.2, 0.4, 0.85), Color(0.2, 0.75, 0.3), Color(0.9, 0.8, 0.15),
	Color(0.6, 0.3, 0.8), Color(0.95, 0.55, 0.1), Color(0.15, 0.75, 0.8), Color(0.95, 0.45, 0.65),
]
const MUTED: Color = Color(0.65, 0.7, 0.8)

@onready var prompt_label: Label = $Margin/VBox/PromptLabel
@onready var grid: GridContainer = $Margin/VBox/GridCenter/Grid
@onready var detail_name: Label = $Margin/VBox/Bottom/Detail/VBox/NameLabel
@onready var detail_text: Label = $Margin/VBox/Bottom/Detail/VBox/TextLabel
@onready var seats_box: VBoxContainer = $Margin/VBox/Bottom/Seats/VBox/SeatList
@onready var start_button: Button = $Margin/VBox/Bottom/Buttons/StartButton
@onready var back_button: Button = $Margin/VBox/Bottom/Buttons/BackButton
@onready var wait_label: Label = $Margin/VBox/Bottom/Buttons/WaitLabel

var _boxes: Array = []
var random_button: Button
# The hero's title, on its own line above the description.
var _detail_subtitle: Label
# Local game only: seat -> hero id, and the seat currently choosing.
var _local_picks: Array[String] = ["", "", "", "", "", "", "", ""]
var _active_seat: int = -1


func _ready() -> void:
	_detail_subtitle = Label.new()
	_detail_subtitle.name = "SubtitleLabel"
	_detail_subtitle.add_theme_font_size_override("font_size", 25)
	_detail_subtitle.add_theme_color_override("font_color", Color(0.62, 0.8, 1.0))
	_detail_subtitle.visible = false
	detail_text.get_parent().add_child(_detail_subtitle)
	detail_text.get_parent().move_child(_detail_subtitle, detail_text.get_index())
	_build_roster()
	back_button.pressed.connect(_on_back)
	start_button.pressed.connect(_on_start)
	if GameState.online:
		# The host goes back to the lobby (with everyone); others leave.
		back_button.text = "Back" if Net.hosting else "Leave"
		Net.hero_state_updated.connect(_refresh)
		Net.kicked.connect(_on_kicked)
		start_button.visible = Net.hosting
		wait_label.visible = not Net.hosting
	else:
		wait_label.visible = false
		_active_seat = _next_unpicked_human(-1)
	_show_detail(-1)
	_refresh()


func _build_roster() -> void:
	for i in Heroes.LIST.size():
		var box: Control = HERO_BOX.new()
		box.slot = i
		var h: Dictionary = Heroes.LIST[i]
		box.hero_id = h["id"]
		box.locked = not Saves.is_hero_unlocked(h["id"])
		box.portrait_color = h.get("color", Color.GRAY)
		box.picture = Heroes.picture(h["id"])
		box.caption = "Level %d" % int(h["unlock_level"]) if box.locked else str(h["name"])
		box.picked.connect(_on_box_picked)
		box.hovered.connect(_show_detail)
		grid.add_child(box)
		_boxes.append(box)
	# Random fills the rest of the last row: one tile-sized slot holds a
	# button as wide as all the empty slots left, and the others are blank.
	var free_slots: int = grid.columns - Heroes.LIST.size() % grid.columns
	if free_slots == grid.columns:
		free_slots = 1
	var sep: float = float(grid.get_theme_constant("h_separation"))
	var holder := Control.new()
	holder.name = "RandomSlot"
	holder.custom_minimum_size = HERO_BOX.BOX_SIZE
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_child(holder)
	random_button = Button.new()
	random_button.name = "RandomButton"
	random_button.text = "Random"
	random_button.add_theme_font_size_override("font_size", 30)
	random_button.size = Vector2(HERO_BOX.BOX_SIZE.x * free_slots + sep * (free_slots - 1), HERO_BOX.BOX_SIZE.y)
	random_button.pressed.connect(_on_random)
	# Styled like a hero tile, so it reads as part of the grid.
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.16, 0.16, 0.19) if state != "pressed" else Color(0.22, 0.2, 0.14)
		sb.border_color = Color(0.996, 0.85, 0.35) if state in ["hover", "pressed"] else Color(0.3, 0.3, 0.36)
		sb.set_border_width_all(3 if state in ["hover", "pressed"] else 2)
		sb.set_corner_radius_all(4)
		if state == "focus":
			sb.draw_center = false
			sb.border_color = Color(0, 0, 0, 0)
		random_button.add_theme_stylebox_override(state, sb)
	random_button.text = "?  Random"
	holder.add_child(random_button)
	for _k in free_slots - 1:
		var blank := Control.new()
		blank.custom_minimum_size = HERO_BOX.BOX_SIZE
		blank.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grid.add_child(blank)


# --- picking -------------------------------------------------------------

func _on_box_picked(slot: int) -> void:
	_show_detail(slot)
	var box: Control = _boxes[slot]
	if not _can_pick(box.hero_id):
		return
	_pick(box.hero_id)


func _pick(hero_id: String) -> void:
	if GameState.online:
		Net.pick_hero(hero_id)
		return
	if _active_seat < 0:
		return
	_local_picks[_active_seat] = hero_id
	# On to the next player still choosing -- or, when everyone has, stay on
	# this one so another click changes their pick.
	var nxt: int = _next_unpicked_human(_active_seat)
	if nxt != -1:
		_active_seat = nxt
	_refresh()


# The seat (other than mine) that has `hero_id`, or -1.
func _taken_by(hero_id: String) -> int:
	var picks: Array[String] = _picks()
	for i in picks.size():
		if i != _my_seat() and picks[i] == hero_id and GameState.player_types[i] != GameState.PlayerType.DISABLED:
			return i
	return -1


func _free_heroes(unlocked_only: bool) -> Array[String]:
	var out: Array[String] = []
	for h in Heroes.LIST:
		if _taken_by(h["id"]) == -1 and (not unlocked_only or Saves.is_hero_unlocked(h["id"])):
			out.append(h["id"])
	return out


# Unlocked and free -- or, for a player with no unlocked hero left, any free.
func _can_pick(hero_id: String) -> bool:
	if _my_seat() < 0 or _taken_by(hero_id) != -1:
		return false
	return Saves.is_hero_unlocked(hero_id) or _free_heroes(true).is_empty()


func _on_random() -> void:
	if _my_seat() < 0:
		return
	var pool: Array[String] = _free_heroes(true)
	if pool.is_empty():
		pool = _free_heroes(false)
	if not pool.is_empty():
		_pick(pool.pick_random())


func _picks() -> Array[String]:
	return Net.hero_picks if GameState.online else _local_picks


func _my_seat() -> int:
	if GameState.online:
		var mine: Array[int] = GameState.local_slots()
		return mine[0] if not mine.is_empty() else -1
	return _active_seat


func _next_unpicked_human(after: int) -> int:
	for k in GameState.MAX_PLAYERS:
		var i: int = (after + 1 + k) % GameState.MAX_PLAYERS
		if GameState.player_types[i] == GameState.PlayerType.HUMAN and _local_picks[i] == "":
			return i
	return -1


func _all_picked() -> bool:
	if GameState.online:
		return Net.all_heroes_picked()
	for i in GameState.MAX_PLAYERS:
		if GameState.player_types[i] == GameState.PlayerType.HUMAN and _local_picks[i] == "":
			return false
	return true


# --- display ---------------------------------------------------------------

func _refresh() -> void:
	var picks: Array[String] = _picks()
	var seat: int = _my_seat()
	var current: String = picks[seat] if seat >= 0 else ""
	var fallback: bool = seat >= 0 and _free_heroes(true).is_empty()
	for box in _boxes:
		box.selected = box.hero_id != "" and box.hero_id == current
		var t: int = _taken_by(box.hero_id)
		box.taken_by = GameState.player_names[t] if t >= 0 else ""
		box.taken_color = PLAYER_COLORS[t] if t >= 0 else Color.WHITE
		# No unlocked hero left for this player: every free one is open to them.
		var was_locked: bool = box.locked
		box.locked = not Saves.is_hero_unlocked(box.hero_id) and not (fallback and t == -1)
		if box.locked != was_locked:
			var h: Dictionary = Heroes.get_hero(box.hero_id)
			box.caption = "Level %d" % int(h["unlock_level"]) if box.locked else str(h["name"])
			box.queue_redraw()
	random_button.disabled = seat < 0

	if GameState.online:
		prompt_label.text = "Pick your hero." if current == "" else "You're playing as %s." % Heroes.hero_name(current)
	elif _active_seat >= 0:
		prompt_label.text = "%s, choose your hero." % GameState.player_names[_active_seat]
	else:
		prompt_label.text = "Everyone has a hero. Click a player to change their pick, or start the game."
	if seat >= 0 and (not GameState.online or current == ""):
		prompt_label.add_theme_color_override("font_color", PLAYER_COLORS[seat])
	else:
		prompt_label.add_theme_color_override("font_color", MUTED)

	for child in seats_box.get_children():
		child.queue_free()
	for i in GameState.MAX_PLAYERS:
		var t: int = GameState.player_types[i]
		if t == GameState.PlayerType.DISABLED:
			continue
		var row := Button.new()
		row.flat = true
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.add_theme_font_size_override("font_size", 22)
		row.add_theme_color_override("font_color", PLAYER_COLORS[i])
		row.add_theme_color_override("font_hover_color", PLAYER_COLORS[i].lightened(0.3))
		var who: String = GameState.player_names[i]
		if t == GameState.PlayerType.COMPUTER:
			who += " (Computer)"
		var hero: String = Heroes.hero_name(picks[i]) if picks[i] != "" else ("random, at the start" if t == GameState.PlayerType.COMPUTER else "choosing…")
		var marker: String = "» " if not GameState.online and i == _active_seat else ""
		row.text = "%s%s — %s" % [marker, who, hero]
		# Local game: click a human seat to (re)pick for it.
		if not GameState.online and t == GameState.PlayerType.HUMAN:
			row.pressed.connect(func() -> void:
				_active_seat = i
				_refresh())
		else:
			row.disabled = true
			row.add_theme_color_override("font_disabled_color", PLAYER_COLORS[i])
		seats_box.add_child(row)

	start_button.disabled = not _all_picked()
	if GameState.online and not Net.hosting:
		wait_label.text = "Waiting for the host to start…" if current != "" else "Pick a hero."


func _show_detail(slot: int) -> void:
	if slot < 0 or slot >= _boxes.size():
		detail_name.text = "Heroes"
		_detail_subtitle.visible = false
		detail_text.text = "Each player plays as a hero with special effects for this game. Unlock more heroes by levelling up."
		return
	var box: Control = _boxes[slot]
	var h: Dictionary = Heroes.get_hero(box.hero_id)
	detail_name.text = str(h["name"])
	_detail_subtitle.text = str(h.get("subtitle", ""))
	_detail_subtitle.visible = _detail_subtitle.text != ""
	if box.locked:
		detail_text.text = "%s\nLocked -- reach level %d to unlock (you're level %d)." % [h["description"], int(h["unlock_level"]), Saves.get_level()]
	else:
		detail_text.text = str(h["description"])


# --- buttons ---------------------------------------------------------------

func _on_start() -> void:
	if not _all_picked():
		return
	if GameState.online:
		var o: Dictionary = Net.pending_options
		Net.start_game(bool(o.get("admin", false)), bool(o.get("quick", false)), bool(o.get("blitz", false)))
		return
	var picks: Array[String] = _local_picks.duplicate()
	for i in GameState.MAX_PLAYERS:
		if GameState.player_types[i] == GameState.PlayerType.COMPUTER:
			picks[i] = Heroes.default_ai_hero(picks)
	GameState.player_heroes = picks
	GameState.hero_mode = true
	GameState.local_setup_memory = {}
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _on_back() -> void:
	if GameState.online and Net.hosting:
		# The host takes everyone back to the lobby's Expansions page.
		Net.cancel_hero_select()
	elif GameState.online:
		Net.leave()
		get_tree().change_scene_to_file("res://scenes/start_menu.tscn")
	else:
		# Back to the setup's Expansions page, choices kept (local_setup_memory).
		get_tree().change_scene_to_file("res://scenes/local_setup.tscn")


func _on_kicked(reason: String) -> void:
	prompt_label.text = reason
	prompt_label.add_theme_color_override("font_color", Color(0.9, 0.42, 0.35))
	start_button.disabled = true
	await get_tree().create_timer(2.5).timeout
	if is_inside_tree():
		get_tree().change_scene_to_file("res://scenes/start_menu.tscn")

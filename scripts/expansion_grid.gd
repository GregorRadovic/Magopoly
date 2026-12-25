class_name ExpansionGrid
extends VBoxContainer

# The Expansions page of the Local Game setup: one large square tile per
# expansion this player has unlocked (see expansions.gd /
# Saves.unlocked_expansions()) -- the name across the top, a picture in the
# middle (EXPANSION_IMAGES; blank until one is given), and along the bottom a
# checkbox to include it plus a "View" button that shows its cards. A
# "Select All" checkbox above the tiles checks / unchecks them all and is
# itself checked exactly when all are. With nothing unlocked yet, it says
# what the next expansion takes instead.
#
# Online lobby: the host's copy emits selection_changed so the choice can be
# shown to everyone; a joined player's copy is read_only (no Select All,
# checkboxes greyed) and shows the HOST's expansions, set with show_ids().

const TILE_SIZE: Vector2 = Vector2(250, 250)
const VIEW_CARD_SIZE: Vector2 = Vector2(180, 252)
const MINI_CARD_SCENE: PackedScene = preload("res://scenes/mini_spell_card.tscn")
const SPELL_CARD_SCENE: PackedScene = preload("res://scenes/spell_card.tscn")
const TILE_BG: Color = Color(0.16, 0.16, 0.19)
const TILE_BORDER: Color = Color(0.32, 0.32, 0.38)
const TILE_SELECTED: Color = Color(0.95, 0.78, 0.25)
const IMAGE_BG: Color = Color(0.11, 0.11, 0.13)
const MUTED: Color = Color(0.55, 0.58, 0.66)

# Expansion id -> picture for its tile (filling the picture area, cropped to
# fit). A missing file just leaves the picture area blank.
const EXPANSION_IMAGES: Dictionary = {
	"free_parking": "res://Magopoly Assets/Expansions/free_parking.png",
	"jail": "res://Magopoly Assets/Expansions/jail.png",
	"dice": "res://Magopoly Assets/Expansions/dice.png",
	"ongoing": "res://Magopoly Assets/Expansions/ongoing.png",
	"landmarks": "res://Magopoly Assets/Expansions/landmarks.png",
}

signal selection_changed

# Joined players: look but don't touch.
var read_only: bool = false
# The expansions to show, by id (null: this player's unlocked ones).
var _show_ids: Variant = null

var _boxes: Dictionary = {}    # expansion id -> CheckBox
var _tiles: Dictionary = {}    # expansion id -> PanelContainer
var _all_box: CheckBox
var _viewer: PopupPanel
var _viewer_title: Label
var _viewer_flow: HFlowContainer
var _spell_card: PopupPanel


func _ready() -> void:
	add_theme_constant_override("separation", 22)
	_build_viewer()
	_build()


# Shows exactly these expansions (by id, in release order) -- a joined
# player seeing the host's.
func show_ids(ids: Array) -> void:
	if _show_ids is Array and (_show_ids as Array) == ids:
		return
	_show_ids = ids.duplicate()
	if is_inside_tree():
		_build()


func _build() -> void:
	for c in get_children():
		if c != _viewer and c != _spell_card:
			remove_child(c)
			c.queue_free()
	_boxes.clear()
	_tiles.clear()
	_all_box = null
	var unlocked: Array[Dictionary] = []
	if _show_ids is Array:
		for e in Expansions.LIST:
			if (_show_ids as Array).has(e["id"]):
				unlocked.append(e)
	else:
		unlocked = Saves.unlocked_expansions()
	if unlocked.is_empty() and read_only:
		var none := Label.new()
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		none.add_theme_font_size_override("font_size", 24)
		none.add_theme_color_override("font_color", MUTED)
		none.text = "The host has no expansions yet."
		add_child(none)
		return
	if unlocked.is_empty():
		var hint := Label.new()
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.add_theme_font_size_override("font_size", 24)
		hint.add_theme_color_override("font_color", MUTED)
		var next: Dictionary = _next_locked()
		hint.text = "No expansions yet.\nReach level %d to unlock the %s." % [next["unlock_level"], next["name"]] \
			if not next.is_empty() else "No expansions yet."
		add_child(hint)
		return

	if read_only:
		var note := Label.new()
		note.text = "The host chooses the expansions."
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.add_theme_font_size_override("font_size", 22)
		note.add_theme_color_override("font_color", MUTED)
		add_child(note)
	else:
		_all_box = CheckBox.new()
		_all_box.text = "Select All"
		_all_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_all_box.add_theme_font_size_override("font_size", 24)
		_all_box.toggled.connect(_on_all_toggled)
		add_child(_all_box)

	var flow := HFlowContainer.new()
	flow.alignment = FlowContainer.ALIGNMENT_CENTER
	flow.add_theme_constant_override("h_separation", 24)
	flow.add_theme_constant_override("v_separation", 24)
	add_child(flow)
	for e in unlocked:
		flow.add_child(_make_tile(e))
	_update_all_button()
	# Keep the viewer popup last (drawn over everything).
	move_child(_viewer, get_child_count() - 1)


func _make_tile(e: Dictionary) -> Control:
	var id: String = str(e["id"])
	var tile := PanelContainer.new()
	tile.name = "Tile_" + id
	tile.custom_minimum_size = TILE_SIZE
	tile.tooltip_text = str(e.get("description", ""))
	_tiles[id] = tile
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	tile.add_child(box)

	var title := Label.new()
	title.text = str(e["name"])
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	box.add_child(title)

	var image_bg := Panel.new()
	image_bg.size_flags_vertical = Control.SIZE_EXPAND_FILL
	image_bg.mouse_filter = Control.MOUSE_FILTER_PASS
	image_bg.clip_contents = true
	var ib := StyleBoxFlat.new()
	ib.bg_color = IMAGE_BG
	ib.set_corner_radius_all(6)
	image_bg.add_theme_stylebox_override("panel", ib)
	box.add_child(image_bg)
	var path: String = str(EXPANSION_IMAGES.get(id, ""))
	if path != "" and ResourceLoader.exists(path):
		var pic := TextureRect.new()
		pic.texture = load(path)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.set_anchors_preset(Control.PRESET_FULL_RECT)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		image_bg.add_child(pic)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 10)
	box.add_child(bottom)
	var check := CheckBox.new()
	check.text = "Include"
	check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	check.add_theme_font_size_override("font_size", 20)
	check.disabled = read_only
	check.toggled.connect(func(_on: bool) -> void:
		_update_all_button()
		_style_tile(id)
		selection_changed.emit())
	bottom.add_child(check)
	_boxes[id] = check
	var view := Button.new()
	view.text = "View"
	view.custom_minimum_size = Vector2(80, 0)
	view.add_theme_font_size_override("font_size", 20)
	view.pressed.connect(_open_viewer.bind(e))
	bottom.add_child(view)
	_style_tile(id)
	return tile


# A tile's border lights up while its expansion is included.
func _style_tile(id: String) -> void:
	var on: bool = (_boxes[id] as CheckBox).button_pressed
	var st := StyleBoxFlat.new()
	st.bg_color = TILE_BG
	st.border_color = TILE_SELECTED if on else TILE_BORDER
	st.set_border_width_all(4 if on else 2)
	st.set_corner_radius_all(10)
	st.set_content_margin_all(12)
	(_tiles[id] as PanelContainer).add_theme_stylebox_override("panel", st)


func _all_selected() -> bool:
	for id in _boxes:
		if not (_boxes[id] as CheckBox).button_pressed:
			return false
	return true


# Keep the Select All box in step with the expansions (without re-firing it).
func _update_all_button() -> void:
	if _all_box:
		_all_box.set_pressed_no_signal(_all_selected())


# Checked: select every expansion. Unchecked (only possible while all were
# selected): clear them all.
func _on_all_toggled(on: bool) -> void:
	for id in _boxes:
		(_boxes[id] as CheckBox).set_pressed_no_signal(on)
		_style_tile(id)
	_update_all_button()
	selection_changed.emit()


# The ids shown (this player's unlocked ones, or the host's).
func shown_ids() -> Array[String]:
	var out: Array[String] = []
	for e in Expansions.LIST:
		if _boxes.has(e["id"]):
			out.append(e["id"])
	return out


# Ids of the checked expansions, in release order.
func selected_ids() -> Array[String]:
	var out: Array[String] = []
	for e in Expansions.LIST:
		if _boxes.has(e["id"]) and (_boxes[e["id"]] as CheckBox).button_pressed:
			out.append(e["id"])
	return out


# Checks exactly these (coming back to this page from hero selection).
func set_selected(ids: Array) -> void:
	for id in _boxes:
		(_boxes[id] as CheckBox).set_pressed_no_signal(ids.has(id))
		_style_tile(id)
	_update_all_button()


# --- View: the expansion's cards ---------------------------------------------

func _build_viewer() -> void:
	_viewer = PopupPanel.new()
	_viewer.name = "ExpansionViewer"
	var vs := StyleBoxFlat.new()
	vs.bg_color = Color(0.12, 0.12, 0.14)
	vs.border_color = TILE_BORDER
	vs.set_border_width_all(2)
	vs.set_corner_radius_all(10)
	_viewer.add_theme_stylebox_override("panel", vs)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	_viewer.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	margin.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	_viewer_title = Label.new()
	_viewer_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_viewer_title.add_theme_font_size_override("font_size", 34)
	head.add_child(_viewer_title)
	var close := Button.new()
	close.text = "Close"
	close.custom_minimum_size = Vector2(120, 48)
	close.add_theme_font_size_override("font_size", 22)
	close.pressed.connect(_viewer.hide)
	head.add_child(close)
	var hint := Label.new()
	hint.text = "Click a card to zoom in"
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_color_override("font_color", MUTED)
	box.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	_viewer_flow = HFlowContainer.new()
	_viewer_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_viewer_flow.alignment = FlowContainer.ALIGNMENT_CENTER
	_viewer_flow.add_theme_constant_override("h_separation", 18)
	_viewer_flow.add_theme_constant_override("v_separation", 18)
	scroll.add_child(_viewer_flow)
	add_child(_viewer)
	# The zoom is the viewer's own child popup, so clicking outside it closes
	# just the zoom and leaves the viewer usable.
	_spell_card = SPELL_CARD_SCENE.instantiate()
	_viewer.add_child(_spell_card)


func _open_viewer(e: Dictionary) -> void:
	for c in _viewer_flow.get_children():
		_viewer_flow.remove_child(c)
		c.queue_free()
	var cards: Dictionary = e["cards"]
	_viewer_title.text = "%s  ·  %d cards" % [e["name"], Expansions.card_total(cards)]
	var k: int = 0
	for spell_name in cards:
		var icon_path: String = str(SpellData.SPELLS.get(spell_name, {}).get("icon", ""))
		if icon_path == "" or not ResourceLoader.exists(icon_path):
			continue
		var icon: Texture2D = load(icon_path)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 4)
		_viewer_flow.add_child(col)
		var mini: Control = MINI_CARD_SCENE.instantiate()
		mini.custom_minimum_size = VIEW_CARD_SIZE
		mini.tooltip_text = spell_name
		col.add_child(mini)
		mini.setup(k, icon, true)
		# Zoom when the button is released, not pressed: a popup opened on the
		# press swallowed the release and left later clicks on the cards
		# unanswered (one zoom, then nothing).
		mini.click_area.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and not ev.pressed \
					and (ev.button_index == MOUSE_BUTTON_LEFT or ev.button_index == MOUSE_BUTTON_RIGHT):
				_spell_card.show_card(icon))
		var copies: int = int(cards[spell_name])
		var note: String = ""
		if Expansions.BASE_CARDS.has(spell_name):
			note = "+%d extra base card%s" % [copies, "" if copies == 1 else "s"]
		elif copies > 1:
			note = "×%d" % copies
		if note != "":
			var cap := Label.new()
			cap.text = note
			cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cap.add_theme_font_size_override("font_size", 16)
			cap.add_theme_color_override("font_color", MUTED)
			col.add_child(cap)
		k += 1
	var vp: Vector2 = get_viewport().get_visible_rect().size
	_viewer.popup_centered(Vector2i(int(minf(vp.x * 0.85, 5 * (VIEW_CARD_SIZE.x + 18) + 80)), int(vp.y * 0.85)))


func _next_locked() -> Dictionary:
	var best: Dictionary = {}
	for e in Expansions.LIST:
		if not Saves.is_expansion_unlocked(e["id"]):
			if best.is_empty() or int(e["unlock_level"]) < int(best["unlock_level"]):
				best = e
	return best

extends Node2D
class_name BoardSpace

signal clicked(index: int)
# A landmark badge on this tile was clicked (main.gd zooms in on its card,
# or treats it as a click on the tile while something is being picked).
signal landmark_clicked(index: int, spell: String, landmark_id: int)

# Border thickness, colour-banner height (top strip) and ownership-banner
# thickness -- the ownership banner juts OUTSIDE the tile toward the board's
# centre, offset by OWNER_GAP.
const BORDER: float = 2.0
# Tall enough for three houses side by side (HOUSE_W x HOUSE_H) on the strip.
const BANNER_H: float = 22.0
const OWNER_T: float = 16.0
const OWNER_GAP: float = 2.0
# Price strip, along the tile edge opposite the colour banner.
const PRICE_H: float = 16.0

const MAGIC_FOREST_COLOR: Color = Color(0.6, 0.2, 0.85)
const SPELL_SHOP_COIN_COLOR: Color = Color(0.9, 0.75, 0.15)
# Bright red frame drawn around a property while a spell targeting it sits on
# the pending spell stack (toggled by main.gd via set_targeted()).
const TARGET_OUTLINE_COLOR: Color = Color(1.0, 0.08, 0.08)

@export var index: int = 0:
	set(value):
		index = value
		_update_label()

@export var label_text: String = "":
	set(value):
		label_text = value
		_update_label()

@export var banner_color: Color = Color(0, 0, 0, 0):
	set(value):
		banner_color = value
		_update_banner()

# "", "magic_forest" (purple star), or "spell_shop" (coin).
@export var special_marker: String = "":
	set(value):
		special_marker = value
		_update_special_marker()

# Picture tiles (taxes, railroads, utilities, Magic Forest, Spell Shop): no
# colour banner or corner marker -- the name sits in a strip at the tile's
# top (as it reads), the price at its bottom, and `space_picture` fills the
# space between (left empty until a picture is given). Set by board.gd.
const PICTURE_NAME_H: float = 36.0
const NAME_FONT_SIZE: int = 12

@export var picture_layout: bool = false:
	set(value):
		picture_layout = value
		_apply_layout()
		_update_banner()
		_update_special_marker()

@export var space_picture: Texture2D = null:
	set(value):
		space_picture = value
		_update_space_picture()

# The picture covers the whole tile instead (no name or price shown): Magic
# Forest and Spell Shop. Set by board.gd.
@export var picture_fills_tile: bool = false:
	set(value):
		picture_fills_tile = value
		_apply_layout()
		_update_label()

var _picture_rect: TextureRect = null

# A full-tile picture that stands in for the name text (GO uses the Go
# asset; the GO corner swaps to the Terminus 2 asset while Terminus is in
# play). null = ordinary text tile.
@export var tile_texture: Texture2D = null:
	set(value):
		if value == tile_texture:
			return
		tile_texture = value
		_update_tile_image()

# e.g. "$120" -- shown on the tile edge opposite the colour banner. Empty for
# spaces without a price (GO, Jail, taxes, ...).
@export var price_text: String = "":
	set(value):
		price_text = value
		_update_price()

# Which side of the board this space is on (0 = bottom, 1 = left, 2 = top,
# 3 = right -- matches board.gd's own side numbering, i / SPACES_PER_SIDE).
# Determines which way the ownership banner juts. Set by board.gd on spawn.
@export var board_side: int = 0:
	set(value):
		board_side = value
		_apply_layout()

# Full pixel size of this tile. Corner tiles are square; edge tiles are
# oblong (see board.gd's _tile_rect). Set by board.gd on spawn.
@export var tile_size: Vector2 = Vector2(72, 72):
	set(value):
		tile_size = value
		_apply_layout()

# A corner tile (GO / Jail / Free Parking / Go To Jail). Its text sits at a
# 45-degree tilt rather than one side's orientation, since it's shared
# between two sides. Set by board.gd on spawn.
@export var is_corner: bool = false:
	set(value):
		is_corner = value
		_apply_layout()

@onready var border: ColorRect = $Border
@onready var background: ColorRect = $Background
@onready var tile_image: TextureRect = $TileImage
@onready var label: Label = $IndexLabel
@onready var click_area: Control = $ClickArea
@onready var banner: ColorRect = $ColorBanner
@onready var house_icon: TextureRect = $ColorBanner/HouseIcon
@onready var house_count_label: Label = $ColorBanner/HouseCountLabel
@onready var special_marker_label: Label = $SpecialMarker
@onready var price_label: Label = $PriceLabel
@onready var owner_banner: ColorRect = $OwnerBanner
@onready var owner_banner_label: Label = $OwnerBanner/OwnerBannerLabel

# Index into main.gd's `players` array; -1 means the property is unowned.
# Only meaningful for spaces whose SPACE_DATA type is "property".
# (Named owner_id, not "owner" -- that name collides with Node.owner.)
var owner_id: int = -1

# Only meaningful for color-group properties (not railroads/utilities).
var house_count: int = 0:
	set(value):
		house_count = value
		_update_house_display()

var is_mortgaged: bool = false

# Bright red targeting frame -- built in code (so no .tscn churn) and kept as
# the last child so it draws on top of the tile. Toggled by set_targeted().
var target_outline: Panel = null
var _targeted: bool = false
var _target_color: Color = Color.RED

# Wizard Vision "you'll land here" highlight -- a translucent tint + border in
# the moving player's colour. Built in code; sits under the target frame.
# Toggled by set_landing_highlight().
var landing_highlight: Panel = null

# Houses and landmarks are drawn on `piece_layer`: a Control the size of the
# tile *as it reads* (short side across, banner at its top, price at its
# bottom), turned with the tile's text by _side_rotation() -- so they face
# the same way as the property on every side of the board.
#
# Houses: one icon per house. The first three sit side by side on the colour
# banner; the 4th and 5th in a second row just under it, above the name
# (which moves down to make room -- see _name_banner_inset()).
const HOUSE_W: float = 22.0
const HOUSE_H: float = 19.0
const HOUSE_GAP: float = 2.0
const MAX_HOUSES_SHOWN: int = 5
# House.png with its grey background made transparent and trimmed (House.png
# itself is opaque, which showed as a pale box on the colour banner).
const HOUSE_TEXTURE: Texture2D = preload("res://Magopoly Assets/House Icon.png")
var piece_layer: Control = null
var _house_icons: Array[TextureRect] = []

# Landmarks: a small square icon per landmark (LANDMARK_ICON_DIR), about a
# third of the tile's width, framed in its owner's colour, in the tile's
# bottom corner beside the price. Clicking one zooms the card (main.gd's
# landmark_clicked handler). Up to LANDMARK_SHOWN; a "+N" on the last one
# covers the rest (its tooltip lists them all). Filled by set_landmarks()
# (main.gd's _refresh_landmark_badges).
const LANDMARK_SHOWN: int = 3
# One square icon per landmark, named after it ("Toll Road" -> toll_road.png;
# SVG sources in src/).
const LANDMARK_ICON_DIR: String = "res://Magopoly Assets/Icons/Landmarks/"
const LANDMARK_FRAME: float = 1.5
const LANDMARK_GAP: float = 2.0
var _landmark_items: Array = []
var _landmark_cards: Array[Control] = []
# Board pick (main.gd's _pick_board_space): 1 = can be chosen (gold frame,
# brighter on hover), -1 = can't (dimmed), 0 = no pick in progress.
# Toggled by set_pick_state(). Built in code; sits under the target frame.
const PICK_COLOR: Color = Color(1.0, 0.82, 0.25)
var pick_overlay: Panel = null
var _pick_state: int = 0
var _pick_hovered: bool = false


func _ready() -> void:
	_build_landing_highlight()
	_build_pick_overlay()
	_build_piece_layer()
	_build_target_outline()
	_apply_layout()
	_update_label()
	_update_banner()
	_update_house_display()
	_update_special_marker()
	_update_price()
	_update_tile_image()
	click_area.gui_input.connect(_on_click_area_gui_input)
	click_area.mouse_entered.connect(_on_pick_hover.bind(true))
	click_area.mouse_exited.connect(_on_pick_hover.bind(false))


func _build_target_outline() -> void:
	target_outline = Panel.new()
	target_outline.name = "TargetOutline"
	target_outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target_outline.visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.border_color = TARGET_OUTLINE_COLOR
	style.set_border_width_all(5)
	target_outline.add_theme_stylebox_override("panel", style)
	add_child(target_outline)
	_position_target_outline()


func _build_piece_layer() -> void:
	piece_layer = Control.new()
	piece_layer.name = "PieceLayer"
	piece_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(piece_layer)
	_picture_rect = TextureRect.new()
	_picture_rect.name = "SpacePicture"
	_picture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	piece_layer.add_child(_picture_rect)
	for k in MAX_HOUSES_SHOWN:
		var icon := TextureRect.new()
		icon.texture = HOUSE_TEXTURE
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.visible = false
		piece_layer.add_child(icon)
		_house_icons.append(icon)
	# The old single icon + number are replaced by the row of houses.
	if house_icon:
		house_icon.visible = false
	if house_count_label:
		house_count_label.visible = false


# The tile as it reads: width across the short side, height along the long
# one (a corner tile stays square and unturned).
func _reading_size() -> Vector2:
	if not is_corner and (board_side == 1 or board_side == 3):
		return Vector2(tile_size.y, tile_size.x)
	return tile_size


func _position_piece_layer() -> void:
	if not piece_layer:
		return
	var rs: Vector2 = _reading_size()
	var c: Vector2 = tile_size * 0.5
	_set_rect(piece_layer, c.x - rs.x * 0.5, c.y - rs.y * 0.5, c.x + rs.x * 0.5, c.y + rs.y * 0.5)
	piece_layer.pivot_offset = rs * 0.5
	piece_layer.rotation = 0.0 if is_corner else _side_rotation()
	_layout_space_picture()
	_layout_houses()
	_layout_landmark_cards()


func _layout_houses() -> void:
	if _house_icons.is_empty():
		return
	var rs: Vector2 = _reading_size()
	var shown: int = clampi(house_count, 0, MAX_HOUSES_SHOWN)
	for k in _house_icons.size():
		var icon: TextureRect = _house_icons[k]
		icon.visible = k < shown
		if k >= shown:
			continue
		var row: int = 0 if k < 3 else 1
		var in_row: int = mini(shown, 3) if row == 0 else shown - 3
		var col: int = k if row == 0 else k - 3
		var row_w: float = in_row * HOUSE_W + (in_row - 1) * HOUSE_GAP
		var x: float = (rs.x - row_w) * 0.5 + col * (HOUSE_W + HOUSE_GAP)
		var y: float
		if row == 0:
			y = BORDER + (BANNER_H - HOUSE_H) * 0.5   # on the banner
		else:
			y = BORDER + BANNER_H + 1.0               # just under it
		_set_rect(icon, x, y, x + HOUSE_W, y + HOUSE_H)


# The picture area of a picture tile, in the tile's reading frame: under the
# name strip, above the price.
func _layout_space_picture() -> void:
	if not _picture_rect:
		return
	var rs: Vector2 = _reading_size()
	if picture_fills_tile:
		_set_rect(_picture_rect, BORDER, BORDER, rs.x - BORDER, rs.y - BORDER)
		_picture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_picture_rect.clip_contents = true
	else:
		var pad: float = BORDER + 3.0
		_set_rect(_picture_rect, pad, BORDER + PICTURE_NAME_H, rs.x - pad, rs.y - BORDER - PRICE_H - 2.0)
		_picture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_picture_rect.clip_contents = false
	_update_space_picture()


func _update_space_picture() -> void:
	if _picture_rect:
		_picture_rect.texture = space_picture
		_picture_rect.visible = picture_layout and space_picture != null


# How far the name sits from the banner edge: below the banner, and below the
# second row of houses when there is one.
func _name_banner_inset() -> float:
	var inset: float = BORDER + BANNER_H
	if house_count > 3:
		inset += HOUSE_H + 2.0
	return inset


func _landmark_card_size() -> Vector2:
	var rs: Vector2 = _reading_size()
	var side: float = roundf(minf(rs.x / 2.6, rs.y / 3.4))
	return Vector2(side, side)


func _layout_landmark_cards() -> void:
	var rs: Vector2 = _reading_size()
	var size: Vector2 = _landmark_card_size()
	for k in _landmark_cards.size():
		# Right-to-left from the bottom-right corner, beside the price.
		var x: float = rs.x - BORDER - 1.0 - (k + 1) * size.x - k * LANDMARK_GAP
		var y: float = rs.y - BORDER - 1.0 - size.y
		_set_rect(_landmark_cards[k], x, y, x + size.x, y + size.y)


# `items`: [{"color": Color, "text": String, "glyph": String, "spell": String}],
# one per landmark here.
func set_landmarks(items: Array) -> void:
	if not piece_layer:
		return
	if items == _landmark_items:
		return
	_landmark_items = items.duplicate(true)
	for card in _landmark_cards:
		card.queue_free()
	_landmark_cards.clear()
	var shown: int = mini(items.size(), LANDMARK_SHOWN)
	for k in shown:
		var spell: String = str(items[k].get("spell", ""))
		var card := Panel.new()
		card.name = "Landmark%d" % k
		var tip: String = str(items[k].get("text", ""))
		var extra: int = items.size() - LANDMARK_SHOWN
		if k == shown - 1 and extra > 0:
			var rest: Array[String] = []
			for j in range(k, items.size()):
				rest.append(str(items[j].get("text", "")))
			tip = "\n".join(rest)
		card.tooltip_text = tip
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.gui_input.connect(_on_landmark_badge_input.bind(spell, int(items[k].get("id", -1))))
		# The owner's colour as a thin frame round the card.
		var style := StyleBoxFlat.new()
		style.bg_color = items[k].get("color", Color.WHITE)
		style.set_corner_radius_all(4)
		card.add_theme_stylebox_override("panel", style)
		var art := TextureRect.new()
		# The landmark's own icon (LANDMARK_ICONS); its card art if missing.
		var icon_path: String = LANDMARK_ICON_DIR + spell.to_lower().replace(" ", "_") + ".png"
		if not ResourceLoader.exists(icon_path):
			var art_spell: String = "Treasure Map" if spell == "Buried Treasure" else spell
			icon_path = str(SpellData.SPELLS.get(art_spell, {}).get("icon", ""))
		if icon_path != "" and ResourceLoader.exists(icon_path):
			art.texture = load(icon_path)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_SCALE
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.set_anchors_preset(Control.PRESET_FULL_RECT)
		art.offset_left = LANDMARK_FRAME
		art.offset_top = LANDMARK_FRAME
		art.offset_right = -LANDMARK_FRAME
		art.offset_bottom = -LANDMARK_FRAME
		card.add_child(art)
		if k == shown - 1 and extra > 0:
			var more := Label.new()
			more.text = "+%d" % extra
			more.mouse_filter = Control.MOUSE_FILTER_IGNORE
			more.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			more.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			more.add_theme_font_size_override("font_size", 11)
			more.add_theme_color_override("font_color", Color.WHITE)
			more.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.05))
			more.add_theme_constant_override("outline_size", 4)
			more.set_anchors_preset(Control.PRESET_FULL_RECT)
			card.add_child(more)
		piece_layer.add_child(card)
		_landmark_cards.append(card)
	_layout_landmark_cards()
	# With a card in the corner, the price moves to the other end of its strip.
	if price_label:
		price_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if items.is_empty() else HORIZONTAL_ALIGNMENT_LEFT


# Passing highlight (main.gd's _flash_pass_target): a bright frame and tint
# over the tile that fades out over `seconds`.
var _pass_flash: Panel = null
var _pass_tween: Tween = null


func flash_pass(color: Color, seconds: float) -> void:
	if _pass_flash == null:
		_pass_flash = Panel.new()
		_pass_flash.name = "PassFlash"
		_pass_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.bg_color = Color(color.r, color.g, color.b, 0.35)
		style.border_color = color
		style.set_border_width_all(5)
		_pass_flash.add_theme_stylebox_override("panel", style)
		add_child(_pass_flash)
	_set_rect(_pass_flash, -3.0, -3.0, tile_size.x + 3.0, tile_size.y + 3.0)
	move_child(_pass_flash, get_child_count() - 1)
	if _pass_tween and _pass_tween.is_valid():
		_pass_tween.kill()
	_pass_flash.visible = true
	_pass_flash.modulate.a = 1.0
	_pass_tween = create_tween()
	_pass_tween.tween_interval(seconds * 0.6)
	_pass_tween.tween_property(_pass_flash, "modulate:a", 0.0, seconds * 0.4)
	_pass_tween.tween_callback(func() -> void: _pass_flash.visible = false)


func _position_target_outline() -> void:
	if target_outline:
		_set_rect(target_outline, -3.0, -3.0, tile_size.x + 3.0, tile_size.y + 3.0)


func _build_landing_highlight() -> void:
	landing_highlight = Panel.new()
	landing_highlight.name = "LandingHighlight"
	landing_highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	landing_highlight.visible = false
	add_child(landing_highlight)
	_position_landing_highlight()


func _position_landing_highlight() -> void:
	if landing_highlight:
		_set_rect(landing_highlight, BORDER, BORDER, tile_size.x - BORDER, tile_size.y - BORDER)


# Called by main.gd's _update_wizard_vision(). `on` false clears it; `color`
# is the moving player's colour.
func set_landing_highlight(on: bool, color: Color = Color.WHITE) -> void:
	if not landing_highlight:
		return
	landing_highlight.visible = on
	if not on:
		return
	var style := StyleBoxFlat.new()
	style.bg_color = Color(color.r, color.g, color.b, 0.30)
	style.border_color = color
	style.set_border_width_all(3)
	landing_highlight.add_theme_stylebox_override("panel", style)


func _build_pick_overlay() -> void:
	pick_overlay = Panel.new()
	pick_overlay.name = "PickOverlay"
	pick_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pick_overlay.visible = false
	add_child(pick_overlay)
	_position_pick_overlay()


func _position_pick_overlay() -> void:
	if pick_overlay:
		_set_rect(pick_overlay, 0.0, 0.0, tile_size.x, tile_size.y)


func set_pick_state(state: int) -> void:
	_pick_state = state
	if click_area:
		click_area.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if state == 1 else Control.CURSOR_ARROW
	_update_pick_overlay()


func _on_pick_hover(on: bool) -> void:
	_pick_hovered = on
	if _pick_state == 1:
		_update_pick_overlay()


func _update_pick_overlay() -> void:
	if not pick_overlay:
		return
	pick_overlay.visible = _pick_state != 0
	if _pick_state == 0:
		return
	var style := StyleBoxFlat.new()
	if _pick_state == 1:
		style.bg_color = Color(PICK_COLOR.r, PICK_COLOR.g, PICK_COLOR.b, 0.38 if _pick_hovered else 0.16)
		style.border_color = PICK_COLOR
		style.set_border_width_all(5 if _pick_hovered else 4)
	else:
		style.bg_color = Color(0.0, 0.0, 0.0, 0.55)
	pick_overlay.add_theme_stylebox_override("panel", style)


# Called by main.gd's _refresh_spell_target_highlights(). `color` is the
# casting player's colour, so it's clear whose spell it is.
func set_targeted(value: bool, color: Color = TARGET_OUTLINE_COLOR) -> void:
	if _targeted == value and (not value or _target_color == color):
		return
	_targeted = value
	_target_color = color
	if target_outline:
		target_outline.visible = value
		var style: StyleBoxFlat = target_outline.get_theme_stylebox("panel")
		style.border_color = color
		style.bg_color = Color(color.r, color.g, color.b, 0.12)


func _on_landmark_badge_input(event: InputEvent, spell: String, landmark_id: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		landmark_clicked.emit(index, spell, landmark_id)


func _on_click_area_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		clicked.emit(index)


# Sizes every child to the current tile_size. A no-op until the @onready
# nodes exist (the setters can fire before _ready during board generation);
# _ready() calls it again once they do.
func _apply_layout() -> void:
	_position_piece_layer()
	_position_pick_overlay()
	var w: float = tile_size.x
	var h: float = tile_size.y

	if border:
		_set_rect(border, 0.0, 0.0, w, h)
	if background:
		_set_rect(background, BORDER, BORDER, w - BORDER, h - BORDER)
	if tile_image:
		_set_rect(tile_image, BORDER, BORDER, w - BORDER, h - BORDER)
	if click_area:
		_set_rect(click_area, 0.0, 0.0, w, h)

	_position_landing_highlight()
	_position_special_marker()
	_position_color_banner()
	_position_price_label()
	_position_name_label()
	_position_owner_banner()
	_position_target_outline()


# The special marker (Magic Forest star / Spell Shop coin) sits in the tile's
# top-left corner *as the tile reads* -- so it steps clockwise round the
# corners as the side rotation increases: screen top-left on the bottom row,
# top-right on the left column, bottom-right on the top row, bottom-left on
# the right column.
func _position_special_marker() -> void:
	if not special_marker_label:
		return
	var w: float = tile_size.x
	var h: float = tile_size.y
	var m: float = 18.0
	var pad: float = BORDER + 2.0
	var x: float
	var y: float
	match board_side:
		0: x = pad;               y = pad
		1: x = w - pad - m;       y = pad
		2: x = w - pad - m;       y = h - pad - m
		_: x = pad;               y = h - pad - m
	_set_rect(special_marker_label, x, y, x + m, y + m)
	special_marker_label.pivot_offset = Vector2(m * 0.5, m * 0.5)
	special_marker_label.rotation = _side_rotation()


func _set_rect(node: Control, l: float, t: float, r: float, b: float) -> void:
	node.offset_left = l
	node.offset_top = t
	node.offset_right = r
	node.offset_bottom = b


# The colour strip runs along the tile edge that faces the board's centre --
# top for the bottom row, bottom for the top row, and vertically down the
# inner edge for the two side columns (same as a real Monopoly board).
func _position_color_banner() -> void:
	if not banner:
		return
	var w: float = tile_size.x
	var h: float = tile_size.y
	match board_side:
		0:  # bottom row -- strip along the top
			_set_rect(banner, BORDER, BORDER, w - BORDER, BORDER + BANNER_H)
		2:  # top row -- strip along the bottom
			_set_rect(banner, BORDER, h - BORDER - BANNER_H, w - BORDER, h - BORDER)
		1:  # left column -- strip down the right edge
			_set_rect(banner, w - BORDER - BANNER_H, BORDER, w - BORDER, h - BORDER)
		_:  # right column -- strip down the left edge
			_set_rect(banner, BORDER, BORDER, BORDER + BANNER_H, h - BORDER)

	# The houses on it are drawn by piece_layer (_layout_houses).


# The price sits along the tile edge OPPOSITE the colour banner (its local
# "bottom"): bottom of the bottom row, top of the top row, and down the
# outer vertical edge of each side column (rotated to read along it).
func _position_price_label() -> void:
	if not price_label:
		return
	var w: float = tile_size.x
	var h: float = tile_size.y
	match board_side:
		0:  # bottom row -- price along the bottom
			_flat_strip(price_label, BORDER, h - BORDER - PRICE_H, w - BORDER, h - BORDER)
		2:  # top row -- price along the top (upside-down, like the name)
			_flat_strip(price_label, BORDER, BORDER, w - BORDER, BORDER + PRICE_H)
		1:  # left column -- price down the left (outer) edge
			_rotated_edge_band(price_label, BORDER + PRICE_H * 0.5)
		_:  # right column -- price down the right (outer) edge
			_rotated_edge_band(price_label, w - BORDER - PRICE_H * 0.5)


# A horizontal strip, turned to this side's orientation (0 or PI) about its
# own centre.
func _flat_strip(node: Control, l: float, t: float, r: float, b: float) -> void:
	_set_rect(node, l, t, r, b)
	node.pivot_offset = Vector2((r - l) * 0.5, (b - t) * 0.5)
	node.rotation = _side_rotation()


# Lays `node` as a vertical band centred on x = `center_x`, spanning the
# tile's height: the label keeps its natural (band-length x PRICE_H) shape
# and rotates to that side's orientation about its centre, which is pinned
# to the band centre.
func _rotated_edge_band(node: Control, center_x: float) -> void:
	var h: float = tile_size.y
	var band: float = h - 2.0 * BORDER
	var cy: float = h * 0.5
	node.offset_left = center_x - band * 0.5
	node.offset_top = cy - PRICE_H * 0.5
	node.offset_right = center_x + band * 0.5
	node.offset_bottom = cy + PRICE_H * 0.5
	node.pivot_offset = Vector2(band * 0.5, PRICE_H * 0.5)
	node.rotation = _side_rotation()


# How far to turn text on this tile so it reads for a player sitting on its
# side: bottom upright, top upside-down, and a quarter-turn each way for the
# columns. A corner tile sits between two sides, so its text points at the
# board centre instead -- a 45-degree diagonal that steps a quarter-turn per
# corner (GO 315, Jail 45, Free Parking 135, Go To Jail 225). Board sides:
# 0 bottom, 1 left, 2 top, 3 right.
func _side_rotation() -> float:
	if is_corner:
		return -PI / 4.0 + board_side * PI / 2.0
	match board_side:
		1: return PI / 2.0
		2: return PI
		3: return -PI / 2.0
		_: return 0.0


# The tile name occupies the clear rectangle between the colour banner and
# the price strip, turned to this side's orientation.
func _position_name_label() -> void:
	if not label:
		return
	var w: float = tile_size.x
	var h: float = tile_size.y
	var b: float = _name_banner_inset()    # colour-banner side (+ 2nd house row)
	var p: float = BORDER + PRICE_H        # price side inset
	var area: Rect2
	if is_corner:
		# No colour strip or price -- just a centred square, tilted 45 deg.
		var m: float = BORDER + 4.0
		area = Rect2(m, m, w - 2.0 * m, h - 2.0 * m)
	elif picture_layout:
		# The name strip along the tile's top as it reads (the inner edge,
		# where a property's colour banner would be).
		var n: float = PICTURE_NAME_H
		match board_side:
			0: area = Rect2(1.0, BORDER, w - 2.0, n)
			2: area = Rect2(1.0, h - BORDER - n, w - 2.0, n)
			1: area = Rect2(w - BORDER - n, 1.0, n, h - 2.0)
			_: area = Rect2(BORDER, 1.0, n, h - 2.0)
	else:
		match board_side:
			0: area = Rect2(1.0, b, w - 2.0, h - b - p)
			2: area = Rect2(1.0, p, w - 2.0, h - b - p)
			1: area = Rect2(p, 1.0, w - b - p, h - 2.0)
			_: area = Rect2(b, 1.0, w - b - p, h - 2.0)

	# A quarter-turn swaps the label's own width/height so its rotated
	# footprint still fills `area`; it's then centred and pivoted on centre.
	var swap: bool = not is_corner and (board_side == 1 or board_side == 3)
	var lw: float = area.size.y if swap else area.size.x
	var lh: float = area.size.x if swap else area.size.y
	var c: Vector2 = area.position + area.size * 0.5
	_set_rect(label, c.x - lw * 0.5, c.y - lh * 0.5, c.x + lw * 0.5, c.y + lh * 0.5)
	label.pivot_offset = Vector2(lw * 0.5, lh * 0.5)
	label.rotation = _side_rotation()
	_fit_picture_name(lw, lh)


# A picture tile's name must fit its strip: shrink the font until the longest
# word fits across and every line fits in the strip's height.
func _fit_picture_name(lw: float, lh: float) -> void:
	if not picture_layout or is_corner:
		label.remove_theme_font_size_override("font_size")
		label.add_theme_font_size_override("font_size", NAME_FONT_SIZE)
		label.remove_theme_constant_override("line_spacing")
		return
	var font: Font = label.get_theme_font("font")
	var words: PackedStringArray = label.text.split(" ", false)
	var fs: int = NAME_FONT_SIZE
	while fs > 8:
		var widest: float = 0.0
		for wd in words:
			widest = maxf(widest, font.get_string_size(wd, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		var lines: int = 1
		var line_w: float = 0.0
		var space_w: float = font.get_string_size(" ", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		for wd in words:
			var ww: float = font.get_string_size(wd, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if line_w > 0.0 and line_w + space_w + ww > lw - 4.0:
				lines += 1
				line_w = ww
			else:
				line_w += (space_w if line_w > 0.0 else 0.0) + ww
		if widest <= lw - 4.0 and lines * font.get_height(fs) <= lh + 2.0:
			break
		fs -= 1
	label.add_theme_font_size_override("font_size", fs)
	label.add_theme_constant_override("line_spacing", -2)


func _update_price() -> void:
	if price_label:
		price_label.text = price_text
		price_label.visible = price_text != ""


func _update_label() -> void:
	if label:
		label.text = label_text if label_text != "" else str(index)
		label.visible = tile_texture == null and not (picture_layout and picture_fills_tile)


func _update_tile_image() -> void:
	if tile_image:
		tile_image.texture = tile_texture
		tile_image.visible = tile_texture != null
	if label:
		label.visible = tile_texture == null and not (picture_layout and picture_fills_tile)


func _update_banner() -> void:
	if banner:
		banner.color = Color(0, 0, 0, 0) if picture_layout else banner_color


func _update_house_display() -> void:
	_layout_houses()
	# A 4th / 5th house takes a row under the banner; the name moves down.
	_position_name_label()


# Positions the ownership banner just outside the tile edge that faces the
# board's centre. Bottom/top rows get a flat horizontal banner; the left/
# right columns get a tall narrow one, so its label rotates 90 degrees to
# fit (see _layout_owner_label_rotated).
func _position_owner_banner() -> void:
	if not owner_banner:
		return
	var w: float = tile_size.x
	var h: float = tile_size.y
	match board_side:
		0:  # bottom row -- jut up
			owner_banner.offset_left = BORDER
			owner_banner.offset_top = -(OWNER_T + OWNER_GAP)
			owner_banner.offset_right = w - BORDER
			owner_banner.offset_bottom = -OWNER_GAP
			_layout_owner_label_flat()
		2:  # top row -- jut down
			owner_banner.offset_left = BORDER
			owner_banner.offset_top = h + OWNER_GAP
			owner_banner.offset_right = w - BORDER
			owner_banner.offset_bottom = h + OWNER_GAP + OWNER_T
			_layout_owner_label_flat()
		1:  # left column -- jut right
			owner_banner.offset_left = w + OWNER_GAP
			owner_banner.offset_top = BORDER
			owner_banner.offset_right = w + OWNER_GAP + OWNER_T
			owner_banner.offset_bottom = h - BORDER
			_layout_owner_label_rotated()
		_:  # right column -- jut left
			owner_banner.offset_left = -(OWNER_T + OWNER_GAP)
			owner_banner.offset_top = BORDER
			owner_banner.offset_right = -OWNER_GAP
			owner_banner.offset_bottom = h - BORDER
			_layout_owner_label_rotated()


func _layout_owner_label_flat() -> void:
	if not owner_banner_label:
		return
	var lw: float = tile_size.x - 2.0 * BORDER
	owner_banner_label.offset_left = 0.0
	owner_banner_label.offset_top = 0.0
	owner_banner_label.offset_right = lw
	owner_banner_label.offset_bottom = OWNER_T
	owner_banner_label.pivot_offset = Vector2(lw * 0.5, OWNER_T * 0.5)
	owner_banner_label.rotation = _side_rotation()  # 0 bottom, PI (upside-down) top


# The banner here is OWNER_T wide x `band` tall. The label keeps its natural
# `band` x OWNER_T shape (so text lays out as elsewhere) and rotates 90 deg
# about its own centre, which is pinned to the banner's centre -- the rotated
# footprint then exactly fills the banner.
func _layout_owner_label_rotated() -> void:
	if not owner_banner_label:
		return
	var band: float = tile_size.y - 2.0 * BORDER
	owner_banner_label.offset_left = OWNER_T * 0.5 - band * 0.5
	owner_banner_label.offset_top = band * 0.5 - OWNER_T * 0.5
	owner_banner_label.offset_right = OWNER_T * 0.5 + band * 0.5
	owner_banner_label.offset_bottom = band * 0.5 + OWNER_T * 0.5
	owner_banner_label.pivot_offset = Vector2(band * 0.5, OWNER_T * 0.5)
	owner_banner_label.rotation = _side_rotation()  # PI/2 left, -PI/2 right


# `new_owner_id` of -1 hides the banner (unowned/returned to the bank).
# `owner_color` is the owning player's color, passed in rather than looked
# up here -- this script has no knowledge of main.gd's PLAYER_COLORS.
func set_owner_banner(new_owner_id: int, owner_color: Color) -> void:
	if not owner_banner:
		return
	if new_owner_id == -1:
		owner_banner.visible = false
		return
	owner_banner.visible = true
	owner_banner.color = owner_color
	owner_banner_label.text = "P%d" % (new_owner_id + 1)


func _update_special_marker() -> void:
	if not special_marker_label:
		return
	if picture_layout:
		special_marker_label.visible = false  # the picture says what it is
		return
	match special_marker:
		"magic_forest":
			special_marker_label.visible = true
			special_marker_label.text = "★"  # star
			special_marker_label.remove_theme_stylebox_override("normal")
			special_marker_label.add_theme_color_override("font_color", MAGIC_FOREST_COLOR)
		"spell_shop":
			special_marker_label.visible = true
			special_marker_label.text = "$"
			special_marker_label.add_theme_color_override("font_color", Color.BLACK)
			var coin_style := StyleBoxFlat.new()
			coin_style.bg_color = SPELL_SHOP_COIN_COLOR
			coin_style.corner_radius_top_left = 20
			coin_style.corner_radius_top_right = 20
			coin_style.corner_radius_bottom_left = 20
			coin_style.corner_radius_bottom_right = 20
			special_marker_label.add_theme_stylebox_override("normal", coin_style)
		_:
			special_marker_label.visible = false

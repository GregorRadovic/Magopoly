extends Control

# Section 1 of a Players-panel row, top to bottom:
#   - the player's profile picture with their name across the top (and a
#     Jail symbol in the top-right corner while they're in Jail),
#   - a row with their money,
#   - a row of up to three symbols, each shown only when the player has at
#     least one of its thing: spiral (Temporary Attunement), fire (ongoing
#     enchantments on them), target (landmarks they own). The row folds away
#     when none of them apply.
# Name and money are in the player's colour. Hovering a symbol (or the Jail
# symbol) emits symbol_hovered so main.gd can show the details. The picture
# is the hero-select placeholder (a dark square with a silhouette, see
# hero_box.gd) until real portraits exist.

signal symbol_hovered(kind: String, on: bool, rect: Rect2)
# Hero Mode: the picture was clicked (use the hero's ability).
signal picture_clicked

const PICTURE_SIZE: Vector2 = Vector2(140, 140)
const MONEY_ROW_H: float = 34.0
const SYMBOL_ROW_H: float = 34.0
const SYMBOL_SIZE: float = 28.0
const JAIL_SIZE: float = 30.0
const SYMBOL_TEXTURES: Dictionary = {
	"attunement": preload("res://Magopoly Assets/Icons/spiral.svg"),
	"ongoing": preload("res://Magopoly Assets/Icons/fire.svg"),
	"landmarks": preload("res://Magopoly Assets/Icons/target.svg"),
}
const JAIL_TEXTURE: Texture2D = preload("res://Magopoly Assets/Icons/jail.svg")
const SYMBOL_TIPS: Dictionary = {
	"attunement": "Temporary Attunement",
	"ongoing": "Ongoing enchantments",
	"landmarks": "Landmarks",
	"jail": "In Jail",
	"hero": "Hero",
}
const GOLD: Color = Color(1.0, 0.8, 0.25)
const BG: Color = Color(0.2, 0.2, 0.24)
const SILHOUETTE: Color = Color(0.46, 0.47, 0.53)
const NAME_SIZE: int = 20
const MONEY_SIZE: int = 26

var player_color: Color = Color.WHITE
var picture: Texture2D = null   # Hero Mode: the hero's portrait
var _name_label: Label
var _money_label: Label
var _symbol_row: HBoxContainer
var _symbols: Dictionary = {}
var _jail_icon: TextureRect
var _hero_zone: Control
# Hero Mode: "" (no clickable ability), "ready" or "used"; uses left.
var ultimate_state: String = ""
var charges_left: int = 0


func _init() -> void:
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	mouse_filter = Control.MOUSE_FILTER_PASS
	_name_label = _make_label(NAME_SIZE)
	_name_label.name = "NameLabel"
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.position = Vector2(4, 2)
	_name_label.size = Vector2(PICTURE_SIZE.x - 8, 30)
	add_child(_name_label)

	# Hovering the picture shows the hero; clicking it uses their ability.
	# Under the Jail symbol (added after), so that keeps its own tooltip.
	_hero_zone = Control.new()
	_hero_zone.name = "HeroZone"
	_hero_zone.position = Vector2.ZERO
	_hero_zone.size = PICTURE_SIZE
	_hero_zone.mouse_filter = Control.MOUSE_FILTER_STOP
	_hero_zone.mouse_default_cursor_shape = Control.CURSOR_HELP
	_hero_zone.visible = false
	_hero_zone.mouse_entered.connect(func() -> void: symbol_hovered.emit("hero", true, _hero_zone.get_global_rect()))
	_hero_zone.mouse_exited.connect(func() -> void: symbol_hovered.emit("hero", false, _hero_zone.get_global_rect()))
	_hero_zone.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			picture_clicked.emit())
	add_child(_hero_zone)
	_symbols["hero"] = _hero_zone

	_jail_icon = _make_icon(JAIL_TEXTURE, JAIL_SIZE, "jail")
	_jail_icon.name = "Jail"
	_jail_icon.position = Vector2(PICTURE_SIZE.x - JAIL_SIZE - 4, 4)
	_jail_icon.size = Vector2(JAIL_SIZE, JAIL_SIZE)
	add_child(_jail_icon)

	_money_label = _make_label(MONEY_SIZE)
	_money_label.name = "MoneyLabel"
	_money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_money_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_money_label.position = Vector2(0, PICTURE_SIZE.y)
	_money_label.size = Vector2(PICTURE_SIZE.x, MONEY_ROW_H)
	add_child(_money_label)

	_symbol_row = HBoxContainer.new()
	_symbol_row.name = "Symbols"
	_symbol_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_symbol_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_symbol_row.add_theme_constant_override("separation", 10)
	_symbol_row.position = Vector2(0, PICTURE_SIZE.y + MONEY_ROW_H)
	_symbol_row.size = Vector2(PICTURE_SIZE.x, SYMBOL_ROW_H)
	add_child(_symbol_row)
	for kind in ["attunement", "ongoing", "landmarks"]:
		var icon: TextureRect = _make_icon(SYMBOL_TEXTURES[kind], SYMBOL_SIZE, kind)
		icon.name = kind.capitalize()
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_symbol_row.add_child(icon)
		_symbols[kind] = icon
	_symbols["jail"] = _jail_icon
	_update_size()


func _make_label(font_size: int) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.07))
	l.add_theme_constant_override("outline_size", 6)
	return l


func _make_icon(tex: Texture2D, side: float, kind: String) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = tex
	icon.custom_minimum_size = Vector2(side, side)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_STOP
	icon.mouse_default_cursor_shape = Control.CURSOR_HELP
	icon.visible = false
	icon.mouse_entered.connect(func() -> void: symbol_hovered.emit(kind, true, icon.get_global_rect()))
	icon.mouse_exited.connect(func() -> void: symbol_hovered.emit(kind, false, icon.get_global_rect()))
	return icon


# Picture + money row, plus the symbol row only while it has something in it.
func _update_size() -> void:
	var any: bool = false
	for kind in ["attunement", "ongoing", "landmarks"]:
		any = any or _symbols[kind].visible
	_symbol_row.visible = any
	custom_minimum_size = Vector2(PICTURE_SIZE.x, PICTURE_SIZE.y + MONEY_ROW_H + (SYMBOL_ROW_H if any else 0.0))


func set_player_color(c: Color) -> void:
	player_color = c
	_name_label.add_theme_color_override("font_color", c)
	_money_label.add_theme_color_override("font_color", c)
	queue_redraw()


func set_info(player_name: String, money: int) -> void:
	_name_label.text = player_name
	_money_label.text = "$%d" % money
	_fit_name()


# Shrink a long name until it fits across the picture (clear of the Jail
# symbol when that's showing).
func _fit_name() -> void:
	var room: float = PICTURE_SIZE.x - 10.0 - (2.0 * (JAIL_SIZE + 4.0) if _jail_icon.visible else 0.0)
	var font: Font = get_theme_default_font()
	var fs: int = NAME_SIZE
	while fs > 11 and font.get_string_size(_name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
		fs -= 1
	_name_label.add_theme_font_size_override("font_size", fs)


# Shows each symbol only if its count is above zero.
func set_symbols(attunement: int, ongoing: int, landmarks: int) -> void:
	_symbols["attunement"].visible = attunement > 0
	_symbols["ongoing"].visible = ongoing > 0
	_symbols["landmarks"].visible = landmarks > 0
	_update_size()


func set_picture(tex: Texture2D) -> void:
	picture = tex
	queue_redraw()


# Hero Mode: whether this seat has a hero (hover info), and its ability's
# state -- a gold border with the uses left while it's "ready".
func set_hero(has_hero: bool, state: String, uses: int = 0) -> void:
	_hero_zone.visible = has_hero
	_hero_zone.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if state == "ready" else Control.CURSOR_HELP
	if state != ultimate_state or uses != charges_left:
		ultimate_state = state
		charges_left = uses
		queue_redraw()


func set_jailed(jailed: bool) -> void:
	if _jail_icon.visible == jailed:
		return
	_jail_icon.visible = jailed
	_fit_name()


func symbol_visible(kind: String) -> bool:
	return _symbols[kind].visible


func symbol_rect(kind: String) -> Rect2:
	return _symbols[kind].get_global_rect()


func get_name_text() -> String:
	return _name_label.text


func get_money_text() -> String:
	return _money_label.text


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, PICTURE_SIZE)
	draw_rect(r, BG)
	if picture:
		draw_texture_rect(picture, r, false)
		# Darken the top so the name reads over the picture.
		for k in 30:
			draw_rect(Rect2(0, k, r.size.x, 1), Color(0, 0, 0, 0.55 * (1.0 - k / 30.0)))
		draw_rect(r, player_color.darkened(0.2), false, 3.0)
		_draw_ultimate(r)
		return
	# Same silhouette as the hero-select placeholder, set a little lower so
	# the name has room above the head.
	var area := Rect2(Vector2(8, 24), Vector2(r.size.x - 16, r.size.y - 24))
	var cx: float = area.get_center().x
	var head_r: float = area.size.x * 0.17
	draw_circle(Vector2(cx, area.position.y + area.size.y * 0.34), head_r, SILHOUETTE)
	var shoulders := Rect2(cx - area.size.x * 0.32, area.position.y + area.size.y * 0.62,
		area.size.x * 0.64, area.size.y * 0.38)
	draw_rect(shoulders, SILHOUETTE)
	draw_circle(Vector2(cx, shoulders.position.y + 2), area.size.x * 0.32, SILHOUETTE)
	draw_rect(r, player_color.darkened(0.2), false, 3.0)
	_draw_ultimate(r)


# A ready ability: a gold frame and a gold star badge (bottom left) with the
# number of uses left when there's more than one.
func _draw_ultimate(r: Rect2) -> void:
	if ultimate_state != "ready":
		return
	draw_rect(r.grow(-1.5), GOLD, false, 4.0)
	var c := Vector2(r.position.x + 18, r.end.y - 18)
	draw_circle(c, 14, Color(0.1, 0.08, 0.04, 0.9))
	draw_circle(c, 14, GOLD, false, 2.0)
	var pts := PackedVector2Array()
	for k in 10:
		var a: float = -PI / 2 + k * PI / 5
		var rad: float = 10.0 if k % 2 == 0 else 4.2
		pts.append(c + Vector2(cos(a), sin(a)) * rad)
	draw_colored_polygon(pts, GOLD)
	if charges_left > 1:
		var font: Font = get_theme_default_font()
		var t: String = "x%d" % charges_left
		var pos := Vector2(c.x + 17, c.y + 7)
		draw_string_outline(font, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, Color(0.05, 0.05, 0.07))
		draw_string(font, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, GOLD)

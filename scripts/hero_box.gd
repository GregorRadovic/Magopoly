extends Control

# One box in the hero selection roster: the hero's portrait (or, without
# one, a placeholder -- the hero's colour with a simple silhouette) and name,
# or a locked tile with a padlock.

signal picked(slot: int)
signal hovered(slot: int)

const BOX_SIZE: Vector2 = Vector2(136, 168)
const LOCKED_BG: Color = Color(0.16, 0.16, 0.19)
const LOCK_COLOR: Color = Color(0.42, 0.44, 0.52)
const SELECTED_BORDER: Color = Color(0.996, 0.85, 0.35)
const HOVER_BORDER: Color = Color(0.75, 0.78, 0.88)

var slot: int = -1
var hero_id: String = ""
var locked: bool = true
var caption: String = ""          # name, or "Level N" while locked
var portrait_color: Color = Color.GRAY
var picture: Texture2D = null      # the hero's portrait, if there is one
var selected: bool = false:
	set(v):
		selected = v
		queue_redraw()
# Another seat has this hero: "" (free) or who has it, drawn in their colour
# over a dimmed portrait. Can't be picked.
var taken_by: String = "":
	set(v):
		if v != taken_by:
			taken_by = v
			mouse_default_cursor_shape = Control.CURSOR_ARROW if v != "" else Control.CURSOR_POINTING_HAND
			queue_redraw()
var taken_color: Color = Color.WHITE
var _hover: bool = false


func _init() -> void:
	custom_minimum_size = BOX_SIZE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(func() -> void:
		_hover = true
		queue_redraw()
		hovered.emit(slot))
	mouse_exited.connect(func() -> void:
		_hover = false
		queue_redraw())


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		picked.emit(slot)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var portrait := Rect2(Vector2(8, 8), Vector2(size.x - 16, size.y - 48))
	draw_rect(r, LOCKED_BG if locked else Color(0.2, 0.2, 0.24))
	if locked:
		_draw_padlock(portrait.get_center() + Vector2(0, 4))
	else:
		if picture:
			draw_texture_rect(picture, portrait, false)
		else:
			draw_rect(portrait, portrait_color.darkened(0.25))
			_draw_silhouette(portrait)
	var font: Font = get_theme_default_font()
	if taken_by != "" and not locked:
		draw_rect(portrait, Color(0.05, 0.05, 0.07, 0.68))
		var fs: int = 18
		while fs > 11 and font.get_string_size(taken_by, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > portrait.size.x - 8:
			fs -= 1
		var ty: float = portrait.get_center().y + fs * 0.35
		draw_string_outline(font, Vector2(portrait.position.x, ty), taken_by, HORIZONTAL_ALIGNMENT_CENTER, portrait.size.x, fs, 5, Color(0.03, 0.03, 0.05))
		draw_string(font, Vector2(portrait.position.x, ty), taken_by, HORIZONTAL_ALIGNMENT_CENTER, portrait.size.x, fs, taken_color)
	# Shrink long names until they fit the box.
	var font_size: int = 17
	while font_size > 11 and font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > size.x - 10:
		font_size -= 1
	var text_color: Color = LOCK_COLOR if locked else Color(0.95, 0.95, 0.97)
	draw_string(font, Vector2(4, size.y - 15), caption, HORIZONTAL_ALIGNMENT_CENTER, size.x - 8, font_size, text_color)
	var border: Color = SELECTED_BORDER if selected else (HOVER_BORDER if _hover and not locked and taken_by == "" else Color(0.3, 0.3, 0.36))
	if taken_by != "" and not selected:
		border = taken_color.darkened(0.15)
	draw_rect(r, border, false, 4.0 if selected else 2.0)


func _draw_silhouette(area: Rect2) -> void:
	var c: Color = portrait_color.lightened(0.35)
	var cx: float = area.get_center().x
	var head_r: float = area.size.x * 0.17
	draw_circle(Vector2(cx, area.position.y + area.size.y * 0.36), head_r, c)
	var shoulders := Rect2(cx - area.size.x * 0.32, area.position.y + area.size.y * 0.62,
		area.size.x * 0.64, area.size.y * 0.38)
	draw_rect(shoulders, c)
	draw_circle(Vector2(cx, shoulders.position.y + 2), area.size.x * 0.32, c)


func _draw_padlock(center: Vector2) -> void:
	var body := Rect2(center + Vector2(-20, -6), Vector2(40, 32))
	draw_arc(center + Vector2(0, -8), 13, PI, TAU, 24, LOCK_COLOR, 5.0)
	draw_line(center + Vector2(-13, -8), center + Vector2(-13, -4), LOCK_COLOR, 5.0)
	draw_line(center + Vector2(13, -8), center + Vector2(13, -4), LOCK_COLOR, 5.0)
	draw_rect(body, LOCK_COLOR)
	draw_circle(body.get_center() + Vector2(0, -3), 4, LOCKED_BG)

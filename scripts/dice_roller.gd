extends Node2D

# Two dice shown just below the action panel while a roll is "in flight"
# (the response window). The real result is already known the moment Roll is
# pressed -- this is purely to cover the wait. roll() tumbles the faces for
# `duration_sec`, then settles on the real values; finish_now() settles them
# early (called when someone pauses); clear_dice() removes them (next roll /
# end of turn).

const DIE_SIZE: float = 60.0
const GAP: float = 18.0
const PIP_R: float = 5.0
const SHUFFLE_MS: int = 55

const BODY_COLOR: Color = Color(0.97, 0.97, 0.94)
const EDGE_COLOR: Color = Color(0.1, 0.1, 0.12)
const PIP_COLOR: Color = Color(0.1, 0.1, 0.12)
const DOUBLES_COLOR: Color = Color(1.0, 0.82, 0.25)
const DOUBLES_FONT_SIZE: int = 26
const DOUBLES_GAP: float = 12.0

var _shown: Array[int] = [1, 1]
var _final: Array[int] = [1, 1]
var _rolling: bool = false
var _visible_dice: bool = false
var _end_msec: int = 0
var _next_shuffle_msec: int = 0
var _jitter: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
# Which dice are tumbling (a spell like Dodge rerolls just one).
var _tumbling: Array[bool] = [false, false]

# Die pick (main.gd's _pick_die): both dice get a gold frame and the one
# clicked is reported as 1 or 2.
signal die_picked(which: int)
const PICK_COLOR: Color = Color(1.0, 0.82, 0.25)
var _picking: bool = false
var _pick_hover: int = 0
# 0: either die can be picked; 1 or 2: only that one.
var _pick_only: int = 0

# A die whose value isn't decided yet (Master Plan, before it's set or
# rolled) shows a "?" -- pass UNKNOWN as its value.
const UNKNOWN: int = -2

# Face dropdown (Master Plan): one die gets a gold frame and a tab; click it
# to open the six faces in a column above it, click a face to set the die.
signal face_chosen(which: int, face: int)
const DD_FACE: float = 34.0
const DD_GAP: float = 5.0
const DD_TAB_H: float = 18.0
var _dd_die: int = 0          # 1 or 2 while a dropdown is offered, else 0
var _dd_open: bool = false
var _dd_hover: int = 0        # face under the mouse in the open list, 0 = none
var _dd_hover_die: bool = false


# Tumbles the dice for `duration_sec` and settles on (die1, die2). `mask`
# picks which dice tumble -- 1 = the first, 2 = the second, 3 = both; the
# other just shows its value (Dodge rerolling one die).
func roll(die1: int, die2: int, duration_sec: float, mask: int = 3) -> void:
	_final = [die1, die2]
	for i in 2:
		_tumbling[i] = (mask & (1 << i)) != 0
		_shown[i] = randi_range(1, 6) if _tumbling[i] else _final[i]
	_rolling = true
	_visible_dice = true
	_end_msec = GameState.now_msec() + int(maxf(0.05, duration_sec) * 1000.0)
	_next_shuffle_msec = 0
	queue_redraw()


func finish_now() -> void:
	if not _rolling:
		return
	_rolling = false
	_tumbling = [false, false]
	_shown = _final.duplicate()
	_jitter = [Vector2.ZERO, Vector2.ZERO]
	queue_redraw()


# Lets the player click a die (gold frames). `only`: 1 or 2 to offer just
# that die; 0 for either.
func start_pick(only: int = 0) -> void:
	finish_now()
	_visible_dice = true
	_picking = true
	_pick_only = only
	_pick_hover = 0
	queue_redraw()


# Offers the face dropdown on die `which` (1 or 2). Answers via face_chosen.
func start_face_dropdown(which: int) -> void:
	finish_now()
	_visible_dice = true
	_dd_die = which
	_dd_open = false
	_dd_hover = 0
	queue_redraw()


func stop_face_dropdown() -> void:
	_dd_die = 0
	_dd_open = false
	_dd_hover = 0
	_dd_hover_die = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	queue_redraw()


func _die_origin(i: int) -> Vector2:
	return Vector2(i * (DIE_SIZE + GAP), 0.0)


# The die + its ▼ tab: clicking anywhere on it opens / closes the list.
func _dd_handle_rect() -> Rect2:
	var o: Vector2 = _die_origin(_dd_die - 1)
	return Rect2(o, Vector2(DIE_SIZE, DIE_SIZE + DD_TAB_H)).grow(6.0)


# Face `f` (1..6) in the open list: a column ABOVE the die (1 at the top),
# over the action panel -- below the dice is the edge of the board.
func _dd_face_rect(f: int) -> Rect2:
	var o: Vector2 = _die_origin(_dd_die - 1)
	var x: float = o.x + (DIE_SIZE - DD_FACE) * 0.5
	var y: float = o.y - 14.0 - (7 - f) * (DD_FACE + DD_GAP) + DD_GAP
	return Rect2(Vector2(x, y), Vector2(DD_FACE, DD_FACE))


func _dd_face_at(local: Vector2) -> int:
	if not _dd_open:
		return 0
	for f in range(1, 7):
		if _dd_face_rect(f).grow(2.0).has_point(local):
			return f
	return 0


func _dd_input(event: InputEvent) -> void:
	var local: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
	if event is InputEventMouseMotion:
		var hover: int = _dd_face_at(local)
		var on_die: bool = _dd_handle_rect().has_point(local)
		if hover != _dd_hover or on_die != _dd_hover_die:
			_dd_hover = hover
			_dd_hover_die = on_die
			Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if (hover or on_die) else Input.CURSOR_ARROW)
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var face: int = _dd_face_at(local)
		if face:
			get_viewport().set_input_as_handled()
			var which: int = _dd_die
			_final[which - 1] = face
			_shown[which - 1] = face
			stop_face_dropdown()
			face_chosen.emit(which, face)
		elif _dd_handle_rect().has_point(local):
			get_viewport().set_input_as_handled()
			_dd_open = not _dd_open
			queue_redraw()
		elif _dd_open:
			_dd_open = false
			queue_redraw()


func stop_pick() -> void:
	_picking = false
	_pick_hover = 0
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	queue_redraw()


# 1 or 2 for the die under `screen_pos`, else 0.
func _die_at(screen_pos: Vector2) -> int:
	var local: Vector2 = get_global_transform_with_canvas().affine_inverse() * screen_pos
	for i in 2:
		if _pick_only != 0 and _pick_only != i + 1:
			continue
		var rect := Rect2(Vector2(i * (DIE_SIZE + GAP), 0.0), Vector2(DIE_SIZE, DIE_SIZE)).grow(6.0)
		if rect.has_point(local):
			return i + 1
	return 0


# _input, not _unhandled_input: the dice sit over the action panel, which
# would otherwise swallow the click.
func _input(event: InputEvent) -> void:
	if _dd_die != 0 and (event is InputEventMouseMotion or event is InputEventMouseButton):
		_dd_input(event)
		return
	if not _picking:
		return
	if event is InputEventMouseMotion:
		var hover: int = _die_at(event.position)
		if hover != _pick_hover:
			_pick_hover = hover
			Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if hover else Input.CURSOR_ARROW)
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var which: int = _die_at(event.position)
		if which:
			get_viewport().set_input_as_handled()
			die_picked.emit(which)


func clear_dice() -> void:
	_rolling = false
	_visible_dice = false
	queue_redraw()


func _process(_delta: float) -> void:
	if not _rolling:
		return
	var now: int = GameState.now_msec()
	if now >= _end_msec:
		finish_now()
		return
	if now >= _next_shuffle_msec:
		_next_shuffle_msec = now + SHUFFLE_MS
		for i in 2:
			if _tumbling[i]:
				_shown[i] = randi_range(1, 6)
				_jitter[i] = Vector2(randf_range(-3.0, 3.0), randf_range(-3.0, 3.0))
		queue_redraw()


func _draw() -> void:
	if not _visible_dice:
		return
	for i in 2:
		var origin: Vector2 = Vector2(i * (DIE_SIZE + GAP), 0.0) + _jitter[i]
		_draw_die(origin, _shown[i])
		if _picking and (_pick_only == 0 or _pick_only == i + 1):
			var frame := Rect2(origin, Vector2(DIE_SIZE, DIE_SIZE)).grow(6.0)
			if _pick_hover == i + 1:
				draw_rect(frame, Color(PICK_COLOR.r, PICK_COLOR.g, PICK_COLOR.b, 0.35))
				_draw_die(origin, _shown[i])
			draw_rect(frame, PICK_COLOR, false, 5.0 if _pick_hover == i + 1 else 3.0)
		if _dd_die == i + 1:
			_draw_dropdown(origin)
	# "Doubles!" for as long as the settled dice match -- double zero (Veto)
	# counts too -- it follows any spell that changes the dice, since those
	# re-roll() them.
	if not _rolling and _shown[0] == _shown[1] and _shown[0] >= 0:
		var font: Font = ThemeDB.fallback_font
		var text: String = "Doubles!"
		var width: float = 2.0 * DIE_SIZE + GAP
		var y: float = -DOUBLES_GAP
		draw_string_outline(font, Vector2(0.0, y), text, HORIZONTAL_ALIGNMENT_CENTER, width, DOUBLES_FONT_SIZE, 6, Color(0.1, 0.1, 0.12))
		draw_string(font, Vector2(0.0, y), text, HORIZONTAL_ALIGNMENT_CENTER, width, DOUBLES_FONT_SIZE, DOUBLES_COLOR)


func _draw_die(origin: Vector2, face: int, size: float = DIE_SIZE) -> void:
	var rect := Rect2(origin, Vector2(size, size))
	draw_rect(rect, BODY_COLOR)
	draw_rect(rect, EDGE_COLOR, false, 2.0)
	if face == UNKNOWN:
		var font: Font = ThemeDB.fallback_font
		var fs: int = int(size * 0.6)
		draw_string(font, origin + Vector2(0.0, size * 0.5 + fs * 0.35), "?", HORIZONTAL_ALIGNMENT_CENTER, size, fs, Color(0.45, 0.45, 0.5))
		return
	for p in _pips(face):
		draw_circle(origin + p * size, PIP_R * size / DIE_SIZE, PIP_COLOR)


# The dropdown on a die: gold frame + tab, and -- open -- the six faces.
func _draw_dropdown(origin: Vector2) -> void:
	var handle: Rect2 = Rect2(origin, Vector2(DIE_SIZE, DIE_SIZE + DD_TAB_H)).grow(6.0)
	if _dd_hover_die:
		draw_rect(handle, Color(PICK_COLOR.r, PICK_COLOR.g, PICK_COLOR.b, 0.25))
		_draw_die(origin, _shown[_dd_die - 1])
	draw_rect(handle, PICK_COLOR, false, 3.0)
	# The tab under the die, with a ▼ (▲ while open).
	var tab := Rect2(origin + Vector2(0.0, DIE_SIZE + 2.0), Vector2(DIE_SIZE, DD_TAB_H - 2.0))
	draw_rect(tab, PICK_COLOR)
	var cx: float = tab.position.x + tab.size.x * 0.5
	var cy: float = tab.position.y + tab.size.y * 0.5
	var tri: PackedVector2Array
	# ▲ while closed (the list opens upward), ▼ while open.
	if not _dd_open:
		tri = PackedVector2Array([Vector2(cx - 6, cy + 3), Vector2(cx + 6, cy + 3), Vector2(cx, cy - 4)])
	else:
		tri = PackedVector2Array([Vector2(cx - 6, cy - 3), Vector2(cx + 6, cy - 3), Vector2(cx, cy + 4)])
	draw_colored_polygon(tri, Color(0.12, 0.12, 0.14))
	if not _dd_open:
		return
	var first: Rect2 = _dd_face_rect(1)
	var last: Rect2 = _dd_face_rect(6)
	var panel := Rect2(first.position - Vector2(6, 6), Vector2(DD_FACE + 12.0, last.end.y - first.position.y + 12.0))
	draw_rect(panel, Color(0.13, 0.13, 0.15, 0.97))
	draw_rect(panel, PICK_COLOR, false, 2.0)
	for f in range(1, 7):
		var r: Rect2 = _dd_face_rect(f)
		if _dd_hover == f:
			draw_rect(r.grow(3.0), PICK_COLOR)
		_draw_die(r.position, f, DD_FACE)


func _pips(face: int) -> Array:
	var c := Vector2(0.5, 0.5)
	var tl := Vector2(0.27, 0.27)
	var tr := Vector2(0.73, 0.27)
	var bl := Vector2(0.27, 0.73)
	var br := Vector2(0.73, 0.73)
	var ml := Vector2(0.27, 0.5)
	var mr := Vector2(0.73, 0.5)
	match face:
		1: return [c]
		2: return [tl, br]
		3: return [tl, c, br]
		4: return [tl, tr, bl, br]
		5: return [tl, tr, c, bl, br]
		6: return [tl, tr, ml, mr, bl, br]
	return []

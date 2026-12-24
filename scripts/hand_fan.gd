class_name HandFan
extends ScrollContainer

# A hand of spell cards, face-up, fanned: one overlapping row (each card
# covers its left neighbour by OVERLAP of a card's width), tilted through
# FAN_DEG from the first card to the last with the ends dipping FAN_SAG lower
# than the middle. The card under the mouse grows a little (HOVER_SCALE) and
# draws above its neighbours. Scrolls sideways when the row is wider than the
# space it has. Left click -> card_clicked(index), right click ->
# card_right_clicked(index), where index is whatever the entry said (the
# hand index, for main.gd's always-visible hand).
#
# show_entries() takes [{index, icon, highlight}] -- `highlight` outlines the
# card in gold with a small `tag` on it (e.g. "Offered" during a trade) -- and
# only rebuilds when they change, so hovering isn't reset by the frequent
# panel refreshes.

signal card_clicked(index: int)
signal card_right_clicked(index: int)

const MINI_CARD_SCENE: PackedScene = preload("res://scenes/mini_spell_card.tscn")
const OVERLAP: float = 1.0 / 6.0
const FAN_DEG: float = 10.0
const FAN_SAG: float = 16.0
const HOVER_SCALE: float = 1.1
const HIGHLIGHT: Color = Color(1.0, 0.82, 0.25)

var card_size: Vector2 = Vector2(150, 210)
var _row: Control
var _shown: Array = []
var _entries: Array = []


func _init() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mouse_filter = Control.MOUSE_FILTER_PASS
	_row = Control.new()
	_row.name = "Row"
	_row.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_row)
	# Centred while the hand fits: lay out again when our width changes.
	resized.connect(func() -> void:
		_shown = []
		show_entries(_entries))


# The height the fan needs for `card_size` (room for a card to grow, the
# arc's dip and a scroll bar).
func needed_height() -> float:
	return card_size.y * HOVER_SCALE + FAN_SAG + 10.0 + 14.0


func show_entries(entries: Array) -> void:
	var key: Array = []
	for e in entries:
		key.append([e["index"], e["icon"], bool(e.get("highlight", false)), str(e.get("tag", ""))])
	if key == _shown:
		return
	_shown = key
	_entries = entries.duplicate()
	for c in _row.get_children():
		_row.remove_child(c)
		c.queue_free()
	var step: float = card_size.x * (1.0 - OVERLAP)
	var grow: Vector2 = card_size * (HOVER_SCALE - 1.0)
	var n: int = entries.size()
	var fan_w: float = card_size.x + step * maxi(0, n - 1) + grow.x
	# Centred in the space we have; scrolls from the left once it's wider.
	var left: float = maxf(0.0, (size.x - fan_w) * 0.5)
	_row.custom_minimum_size = Vector2(fan_w + left, card_size.y + grow.y + FAN_SAG + 10.0)
	for k in n:
		var e: Dictionary = entries[k]
		var t: float = 0.0 if n <= 1 else (float(k) / (n - 1)) * 2.0 - 1.0
		var holder := Control.new()
		holder.mouse_filter = Control.MOUSE_FILTER_PASS
		holder.position = Vector2(left + grow.x * 0.5 + step * k, grow.y + 4.0 + FAN_SAG * t * t)
		holder.size = card_size
		holder.pivot_offset = Vector2(card_size.x * 0.5, card_size.y)
		holder.rotation = deg_to_rad(FAN_DEG * 0.5 * t)
		holder.set_meta("slot", k)
		_row.add_child(holder)
		var mini: Control = MINI_CARD_SCENE.instantiate()
		mini.custom_minimum_size = card_size
		mini.size = card_size
		holder.add_child(mini)
		mini.setup(int(e["index"]), e["icon"])
		var idx: int = int(e["index"])
		mini.card_clicked.connect(func(_i: int) -> void: card_clicked.emit(idx))
		mini.card_right_clicked.connect(func(_i: int) -> void: card_right_clicked.emit(idx))
		# The card's ClickArea is what the mouse actually lands on.
		mini.click_area.mouse_entered.connect(_hover.bind(holder, true))
		mini.click_area.mouse_exited.connect(_hover.bind(holder, false))
		if bool(e.get("highlight", false)):
			_add_highlight(holder, str(e.get("tag", "")))


func _add_highlight(holder: Control, tag: String) -> void:
	var frame := Panel.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.draw_center = false
	st.border_color = HIGHLIGHT
	st.set_border_width_all(4)
	st.set_corner_radius_all(8)
	frame.add_theme_stylebox_override("panel", st)
	frame.position = Vector2(-3, -3)
	frame.size = card_size + Vector2(6, 6)
	holder.add_child(frame)
	if tag == "":
		return
	var label := Label.new()
	label.text = tag
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color(0.12, 0.09, 0.02))
	var ts := StyleBoxFlat.new()
	ts.bg_color = HIGHLIGHT
	ts.set_corner_radius_all(4)
	ts.content_margin_left = 6
	ts.content_margin_right = 6
	label.add_theme_stylebox_override("normal", ts)
	label.position = Vector2(card_size.x * 0.5 - 30, -12)
	holder.add_child(label)


# The hovered card grows a little and draws above the cards covering it --
# by moving to the end of the row (drawn last), not by raising its z_index,
# which would lift it over everything else on screen too (a popup's blur).
func _hover(holder: Control, on: bool) -> void:
	if not is_instance_valid(holder) or holder.get_parent() != _row:
		return
	_row.move_child(holder, _row.get_child_count() - 1 if on else int(holder.get_meta("slot", 0)))
	var tw: Tween = holder.create_tween()
	tw.tween_property(holder, "scale", Vector2.ONE * (HOVER_SCALE if on else 1.0), 0.1).set_ease(Tween.EASE_OUT)


# The cards in hand order (tests and screenshots).
func card_holders() -> Array:
	var out: Array = _row.get_children()
	out.sort_custom(func(a, b): return int(a.get_meta("slot", 0)) < int(b.get_meta("slot", 0)))
	return out

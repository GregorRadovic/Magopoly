extends PopupPanel

# A near-bare zoom of a spell's full art -- no panel background, no Close
# button (clicking anywhere outside dismisses it, like any popup).

const FALLBACK_SIZE: Vector2i = Vector2i(660, 920)

# Tallest the zoom may be.
var max_height: float = 950.0
# Tutorial: the y the card must stay above (the top of the tutorial's text
# box; 0 = no limit). The card then fits -- and is centred -- in the space
# above it, whatever the screen resolution. Set by main.gd.
var keep_above: float = 0.0
const KEEP_ABOVE_GAP: float = 14.0

@onready var icon_rect: TextureRect = $Root/IconRect


# Notes under the card (show_card's `notes`): a landmark's activations left,
# where it sends you, and so on.
const NOTES_FONT: int = 22
const NOTE_LINE_H: float = 30.0
var _notes_label: Label


func show_card(icon: Texture2D, notes: Array = []) -> void:
	icon_rect.texture = icon
	var notes_h: float = 0.0
	if _notes_label == null:
		_notes_label = Label.new()
		_notes_label.name = "NotesLabel"
		_notes_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_notes_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_notes_label.add_theme_font_size_override("font_size", NOTES_FONT)
		_notes_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.6))
		_notes_label.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.06))
		_notes_label.add_theme_constant_override("outline_size", 6)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.08, 0.08, 0.1, 0.92)
		bg.set_corner_radius_all(8)
		bg.set_content_margin_all(8)
		_notes_label.add_theme_stylebox_override("normal", bg)
		$Root.add_child(_notes_label)
	_notes_label.visible = not notes.is_empty()
	_notes_label.text = "\n".join(PackedStringArray(notes))
	if not notes.is_empty():
		notes_h = notes.size() * NOTE_LINE_H + 22.0
	icon_rect.anchor_bottom = 1.0
	icon_rect.offset_bottom = -notes_h
	_notes_label.anchor_left = 0.0
	_notes_label.anchor_right = 1.0
	_notes_label.anchor_top = 1.0
	_notes_label.anchor_bottom = 1.0
	_notes_label.offset_top = -notes_h + 6.0
	_notes_label.offset_bottom = 0.0
	var tex: Vector2 = Vector2(icon.get_size()) if icon != null else Vector2.ZERO
	if tex.x <= 0.0 or tex.y <= 0.0:
		popup_centered(FALLBACK_SIZE)
		return
	# Show it as tall as it'll comfortably fit, keeping the art's aspect
	# (with room for the notes below).
	var vp: Vector2 = get_tree().root.get_visible_rect().size
	var target_h: float = minf(max_height, vp.y * 0.9) - notes_h
	if keep_above > 0.0:
		target_h = minf(target_h, keep_above - 2.0 * KEEP_ABOVE_GAP)
	var target_w: float = target_h * tex.x / tex.y
	if keep_above > 0.0:
		var top: float = (keep_above - target_h - notes_h) * 0.5
		popup(Rect2i(Vector2i(roundi((vp.x - target_w) * 0.5), roundi(top)), Vector2i(roundi(target_w), roundi(target_h + notes_h))))
		return
	popup_centered(Vector2i(roundi(target_w), roundi(target_h + notes_h)))

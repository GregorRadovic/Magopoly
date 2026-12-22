class_name ModeOptions
extends RefCounted

# The game-mode options on the setup screens (Local Game, the online lobby
# and what joined players see of it): what each one does, shown in a line
# under the options while it's hovered. Keys are the checkboxes' node names.

const INFO: Dictionary = {
	"AdminModeCheckBox": "Admin Mode: for testing. Adds Admin buttons to the game for choosing the dice roll and handing out properties and spells.",
	"QuickstartModeCheckBox": "Quickstart Mode: every player starts with 3 random properties and 2 random spells.",
	"BlitzstartModeCheckBox": "BlitzStart Mode: every player starts with 6 random properties and 4 random spells. Up to 4 players; overrides Quickstart.",
	"HeroModeCheckBox": "Hero Mode: before the game starts, each player chooses a Hero with special effects.",
}
const IDLE: String = "Hover over an option to see what it does."


# Hooks each checkbox up so hovering it shows its line in `info_label`.
static func wire(boxes: Array, info_label: Label) -> void:
	for box in boxes:
		var text: String = INFO.get(box.name, "")
		box.tooltip_text = text
		box.mouse_entered.connect(func() -> void: info_label.text = text)
		box.mouse_exited.connect(func() -> void: info_label.text = IDLE)

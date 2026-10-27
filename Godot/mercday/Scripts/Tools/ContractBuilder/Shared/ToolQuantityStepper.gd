@tool
class_name ToolQuantityStepper extends QuantityStepper

#QuantityStepper for editor tools, made by make() from ToolQuantityStepper.tscn; _init primes the glyph Icons.
#The editor has no UiSfx or GameSfx autoload, so there _sounds_on skips the click and reject cues.

const SCENE_PATH: String = "res://Scenes/Tools/Shared/ToolQuantityStepper.tscn"


static func make(low: int, high: int, start: int) -> ToolQuantityStepper:
	var made: ToolQuantityStepper = (load(SCENE_PATH) as PackedScene).instantiate() as ToolQuantityStepper
	made.min_value = low
	made.max_value = high
	made.value = start
	return made


func _init() -> void:
	ToolIcons.prime()


func _sounds_on() -> bool:
	return not Engine.is_editor_hint()

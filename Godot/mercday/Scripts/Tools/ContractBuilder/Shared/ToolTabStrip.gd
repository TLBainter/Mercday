@tool
class_name ToolTabStrip extends TabStrip

#TabStrip for editor tools: it builds from the tool tab scene in place of TAB_SCENE.

const TOOL_TAB_SCENE: PackedScene = preload("res://Scenes/Tools/Shared/ToolTabButton.tscn")


func _tab_scene() -> PackedScene:
	return TOOL_TAB_SCENE

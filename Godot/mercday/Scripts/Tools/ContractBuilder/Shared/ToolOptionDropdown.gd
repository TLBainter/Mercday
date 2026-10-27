@tool
class_name ToolOptionDropdown extends OptionDropdown

#OptionDropdown for editor tools: the @tool subclass makes the editor run the original's code on this node.
#The caret icon reads the Icons tables, so _init primes them first; OptionDropdown has no _init of its own.
#Edit ToolOptionDropdown.tscn as text and never save it from the scene editor: that save writes runtime state into it.

const TOOL_SCENE_PATH: String = "res://Scenes/Tools/Shared/ToolOptionDropdown.tscn"


func _init() -> void:
	ToolIcons.prime()


#The toggle is sized before the dropdown enters the tree; its scene minimum is 92 px with clipped text.
static func make_tool(toggle_size: Vector2) -> ToolOptionDropdown:
	var dropdown: ToolOptionDropdown = (load(TOOL_SCENE_PATH) as PackedScene).instantiate() as ToolOptionDropdown
	(dropdown.get_node(^"Toggle") as Control).custom_minimum_size = toggle_size
	dropdown.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return dropdown

@tool
class_name ToolBevelButton extends BevelButton

#BevelButton for editor tools: the @tool subclass makes the editor run the original's code on this node.
#Edit ToolBevelButton.tscn as text and never save it from the scene editor: that save writes runtime state into it.

const TOOL_SCENE_PATH: String = "res://Scenes/Tools/Shared/ToolBevelButton.tscn"


#BevelButton.make on the tool scene.
static func make_tool(label: String, kind_name: StringName, wanted: Vector2) -> ToolBevelButton:
	var node: ToolBevelButton = (load(TOOL_SCENE_PATH) as PackedScene).instantiate() as ToolBevelButton
	node.text = label
	node.kind = kind_name
	node.min_size = wanted
	node.custom_minimum_size = wanted
	return node


#A blue toggle in group that turns orange while it is the pressed one.
static func make_radio(label: String, group: ButtonGroup, wanted: Vector2) -> ToolBevelButton:
	var radio: ToolBevelButton = make_tool(label, &"blue", wanted)
	radio.toggle_mode = true
	radio.button_group = group
	radio.active_kind = &"orange"
	radio.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return radio

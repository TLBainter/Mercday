@tool
class_name ToolListRow extends ListRow

#ListRow for editor tools: the @tool subclass makes the editor run the original's code on this node.
#Edit ToolListRow.tscn as text and never save it from the scene editor: that save writes runtime state into it.

const TOOL_SCENE: String = "res://Scenes/Tools/Shared/ToolListRow.tscn"
const ROW_HEIGHT: float = 34.0
const STRIP_WIDTH: float = 4.0
#The script swap in the scene keeps the BevelButton values of these over what ListRow._init set, so make_row copies them back.
const ROW_LOOK: Array[StringName] = [&"fill", &"hi", &"lo", &"hover_fill", &"pressed_fill", &"click_move", &"click_shade",
	&"hover_move", &"hover_shade", &"stay_move", &"stay_shade", &"active_move", &"active_shade"]

var strip_color: Color = Color.TRANSPARENT:
	set(value):
		strip_color = value
		queue_redraw()


static func make_row() -> ToolListRow:
	var row: ToolListRow = (load(TOOL_SCENE) as PackedScene).instantiate() as ToolListRow
	var fresh: ListRow = ListRow.new()
	for key: StringName in ROW_LOOK:
		row.set(key, fresh.get(key))
	fresh.free()
	row.custom_minimum_size.y = ROW_HEIGHT
	return row


func _init() -> void:
	super()
	custom_minimum_size.y = ROW_HEIGHT


func _draw() -> void:
	super()
	if strip_color.a > 0.0:
		draw_rect(Rect2(content_margin, content_margin, STRIP_WIDTH, maxf(size.y - content_margin * 2.0, 0.0)), strip_color)

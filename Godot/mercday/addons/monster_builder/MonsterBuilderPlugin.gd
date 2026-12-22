@tool
extends EditorPlugin

#Adds Project > Tools > Monster Builder, which runs the builder scene as the played scene. The row checks read
#DataManager and the stats sheet, which only load in a running game, so the builder runs there instead of in the editor.

const MENU_NAME: String = "Monster Builder"
const SCENE_PATH: String = "res://Scenes/Tools/MonsterBuilder.tscn"


func _enter_tree() -> void:
	add_tool_menu_item(MENU_NAME, _open)


func _exit_tree() -> void:
	remove_tool_menu_item(MENU_NAME)


func _open() -> void:
	if not ResourceLoader.exists(SCENE_PATH):
		push_error("Monster Builder: cannot find %s" % SCENE_PATH)
		return
	EditorInterface.play_custom_scene(SCENE_PATH)

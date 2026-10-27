@tool
class_name ToolModalDialog extends ModalDialog

#ModalDialog for editor tools, made from ToolModalDialog.tscn; its close X reads Icons, so _init primes them.
#The editor has no UiSfx autoload, so there _sounds_on skips the summon and dismiss sounds.


func _init() -> void:
	ToolIcons.prime()


func _sounds_on() -> bool:
	return not Engine.is_editor_hint()

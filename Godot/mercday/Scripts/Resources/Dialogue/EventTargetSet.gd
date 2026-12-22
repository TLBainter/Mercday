@tool
class_name EventTargetSet extends Resource

#The click targets an event can wait on.

@export var rows: Array[EventTargetRow] = []


#The row with this id; null when there is none.
func row(id: StringName) -> EventTargetRow:
	for entry: EventTargetRow in rows:
		if entry != null and entry.id == id:
			return entry
	return null

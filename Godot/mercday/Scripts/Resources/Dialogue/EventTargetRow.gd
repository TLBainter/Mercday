@tool
class_name EventTargetRow extends Resource

#One click target of an event. find lists the event ids tried in order to reach its control, allow the ids that
#stay live while it waits, until the name of the handler that reports it done; speed is the clock speed of a
#speed button, -1 for any other row. many opens every control that answers to the find id, so any of them can act.

@export var id: StringName = &""
@export var find: Array[StringName] = []
@export var marks: Array[StringName] = []
@export var allow: Array[StringName] = []
@export var until: StringName = &""
@export var speed: int = -1
@export var many: bool = false

@tool
class_name EventNode extends Resource

#One step of an event script. id is the sheet row the node shows, empty on a node without a row; label names the
#node for jumps; to is the label the runner jumps to after the node when go is empty. An empty name is unset.

@export var id: StringName = &""
@export var label: StringName = &""
@export var fx: StringName = &""
@export var branches: Dictionary = {}
@export var go: StringName = &""
@export var to: StringName = &""
@export var only: StringName = &""
@export var cam: StringName = &""
@export var scold: StringName = &""
@export var resume: StringName = &""
@export var good: StringName = &""
@export var mid: StringName = &""
@export var low: StringName = &""
@export var ok: StringName = &""
@export var fail: StringName = &""
@export var once: bool = false
@export var last: bool = false

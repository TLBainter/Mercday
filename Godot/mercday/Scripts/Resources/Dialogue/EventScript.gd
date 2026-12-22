@tool
class_name EventScript extends Resource

#An event: its nodes in play order.

@export var nodes: Array[EventNode] = []


#The index of the first node that carries the label; -1 when none does.
func index_of(label: StringName) -> int:
	if label == &"":
		return -1
	for i: int in range(nodes.size()):
		if nodes[i] != null and nodes[i].label == label:
			return i
	return -1

@tool
class_name RouteNode extends Resource
#One baked route node; id equals its index in RouteNetwork.nodes.

enum Kind { SETTLEMENT, STATION, JUNCTION, BRIDGE }

@export var id: int = 0
@export var kind: int = Kind.JUNCTION
@export var pos: Vector3 = Vector3.ZERO
#Settlements row id; Marida Station uses its label key.
@export var settlement_key: StringName = &""
@export var nation: int = 0
#bridge_list index, -1 when the node is no bridge end.
@export var bridge_id: int = -1
@export var edge_ids: PackedInt32Array = PackedInt32Array()

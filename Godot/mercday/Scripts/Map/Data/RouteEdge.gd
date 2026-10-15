@tool
class_name RouteEdge extends Resource
#One baked route edge with its draped world curve and travel length in km.

const MODE_FOOT: int = 1
const MODE_CARAVAN: int = 2
const MODE_TRAIN: int = 4

@export var id: int = 0
@export var a: int = -1
@export var b: int = -1
@export var mode_mask: int = 0
@export var curve: Curve3D
@export var length_km: float = 0.0
@export var bridge_id: int = -1
@export var nation: int = 0
#Majority trail group 0-6; -1 on bridge edges.
@export var surface: int = -1


func allows(mode: int) -> bool:
	return mode == 0 or (mode_mask & mode) != 0


func other(node_id: int) -> int:
	if node_id == a:
		return b
	if node_id == b:
		return a
	return -1


#Curve point km along the edge measured from from_node; km maps onto the baked curve by length ratio.
func point_at(km: float, from_node: int) -> Vector3:
	if curve == null or curve.point_count == 0:
		return Vector3.ZERO
	if length_km <= 0.0:
		return curve.get_point_position(0)
	var baked: float = curve.get_baked_length()
	var offset: float = clampf(km, 0.0, length_km) * baked / length_km
	if from_node == b and from_node != a:
		offset = baked - offset
	return curve.sample_baked(offset)


static func mode_of(key: String) -> int:
	match key:
		"foot":
			return MODE_FOOT
		"caravan", "horse":
			return MODE_CARAVAN
		"train":
			return MODE_TRAIN
	return 0


static func xz_length(c: Curve3D) -> float:
	if c == null:
		return 0.0
	var total: float = 0.0
	for i: int in range(1, c.point_count):
		var p: Vector3 = c.get_point_position(i - 1)
		var q: Vector3 = c.get_point_position(i)
		total += Vector2(p.x, p.z).distance_to(Vector2(q.x, q.z))
	return total

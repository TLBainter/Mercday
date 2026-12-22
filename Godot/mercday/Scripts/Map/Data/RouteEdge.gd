@tool
class_name RouteEdge extends Resource
#One baked route edge with its draped world curve and travel length in km.

const MODE_FOOT: int = 1
const MODE_CARAVAN: int = 2
const MODE_TRAIN: int = 4
#Foot connector across open ground; only a query whose mask carries this bit sees it.
const MODE_CUT: int = 8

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
#Connector only: walked km per FootCost part from a to b and from b to a, and the image px points from a to b.
var parts_ab: Dictionary = {}
var parts_ba: Dictionary = {}
var pts: PackedVector2Array = PackedVector2Array()


#Mode 0 matches every edge but a connector.
func allows(mode: int) -> bool:
	if mode == 0:
		return (mode_mask & MODE_CUT) == 0
	return (mode_mask & mode) != 0


#Walked km per FootCost part when leaving from_node; a road edge is all on path.
func foot_parts(from_node: int) -> Dictionary:
	if (mode_mask & MODE_CUT) == 0:
		return {FootCost.ON: length_km}
	return parts_ba if from_node == b and from_node != a else parts_ab


#A connector edge from one route_shortcuts row: a, b, length_km, pts and ys (image px x, z and world y), ab and ba.
static func from_cut(row: Dictionary) -> RouteEdge:
	var e: RouteEdge = RouteEdge.new()
	e.a = int(row.get("a", -1))
	e.b = int(row.get("b", -1))
	e.mode_mask = MODE_CUT
	e.length_km = float(row.get("length_km", 0.0))
	e.parts_ab = row.get("ab", {}) as Dictionary
	e.parts_ba = row.get("ba", {}) as Dictionary
	e.curve = Curve3D.new()
	e.curve.bake_interval = 1.0
	var flat: Array = row.get("pts", []) as Array
	var ys: Array = row.get("ys", []) as Array
	for i: int in flat.size() >> 1:
		var p: Vector2 = Vector2(float(flat[2 * i]), float(flat[2 * i + 1]))
		e.pts.append(p)
		e.curve.add_point(MapSpace.img_to_world(p, float(ys[i]) if i < ys.size() else 0.0))
	return e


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

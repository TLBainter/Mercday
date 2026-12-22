class_name MapCoachTow extends RefCounted
#Two-link tow chain per pose id in image px: the team pursues the head at TEAM_BACK, the coach rides the head trail LC
#behind the team. push() calls begin() once, step() or reseed() per coach, then sweep().

const TEAM_BACK: float = 2.4 * MapTrainConsist.KP
const COACH_BACK: float = 8.2 * MapTrainConsist.KP
const LC: float = COACH_BACK - TEAM_BACK
const SUB_PX: float = 0.5
const RESEED_PX: float = 40.0
const TRAIL_MAX: int = 48
const REVERSE_RAD: float = PI / 2.0
#Coach heading turn rate in rad per px of head travel (15 deg), with a per-call floor so a stopped coach settles.
const COACH_TURN: float = PI / 12.0
const COACH_TURN_MIN: float = PI / 180.0

var _state: Dictionary = {}
var _frame: int = 0


func begin() -> void:
	_frame += 1


#Drops every id not stepped or reseeded since the last begin(), so it reseeds when it comes back.
func sweep() -> void:
	for id: int in _state.keys():
		if int((_state[id] as Dictionary)["stamp"]) != _frame:
			_state.erase(id)


#Straight layout behind head_img along heading; the trail runs from the coach to the head every SUB_PX.
func reseed(id: int, head_img: Vector2, heading: float) -> Dictionary:
	var dir: Vector2 = Vector2.from_angle(heading)
	var c: Vector2 = head_img - dir * COACH_BACK
	var t: Vector2 = head_img - dir * TEAM_BACK
	var trail: PackedVector2Array = PackedVector2Array()
	var n: int = ceili(COACH_BACK / SUB_PX)
	for k: int in n + 1:
		trail.append(c.lerp(head_img, k / float(n)))
	_state[id] = {"h": head_img, "t": t, "c": c, "ch": heading, "trail": trail, "stamp": _frame}
	return {"team": t, "coach": c, "team_heading": heading, "coach_heading": heading}


func step(id: int, head_img: Vector2, heading: float, moving: bool) -> Dictionary:
	var s: Dictionary = _state.get(id, {})
	if s.is_empty():
		return reseed(id, head_img, heading)
	var h: Vector2 = s["h"]
	var t: Vector2 = s["t"]
	if head_img.distance_to(h) > RESEED_PX or (not moving and h != t
			and absf(angle_difference(heading, (h - t).angle())) > REVERSE_RAD):
		return reseed(id, head_img, heading)
	var trail: PackedVector2Array = s["trail"]
	var n: int = ceili(h.distance_to(head_img) / SUB_PX)
	for k: int in range(1, n + 1):
		var p: Vector2 = h.lerp(head_img, k / float(n))
		if trail.is_empty() or p.distance_to(trail[trail.size() - 1]) >= SUB_PX:
			trail.append(p)
			if trail.size() > TRAIL_MAX:
				trail.remove_at(0)
		if p != t:
			t = p - (p - t).normalized() * TEAM_BACK
	var c: Vector2 = s["c"]
	if head_img != t:
		c = t - (head_img - t).normalized() * LC
	for i: int in range(trail.size() - 2, -1, -1):
		if trail[i].distance_to(t) >= LC:
			c = _on_circle(trail[i], trail[i + 1], t)
			break
	#The hitch line sweeps a hard vertex faster than the head moves, so the coach heading turns at a capped rate.
	var ch: float = rotate_toward(float(s.get("ch", heading)), (t - c).angle() if t != c else heading,
			maxf(COACH_TURN * h.distance_to(head_img), COACH_TURN_MIN))
	s["h"] = head_img
	s["t"] = t
	s["c"] = c
	s["ch"] = ch
	s["trail"] = trail
	s["stamp"] = _frame
	return {"team": t, "coach": c, "team_heading": (head_img - t).angle() if head_img != t else heading,
			"coach_heading": ch}


#Night camp L sizes in image px and the three candidate tiers for MapCampLayout, searched in order. The compact tier
#parks the coach on the road shoulder (its coach box may cover trail cells) with the team and fire beyond it.
static func camp_shape() -> Dictionary:
	return {"back": COACH_BACK, "hitch": 7.0, "arm": 1.85, "coach_half": Vector2(4.9, 2.7), "team_back": 3.8,
			"team_front": 4.25, "team_half": 1.95, "fire_along": 1.0, "fire_in": 6.1, "fire_r": 3.0,
			"kit_half": Vector2(2.9, 2.6), "tiers": [
				{"offsets": PackedFloat32Array([13, 15, 17]), "turns_deg": PackedFloat32Array([0, 8, -8, 16, -16]),
						"slides": PackedFloat32Array([0, 3, -3, 6, -6])},
				{"offsets": PackedFloat32Array([13, 15, 17, 19, 21]),
						"turns_deg": PackedFloat32Array([0, 8, -8, 16, -16, 24, -24]),
						"slides": PackedFloat32Array([0, 3, -3, 6, -6, 9, -9])},
				{"offsets": PackedFloat32Array([5, 7, 9, 11]), "turns_deg": PackedFloat32Array([0, 8, -8, 16, -16]),
						"slides": PackedFloat32Array([0, 3, -3, 6, -6, 9, -9, 12, -12, 15, -15]),
						"arm": -2.5, "fire_in": -4.2, "fire_along": 2.0, "coach_on_trail": true}]}


#Point on segment a to b at distance LC from o, with a outside the circle and b inside (the root in [0, 1]).
static func _on_circle(a: Vector2, b: Vector2, o: Vector2) -> Vector2:
	var d: Vector2 = b - a
	var f: Vector2 = a - o
	var qa: float = d.dot(d)
	if qa < 0.000001:
		return a
	var qb: float = 2.0 * f.dot(d)
	var qc: float = f.dot(f) - LC * LC
	var root: float = (-qb - sqrt(maxf(qb * qb - 4.0 * qa * qc, 0.0))) / (2.0 * qa)
	return a + d * clampf(root, 0.0, 1.0)

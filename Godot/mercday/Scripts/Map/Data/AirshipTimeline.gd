class_name AirshipTimeline extends RefCounted

#Where the airship of one run is at a minute, from the run's out legs, its return legs and their start minutes. The
#first air leg of each list is the flight. Between landing and the return flight the airship hovers at the dock; with
#no return flight it ferries home empty along its out path as soon as it lands; with a return flight and no out flight
#it leaves home empty in time to reach the dock as the return flight starts. A pure function of its arguments.

enum State { HOME, OUT, HOVER, BACK, FERRY }


#{state, dock, pos}: state a State, dock the image px the airship sets down at (Vector2(-1, -1) without a flight) and
#pos its image px at minute. depart is the minute the out legs start, back_depart the minute the return legs start;
#home is the pos reported when neither list holds an air leg.
static func at(out_legs: Array, back_legs: Array, depart: int, back_depart: int, minute: int,
		home: Vector2 = Vector2(-1, -1)) -> Dictionary:
	var a: int = air_index(out_legs)
	var b: int = air_index(back_legs)
	if a < 0 and b < 0:
		return _pose(State.HOME, Vector2(-1, -1), home)
	if a >= 0:
		var out_leg: Dictionary = out_legs[a]
		var t0: int = depart + _minutes_before(out_legs, a)
		var span: int = int(out_leg.get("minutes", 0))
		var dock: Vector2 = out_leg["to_img"]
		var base: Vector2 = out_leg["from_img"]
		if minute < t0:
			return _pose(State.HOME, dock, base)
		if minute < t0 + span:
			return _pose(State.OUT, dock, point_at(out_leg, minute - t0, false))
		if b < 0:
			if minute < t0 + 2 * span:
				return _pose(State.FERRY, dock, point_at(out_leg, minute - t0 - span, true))
			return _pose(State.HOME, dock, base)
	var back_leg: Dictionary = back_legs[b]
	var r0: int = back_depart + _minutes_before(back_legs, b)
	var r_span: int = int(back_leg.get("minutes", 0))
	var at_dock: Vector2 = back_leg["from_img"]
	var hall: Vector2 = back_leg["to_img"]
	if minute >= r0 + r_span:
		return _pose(State.HOME, at_dock, hall)
	if minute >= r0:
		return _pose(State.BACK, at_dock, point_at(back_leg, minute - r0, false))
	if a >= 0:
		return _pose(State.HOVER, at_dock, at_dock)
	if minute < r0 - r_span:
		return _pose(State.HOME, at_dock, hall)
	return _pose(State.OUT, at_dock, point_at(back_leg, minute - r0 + r_span, true))


#Index of the first air leg of legs, -1 when none.
static func air_index(legs: Array) -> int:
	for i: int in legs.size():
		if StringName((legs[i] as Dictionary).get("mode", &"")) == &"air":
			return i
	return -1


#Image px along the air leg after elapsed of its minutes, flown from its far end when reverse is set.
static func point_at(leg: Dictionary, elapsed: int, reverse: bool) -> Vector2:
	var span: int = int(leg.get("minutes", 0))
	var f: float = clampf(float(elapsed) / float(span), 0.0, 1.0) if span > 0 else 1.0
	if reverse:
		f = 1.0 - f
	var pts_v: Variant = leg.get("pts", null)
	var w_v: Variant = leg.get("w", null)
	if not (pts_v is PackedVector2Array) or not (w_v is PackedFloat32Array):
		return (leg["from_img"] as Vector2).lerp(leg["to_img"] as Vector2, f)
	var pts: PackedVector2Array = pts_v
	var w: PackedFloat32Array = w_v
	var n: int = mini(pts.size(), w.size())
	if n == 0:
		return (leg["from_img"] as Vector2).lerp(leg["to_img"] as Vector2, f)
	var km: float = f * w[n - 1]
	for i: int in range(1, n):
		if km <= w[i]:
			var seg: float = w[i] - w[i - 1]
			return pts[i - 1].lerp(pts[i], (km - w[i - 1]) / seg if seg > 0.0 else 1.0)
	return pts[n - 1]


static func _minutes_before(legs: Array, i: int) -> int:
	var total: int = 0
	for k: int in i:
		total += int((legs[k] as Dictionary).get("minutes", 0))
	return total


static func _pose(state: State, dock: Vector2, pos: Vector2) -> Dictionary:
	return {"state": state, "dock": dock, "pos": pos}

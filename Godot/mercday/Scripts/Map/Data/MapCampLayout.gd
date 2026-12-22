class_name MapCampLayout extends RefCounted
#Night camp as an L beside a road: the coach along the road, the team across its front facing the road, fire in the crook.
#A tier dict holds its candidate offsets, turns and slides and may override any size key of the shape; negative arm and
#fire_in put the team and fire on the far side of the coach from the road.

#Sample points of the coach box, the last block of a placement's points.
const COACH_POINTS: int = 24

static func count(shape: Dictionary, tier: int) -> int:
	var t: Dictionary = (shape["tiers"] as Array)[tier]
	return 4 * (t["offsets"] as PackedFloat32Array).size() * (t["turns_deg"] as PackedFloat32Array).size() \
			* (t["slides"] as PackedFloat32Array).size()


#Candidate k of a tier, decoded side, end, offset, turn, slide (slide fastest); head is the team front on the road.
#The points from coach_from on are the coach box. sizes is the shape merged with the tier, built here when empty.
static func place(head: Vector2, heading: float, first_side: float, k: int, shape: Dictionary, tier: int,
		sizes: Dictionary = {}) -> Dictionary:
	var t: Dictionary = (shape["tiers"] as Array)[tier]
	var sz: Dictionary = sizes if not sizes.is_empty() else shape.merged(t, true)
	var offsets: PackedFloat32Array = t["offsets"]
	var turns: PackedFloat32Array = t["turns_deg"]
	var slides: PackedFloat32Array = t["slides"]
	var l: int = k % slides.size()
	var rest: int = floori(float(k) / slides.size())
	var ti: int = rest % turns.size()
	rest = floori(float(rest) / turns.size())
	var o: int = rest % offsets.size()
	rest = floori(float(rest) / offsets.size())
	var e: int = rest % 2
	var s: int = floori(rest / 2.0)
	var side: float = first_side if s == 0 else -first_side
	var end: float = 1.0 if e == 0 else -1.0
	var dir: Vector2 = Vector2.from_angle(heading)
	var n: Vector2 = Vector2(-dir.y, dir.x)
	var anchor: Vector2 = head - dir * float(sz["back"]) + dir * slides[l]
	var coach: Vector2 = anchor + n * side * offsets[o]
	var u: Vector2 = dir * end
	var r: Vector2 = -side * n
	var team: Vector2 = coach + u * float(sz["hitch"]) + r * float(sz["arm"])
	var fire: Vector2 = coach + u * float(sz["fire_along"]) + r * float(sz["fire_in"])
	var turn: float = deg_to_rad(turns[ti])
	coach = anchor + (coach - anchor).rotated(turn)
	team = anchor + (team - anchor).rotated(turn)
	fire = anchor + (fire - anchor).rotated(turn)
	u = u.rotated(turn)
	r = r.rotated(turn)
	n = n.rotated(turn)
	var points: PackedVector2Array = _points(coach, team, fire, u, r, n, sz)
	return {"coach": coach, "coach_heading": u.angle(), "team": team, "team_heading": r.angle(), "fire": fire,
			"points": points, "coach_from": points.size() - COACH_POINTS, "k": k, "tier": tier}


#First candidate whose points all pass clear, tiers in order; a tier with coach_on_trail tests its coach box points with
#clear_trail when that is valid. tried counts the candidates of every tier searched.
static func find(head: Vector2, heading: float, first_side: float, shape: Dictionary, clear: Callable,
		clear_trail: Callable = Callable()) -> Dictionary:
	var tried: int = 0
	var tiers: Array = shape["tiers"]
	for tier: int in tiers.size():
		var t: Dictionary = tiers[tier]
		var coach_clear: Callable = clear_trail if bool(t.get("coach_on_trail", false)) and clear_trail.is_valid() else clear
		var sz: Dictionary = shape.merged(t, true)
		for k: int in count(shape, tier):
			tried += 1
			var lay: Dictionary = place(head, heading, first_side, k, shape, tier, sz)
			var pts: PackedVector2Array = lay["points"]
			var from: int = int(lay["coach_from"])
			var ok: bool = true
			for j: int in pts.size():
				if not bool((coach_clear if j >= from else clear).call(pts[j])):
					ok = false
					break
			if ok:
				return {"tried": tried, "place": lay}
	return {"tried": tried, "place": {}}


#Fire disc and kit box, then the team box, then the coach box (the last COACH_POINTS).
static func _points(coach: Vector2, team: Vector2, fire: Vector2, u: Vector2, r: Vector2, n: Vector2,
		shape: Dictionary) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var fr: float = float(shape["fire_r"])
	out.append_array([fire, fire + r * fr, fire - r * fr, fire + u * fr, fire - u * fr])
	var kit: Vector2 = shape["kit_half"]
	for a: float in [-kit.x, -kit.x / 3.0, kit.x / 3.0, kit.x]:
		for b: float in [-kit.y, -kit.y / 3.0, kit.y / 3.0, kit.y]:
			out.append(fire + u * a + n * b)
	var tb: float = float(shape["team_back"])
	var tf: float = float(shape["team_front"])
	var th: float = float(shape["team_half"])
	for i: int in 6:
		var a: float = lerpf(-tb, tf, i / 5.0)
		for b: float in [-th, 0.0, th]:
			out.append(team + r * a + u * b)
	var ch: Vector2 = shape["coach_half"]
	for i: int in 6:
		var a: float = lerpf(-ch.x, ch.x, i / 5.0)
		for j: int in 4:
			out.append(coach + u * a + n * lerpf(-ch.y, ch.y, j / 3.0))
	return out

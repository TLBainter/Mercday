class_name MapAirHoverCases extends RefCounted
#Airship of a chain run after landing: hover at the dock until the return flight, ferry home with no return planned,
#party and airship posed together, purity, and a hidden party keeping its airship.

const AIR_MIN: int = 240
const TAIL_MIN: int = 60
const ID: int = 91


static func run_all(res: Dictionary) -> void:
	var home: Vector2 = MapPartyLinks.home_img()
	var dock: Vector2 = home + Vector2(120.0, -40.0)
	var target: Vector2 = dock + Vector2(20.0, 10.0)
	var d: int = MapVehicleCases._depart()
	_hover(res, home, dock, target, d)
	_ferry(res, home, dock, target, d)
	_hidden(res, home, d)


static func _leg(mode: String, rate: String, from: Vector2, to: Vector2, minutes: int) -> Dictionary:
	var km: float = MapConst.km(from.distance_to(to))
	return {"mode": mode, "rate_key": rate, "km": km, "minutes": minutes, "from_node": -1, "to_node": -1,
		"from_img": from, "to_img": to, "pts": PackedVector2Array([from, to]), "w": PackedFloat32Array([0.0, km])}


#A placed link of ID flying from home to dock and walking to target, leaving at d; with a return the party turns home
#at back_start and walks back to the dock for the return flight.
static func _vehicles(home: Vector2, dock: Vector2, target: Vector2, d: int, back_start: int) -> MapMercVehicles:
	var job: ActiveRun = MapVehicleCases.foot_job(ID, d, 3)
	job.travel_mode = "airship"
	job.return_mode = "airship" if back_start >= 0 else "foot"
	job.out_legs.assign([_leg("air", "airship", home, dock, AIR_MIN), _leg("walk", "foot", dock, target, TAIL_MIN)])
	if back_start >= 0:
		job.back_legs.assign([_leg("walk", "foot", target, dock, TAIL_MIN), _leg("air", "airship", dock, home, AIR_MIN)])
	var mv: MapMercVehicles = MapMercVehicles.new()
	var minutes: int = AIR_MIN + TAIL_MIN
	mv.rebuild([{"entry_id": ID, "run": job, "target_img": target, "mode": job.travel_mode,
		"return_mode": job.return_mode, "placed": true, "travel_min": minutes, "back_min": minutes,
		"back_start": back_start, "out_legs": job.out_legs, "back_legs": job.back_legs, "synced_min": d}])
	return mv


#[party pose, airship pose] of ID at minute; an absent pose is empty.
static func _poses(mv: MapMercVehicles, minute: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = [{}, {}]
	for p: Dictionary in mv.pose_at(minute):
		if int(p["entry_id"]) == ID:
			out[1 if p.has("air_state") else 0] = p
	return out


static func _hover(res: Dictionary, home: Vector2, dock: Vector2, target: Vector2, d: int) -> void:
	var back_start: int = Reachability.arrival_minute(d, AIR_MIN + TAIL_MIN) + 180
	var mv: MapMercVehicles = _vehicles(home, dock, target, d, back_start)
	var t: Vector4i = mv._legs(ID)
	var land: int = MapMercVehicles._part_bounds(mv._trips[ID], 0, t.x, t.y)[0].y
	var lift: int = MapMercVehicles._part_bounds(mv._trips[ID], 1, t.z, t.w)[1].x
	var bad: int = 0
	var first_bad: int = -1
	for m: int in range(land, lift):
		var air: Dictionary = _poses(mv, m)[1]
		var ok: bool = not air.is_empty() and int(air["air_state"]) == AirshipTimeline.State.HOVER \
			and (air["img"] as Vector2).distance_to(dock) < 0.01 and not bool(air["moving"])
		if not ok:
			bad += 1
			first_bad = m if first_bad < 0 else first_bad
	var after: Dictionary = _poses(mv, lift)[1]
	TestFixtures.check(res, "the airship hovers at the dock from landing to the return flight",
		bad == 0 and lift > land and after.is_empty(),
		"bad %d first %d land %d lift %d after %s" % [bad, first_bad, land, lift, str(after.keys())])
	var tail: Array[Dictionary] = _poses(mv, land + TAIL_MIN / 2)
	TestFixtures.check(res, "the party and its airship both pose during the tail walk",
		not tail[0].is_empty() and not tail[1].is_empty() and StringName(tail[0]["kind"]) == &"foot"
		and StringName(tail[1]["kind"]) == &"airship" and int(tail[0]["id"]) != int(tail[1]["id"]),
		"party %s airship %s" % [str(tail[0].get("kind", "")), str(tail[1].get("kind", ""))])
	var m0: int = land + 10
	var first: String = str(mv.pose_at(m0))
	mv.pose_at(lift + 30)
	mv.pose_at(m0 - 100, 0.5)
	TestFixtures.check(res, "pose_at gives the same hover poses for the same minute", str(mv.pose_at(m0)) == first, "")


static func _ferry(res: Dictionary, home: Vector2, dock: Vector2, target: Vector2, d: int) -> void:
	var mv: MapMercVehicles = _vehicles(home, dock, target, d, -1)
	var t: Vector4i = mv._legs(ID)
	var land: int = MapMercVehicles._part_bounds(mv._trips[ID], 0, t.x, t.y)[0].y
	var free: int = land + AIR_MIN
	var last_d: float = INF
	var bad: int = 0
	var first_bad: int = -1
	for m: int in range(land, free):
		var air: Dictionary = _poses(mv, m)[1]
		var dist: float = (air.get("img", dock) as Vector2).distance_to(home)
		if air.is_empty() or int(air["air_state"]) != AirshipTimeline.State.FERRY or dist > last_d + 0.001:
			bad += 1
			first_bad = m if first_bad < 0 else first_bad
		last_d = dist
	var step: float = dock.distance_to(home) / float(AIR_MIN)
	var gone: Dictionary = _poses(mv, free)[1]
	TestFixtures.check(res, "the ferry flies home without a return and ends at the guild at the free minute",
		bad == 0 and last_d <= step + 0.01 and gone.is_empty() and mv.next_move(land + 5) == land + 5,
		"bad %d first %d last %.2f step %.2f gone %s" % [bad, first_bad, last_d, step, str(gone.keys())])


#A tail ending inside a city or capital hides the party at its target; the airship keeps hovering at the dock.
static func _hidden(res: Dictionary, home: Vector2, d: int) -> void:
	var sites: MapSettlements = MapSettlements.load_default()
	var town: Vector2 = Vector2(-1, -1)
	for i: int in (sites.count() if sites != null else 0):
		var rec: Dictionary = sites.record(i)
		var p: Vector2 = Vector2(float(rec.get("x", 0)), float(rec.get("z", 0)))
		if sites.town_at(p) >= 0 and p.distance_to(home) > 150.0:
			town = p
			break
	if town.x < 0.0:
		TestFixtures.check(res, "a hidden party keeps its hovering airship", false, "no town found")
		return
	var dock: Vector2 = town + Vector2(-60.0, 0.0)
	var out_end: int = Reachability.arrival_minute(d, AIR_MIN + TAIL_MIN)
	var mv: MapMercVehicles = _vehicles(home, dock, town, d, out_end + 600)
	var at: Array[Dictionary] = _poses(mv, out_end + 30)
	var party: Dictionary = mv._pose(ID, out_end + 30)
	TestFixtures.check(res, "a hidden party keeps its hovering airship",
		bool(party.get("hidden", false)) and at[0].is_empty() and not at[1].is_empty()
		and int(at[1]["air_state"]) == AirshipTimeline.State.HOVER,
		"hidden %s party %s airship %s" % [str(party.get("hidden", false)), str(at[0].keys()), str(at[1].keys())])

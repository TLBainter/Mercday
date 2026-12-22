class_name MapStormShowcaseCases extends RefCounted
#The look around preset on the baked map: a run without --storm-showcase keeps it off; off, a new campaign seeds the same
#opening storms as a plain seeded start and the clock steps them; on, a campaign starts at noon of its first day and
#there it places, within PLACE_MS, every storm kind, the rain over snow storm and every atmosphere rule, each showing
#its kind and spaced apart, land rows on land and each label naming kind and draw, storms on their ground, patches in
#the play rect, and holds them still as the clock runs.

const HOLD_HOURS: Array[int] = [3, 30, 500]
const PLACE_MS: int = 8000
const SHORE_COAST: int = 1


static func run(res: Dictionary) -> void:
	if not MapTestFixtures.require_baked(res, "region_id.res"):
		return
	var kept: MapWeatherSim = MapWeather._sim
	var kept_seed: bool = MapWeather._seed_wanted
	var kept_clock: int = CampaignClock.minutes
	var kept_entries: Array[Dictionary] = MapStormShowcase.entries.duplicate(true)
	MapStormShowcase._on = -1
	TestFixtures.check(res, "showcase: a run without --storm-showcase leaves it off", not MapStormShowcase.on())
	TestFixtures.check(res, "showcase off: a new campaign starts at the start minute",
		MapStormShowcase.launch_minute(TrynnCalendar.START_MINUTE) == TrynnCalendar.START_MINUTE)
	_case_off(res)
	_case_on(res)
	MapStormShowcase._on = -1
	MapStormShowcase.entries.assign(kept_entries)
	CampaignClock.minutes = kept_clock
	MapWeather._sim = kept
	MapWeather._seed_wanted = kept_seed


static func _case_off(res: Dictionary) -> void:
	MapStormShowcase._on = 0
	MapWeather._sim = null
	MapWeather.request_seed()
	var a: MapWeatherSim = MapWeather.sim()
	var b: MapWeatherSim = MapWeatherSim.create(MapClimate.from_baked())
	b.start(CampaignClock.now(), true)
	var diff: String = MapWeatherSaveCases._diff(a.to_dict(), b.to_dict(), "state")
	TestFixtures.check(res, "showcase off: a new campaign seeds as a plain seeded start", diff.is_empty(), diff)
	var seeded: int = int(a.tally["seed"])
	TestFixtures.check(res, "showcase off: 3 to 5 opening storms", seeded >= 3 and seeded <= 5, "seeded %d" % seeded)
	var from: int = a.step
	MapWeather.catch_up(CampaignClock.now() + 3 * MapWeatherSim.STEP_MINUTES)
	TestFixtures.check(res, "showcase off: the clock steps the weather", a.step == from + 3, "step %d from %d" % [a.step, from])
	MapWeather._sim = null


static func _case_on(res: Dictionary) -> void:
	MapStormShowcase._on = 1
	var noon: int = MapStormShowcase.launch_minute(TrynnCalendar.START_MINUTE)
	TestFixtures.check(res, "showcase on: a new campaign starts at noon of the start day",
		TrynnCalendar.day_index(noon) == TrynnCalendar.day_index(TrynnCalendar.START_MINUTE)
		and TrynnCalendar.minute_of_day(noon) == MapStormShowcase.LAUNCH_HOUR * 60, "minute %d" % noon)
	CampaignClock.minutes = noon
	MapWeather._sim = null
	MapWeather.request_seed()
	var t0: int = Time.get_ticks_msec()
	var s: MapWeatherSim = MapWeather.sim()
	var took: int = Time.get_ticks_msec() - t0
	TestFixtures.check(res, "showcase on: seeding and placing every entry takes under %d ms" % PLACE_MS, took < PLACE_MS,
		"%d ms" % took)
	var want: Dictionary = {}
	for kind: StringName in s.systems_table.ids():
		want[String(kind).capitalize()] = kind
	want[MapStormShowcase.BLEND_NAME] = MapStormShowcase.BLEND_KIND
	for r: Dictionary in s.atmo.table.rules:
		want[String(r["name"])] = r["kind"]
	var bad: PackedStringArray = PackedStringArray()
	var names: Dictionary = {}
	for e: Dictionary in MapStormShowcase.entries:
		names[e["name"]] = true
		var shown: StringName = s.weather_at(e["at"])["kind"] if bool(e["storm"]) else s.atmo.point(e["at"])["kind"]
		if e["name"] != MapStormShowcase.BLEND_NAME and shown != e["kind"]:
			bad.append("%s shows %s" % [e["name"], shown])
	for n: String in want:
		if not names.has(n):
			bad.append("%s missing" % n)
	TestFixtures.check(res, "showcase on: every storm kind, the blend and every atmosphere show as themselves",
		bad.is_empty(), "; ".join(bad))
	TestFixtures.check(res, "showcase on: one system per storm entry and one patch per atmosphere entry",
		s.systems.size() + s.atmo.patches.size() == MapStormShowcase.entries.size(),
		"%d systems %d patches %d entries" % [s.systems.size(), s.atmo.patches.size(), MapStormShowcase.entries.size()])
	var close: PackedStringArray = PackedStringArray()
	var list: Array[Dictionary] = MapStormShowcase.entries
	for x: int in list.size():
		for y: int in range(x + 1, list.size()):
			var gap: float = float(list[x]["reach"]) + float(list[y]["reach"])
			if Vector2(list[x]["at"]).distance_to(list[y]["at"]) < gap:
				close.append("%s and %s" % [list[x]["name"], list[y]["name"]])
	TestFixtures.check(res, "showcase on: entries stay apart by their summed reach", close.is_empty(), "; ".join(close))
	_case_land(res, s)
	var before: Dictionary = _shown(s)
	var start: int = CampaignClock.now()
	var moved: PackedStringArray = PackedStringArray()
	for h: int in HOLD_HOURS:
		CampaignClock.minutes = start + h * MapWeatherSim.STEP_MINUTES
		MapWeather.catch_up(CampaignClock.now())
		var now: Dictionary = _shown(s)
		var diff: String = MapWeatherSaveCases._diff(before, now, "%d h" % h)
		if not diff.is_empty():
			moved.append(diff)
	TestFixtures.check(res, "showcase on: storms and patches hold still as the clock runs", moved.is_empty(),
		"; ".join(moved))
	MapWeather._sim = null


#Every row is placed; a land row centres on land with most of its disc on land, a water row on water; Haar and
#Sea Smoke count as water rows and Heat Shimmer and Pollen as land rows; each label names the kind and, for a patch, the draw.
static func _case_land(res: Dictionary, s: MapWeatherSim) -> void:
	TestFixtures.check(res, "showcase on: every storm and atmosphere row has a spot", MapStormShowcase.unplaced.is_empty(),
		", ".join(MapStormShowcase.unplaced))
	_case_ground(res, s)
	var wet: PackedStringArray = PackedStringArray()
	var rows: Dictionary = {}
	var labels: PackedStringArray = PackedStringArray()
	for e: Dictionary in MapStormShowcase.entries:
		var label: String = MapStormShowcase.label_of(e)
		if not label.contains(String(e["kind"]).capitalize()):
			labels.append(label)
		if bool(e["storm"]):
			continue
		rows[e["name"]] = bool(e["land"])
		if not label.contains(String(e["draw"]).capitalize()):
			labels.append(label)
		var c: int = s.climate.cell_at(e["at"])
		if not bool(e["land"]):
			if not s.climate.is_sea(c):
				wet.append("%s off the water" % e["name"])
			continue
		var share: float = MapStormShowcase.land_of(s, e["at"], float(e["r"]))
		if s.climate.is_sea(c) or share < MapAtmoSim.LAND_MIN:
			wet.append("%s land %.0f%%" % [e["name"], share * 100.0])
	TestFixtures.check(res, "showcase on: every land row sits on land, never over water; water rows on water",
		wet.is_empty(), "; ".join(wet))
	var split: bool = rows.get("Haar", true) == false and rows.get("Sea Smoke", true) == false \
		and rows.get("Heat Shimmer", false) == true and rows.get("Pollen", false) == true
	TestFixtures.check(res, "showcase on: Haar and Sea Smoke are water rows, Heat Shimmer and Pollen land rows", split,
		str(rows))
	TestFixtures.check(res, "showcase on: each label names its kind and draw", labels.is_empty(), "; ".join(labels))


#Each storm sits on its ground: a sea kind on water, any other kind on land with the last STORM_LAND share in its disc.
#Each patch disc lies inside the play rect; every shore row has a SHORE_LAND share of land in its disc and centres within
#SHORE_COAST cells of the coast; every coastal row centres on lifting land within MapAtmoSim.COAST_CELLS of the coast with
#a COAST_LAND share; every dusty row has a DUST_PATCH dust share; every volcano row centres within VOLCANO_SPOT cells.
static func _case_ground(res: Dictionary, s: MapWeatherSim) -> void:
	var cl: MapClimate = s.climate
	var least: float = MapStormShowcase.STORM_LAND[MapStormShowcase.STORM_LAND.size() - 1]
	var storms: PackedStringArray = PackedStringArray()
	var outside: PackedStringArray = PackedStringArray()
	var play: Rect2 = Rect2(MapConst.PLAY_RECT)
	for e: Dictionary in MapStormShowcase.entries:
		var at: Vector2 = e["at"]
		var r: float = float(e["r"])
		if bool(e["storm"]):
			if not MapStormShowcase.storm_ground(s, e["kind"], cl.cell_at(at), r, least):
				storms.append("%s land %.0f%%" % [e["name"], MapStormShowcase.land_of(s, at, r) * 100.0])
		elif not play.encloses(Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0)):
			outside.append(e["name"])
	TestFixtures.check(res, "showcase on: sea storms over water, land storms over land", storms.is_empty(),
		"; ".join(storms))
	TestFixtures.check(res, "showcase on: every patch lies inside the play rect", outside.is_empty(), ", ".join(outside))
	var places: PackedStringArray = PackedStringArray()
	for rule: Dictionary in s.atmo.table.rules:
		var e: Dictionary = _entry(String(rule["name"]))
		if e.is_empty():
			continue
		var at: Vector2 = e["at"]
		var cell: int = cl.cell_at(at)
		var share: float = MapStormShowcase.land_of(s, at, float(e["r"]))
		if rule["where"].has(MapStormShowcase.SHORE_TOKEN):
			if share < MapStormShowcase.SHORE_LAND.x or share > MapStormShowcase.SHORE_LAND.y:
				places.append("%s shore land %.0f%%" % [e["name"], share * 100.0])
			if cl.coast[cell] > SHORE_COAST:
				places.append("%s %d cells off the coast" % [e["name"], cl.coast[cell]])
		if MapStormShowcase.coastal_row(rule):
			if cl.is_sea(cell) or cl.coast[cell] > MapAtmoSim.COAST_CELLS or not MapStormShowcase.lifts(at):
				places.append("%s off lifting coast land" % e["name"])
			if share < MapStormShowcase.COAST_LAND.x or share > MapStormShowcase.COAST_LAND.y:
				places.append("%s coast land %.0f%%" % [e["name"], share * 100.0])
		if MapStormShowcase.dusty_row(rule):
			var dust: float = MapStormShowcase.dust_of(s, at, float(e["r"]))
			if dust < MapStormShowcase.DUST_PATCH:
				places.append("%s dust %.0f%%" % [e["name"], dust * 100.0])
		if rule["where"].has("volcano"):
			var near: bool = false
			var c: Vector2i = Vector2i(cl.cell_at(at) % cl.w, cl.row_of(cl.cell_at(at)))
			for v: Vector2 in s.atmo.volcanoes:
				var vc: Vector2i = Vector2i(cl.cell_at(v) % cl.w, cl.row_of(cl.cell_at(v)))
				near = near or c.distance_squared_to(vc) <= MapStormShowcase.VOLCANO_SPOT * MapStormShowcase.VOLCANO_SPOT
			if not near and not s.atmo.volcanoes.is_empty():
				places.append("%s off the volcano" % e["name"])
	TestFixtures.check(res, "showcase on: shore rows on a shore, coastal rows on lifting coast land, dusty rows on dust,"
		+ " volcano rows at a volcano", places.is_empty(),
		"; ".join(places))


static func _entry(name: String) -> Dictionary:
	for e: Dictionary in MapStormShowcase.entries:
		if e["name"] == name and not bool(e["storm"]):
			return e
	return {}


#Shown centre, radius and strength of every system and patch of s at the clock minute, by id.
static func _shown(s: MapWeatherSim) -> Dictionary:
	var now: int = CampaignClock.now()
	var out: Dictionary = {"systems": s.systems.size(), "patches": s.atmo.patches.size()}
	for sys: Dictionary in s.systems:
		out["s%d" % int(sys["id"])] = [s.centre_at(sys, now).round(), snappedf(s.r_at(sys, now), 0.01),
			snappedf(s.i_at(sys, now), 0.001), snappedf(s.turn_at(sys, now), 0.001)]
	for p: Dictionary in s.atmo.patches:
		out["p%d" % int(p["id"])] = [s.atmo.centre_at(p, now).round(), snappedf(s.atmo.i_at(p, now), 0.001),
			snappedf(s.atmo.turn_at(p, now), 0.001)]
	return out


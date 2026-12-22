class_name GuildSiteCases

#Building areas, the site check codes, and the default site pick with every fallback rung.

const FIXTURE_CELLS: int = 160
const SEEDS: int = 10
const RUNS: int = 20
const PICK_BUDGET_MS: int = 50


static func run(res: Dictionary) -> void:
	GuildSites.reset()
	GuildSiteCheck.reset()
	GuildAutoPlace.rail_planner = Callable()
	_case_check_codes(res)
	_case_rungs(res)
	_case_baked_areas(res)
	GuildAutoPlace.rail_planner = GuildRailLink.plan
	_case_pick(res)
	GuildSites.reset()
	GuildSiteCheck.reset()


static func _blank(nation: int) -> Dictionary:
	var n: int = FIXTURE_CELLS * FIXTURE_CELLS
	var level: PackedByteArray = PackedByteArray()
	level.resize(n)
	level.fill(10)
	var nat: PackedByteArray = PackedByteArray()
	nat.resize(n)
	nat.fill(nation)
	var zero: PackedByteArray = PackedByteArray()
	zero.resize(n)
	return GuildSiteCheck.make_layers(level, nat, zero.duplicate(), zero.duplicate(), zero.duplicate(), zero.duplicate(),
		FIXTURE_CELLS, FIXTURE_CELLS, nat.duplicate())


static func _put(layers: Dictionary, key: String, cell: Vector2i, value: int, size: int = 1) -> void:
	var data: PackedByteArray = layers[key]
	for y: int in size:
		for x: int in size:
			data[(cell.y + y) * FIXTURE_CELLS + cell.x + x] = value
	layers[key] = data


static func _case_check_codes(res: Dictionary) -> void:
	var kath: int = GuildSites.nation_id("Kathaya")
	var origin: Vector2i = Vector2i(40, 40)
	var inside: Vector2i = Vector2i(30, 30)
	var clear: Dictionary = GuildSiteCheck.check(origin, _blank(kath))
	TestFixtures.check(res, "a flat reserve inside one legal nation passes with its difficulty and levels",
		bool(clear["ok"]) and int(clear["code"]) == 0 and int(clear["nation"]) == kath and int(clear["diff"]) == 1
		and int(clear["lo"]) == 10 and int(clear["hi"]) == 10, str(clear))
	var cases: Array[Array] = [["river", 1, 1], ["town", 1, 2], ["rail", 1, 3], ["trail", 1, 4]]
	for row: Array in cases:
		var layers: Dictionary = _blank(kath)
		_put(layers, row[0], inside, row[1])
		var out: Dictionary = GuildSiteCheck.check(origin, layers)
		TestFixtures.check(res, "a %s cell in the reserve gives code %d" % [row[0], row[2]],
			not bool(out["ok"]) and int(out["code"]) == int(row[2]) and String(out["reason"]) != "", str(out))
	var other: Dictionary = _blank(kath)
	_put(other, "nation", inside, GuildSites.nation_id("Suorr"))
	TestFixtures.check(res, "a cell of another nation gives code 5", int(GuildSiteCheck.check(origin, other)["code"]) == 5, "")
	var split: Dictionary = _blank(kath)
	_put(split, "lift", inside, GuildSites.nation_id("Suorr"))
	var split_out: Dictionary = GuildSiteCheck.check(origin, split)
	TestFixtures.check(res, "a reserve across two lift groups gives code 5 and keeps the centre group",
		int(split_out["code"]) == 5 and int(split_out["group"]) == kath and int(clear["group"]) == kath, str(split_out))
	var islet: Dictionary = _blank(kath)
	_put(islet, "lift", inside, kath | BakeNations.ISLET_BIT)
	TestFixtures.check(res, "a reserve holding a no-lift islet block gives code 5",
		int(GuildSiteCheck.check(origin, islet)["code"]) == 5, "")
	var banned: Dictionary = _blank(GuildSites.nation_id("Cyfrolaef"))
	TestFixtures.check(res, "a reserve in a nation that cannot hold a hall gives code 5",
		int(GuildSiteCheck.check(origin, banned)["code"]) == 5, "")
	var steep: Dictionary = _blank(kath)
	_put(steep, "level", inside, 14, 5)
	var steep_out: Dictionary = GuildSiteCheck.check(origin, steep)
	TestFixtures.check(res, "a reserve more than two terraces from its median gives code 6",
		int(steep_out["code"]) == 6 and int(steep_out["hi"]) == 14, str(steep_out))
	var gentle: Dictionary = _blank(kath)
	_put(gentle, "level", inside, 12, 5)
	TestFixtures.check(res, "a two terrace rise still passes", bool(GuildSiteCheck.check(origin, gentle)["ok"]), "")
	var both: Dictionary = _blank(kath)
	_put(both, "river", inside, 1)
	_put(both, "town", inside + Vector2i(2, 2), 1)
	TestFixtures.check(res, "water outranks a town in the same reserve", int(GuildSiteCheck.check(origin, both)["code"]) == 1, "")
	var edge: Dictionary = GuildSiteCheck.check(Vector2i(2 * FIXTURE_CELLS - 40, 40), _blank(kath))
	TestFixtures.check(res, "a reserve past the map edge fails", not bool(edge["ok"]), "")
	var pond: Dictionary = _blank(kath)
	_put(pond, "level", inside, 10 | GuildSiteCheck.POND_BIT)
	TestFixtures.check(res, "a pond cell counts as water", int(GuildSiteCheck.check(origin, pond)["code"]) == 1, "")


static func _fixture_data(origins: Array, nation: int) -> Dictionary:
	var flat: Array = []
	for o: Vector2i in origins:
		flat.append(o.x)
		flat.append(o.y)
	return {"areas": [{"nation": nation, "rung": 0, "count": origins.size(), "centre": [origins[0].x, origins[0].y],
		"bounds": [0, 0, 100, 100], "origins": flat}]}


static func _case_rungs(res: Dictionary) -> void:
	var kath: int = GuildSites.nation_id("Kathaya")
	var layers: Dictionary = _blank(kath)
	var anchor: Vector2 = Vector2(160.0, 160.0)
	var near: Array = [Vector2i(130, 130), Vector2i(134, 130)]
	GuildSites.load_data(_fixture_data(near, kath))
	var first: Dictionary = GuildAutoPlace.pick(kath, 3, anchor, layers)
	TestFixtures.check(res, "a clear area gives a site at rung 0 with the label point",
		bool(first["ok"]) and int(first["rung"]) == GuildAutoPlace.RUNG_NEAREST and not bool(first["fallback"])
		and near.has(first["origin"]) and Vector2(first["img"]) == GuildSites.label_point(first["origin"]), str(first))
	var blocked: Dictionary = _blank(kath)
	_put(blocked, "river", Vector2i(60, 60), 1, 50)
	var two: Dictionary = _fixture_data([Vector2i(130, 130)], kath)
	two["areas"].append({"nation": kath, "rung": 0, "count": 1, "centre": [20, 20], "bounds": [0, 0, 10, 10],
		"origins": [20, 20]})
	GuildSites.load_data(two)
	var second: Dictionary = GuildAutoPlace.pick(kath, 3, Vector2(150.0, 150.0), blocked)
	TestFixtures.check(res, "a blocked nearest area leads to another area at rung 1",
		int(second["rung"]) == GuildAutoPlace.RUNG_OTHER and second["origin"] == Vector2i(20, 20), str(second))
	GuildSites.load_data(_fixture_data(near, kath))
	GuildAutoPlace.rail_planner = func(_site: Dictionary) -> Dictionary: return {"ok": false}
	var no_rail: Dictionary = GuildAutoPlace.pick(kath, 3, anchor, layers)
	TestFixtures.check(res, "a failing rail plan drops the rail test at rung 2",
		bool(no_rail["ok"]) and int(no_rail["rung"]) == GuildAutoPlace.RUNG_NO_RAIL, str(no_rail))
	GuildAutoPlace.rail_planner = Callable()
	GuildSites.load_data({"areas": []})
	var lattice: Dictionary = GuildAutoPlace.pick(kath, 3, Vector2(120.0, 120.0), layers)
	TestFixtures.check(res, "no area leaves the lattice scan at rung 3",
		bool(lattice["ok"]) and int(lattice["rung"]) == GuildAutoPlace.RUNG_LATTICE and not bool(lattice["fallback"]),
		str(lattice))
	var water: Dictionary = _blank(kath)
	_put(water, "river", Vector2i(0, 0), 1, FIXTURE_CELLS)
	GuildSites.load_data(_fixture_data(near, kath))
	var last: Dictionary = GuildAutoPlace.pick(kath, 3, anchor, water)
	TestFixtures.check(res, "no clear reserve returns the largest area centre as a fallback",
		int(last["rung"]) == GuildAutoPlace.RUNG_FALLBACK and bool(last["fallback"]) and last["origin"] == near[0],
		str(last))
	GuildSites.reset()


static func _case_baked_areas(res: Dictionary) -> void:
	GuildSites.reset()
	var all: Array[Dictionary] = GuildSites.areas()
	if all.is_empty():
		TestFixtures.skip(res, "baked building areas", "guild_sites.json is not baked")
		return
	var counts_ok: bool = true
	var detail: String = ""
	var clear_ok: bool = true
	var bad: String = ""
	for short_name: String in GuildSites.DIFFICULTY:
		var id: int = GuildSites.nation_id(short_name)
		var list: Array[Dictionary] = GuildSites.areas(id)
		var site_count: int = GuildSites.sites(id).size()
		detail += "%s %d, " % [short_name, site_count]
		if site_count < 1 or site_count > GuildSites.MAX_SITES:
			counts_ok = false
		for a: Dictionary in list:
			var origins: Array = a["origins"]
			for i: int in range(0, origins.size(), 7):
				var out: Dictionary = GuildSiteCheck.check(origins[i] as Vector2i)
				var code: int = int(out["code"])
				if code == GuildSiteCheck.CODE_WATER or code == GuildSiteCheck.CODE_RAIL or code == GuildSiteCheck.CODE_NATION \
						or int(out["nation"]) != id:
					clear_ok = false
					bad = "%s %s code %d" % [short_name, origins[i], code]
					break
	TestFixtures.check(res, "each of the ten legal nations has one to three build sites",
		counts_ok and GuildSites.DIFFICULTY.size() == 10, detail)
	TestFixtures.check(res, "no sampled area origin stands on water, rail or across a border", clear_ok, bad)
	var sample: Vector2i = (all[0]["origins"] as Array)[0]
	TestFixtures.check(res, "the area mask covers an area origin and not the map corner",
		GuildSites.contains(sample) and not GuildSites.contains(Vector2i(10, 10)), str(sample))
	TestFixtures.check(res, "a reserve in the open sea fails the check",
		not bool(GuildSiteCheck.check(Vector2i(10, 10))["ok"]), "")


static func _case_pick(res: Dictionary) -> void:
	GuildSites.reset()
	if GuildSites.areas().is_empty():
		TestFixtures.skip(res, "default site pick", "guild_sites.json is not baked")
		return
	var kath: int = GuildSites.nation_id("Kathaya")
	var first: Dictionary = GuildAutoPlace.pick(kath, 11)
	var same: bool = true
	for i: int in RUNS:
		var again: Dictionary = GuildAutoPlace.pick(kath, 11)
		same = same and again["origin"] == first["origin"] and int(again["rung"]) == int(first["rung"])
	TestFixtures.check(res, "the same seed gives the same site over %d runs" % RUNS, same, str(first.get("origin")))
	var seen: Dictionary = {}
	var worst_us: int = 0
	var most_plans: int = 0
	var plans: Array[int] = [0, 0]
	GuildAutoPlace.rail_planner = func(site: Dictionary) -> Dictionary:
		var t1: int = Time.get_ticks_usec()
		var out: Dictionary = GuildRailLink.plan(site)
		plans[0] += 1
		plans[1] = maxi(plans[1], Time.get_ticks_usec() - t1)
		return out
	for s: int in SEEDS:
		GuildRailLink.reset()
		plans[0] = 0
		plans[1] = 0
		var t0: int = Time.get_ticks_usec()
		var site: Dictionary = GuildAutoPlace.pick(kath, s)
		worst_us = maxi(worst_us, Time.get_ticks_usec() - t0 - plans[1])
		most_plans = maxi(most_plans, plans[0])
		seen[site["origin"]] = true
	GuildAutoPlace.rail_planner = GuildRailLink.plan
	TestFixtures.check(res, "ten seeds give two or more different sites", seen.size() >= 2, "%d sites" % seen.size())
	TestFixtures.check(res, "a pick takes under %d ms apart from one rail plan" % PICK_BUDGET_MS,
		worst_us < PICK_BUDGET_MS * 1000, "worst %d ms" % (worst_us / 1000))
	TestFixtures.check(res, "a pick runs at most %d rail plans" % GuildAutoPlace.RAIL_TRIES,
		most_plans <= GuildAutoPlace.RAIL_TRIES, "%d plans" % most_plans)
	var check: Dictionary = GuildSiteCheck.check(first["origin"])
	TestFixtures.check(res, "the default site passes the check in Kathaya and is not a fallback",
		bool(check["ok"]) and int(check["nation"]) == kath and not bool(first["fallback"]) and GuildSites.contains(first["origin"])
		and int(first["group"]) == GuildHallState.group_at(Vector2(Vector2i(first["origin"]) + GuildSites.RESERVE_CENTRE)),
		"rung %d %s" % [int(first["rung"]), str(check)])
	TestFixtures.check(res, "the default pick plans its rail link through the rail link service",
		GuildAutoPlace.rail_planner == GuildRailLink.plan and int(first["rung"]) <= GuildAutoPlace.RUNG_OTHER
		and bool(GuildRailLink.plan(first)["ok"]), "rung %d" % int(first["rung"]))

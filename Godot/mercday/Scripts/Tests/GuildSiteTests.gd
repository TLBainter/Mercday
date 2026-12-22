extends RefCounted

#Build sites per nation, their flags and the site pick.

const FLAG_SCENE: PackedScene = preload("res://Scenes/GUI/Guild/BuildSiteFlag.tscn")
const TEST_PRICE: int = 100
const CHECK_CAP: int = 400


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var listed: bool = false
	for row: Array in HarnessEntry._suite_flags(null):
		listed = listed or str(row[0]) == "--guild-site-tests"
	TestFixtures.check(res, "--guild-site-tests is a harness suite flag", listed, "")
	var saved: Dictionary = GuildHallState.to_dict()
	var build_saved: Dictionary = GuildBuild.to_dict()
	var bank: int = GameState.bank_notes
	var was: bool = Onboarding.enabled()
	GuildSites.reset()
	if GuildSites.areas().is_empty():
		TestFixtures.skip(res, "build sites", "guild_sites.json is not baked")
		return TestFixtures.summarize(res, "GUILD SITE")
	_case_sites(res)
	_case_spread(res)
	_case_first(res)
	_case_full(res)
	_case_nations(res)
	_case_names(res)
	_case_pick(res)
	_case_price(res)
	_case_begin(res)
	_case_flag(res)
	Onboarding.end()
	Onboarding.set_enabled(was)
	GameState.bank_notes = bank
	GuildHallState.clear()
	GuildHallState.from_dict(saved)
	GuildBuild.from_dict(build_saved)
	return TestFixtures.summarize(res, "GUILD SITE")


static func _case_sites(res: Dictionary) -> void:
	var counts: Array[String] = []
	var overlap: Array[String] = []
	var failing: Array[String] = []
	var ids_ok: bool = true
	for nation: int in GuildSites.legal_ids():
		var list: Array[Dictionary] = GuildSites.sites(nation)
		if list.is_empty() or list.size() > GuildSites.MAX_SITES:
			counts.append("%s %d" % [MapNations.short_name_of(nation), list.size()])
		for i: int in list.size():
			var s: Dictionary = list[i]
			ids_ok = ids_ok and s["id"] == "%d_%d" % [nation, i] and GuildSites.site(s["id"])["origin"] == s["origin"] \
				and String(s["name"]).begins_with("Site %s (near " % GuildSites.LETTERS[i])
			var check: Dictionary = GuildSiteCheck.check(s["origin"])
			if not bool(check["ok"]) or int(check["nation"]) != nation:
				failing.append(String(s["id"]))
			for j: int in i:
				if _overlaps(s["origin"], [list[j]]):
					overlap.append("%s/%s" % [s["id"], list[j]["id"]])
	var total: int = GuildSites.legal_ids().size()
	TestFixtures.check(res, "every legal nation has one to three build sites", counts.is_empty(),
		TestFixtures.detail(counts, total, "nations"))
	TestFixtures.check(res, "the reserves of the sites of a nation never overlap", overlap.is_empty(),
		TestFixtures.detail(overlap, total, "pairs"))
	TestFixtures.check(res, "every build site passes the site check in its own nation", failing.is_empty(),
		TestFixtures.detail(failing, total, "sites"))
	TestFixtures.check(res, "site ids, letters and site(id) agree", ids_ok, "")
	var first: Array = []
	for nation: int in GuildSites.legal_ids():
		first.append(GuildSites.sites(nation))
	GuildSites.reset()
	var same: bool = true
	var k: int = 0
	for nation: int in GuildSites.legal_ids():
		var again: Array[Dictionary] = GuildSites.sites(nation)
		var before: Array = first[k]
		same = same and again.size() == before.size()
		for i: int in mini(again.size(), before.size()):
			same = same and again[i]["origin"] == before[i]["origin"] and again[i]["id"] == before[i]["id"]
		k += 1
	TestFixtures.check(res, "the same seed gives the same site list", same, "")


#The second and third sites are the candidates farthest from the sites kept before them.
static func _case_spread(res: Dictionary) -> void:
	var bad: Array[String] = []
	var checked: int = 0
	for nation: int in GuildSites.legal_ids():
		var list: Array[Dictionary] = GuildSites.sites(nation)
		var cap: int = checked + CHECK_CAP
		for k: int in range(1, list.size()):
			var kept: Array[Dictionary] = list.slice(0, k)
			var want: float = _min_dist(list[k]["origin"], kept)
			for a: Dictionary in GuildSites.areas(nation):
				for o: Vector2i in a["origins"]:
					if checked >= cap or _min_dist(o, kept) <= want or _overlaps(o, kept):
						continue
					checked += 1
					var check: Dictionary = GuildSiteCheck.check(o)
					if bool(check["ok"]) and int(check["nation"]) == nation:
						bad.append("%s beaten by %s" % [list[k]["id"], o])
	TestFixtures.check(res, "each next site is the farthest clear candidate from the kept ones", bad.is_empty(),
		TestFixtures.detail(bad, maxi(checked, 1), "candidates"))


#The first site is the passing origin nearest the centre of the largest area of its nation.
static func _case_first(res: Dictionary) -> void:
	var bad: Array[String] = []
	var checked: int = 0
	for nation: int in GuildSites.legal_ids():
		var list: Array[Dictionary] = GuildSites.sites(nation)
		if list.is_empty():
			continue
		var centre: Vector2 = Vector2.ZERO
		var largest: int = -1
		for a: Dictionary in GuildSites.areas(nation):
			if int(a["count"]) > largest:
				largest = int(a["count"])
				centre = Vector2(a["centre"])
		var want: float = Vector2(Vector2i(list[0]["origin"])).distance_squared_to(centre)
		var cap: int = checked + CHECK_CAP
		for a: Dictionary in GuildSites.areas(nation):
			for o: Vector2i in a["origins"]:
				if checked >= cap or Vector2(o).distance_squared_to(centre) >= want:
					continue
				checked += 1
				if _passes(o, nation):
					bad.append("%s beaten by %s" % [list[0]["id"], o])
	TestFixtures.check(res, "the first site is the passing origin nearest the centre of the largest area", bad.is_empty(),
		TestFixtures.detail(bad, maxi(checked, 1), "candidates"))


#A nation with fewer than MAX_SITES sites has no passing origin left whose reserve clears every kept one.
static func _case_full(res: Dictionary) -> void:
	var bad: Array[String] = []
	var checked: int = 0
	var short: int = 0
	for nation: int in GuildSites.legal_ids():
		var list: Array[Dictionary] = GuildSites.sites(nation)
		if list.size() >= GuildSites.MAX_SITES:
			continue
		short += 1
		var cap: int = checked + CHECK_CAP
		for a: Dictionary in GuildSites.areas(nation):
			for o: Vector2i in a["origins"]:
				if checked >= cap or _overlaps(o, list):
					continue
				checked += 1
				if _passes(o, nation):
					bad.append("%s left %s" % [MapNations.short_name_of(nation), o])
	TestFixtures.check(res, "a nation short of three sites has no clear passing origin left", short > 0 and bad.is_empty(),
		"%d nations; %s" % [short, TestFixtures.detail(bad, maxi(checked, 1), "candidates")])


static func _passes(o: Vector2i, nation: int) -> bool:
	var check: Dictionary = GuildSiteCheck.check(o)
	return bool(check["ok"]) and int(check["nation"]) == nation


static func _min_dist(o: Vector2i, kept: Array) -> float:
	var best: float = INF
	for s: Dictionary in kept:
		best = minf(best, Vector2(o).distance_squared_to(Vector2(Vector2i(s["origin"]))))
	return best


static func _overlaps(o: Vector2i, kept: Array) -> bool:
	for s: Dictionary in kept:
		if Rect2i(o, GuildSiteCheck.RESERVE_PX).intersects(Rect2i(s["origin"], GuildSiteCheck.RESERVE_PX)):
			return true
	return false


static func _case_nations(res: Dictionary) -> void:
	var rossade: int = GuildSites.nation_id("Rossade")
	var miliim: int = GuildSites.nation_id("Miliim")
	TestFixtures.check(res, "Rossade and Miliim are legal with one site each",
		GuildSites.is_legal(rossade) and GuildSites.is_legal(miliim) and GuildSites.sites(rossade).size() == 1
		and GuildSites.sites(miliim).size() == 1,
		"%d %d" % [GuildSites.sites(rossade).size(), GuildSites.sites(miliim).size()])
	TestFixtures.check(res, "ten nations are legal", GuildSites.legal_ids().size() == 10,
		str(GuildSites.legal_ids().size()))
	var cyf: int = GuildSites.nation_id("Cyfrolaef")
	TestFixtures.check(res, "Cyfrolaef and a nation outside the legal list give no sites",
		cyf > 0 and not GuildSites.is_legal(cyf) and GuildSites.sites(cyf).is_empty() and GuildSites.sites(0).is_empty()
		and GuildSites.sites(MapNations.COUNT + 1).is_empty(), "")
	TestFixtures.check(res, "an unknown site id gives no site",
		GuildSites.site("bad").is_empty() and GuildSites.site("%d_0" % cyf).is_empty()
		and GuildSites.site("%d_9" % rossade).is_empty(), "")


static func _case_names(res: Dictionary) -> void:
	var nation: int = GuildSites.legal_ids()[0]
	var s: Dictionary = GuildSites.sites(nation)[0]
	var centre: Vector2 = Vector2(Vector2i(s["origin"]) + GuildSites.RESERVE_CENTRE)
	var near: String = GuildSites.near_name(centre, nation)
	TestFixtures.check(res, "the shown name reads Site A (near Name)",
		s["name"] == "Site A (near %s)" % near and near != "", String(s["name"]))
	var labels: MapLabelSet = GuildSites._label_set()
	var count: int = mini(labels.count(), labels.nations.size()) if labels != null else 0
	var poi: int = -1
	for i: int in count:
		if poi < 0 and int(labels.nations[i]) == nation and int(labels.tiers[i]) == MapLabelSet.Tier.POI:
			poi = i
	if poi >= 0:
		var at: Vector2 = Vector2(labels.pos[poi].x, labels.pos[poi].z)
		TestFixtures.check(res, "a point of interest of the nation names the place before a city",
			GuildSites.near_name(at, nation) == labels.texts[poi], labels.texts[poi])
	else:
		TestFixtures.skip(res, "point of interest name", "the nation has no point of interest label")
	var other: int = GuildSites.legal_ids()[1]
	var far_name: String = GuildSites.near_name(centre, other)
	var is_label: bool = false
	var own: bool = false
	for i: int in count:
		if labels.texts[i] == far_name:
			is_label = true
			own = own or int(labels.nations[i]) == other
	TestFixtures.check(res, "the near name stays inside the asked nation",
		far_name != "" and (own or not is_label), far_name)


static func _fresh() -> void:
	Onboarding.end()
	GuildHallState.clear()
	GuildBuild.reset()


static func _case_pick(res: Dictionary) -> void:
	var s: Dictionary = GuildSites.sites(GuildSites.legal_ids()[0])[0]
	_fresh()
	TestFixtures.check(res, "pick_site on an unknown id returns false", not GuildHallSetup.pick_site("bad")
		and not GuildHallState.is_placed(), "")
	var want: Dictionary = GuildBuild.can_upgrade(GuildHallSetup.PART_MAIN)
	TestFixtures.check(res, "pick_site founds the hall on the site and returns true",
		GuildHallSetup.pick_site(String(s["id"])) and GuildHallState.is_placed() and GuildHallState.origin() == s["origin"],
		str(GuildHallState.origin()))
	var job: Dictionary = GuildBuild.job(GuildHallSetup.PART_MAIN)
	TestFixtures.check(res, "pick_site starts a Main Hall job of the sheet minutes",
		bool(want["ok"]) and not job.is_empty() and int(job["end_min"]) - int(job["start_min"]) == int(want["minutes"])
		and int(job["to"]) == 1, "%s %s" % [want, job])
	TestFixtures.check(res, "contracts are blocked with the Main Hall reason while the job runs",
		GuildBuild.blocked(GuildBuild.FEATURE_CONTRACTS) == GuildBuild.BLOCK_MAIN, "")
	GuildBuild.finish_job(GuildHallSetup.PART_MAIN)
	TestFixtures.check(res, "the job end stands the Main Hall at level 1 and opens contracts",
		GuildBuild.level(GuildHallSetup.PART_MAIN) == 1 and GuildBuild.blocked(GuildBuild.FEATURE_CONTRACTS) == "", "")
	TestFixtures.check(res, "a second pick on a placed hall returns false", not GuildHallSetup.pick_site(String(s["id"])), "")
	_fresh()
	Onboarding.begin(false)
	Onboarding.set_flag(&"hall_minutes", 0)
	TestFixtures.check(res, "hall_minutes 0 stands the Main Hall at level 1 with no job",
		GuildHallSetup.pick_site(String(s["id"])) and GuildBuild.level(GuildHallSetup.PART_MAIN) == 1
		and not GuildBuild.is_busy(GuildHallSetup.PART_MAIN), "")
	_fresh()


static func _case_price(res: Dictionary) -> void:
	var s: Dictionary = GuildSites.sites(GuildSites.legal_ids()[0])[0]
	var main: GuildPartData = GuildBuild.part(GuildHallSetup.PART_MAIN)
	if main == null or main.levels.is_empty():
		TestFixtures.skip(res, "Main Hall price", "no Main Hall level rows")
		return
	var row_cost: Variant = main.levels[0].get("cost")
	main.levels[0]["cost"] = TEST_PRICE
	var moves: Array = []
	var catch: Callable = func(delta: int, reason: String) -> void: moves.append([delta, reason])
	GameState.money_moved.connect(catch)
	var paid: bool = true
	for walk: bool in [false, true]:
		_fresh()
		Onboarding.set_enabled(walk)
		if walk:
			Onboarding.begin(true)
		GameState.bank_notes = TEST_PRICE + 5
		moves.clear()
		var ok: bool = GuildHallSetup.pick_site(String(s["id"]))
		paid = paid and ok and GameState.bank_notes == 5 and moves.size() == 1 and absi(int(moves[0][0])) == TEST_PRICE \
			and moves[0][1] == GameState.REASON_GUILD
	TestFixtures.check(res, "a Main Hall price of 100 debits 100 once with the guild reason in every mode", paid, str(moves))
	_fresh()
	GameState.bank_notes = TEST_PRICE - 1
	moves.clear()
	TestFixtures.check(res, "a bank below the price refuses and founds nothing",
		not GuildHallSetup.pick_site(String(s["id"])) and not GuildHallState.is_placed() and moves.is_empty()
		and GameState.bank_notes == TEST_PRICE - 1 and not GuildBuild.is_busy(GuildHallSetup.PART_MAIN), "")
	GameState.money_moved.disconnect(catch)
	if row_cost == null:
		main.levels[0].erase("cost")
	else:
		main.levels[0]["cost"] = row_cost
	Onboarding.set_enabled(false)
	_fresh()


static func _case_begin(res: Dictionary) -> void:
	_fresh()
	Onboarding.set_enabled(false)
	GuildConstruction.detach()
	var mode: StringName = GuildHallSetup.begin(null, false)
	TestFixtures.check(res, "begin with found_now false attaches the clock and founds nothing",
		mode == GuildHallSetup.MODE_PLACEMENT and not GuildHallState.is_placed()
		and GameState.clock != null and GuildConstruction._clock == GameState.clock, String(mode))
	_fresh()


static func _case_flag(res: Dictionary) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null:
		TestFixtures.skip(res, "site flag help target", "no scene tree")
		return
	var flag: BuildSiteFlag = FLAG_SCENE.instantiate() as BuildSiteFlag
	flag.site_id = "1_0"
	tree.root.add_child(flag)
	var hits: Array[String] = []
	flag.chosen.connect(func(id: String) -> void: hits.append(id))
	flag.pressed.emit()
	var found: Control = EventTargets.find(&"site_flag")
	TestFixtures.check(res, "EventTargets.find(site_flag) returns a build site flag", found is BuildSiteFlag, str(found))
	TestFixtures.check(res, "a flag press emits chosen with its site id", hits == ["1_0"], str(hits))
	flag.set_label("Site A (near Test)")
	TestFixtures.check(res, "the flag chip shows the label", flag.label_text() == "Site A (near Test)", "")
	tree.root.remove_child(flag)
	flag.free()

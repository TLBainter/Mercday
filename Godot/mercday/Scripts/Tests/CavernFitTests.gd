class_name CavernFitTests

#Wide bodies in caverns: the lair-to-party route fits every footprint, a wide monster spawns on an anchor its body
#fits, and scattered rock never cuts that route. The party walks upright to the lair and reaches every chamber, and
#the lair chamber holds two bodies of the monster. Against a monster the lair grows to five cells per Size, short
#side two footprints, within the map margin and clear of the party chamber.
#Run: godot --headless --path . -- --cavern-fit-tests [--fit-full]
#--fit-full floods FULL_FIT_SEEDS caverns per footprint in place of FIT_SEEDS; that run takes several minutes.

const FIT_SEEDS := 30
const FULL_FIT_SEEDS := 200
const SPAWN_SEEDS := 20
const SCATTER_SEEDS := 20
const SPAWN_SIZES: Array[int] = [7, 10, 13, 21, 26]
const SCATTER_PACES: Array[int] = [4, 8, 10]
const REACH_SEEDS := 20
const REACH_PACES: Array[int] = [1, 4, 8]
#Size stat of the tallest merc the reach cases walk.
const MERC_SIZE := 3
const STRETCH_SEEDS := 10
const SMALL_SEEDS := 5
const STRETCH_PACES: Array[int] = [1, 2, 4, 6, 8]
const STRETCH_SIZES: Array[int] = [3, 9, 15, 26]


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var fp := MoverRouting.footprint
	var bp := MoverRouting.burrow_pace
	MoverRouting.water_cost = 2
	MoverRouting.sunk_depth = 0
	MoverRouting.burrow_pace = 0
	_case_tunnel_fit(res)
	_case_spawn_anchor(res)
	_case_scatter_kept(res)
	_case_upright_route(res)
	_case_chambers_reached(res)
	_case_lair_room(res)
	_case_short_side_two_footprints(res)
	_case_area_five_size(res)
	_case_grows_shorter_first(res)
	_case_lair_margin_kept(res)
	_case_party_chamber_clear(res)
	_case_validate_clean_stretched(res)
	_case_small_map_capped(res)
	_case_no_monster_no_stretch(res)
	_case_lair_need_kept(res)
	_case_monster_size_of(res)
	_case_runner_passes_size(res)
	MoverRouting.footprint = fp
	MoverRouting.burrow_pace = bp
	MoverRouting.water_cost = 2
	MoverRouting.sunk_depth = 0
	randomize()
	return TestFixtures.summarize(res, "CAVERN FIT")


static func _cavern(seed_i: int, paces: int, team_b: int = 1, size: int = 0) -> BattlefieldArea:
	seed(seed_i)
	var ctx := GenerationContext.new()
	ctx.team_size_a = 4
	ctx.team_size_b = team_b
	ctx.max_footprint_b = paces
	ctx.max_size_b = size
	return MapFactory.generate_random(null, ctx, "Cavern")


#Smallest Size stat whose footprint is at least paces across.
static func _size_for(paces: int) -> int:
	for size: int in range(1, 41):
		if MonsterFootprint.paces(size) >= paces:
			return size
	return 40


#True when a body of paces standing at zone B's centre walks, on the real step pricer, to an anchor whose body
#covers or touches a zone A cell.
static func _body_reaches_party(f: BattlefieldArea, paces: int) -> bool:
	var size: int = _size_for(paces)
	var goal: Dictionary = {}
	for cell: Vector2i in f.spawn_zone_a.keys():
		for d: Vector2i in PathCost.DIRS8 + [Vector2i.ZERO]:
			for o: Vector2i in BattleFootprint.offsets(paces):
				goal[cell + d - o] = true
	MoverRouting.footprint = paces
	var passable: Dictionary = f.reserved_corridor_cells
	var start := Vector3i(f.spawn_center_b.x, f.spawn_center_b.y, 0)
	var ok: bool = false
	if PathCost.body_fits(start, f, size, paces, false):
		var seen: Dictionary = {start: true}
		var queue: Array[Vector3i] = [start]
		var qi: int = 0
		while qi < queue.size():
			var curr: Vector3i = queue[qi]
			qi += 1
			if goal.has(Vector2i(curr.x, curr.y)):
				ok = true
				break
			for d: Vector2i in PathCost.DIRS8:
				var nb := Vector3i(curr.x + d.x, curr.y + d.y, 0)
				if seen.has(nb) or not f.in_bounds_xy(nb.x, nb.y):
					continue
				seen[nb] = true
				if PathCost.cell_pace_cost(curr, nb, f, passable, 1.0, false, true, size) >= 0:
					queue.append(nb)
	MoverRouting.footprint = 1
	return ok


static func _case_tunnel_fit(res: Dictionary) -> void:
	var seeds: int = FULL_FIT_SEEDS if OS.get_cmdline_user_args().has("--fit-full") else FIT_SEEDS
	for paces: int in range(1, 11):
		var cut: Array[int] = []
		var invalid: Array[int] = []
		for i: int in range(seeds):
			var f := _cavern(i + 1, paces)
			if not CavernGenerator.validate(f).is_empty():
				invalid.append(i + 1)
			if not _body_reaches_party(f, paces):
				cut.append(i + 1)
		TestFixtures.check(res, "%d-pace body walks from the lair to the party" % paces, cut.is_empty(),
			"%d of %d seeds cut, first %s" % [cut.size(), seeds, str(cut.slice(0, 5))])
		TestFixtures.check(res, "%d-pace caverns validate" % paces, invalid.is_empty(),
			"%d of %d seeds invalid, first %s" % [invalid.size(), seeds, str(invalid.slice(0, 5))])


static func _monster(size: int) -> Monster:
	var def := MonsterDef.new()
	def.kind = "Fit Beast"
	def.display_name = "Beast"
	def.creature_types.append("Beast")
	def.stat_weights = {"cognition": 1, "dexterity": 1, "vigor": 2, "wile": 1}
	def.size = size
	def.level_max = 20
	def.movement = {"walk": true, "swim": false, "fly": false, "climb": false, "burrow": false}
	return MonsterGenerator.generate(def, 6)


static func _case_spawn_anchor(res: Dictionary) -> void:
	for size: int in SPAWN_SIZES:
		var paces: int = MonsterFootprint.paces(size)
		var misfit: Array[int] = []
		var outside: Array[int] = []
		var logged: Array[int] = []
		for i: int in range(SPAWN_SEEDS):
			var f := _cavern(500 + i, paces)
			var crew: Array[MercenaryData] = []
			for k: int in range(4):
				crew.append(TestFixtures.flat_merc("A%d" % k, {"size": 1}))
			var beast := _monster(size)
			var st := BattleState.create(crew, [beast], f)
			var pos: Vector2i = st.get_position(beast)
			if not PathCost.body_fits(Vector3i(pos.x, pos.y, 0), f, beast.unit_size(), paces, false) \
					or f.is_water(pos):
				misfit.append(500 + i)
			if not f.spawn_zone_b.has(pos):
				outside.append(500 + i)
			for line: String in f.generation_log:
				if line.contains("no anchor fits"):
					logged.append(500 + i)
					break
		TestFixtures.check(res, "Size %d monster spawns where its body fits" % size, misfit.is_empty(),
			"%d of %d seeds, first %s" % [misfit.size(), SPAWN_SEEDS, str(misfit.slice(0, 5))])
		TestFixtures.check(res, "Size %d monster spawns in the lair" % size, outside.is_empty(),
			"%d of %d seeds, first %s" % [outside.size(), SPAWN_SEEDS, str(outside.slice(0, 5))])
		TestFixtures.check(res, "Size %d monster never falls back off a body anchor" % size, logged.is_empty(),
			"%d of %d seeds, first %s" % [logged.size(), SPAWN_SEEDS, str(logged.slice(0, 5))])


#A second scatter pass doubles the rock; the guard still leaves the route open.
static func _case_scatter_kept(res: Dictionary) -> void:
	for paces: int in SCATTER_PACES:
		var cut: Array[int] = []
		var added: int = 0
		for i: int in range(SCATTER_SEEDS):
			var f := _cavern(900 + i, paces)
			added += CavernScatter.place(f, paces)
			f.bump_path_version()
			if not _body_reaches_party(f, paces):
				cut.append(900 + i)
		TestFixtures.check(res, "%d-pace route survives a second scatter" % paces, cut.is_empty() and added > 0,
			"%d of %d seeds cut, %d objects added" % [cut.size(), SCATTER_SEEDS, added])


#Open cells with at least ROUTE_HEIGHT of headroom, stalactites included, join zone A to zone B, side step by side step.
static func _upright_to_lair(f: BattlefieldArea) -> bool:
	var seen: Dictionary = {}
	var queue: Array[Vector2i] = []
	for cell: Vector2i in f.spawn_zone_a.keys():
		if f.clearance(cell) >= float(CavernGenerator.ROUTE_HEIGHT) - CavernGenerator.EPS:
			seen[cell] = true
			queue.append(cell)
	var qi: int = 0
	while qi < queue.size():
		var curr: Vector2i = queue[qi]
		qi += 1
		if f.spawn_zone_b.has(curr):
			return true
		for d: Vector2i in PathCost.DIRS4:
			var nb: Vector2i = curr + d
			if seen.has(nb) or f.clearance(nb) < float(CavernGenerator.ROUTE_HEIGHT) - CavernGenerator.EPS:
				continue
			seen[nb] = true
			queue.append(nb)
	return false


static func _case_upright_route(res: Dictionary) -> void:
	for paces: int in REACH_PACES:
		var low: Array[int] = []
		for i: int in range(REACH_SEEDS):
			var f := _cavern(1300 + i, paces)
			if not _upright_to_lair(f):
				low.append(1300 + i)
		TestFixtures.check(res, "%d-pace cavern route stands %d high from the party to the lair" % [
			paces, CavernGenerator.ROUTE_HEIGHT], low.is_empty(),
			"%d of %d seeds low, first %s" % [low.size(), REACH_SEEDS, str(low.slice(0, 5))])


#Chamber indices a 1-pace merc of MERC_SIZE reaches from zone A on the real step pricer.
static func _chambers_walked(f: BattlefieldArea) -> Dictionary:
	var by_cell: Dictionary = CavernGenerator.chamber_index(f)
	var found: Dictionary = {}
	var seen: Dictionary = {}
	var queue: Array[Vector3i] = []
	for cell: Vector2i in f.spawn_zone_a.keys():
		var c := Vector3i(cell.x, cell.y, 0)
		seen[c] = true
		queue.append(c)
	MoverRouting.footprint = 1
	var qi: int = 0
	while qi < queue.size():
		var curr: Vector3i = queue[qi]
		qi += 1
		var c2 := Vector2i(curr.x, curr.y)
		if by_cell.has(c2):
			found[by_cell[c2]] = true
		for d: Vector2i in PathCost.DIRS8:
			var nb := Vector3i(curr.x + d.x, curr.y + d.y, 0)
			if seen.has(nb) or not f.in_bounds_xy(nb.x, nb.y):
				continue
			seen[nb] = true
			if PathCost.cell_pace_cost(curr, nb, f, {}, 1.0, false, true, MERC_SIZE) >= 0:
				queue.append(nb)
	return found


static func _case_chambers_reached(res: Dictionary) -> void:
	for paces: int in REACH_PACES:
		var cut: Array[int] = []
		for i: int in range(REACH_SEEDS):
			var f := _cavern(1400 + i, paces)
			if _chambers_walked(f).size() < f.cavern_chambers.size():
				cut.append(1400 + i)
		TestFixtures.check(res, "party walks to every chamber of a %d-pace cavern" % paces, cut.is_empty(),
			"%d of %d seeds leave a chamber cut off, first %s" % [cut.size(), REACH_SEEDS, str(cut.slice(0, 5))])


static func _case_lair_room(res: Dictionary) -> void:
	for size: int in [3] + SPAWN_SIZES:
		var paces: int = MonsterFootprint.paces(size)
		var body: int = BattleFootprint.offsets(paces).size()
		var small: Array[String] = []
		for i: int in range(SPAWN_SEEDS):
			var f := _cavern(1500 + i, paces)
			for ch: Dictionary in f.cavern_chambers:
				if not ch.has("lair_anchor"):
					continue
				var cells: int = (ch["cells"] as Dictionary).size()
				if cells < CavernGenerator.LAIR_ROOM * body:
					small.append("%d:%d" % [1500 + i, cells])
		TestFixtures.check(res, "Size %d lair chamber holds %d bodies of %d cells" % [
			size, CavernGenerator.LAIR_ROOM, body], small.is_empty(),
			"%d of %d seeds small (seed:cells), first %s" % [small.size(), SPAWN_SEEDS, str(small.slice(0, 5))])


#The chamber holding lair_anchor and its index; {} when none does.
static func _lair_of(f: BattlefieldArea) -> Dictionary:
	for i: int in range(f.cavern_chambers.size()):
		if f.cavern_chambers[i].has("lair_anchor"):
			return {"index": i, "chamber": f.cavern_chambers[i]}
	return {}


#The first generation log line holding text; "" when none does.
static func _log_line(f: BattlefieldArea, text: String) -> String:
	for line: String in f.generation_log:
		if line.contains(text):
			return line
	return ""


static func _held(f: BattlefieldArea) -> bool:
	var line: String = _log_line(f, "for Size")
	return line.contains("capped") or line.contains("stopped")


#Rect of the chamber the party entrance opens into; a zero rect when the lair is that chamber or none is known.
static func _party_rect(f: BattlefieldArea, lair: int) -> Rect2i:
	for t: Dictionary in f.cavern_tunnels:
		if String(t.get("kind", "")) == "entrance":
			var ci: int = int(t.get("from", -1))
			if ci < 0 or ci == lair:
				return Rect2i()
			return f.cavern_chambers[ci]["rect"] as Rect2i
	return Rect2i()


static func _case_short_side_two_footprints(res: Dictionary) -> void:
	for paces: int in STRETCH_PACES:
		var short: Array[String] = []
		for i: int in range(STRETCH_SEEDS):
			var f := _cavern(2000 + i, paces, 1, _size_for(paces))
			var rect: Rect2i = _lair_of(f)["chamber"]["rect"] as Rect2i
			var want_x: int = mini(CavernGenerator.LAIR_SHORT_PER_FOOTPRINT * paces,
				f.width - 2 * CavernGenerator.CHAMBER_MARGIN)
			var want_y: int = mini(CavernGenerator.LAIR_SHORT_PER_FOOTPRINT * paces,
				f.length - 2 * CavernGenerator.CHAMBER_MARGIN)
			if (rect.size.x < want_x or rect.size.y < want_y) and not _log_line(f, "for Size").contains("stopped"):
				short.append("%d:%dx%d" % [2000 + i, rect.size.x, rect.size.y])
		TestFixtures.check(res, "%d-pace lair short side is at least two footprints or the map bound" % paces,
			short.is_empty(), "%d of %d seeds short (seed:WxL), first %s" % [
				short.size(), STRETCH_SEEDS, str(short.slice(0, 5))])


static func _case_area_five_size(res: Dictionary) -> void:
	for size: int in STRETCH_SIZES:
		var small: Array[String] = []
		for i: int in range(STRETCH_SEEDS):
			var f := _cavern(2100 + i, MonsterFootprint.paces(size), 1, size)
			var cells: int = (_lair_of(f)["chamber"]["cells"] as Dictionary).size()
			if cells < CavernGenerator.LAIR_CELLS_PER_SIZE * size and not _held(f):
				small.append("%d:%d" % [2100 + i, cells])
		TestFixtures.check(res, "Size %d lair holds %d cells per Size unless capped or stopped" % [
			size, CavernGenerator.LAIR_CELLS_PER_SIZE], small.is_empty(),
			"%d of %d seeds small (seed:cells), first %s" % [small.size(), STRETCH_SEEDS, str(small.slice(0, 5))])


#After a stretch that met its targets the lair sides differ by at most one pace, or the long side is the long side
#of the chamber as placed, so only the shorter side grew.
static func _case_grows_shorter_first(res: Dictionary) -> void:
	for size: int in STRETCH_SIZES:
		var lopsided: Array[String] = []
		var checked: int = 0
		for i: int in range(STRETCH_SEEDS):
			var f := _cavern(2200 + i, MonsterFootprint.paces(size), 1, size)
			if not _log_line(f, "for Size").ends_with("met)") or _log_line(f, "grown to") != "":
				continue
			var lair: Dictionary = _lair_of(f)
			var placed: String = _log_line(f, "[CAVERN] chamber %d pos=" % (int(lair["index"]) + 1))
			var dims: PackedStringArray = placed.get_slice("size=", 1).get_slice(" ", 0).split("x")
			var long0: int = maxi(int(dims[0]), int(dims[1]))
			var rect: Rect2i = lair["chamber"]["rect"] as Rect2i
			checked += 1
			if absi(rect.size.x - rect.size.y) > 1 and maxi(rect.size.x, rect.size.y) != long0:
				lopsided.append("%d:%d:%dx%d" % [size, 2200 + i, rect.size.x, rect.size.y])
		TestFixtures.check(res, "Size %d lair grows its shorter side first" % size, lopsided.is_empty(),
			"%d lopsided of %d checked (size:seed:WxL), first %s" % [lopsided.size(), checked, str(lopsided.slice(0, 5))])


static func _case_lair_margin_kept(res: Dictionary) -> void:
	var near: Array[String] = []
	var m: int = CavernGenerator.CHAMBER_MARGIN
	for size: int in [9, 26]:
		for i: int in range(SPAWN_SEEDS):
			var f := _cavern(2300 + i, MonsterFootprint.paces(size), 1, size)
			var rect: Rect2i = _lair_of(f)["chamber"]["rect"] as Rect2i
			if rect.position.x < m or rect.position.y < m or rect.end.x > f.width - m or rect.end.y > f.length - m:
				near.append("%d:%d" % [size, 2300 + i])
	TestFixtures.check(res, "stretched lair stays %d paces off every map border" % m, near.is_empty(),
		"%d lairs too near (size:seed), first %s" % [near.size(), str(near.slice(0, 5))])


static func _case_party_chamber_clear(res: Dictionary) -> void:
	var touching: Array[String] = []
	var checked: int = 0
	for size: int in [9, 26]:
		for i: int in range(SPAWN_SEEDS):
			var f := _cavern(2400 + i, MonsterFootprint.paces(size), 1, size)
			if _log_line(f, "grown to") != "":
				continue
			var lair: Dictionary = _lair_of(f)
			var party: Rect2i = _party_rect(f, int(lair["index"]))
			if party.size == Vector2i.ZERO:
				continue
			checked += 1
			var rect: Rect2i = lair["chamber"]["rect"] as Rect2i
			if rect.grow(CavernGenerator.CHAMBER_MARGIN).intersects(party):
				touching.append("%d:%d" % [size, 2400 + i])
	TestFixtures.check(res, "stretched lair stays %d paces clear of the party chamber" % CavernGenerator.CHAMBER_MARGIN,
		touching.is_empty() and checked > 0, "%d of %d checked touch (size:seed), first %s" % [
			touching.size(), checked, str(touching.slice(0, 5))])


static func _case_validate_clean_stretched(res: Dictionary) -> void:
	var invalid: Array[String] = []
	for i: int in range(SPAWN_SEEDS):
		var f := _cavern(2500 + i, 8, 1, 26)
		var bad: Array[String] = CavernGenerator.validate(f)
		if not bad.is_empty():
			invalid.append("%d:%s" % [2500 + i, bad[0]])
	TestFixtures.check(res, "Size 26 caverns with a stretched lair validate", invalid.is_empty(),
		"%d of %d seeds invalid, first %s" % [invalid.size(), SPAWN_SEEDS, str(invalid.slice(0, 3))])


static func _case_small_map_capped(res: Dictionary) -> void:
	var area: Dictionary = {"name": "Small Cavern", "type": "Cavern", "min_size": 30, "max_size": 30}
	var bad: Array[String] = []
	for i: int in range(SMALL_SEEDS):
		seed(2600 + i)
		var ctx := GenerationContext.new()
		ctx.team_size_a = 4
		ctx.team_size_b = 1
		ctx.max_footprint_b = 10
		ctx.max_size_b = 30
		var f := MapFactory.generate_random(null, ctx, "Cavern", area)
		var violations: Array[String] = CavernGenerator.validate(f)
		if not violations.is_empty():
			bad.append("%d:%s" % [2600 + i, violations[0]])
		elif not _held(f):
			bad.append("%d:%s" % [2600 + i, _log_line(f, "for Size")])
	TestFixtures.check(res, "Size 30 lair on a 30x30 cavern generates and logs the cap or the stop", bad.is_empty(),
		"%d of %d seeds, first %s" % [bad.size(), SMALL_SEEDS, str(bad.slice(0, 3))])


static func _case_no_monster_no_stretch(res: Dictionary) -> void:
	var grown: Array[String] = []
	for i: int in range(SPAWN_SEEDS):
		var f := _cavern(2700 + i, 1)
		var rect: Rect2i = _lair_of(f)["chamber"]["rect"] as Rect2i
		if _log_line(f, "for Size") != "" or rect.size.x > CavernGenerator.MAX_CHAMBER \
				or rect.size.y > CavernGenerator.MAX_CHAMBER:
			grown.append("%d:%dx%d" % [2700 + i, rect.size.x, rect.size.y])
	TestFixtures.check(res, "lair without a monster keeps its placed size", grown.is_empty(),
		"%d of %d seeds grown (seed:WxL), first %s" % [grown.size(), SPAWN_SEEDS, str(grown.slice(0, 5))])


static func _case_lair_need_kept(res: Dictionary) -> void:
	for size: int in [3, 15, 26]:
		var paces: int = MonsterFootprint.paces(size)
		var need: int = CavernGenerator.lair_need(paces, 1)
		var small: Array[String] = []
		for i: int in range(STRETCH_SEEDS):
			var f := _cavern(2800 + i, paces, 1, size)
			var cells: int = (_lair_of(f)["chamber"]["cells"] as Dictionary).size()
			if cells < need:
				small.append("%d:%d" % [2800 + i, cells])
		TestFixtures.check(res, "Size %d stretched lair still holds %d cells" % [size, need], small.is_empty(),
			"%d of %d seeds small (seed:cells), first %s" % [small.size(), STRETCH_SEEDS, str(small.slice(0, 5))])


static func _case_monster_size_of(res: Dictionary) -> void:
	var mercs: Array = [TestFixtures.flat_merc("A", {"size": 5}), TestFixtures.flat_merc("B", {"size": 7})]
	TestFixtures.check(res, "empty team has monster size 0", GenerationContext.monster_size_of([]) == 0)
	TestFixtures.check(res, "mercs only have monster size 0", GenerationContext.monster_size_of(mercs) == 0,
		"got %d" % GenerationContext.monster_size_of(mercs))
	var team: Array = [_monster(4), _monster(9)] + mercs
	TestFixtures.check(res, "largest monster Size wins", GenerationContext.monster_size_of(team) == 9,
		"got %d" % GenerationContext.monster_size_of(team))


static func _case_runner_passes_size(res: Dictionary) -> void:
	var small: Array[String] = []
	for i: int in range(SMALL_SEEDS):
		seed(2900 + i)
		TestFixtures.reset_generator_rolls()
		var f: BattlefieldArea = MonsterBalanceRunner.field_for("cavern", 3, 1, 4)
		var cells: int = (_lair_of(f)["chamber"]["cells"] as Dictionary).size()
		if cells < 4 * CavernGenerator.LAIR_CELLS_PER_SIZE and not _held(f):
			small.append("%d:%d" % [2900 + i, cells])
	TestFixtures.check(res, "balance runner cavern grows the lair for a Size 4 monster", small.is_empty(),
		"%d of %d seeds small (seed:cells), first %s" % [small.size(), SMALL_SEEDS, str(small.slice(0, 5))])

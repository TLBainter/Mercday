class_name MonsterBalanceRunner

#"--monster-balance=<count>[,stars=1,3,5][,monsters=<a>/<b>][,terrain=<a>/<b>][,seed=<n>][,out=<dir>]
#[,logs=no][,hour=<0..23>|random][,mlevel=<n>][,dice=off][,source=live][,types=<a>/<b>]"
#Fights every shipped Monsters row, limited to the names and creature types given, count battles at each star
#rating, rotating the terrains listed (outdoor, cavern and forest by default). Per battle a party of 3 to 5 mercs is
#drawn 25/50/25 among the sizes whose lone 3 star level fits the creature band, at a party level drawn among the levels
#that fit, with half the party casters (an odd size rounds on a coin). A creature no pair reaches fights 3 mercs at
#level 1, marked below range. A kind fights as a pack of its Pack Min members. Battle i of the sweep runs under
#seed + i. Each battle writes its text log to <out>/logs/<monster>/<level>/<star>/<n>.txt; the results CSV and
#summary go to <out>/results.
#hour=random (the default) draws each battle hour inside the creature's waking hours; a number pins it.
#mlevel fixes every monster at that level; the default -1 keeps the star rule level. dice=off runs the sweep with
#the creature level dice turned off and turns them back to their prior setting at the end.

const FLAG: String = "--monster-balance"
const TERRAINS: Array[String] = ["outdoor", "cavern", "forest"]
const DEFAULT_STARS: Array[int] = [1, 3, 5]
const DEFAULT_SEED: int = 7001
const DEFAULT_OUT: String = "user://monster_balance"
const FOREST_AREA: String = "Forest"
const STAGING: String = "staging"
#Battle hours drawn for a creature that never sleeps: the daytime hours contract events run in.
const HOUR_FIRST: int = 6
const HOUR_LAST: int = 21
const HOUR_RANDOM: int = -2
const SOURCE_LIVE: String = "live"
const PARTY_LEVEL_TOP: int = 40
const PARTY_STAR: float = 3.0

static var _uses: Dictionary = {}


#{"count", "stars", "monsters", "terrains", "seed", "out", "logs", "hour", "mlevel", "dice", "source", "types",
#"errors"} read from the flag value.
static func parse_spec(spec: String) -> Dictionary:
	var out: Dictionary = {"count": 0, "stars": DEFAULT_STARS.duplicate(),
		"monsters": [] as Array[String], "terrains": TERRAINS.duplicate(), "seed": DEFAULT_SEED, "out": DEFAULT_OUT,
		"logs": true, "hour": HOUR_RANDOM, "mlevel": -1, "dice": true, "source": SOURCE_LIVE,
		"types": [] as Array[String], "errors": []}
	var groups: Dictionary = {}
	var key: String = "count"
	for raw: String in spec.split(","):
		var token: String = raw.strip_edges()
		if token.contains("="):
			key = token.get_slice("=", 0).strip_edges().to_lower()
			token = token.substr(token.find("=") + 1).strip_edges()
		if not groups.has(key):
			groups[key] = [] as Array[String]
		if token != "":
			(groups[key] as Array).append(token)
	var errors: Array = out["errors"]
	for k: String in groups:
		var values: Array = groups[k]
		match k:
			"count":
				out["count"] = int(values[0]) if not values.is_empty() and String(values[0]).is_valid_int() else 0
			"stars":
				out["stars"] = _ints(values)
			"monsters":
				var names: Array[String] = []
				for v: String in values:
					for part: String in v.split("/"):
						if part.strip_edges() != "":
							names.append(part.strip_edges())
				out["monsters"] = names
			"terrain", "terrains":
				out["terrains"] = _terrains(values, errors)
			"seed":
				out["seed"] = int(values[0]) if not values.is_empty() and String(values[0]).is_valid_int() else DEFAULT_SEED
			"out":
				out["out"] = ",".join(values)
			"logs":
				out["logs"] = values.is_empty() or not ["no", "false", "0", "off"].has(String(values[0]).to_lower())
			"hour":
				out["hour"] = _hour(values, errors)
			"mlevel":
				out["mlevel"] = int(values[0]) if not values.is_empty() and String(values[0]).is_valid_int() else -1
			"dice":
				out["dice"] = values.is_empty() or not ["no", "false", "0", "off"].has(String(values[0]).to_lower())
			"source":
				var source: String = String(values[0]).to_lower() if not values.is_empty() else ""
				if source == SOURCE_LIVE:
					out["source"] = source
				else:
					errors.append("source '%s' is not live" % source)
			"types":
				var types: Array[String] = []
				for v: String in values:
					for part: String in v.split("/"):
						if part.strip_edges() != "":
							types.append(part.strip_edges())
				out["types"] = types
			_:
				errors.append("unknown key '%s'" % k)
	if int(out["count"]) <= 0:
		errors.append("count must be a whole number above 0")
	if (out["stars"] as Array).is_empty():
		errors.append("no star ratings")
	if (out["terrains"] as Array).is_empty():
		errors.append("no terrains")
	return out


#"random" or a whole hour from 0 to 23; anything else is an error.
static func _hour(values: Array, errors: Array) -> int:
	var text: String = String(values[0]).to_lower() if not values.is_empty() else "random"
	if text == "random":
		return HOUR_RANDOM
	if text.is_valid_int() and text.to_int() >= 0 and text.to_int() <= 23:
		return text.to_int()
	errors.append("hour '%s' is not random or 0 to 23" % text)
	return HOUR_RANDOM


#Terrain names split on commas or slashes; a name outside TERRAINS is an error.
static func _terrains(values: Array, errors: Array) -> Array[String]:
	var out: Array[String] = []
	for v: String in values:
		for part: String in v.split("/"):
			var terrain: String = part.strip_edges().to_lower()
			if terrain == "":
				continue
			if TERRAINS.has(terrain):
				out.append(terrain)
			else:
				errors.append("unknown terrain '%s'" % terrain)
	return out


static func _ints(values: Array) -> Array[int]:
	var out: Array[int] = []
	for v: String in values:
		for part: String in v.split("/"):
			if part.strip_edges().is_valid_int():
				out.append(part.strip_edges().to_int())
	return out


static func run(spec_text: String) -> bool:
	var spec: Dictionary = parse_spec(spec_text)
	if not (spec["errors"] as Array).is_empty():
		print("MONSTER BALANCE: bad spec: %s" % "; ".join(spec["errors"]))
		return false
	var dice_was: bool = MonsterDice.enabled
	MonsterDice.enabled = bool(spec["dice"])
	var ok: bool = await _sweep(spec)
	MonsterDice.enabled = dice_was
	return ok


#[[size, party level], ...] whose lone creature at PARTY_STAR lands inside the def's band.
static func fitting_pairs(def: MonsterDef) -> Array[Array]:
	var out: Array[Array] = []
	for size: int in BalanceCrew.SIZES:
		for level: int in range(1, PARTY_LEVEL_TOP + 1):
			if def.covers_level(MonsterLevel.member_levels(MonsterLevel.group_score(level * size, size, PARTY_STAR), 1, 0)[0]):
				out.append([size, level])
	return out


#{"size", "level", "below_range"} for one live battle on the global stream.
static func draw_party(def: MonsterDef) -> Dictionary:
	var pairs: Array[Array] = fitting_pairs(def)
	if pairs.is_empty():
		return {"size": BalanceCrew.SIZES[0], "level": 1, "below_range": true}
	var sizes: Array[int] = []
	for pair: Array in pairs:
		if not sizes.has(int(pair[0])):
			sizes.append(int(pair[0]))
	var size: int = BalanceCrew.draw_size(sizes)
	var levels: Array = pairs.filter(func(p: Array) -> bool: return int(p[0]) == size)
	return {"size": size, "level": int(levels[randi() % levels.size()][1]), "below_range": false}


static func _sweep(spec: Dictionary) -> bool:
	MonsterBalanceSheets.reset()
	var defs: Array[MonsterDef] = MonsterBalanceSheets.live_defs(spec["monsters"], spec["types"])
	if defs.is_empty():
		print("MONSTER BALANCE: no %s monster matches %s" % [String(spec["source"]), str(spec["monsters"])])
		MonsterBalanceSheets.reset()
		return false
	var out_dir: String = ProjectSettings.globalize_path(String(spec["out"]))
	var saved: Array = [EncounterLogger.suppressed, EncounterLogger.text_log, EncounterLogger.view_map,
		EncounterLogger.log_dir]
	EncounterLogger.suppressed = not bool(spec["logs"])
	EncounterLogger.text_log = bool(spec["logs"])
	EncounterLogger.view_map = false
	EncounterLogger.log_dir = out_dir.path_join(STAGING)
	var rows: Array[Dictionary] = []
	var failed: Array[Dictionary] = []
	var count: int = int(spec["count"])
	var index: int = 0
	var t0: int = Time.get_ticks_msec()
	for def: MonsterDef in defs:
		for star: int in spec["stars"]:
			for n: int in range(count):
				var battle_seed: int = int(spec["seed"]) + index
				seed(battle_seed)
				var party: Dictionary = draw_party(def)
				var row: Dictionary = await battle(def, int(party["level"]), star, n, battle_seed, spec["terrains"],
					true, int(spec["hour"]), int(spec["mlevel"]), int(party["size"]), true)
				index += 1
				if row.is_empty():
					print("MONSTER BALANCE: %s level %d star %d seed %d skipped, crew size or casters missed" % [
						def.kind, int(party["level"]), star, battle_seed])
					failed.append({"monster": def.kind, "stars": star, "error": true})
					continue
				row["below_range"] = bool(party["below_range"])
				row["log"] = _file_log(row, out_dir) if bool(spec["logs"]) else ""
				rows.append(row)
			print("MONSTER BALANCE: %s level 0 star %d done (%d battles, %.1fs)" % [def.kind, star,
				index, (Time.get_ticks_msec() - t0) / 1000.0])
	var seconds: float = maxf(0.001, (Time.get_ticks_msec() - t0) / 1000.0)
	EncounterLogger.suppressed = saved[0]
	EncounterLogger.text_log = saved[1]
	EncounterLogger.view_map = saved[2]
	EncounterLogger.log_dir = saved[3]
	MonsterBalanceSheets.reset()
	var paths: Dictionary = MonsterBalanceReport.write(rows, out_dir.path_join("results"), seconds, failed)
	print("MONSTER BALANCE: %d battles in %.1fs (%.3f battles/s) csv=%s table=%s" % [rows.size(), seconds,
		rows.size() / seconds, paths["csv"], paths["table"]])
	return not rows.is_empty()


#One battle: a fresh crew, the monster at the star level it faces them at, and a field for the rotation slot n.
#Returns an empty row when the crew misses its size or caster count; draw_casters rolls an odd size's casters.
#hunt false opens the fight with the monster awake and the party seen; hour HOUR_RANDOM draws the battle hour.
static func battle(def: MonsterDef, level: int, star: int, n: int, battle_seed: int,
		terrains: Array = TERRAINS, hunt: bool = true, hour: int = HOUR_RANDOM, monster_level: int = -1,
		size: int = BalanceCrew.DEFAULT_SIZE, draw_casters: bool = false) -> Dictionary:
	seed(battle_seed)
	TestFixtures.reset_generator_rolls()
	var casters: int = BalanceCrew.caster_count(size) if draw_casters else size / 2
	var crew: Array[MercenaryData] = BalanceCrew.build(level, size, casters)
	if crew.size() != size or BalanceCrew.magic_count(crew) != casters:
		return {}
	var pack: Array[Monster] = monsters_for(def, crew, star, monster_level, pack_size(def))
	var monster: Monster = pack[0]
	var terrain: String = terrain_for(n, terrains)
	var field: BattlefieldArea = field_for(terrain, star, monster.footprint_paces(), int(monster.stats.get("size", 0)),
		pack.size())
	var state: BattleState = BattleState.create(crew, pack, field)
	state.hour = hour_for(battle_seed, def.sleep) if hour == HOUR_RANDOM else hour
	state.hunt_opening = hunt
	_uses = {"merc": {}, "monster": {}}
	AutoBattle.use_listener = _note_use
	var t0: int = Time.get_ticks_msec()
	var result: Dictionary = await AutoBattle.run_battle(state, Callable(), "balance")
	AutoBattle.use_listener = Callable()
	var deaths: int = 0
	for merc: MercenaryData in crew:
		if merc.is_dead:
			deaths += 1
	var max_hp: int = 0
	var hp: int = 0
	for member: Monster in pack:
		max_hp += int(member.stats.get("maximum_hit_points", 1))
		hp += maxi(0, member.current_hp) if not member.is_dead else 0
	max_hp = maxi(1, max_hp)
	var row: Dictionary = outcome(result, state)
	row.merge({"monster": def.kind, "merc_level": level, "stars": star, "index": n, "seed": battle_seed,
		"terrain": terrain, "area": field.area_name, "monster_level": int(monster.stats.get("level", 0)),
		"magic": BalanceCrew.magic_count(crew), "party_size": crew.size(), "pack": pack.size(),
		"rounds": int(result.get("rounds", 0)),
		"hour": state.hour, "asleep": int(state.hunt.get("slept", 0)) > 0,
		"spotted_round": int(state.hunt.get("spotted_round", -1)),
		"merc_deaths": deaths, "monster_hp": hp, "monster_max_hp": max_hp,
		"monster_hp_left_pct": 100.0 * hp / max_hp, "ms": Time.get_ticks_msec() - t0,
		"merc_actions": (_uses["merc"] as Dictionary).duplicate(),
		"monster_actions": (_uses["monster"] as Dictionary).duplicate(), "owned_actions": def.action_keys.duplicate(),
		"staged_log": EncounterLogger.current_log_path()})
	return row


#{"winner", "party_won", "draw", "end", "creatures_fled"} of a finished battle; creatures_fled counts the creature side
#members that left the field alive by fleeing.
static func outcome(result: Dictionary, state: BattleState) -> Dictionary:
	var winner: int = int(result.get("winner", -1))
	var end: String = String(result.get("end", ""))
	var fled: int = state.escaped.filter(func(b: Battler) -> bool: return b is Monster).size()
	return {"winner": winner, "party_won": winner == 0 and end == MonsterBalanceReport.END_VICTORY,
		"draw": winner < 0, "end": end, "creatures_fled": fled}


#The battle hour among the waking hours of the sleep kind, from its own generator seeded by the battle seed, so the
#draw leaves the global stream alone.
static func hour_for(battle_seed: int, sleep: String = "none") -> int:
	var hours: Array[int] = waking_hours(sleep)
	var rng := RandomNumberGenerator.new()
	rng.seed = battle_seed
	return hours[rng.randi_range(0, hours.size() - 1)]


#Hours a creature of the sleep kind is awake at: outside its sleep band and not in the hour before it, when it
#heads to bed. A kind that never sleeps wakes at HOUR_FIRST to HOUR_LAST.
static func waking_hours(sleep: String) -> Array[int]:
	var out: Array[int] = []
	if not MonsterHunt.SLEEP_BANDS.has(sleep):
		for hour: int in range(HOUR_FIRST, HOUR_LAST + 1):
			out.append(hour)
		return out
	for hour: int in range(24):
		if not MonsterHunt.in_sleep_band(sleep, hour) and not MonsterHunt.near_bedtime(sleep, hour):
			out.append(hour)
	return out


#The monster at its star level: OpponentGenerator reads the level from MonsterLevel.levels_for for this crew.
#A fixed monster_level above 0 replaces the star rule level; the stars still set the difficulty.
static func monster_for(def: MonsterDef, crew: Array[MercenaryData], star: int, monster_level: int = -1) -> Monster:
	return monsters_for(def, crew, star, monster_level)[0]


#count monsters of the kind as one group: the generator splits the star level score among the members.
static func monsters_for(def: MonsterDef, crew: Array[MercenaryData], star: int, monster_level: int = -1,
		count: int = 1) -> Array[Monster]:
	var req := OpponentRequest.new()
	req.count = count
	req.party = crew
	req.difficulty = float(star)
	if monster_level > 0:
		req.fixed_level = monster_level
	return OpponentGenerator.generate_monsters(req, def)


#The pack a sweep fields for the kind: its Pack Min, one for a solo creature.
static func pack_size(def: MonsterDef) -> int:
	return maxi(1, def.pack_min)


static func terrain_for(n: int, terrains: Array = TERRAINS) -> String:
	return String(terrains[n % terrains.size()])


#footprint is the monster body in paces; the cavern generator sizes the route from its chamber to fit it. size is
#the monster Size stat the cavern lair grows from. team_b is the number of monsters fielded.
static func field_for(terrain: String, star: int, footprint: int = 1, size: int = 0, team_b: int = 1) -> BattlefieldArea:
	var ctx := GenerationContext.new()
	ctx.team_size_a = 4
	ctx.team_size_b = team_b
	ctx.max_footprint_b = footprint
	ctx.max_size_b = size
	ctx.difficulty = float(star)
	match terrain:
		"cavern":
			return MapFactory.generate_random(null, ctx, "Cavern", DataManager.get_random_area("Cavern"))
		"forest":
			return MapFactory.generate_random(null, ctx, "Exterior", DataManager.get_area_by_name(FOREST_AREA))
	var open: Array = DataManager.areas_pool.filter(func(a: Dictionary) -> bool:
		return String(a.get("type", "")) == "Exterior" and not String(a.get("name", "")).contains(FOREST_AREA))
	var area: Dictionary = open[randi() % open.size()] if not open.is_empty() else {}
	return MapFactory.generate_random(null, ctx, "Exterior", area)


static func _note_use(battler: Battler, action_name: String) -> void:
	var side: String = "merc" if battler is MercenaryData else "monster"
	var tally: Dictionary = _uses.get(side, {})
	tally[action_name] = int(tally.get(action_name, 0)) + 1
	_uses[side] = tally


#Moves the staged text log to logs/<monster>/<level>/<star>/<n>.txt; the new path, or "" when none was written.
static func _file_log(row: Dictionary, out_dir: String) -> String:
	var staged: String = String(row.get("staged_log", ""))
	row.erase("staged_log")
	if staged == "":
		return ""
	var dir: String = out_dir.path_join("logs").path_join(String(row["monster"]).replace(" ", "_")) \
		.path_join(str(row["merc_level"])).path_join(str(row["stars"]))
	DirAccess.make_dir_recursive_absolute(dir)
	var target: String = dir.path_join("%d.txt" % int(row["index"]))
	if FileAccess.file_exists(target):
		DirAccess.remove_absolute(target)
	return target if DirAccess.rename_absolute(staged, target) == OK else staged

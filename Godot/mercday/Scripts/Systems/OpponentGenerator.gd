class_name OpponentGenerator

#Builds opponents from an OpponentRequest: Mercs, one NPCs.tsv template, a comma crew cell, or one monster kind.

const LEVEL_CAP: int = 40


static func context(req: OpponentRequest) -> Dictionary:
	var ctx: Dictionary = PartyStats.context(req.party)
	#A contract level replaces the party average, so the formulas scale to the contract, not the team.
	if req.contract_level >= 1:
		ctx["average_level"] = float(req.contract_level)
	ctx["difficulty"] = req.difficulty
	ctx["difficulty_factor"] = OpponentFormula.difficulty_factor(req.difficulty)
	for key: Variant in req.extra_ctx:
		ctx[key] = req.extra_ctx[key]
	return ctx


#A fixed level skips every formula and clamp; otherwise the request, template and config formulas, then the clamps.
#Only merc-built opponents stop at LEVEL_CAP; monsters pass capped = false and have no ceiling.
static func roll_level(req: OpponentRequest, template_formula: String = "", capped: bool = true) -> int:
	if req.fixed_level >= 0:
		return req.fixed_level
	var formula: String = req.level_formula
	if formula.strip_edges() == "":
		formula = template_formula
	if formula.strip_edges() == "":
		var config: ContractConfig = ContractLibrary.config()
		formula = config.opponent_level_formula if config != null else ""
	return _clamp_to_request(req, OpponentFormula.eval_level(formula, req.resolved_ctx), capped)


static func _clamp_to_request(req: OpponentRequest, level: int, capped: bool = true) -> int:
	if req.level_min >= 0:
		level = maxi(level, req.level_min)
	if req.level_max >= 0:
		level = mini(level, req.level_max)
	return mini(level, LEVEL_CAP) if capped else level


#The context and the count; a count already read before the monster pick stays as it is.
static func resolve_count(req: OpponentRequest) -> void:
	req.resolved_ctx = context(req)
	if req.count_resolved:
		return
	req.resolved_count = req.count
	if req.count < 0:
		req.resolved_count = OpponentFormula.eval_count(req.count_formula, req.resolved_ctx, req.tag)


#A passed rng carries every draw of the generation; null draws the global stream.
static func generate(req: OpponentRequest, rng: RandomNumberGenerator = null) -> Array[MercenaryData]:
	Rng.push(rng)
	var out: Array[MercenaryData] = _generate(req)
	Rng.pop()
	return out


static func _generate(req: OpponentRequest) -> Array[MercenaryData]:
	var out: Array[MercenaryData] = []
	if req == null:
		return out
	resolve_count(req)
	req.rolled_levels.clear()
	if req.resolved_count <= 0:
		return out
	if req.source == "Mercs":
		out.assign(_generate_mercs(req))
	elif req.source.contains(","):
		out.assign(_build_crew(req.source, req.resolved_count, req))
	else:
		var template: NPCTemplate = DataManager.npc_templates.get(req.source, null) as NPCTemplate
		if template == null:
			push_error("OpponentGenerator: unknown opponent source '%s'%s" % [req.source, _tag_suffix(req.tag)])
			return out
		for i: int in range(req.resolved_count):
			out.append(NPCGenerator.generate(template, req.resolved_ctx, roll_level(req, template.level_formula)))
	for merc: MercenaryData in out:
		req.rolled_levels.append(int(merc.stats.get("level", 0)))
	return out


#Monsters of one kind: the request count and context apply. A fixed level or level formula goes through
#roll_level; otherwise the group levels come from the party and the difficulty stars. The request level clamps
#apply, then the def's own level clamps.
static func generate_monsters(req: OpponentRequest, def: MonsterDef,
		rng: RandomNumberGenerator = null) -> Array[Monster]:
	var out: Array[Monster] = []
	if req == null or def == null:
		return out
	Rng.push(rng)
	resolve_count(req)
	req.rolled_levels.clear()
	var count: int = maxi(0, req.resolved_count)
	var stars: Array[int] = []
	if uses_star_levels(req) and count > 0:
		stars = star_levels(req, def, count)
	for i: int in range(count):
		var level: int = roll_level(req, "", false) if stars.is_empty() else stars[i]
		var monster: Monster = MonsterGenerator.generate(def, level, req.difficulty)
		ShapeshiftSystem.roll_start(monster)
		req.rolled_levels.append(int(monster.stats.get("level", 0)))
		out.append(monster)
	Rng.pop()
	return out


#True when sheet monsters for the request take their levels from the difficulty stars: no fixed level, no formula.
static func uses_star_levels(req: OpponentRequest) -> bool:
	return req.fixed_level < 0 and req.level_formula.strip_edges() == ""


#Levels of count monsters of the kind facing the request party at its difficulty stars, clamped to the request band
#and then to the kind's Level Min and Max.
static func star_levels(req: OpponentRequest, def: MonsterDef, count: int) -> Array[int]:
	var out: Array[int] = []
	for level: int in MonsterLevel.levels_for(def, req.party, req.difficulty, count):
		out.append(def.clamp_level(_clamp_to_request(req, level, false)))
	return out


#True when the request asks for monsters by kind, creature type or the monster flag.
static func wants_monsters(req: OpponentRequest) -> bool:
	return req != null and (req.wants_monster or req.monster_name.strip_edges() != ""
		or req.monster_type.strip_edges() != "")


#Monsters.tsv defs the request can draw: the named kind, else the creature type, else every kind. A def whose
#level clamps miss the request band [level_min, level_max], whose type is excluded or whose Habitat names none of
#the request's habitat names drops out; the named kind skips the type exclude and Habitat tests.
static func monster_defs(req: OpponentRequest) -> Array[MonsterDef]:
	var out: Array[MonsterDef] = []
	if not wants_monsters(req):
		return out
	var pool: Array[MonsterDef] = []
	var type_name: String = req.monster_type.strip_edges()
	if req.monster_name.strip_edges() != "":
		var named: MonsterDef = MonsterSheet.def_named(req.monster_name)
		if named != null and (type_name == "" or type_name.to_lower() == ContractTarget.PICK_ALL
				or named.has_type(type_name)):
			pool.append(named)
	elif type_name == "" or type_name.to_lower() == ContractTarget.PICK_ALL:
		pool = MonsterSheet.defs()
	else:
		pool = MonsterSheet.defs_of_type(type_name)
	var named_kind: bool = req.monster_name.strip_edges() != ""
	for def: MonsterDef in pool:
		if not _band_overlaps(def, req.level_min, req.level_max):
			continue
		if not named_kind and (_excluded(def, req.exclude_types) or not habitat_matches(def, req.habitat_names)):
			continue
		out.append(def)
	return out


static func _excluded(def: MonsterDef, types: Array[String]) -> bool:
	for type_name: String in types:
		if def.has_type(type_name):
			return true
	return false


#A blank Habitat, or an empty name list, matches; otherwise one Habitat entry must equal a name in any case.
static func habitat_matches(def: MonsterDef, names: Array[String]) -> bool:
	if def.habitat.is_empty() or names.is_empty():
		return true
	for entry: String in def.habitat:
		for name: String in names:
			if entry.strip_edges().to_lower() == name.strip_edges().to_lower():
				return true
	return false


#The level the pick tests kinds at: the fixed level, else the top member level of the group at the stars clamped
#into the request band; -1 when a level formula sets the level, which skips the test.
static func pick_level(req: OpponentRequest) -> int:
	if req.fixed_level >= 0:
		return req.fixed_level
	if not uses_star_levels(req):
		return -1
	var size: int = req.resolved_count if req.count_resolved else req.count
	return _clamp_to_request(req, MonsterLevel.group_top_level(req.party, req.difficulty, maxi(1, size)), false)


#monster_defs narrowed to the kinds whose band holds pick_level; with none, the kinds nearest to it from either side.
#The named kind skips the level test.
static func pick_pool(req: OpponentRequest) -> Array[MonsterDef]:
	var pool: Array[MonsterDef] = monster_defs(req)
	var level: int = pick_level(req)
	if pool.is_empty() or level < 0 or req.monster_name.strip_edges() != "":
		return pool
	var out: Array[MonsterDef] = []
	var best: int = -1
	for def: MonsterDef in pool:
		var gap: int = level_gap(def, level)
		if best < 0 or gap < best:
			best = gap
			out.clear()
		if gap == best:
			out.append(def)
	return out


#Levels between level and the def's band; 0 inside it.
static func level_gap(def: MonsterDef, level: int) -> int:
	if def.level_min >= 0 and level < def.level_min:
		return def.level_min - level
	if def.level_max >= 0 and level > def.level_max:
		return level - def.level_max
	return 0


static func _band_overlaps(def: MonsterDef, low: int, high: int) -> bool:
	if low >= 0 and def.level_max >= 0 and def.level_max < low:
		return false
	return not (high >= 0 and def.level_min >= 0 and def.level_min > high)


#One def drawn evenly from pick_pool on the current stream; null when none matches.
static func pick_monster_def(req: OpponentRequest) -> MonsterDef:
	var pool: Array[MonsterDef] = pick_pool(req)
	if pool.is_empty():
		return null
	return pool[Rng.rand_range_i(0, pool.size() - 1)]


#Monsters when the request wants them and a def matches; otherwise the merc source builds the team. A monster
#request reads its count once, before the pick.
static func generate_battlers(req: OpponentRequest, rng: RandomNumberGenerator = null) -> Array[Battler]:
	var out: Array[Battler] = []
	Rng.push(rng)
	if wants_monsters(req):
		resolve_count(req)
		req.count_resolved = true
	var def: MonsterDef = pick_monster_def(req)
	if def != null:
		out.assign(generate_monsters(req, def))
	else:
		out.assign(_generate(req))
	req.count_resolved = false
	Rng.pop()
	return out


#The MercGenerator statics are saved at entry and restored at exit, so a request leaves no trace on later rolls.
static func _generate_mercs(req: OpponentRequest) -> Array[MercenaryData]:
	var out: Array[MercenaryData] = []
	var saved_rolls: Dictionary = RollingPenalties.snapshot()
	var saved_level: int = MercGenerator.forced_level
	var saved_tradition: String = MercGenerator.forced_tradition
	var saved_odds: Dictionary = MercGenerator.tradition_odds
	for i: int in range(req.resolved_count):
		if req.independent_traditions:
			RollingPenalties.tradition_batch_counts.clear()
			(RollingPenalties.rolling_penalties["tradition"] as Dictionary).clear()
			(RollingPenalties.rolling_penalty_age["tradition"] as Dictionary).clear()
		MercGenerator.forced_level = roll_level(req)
		MercGenerator.forced_tradition = ""
		if not req.traditions.is_empty():
			MercGenerator.forced_tradition = req.traditions[mini(i, req.traditions.size() - 1)]
		MercGenerator.tradition_odds = req.tradition_odds
		out.append(MercGenerator.generate(i))
	RollingPenalties.restore(saved_rolls)
	MercGenerator.forced_level = saved_level
	MercGenerator.forced_tradition = saved_tradition
	MercGenerator.tradition_odds = saved_odds
	return out


#A comma cell is a crew: the first term leads and spawns once, the rest fill the roster.
static func _build_crew(cell: String, count: int, req: OpponentRequest) -> Array[MercenaryData]:
	var crew: Array[MercenaryData] = []
	var terms: Array[String] = []
	for raw: String in cell.split(","):
		var term: String = raw.strip_edges()
		if term != "":
			terms.append(term)
	if terms.is_empty():
		return crew
	_add_crew_member(crew, terms[0], req)
	var rest: Array[String] = terms.slice(1)
	if rest.is_empty():
		rest = terms
	for i: int in range(1, count):
		_add_crew_member(crew, rest[Rng.rand_int() % rest.size()], req)
	_bump_leader(crew)
	return crew


#An unknown term leaves its slot empty.
static func _add_crew_member(crew: Array[MercenaryData], term: String, req: OpponentRequest) -> void:
	var template: NPCTemplate = DataManager.npc_templates.get(term, null) as NPCTemplate
	if template == null:
		push_error("OpponentGenerator: unknown crew term '%s'%s" % [term, _tag_suffix(req.tag)])
		return
	crew.append(NPCGenerator.generate(template, req.resolved_ctx, roll_level(req, template.level_formula)))


#The crew's first member outranks it: at least 110 percent of the mean level of the rest.
static func _bump_leader(crew: Array[MercenaryData]) -> void:
	if crew.size() < 2 or crew[0] == null:
		return
	var total: float = 0.0
	var counted: int = 0
	for i: int in range(1, crew.size()):
		if crew[i] == null:
			continue
		total += float(crew[i].stats.get("level", 0.0))
		counted += 1
	if counted == 0:
		return
	var leader: MercenaryData = crew[0]
	var wanted: int = mini(int(ceilf(total / float(counted) * 1.1)), LEVEL_CAP)
	if wanted <= int(leader.stats.get("level", 0.0)):
		return
	leader.stats["level"] = float(wanted)
	leader.xp = ExperienceSystem.xp_for_level(wanted)
	StatCalculator.refresh(leader)
	LevelUpSystem.catch_up(leader)


#Adds core points one at a time; a point that cannot lift its core by exactly one is reverted with a warning.
static func apply_skew(merc: MercenaryData, skew: Dictionary, tag: String) -> void:
	if merc == null or skew.is_empty():
		return
	if merc.stats_baseline.is_empty():
		StatCalculator.prime(merc)
	var hp_max: int = int(merc.stats.get("maximum_hit_points", 0))
	var ep_max: int = int(merc.stats.get("maximum_endurance_points", 0))
	var mp_max: int = int(merc.stats.get("maximum_magic_points", 0))
	for key: Variant in skew:
		var stat: String = str(key).to_lower()
		if not StatCalculator.CORE_STATS.has(stat):
			push_warning("OpponentGenerator: skew key '%s' is not a core stat%s" % [str(key), _tag_suffix(tag)])
			continue
		for _point: int in range(int(skew[key])):
			if not _skew_point(merc, stat):
				push_warning("OpponentGenerator: could not raise %s of %s by one%s"
					% [stat, merc.merc_name, _tag_suffix(tag)])
	#Carried battles read the pools as they stand, so a raised maximum is added to the current value.
	merc.current_hp += int(merc.stats.get("maximum_hit_points", 0)) - hp_max
	merc.current_ep += int(merc.stats.get("maximum_endurance_points", 0)) - ep_max
	merc.current_mp += int(merc.stats.get("maximum_magic_points", 0)) - mp_max


#Tries a bonus point; a rise of 2 from a percent multiplier retries with a half then a quarter point,
#and no rise at the max retries with a cap two wider, then one wider for a bonus already past it.
static func _skew_point(merc: MercenaryData, stat: String) -> bool:
	var max_key: String = "max_" + stat
	var before: float = float(merc.stats.get(stat, 0))
	var overshot: bool = false
	for attempt: int in range(3):
		var bonus_was: Variant = merc.stat_bonuses.get(stat)
		var max_was: Variant = merc.max_stats.get(max_key)
		if attempt == 0 or overshot:
			merc.stat_bonuses[stat] = float(merc.stat_bonuses.get(stat, 0.0)) + pow(0.5, float(attempt))
		elif attempt == 1:
			merc.max_stats[max_key] = int(merc.max_stats.get(max_key, 0)) + 2
		else:
			merc.max_stats[max_key] = int(merc.max_stats.get(max_key, 0)) + 1
		StatCalculator.refresh(merc)
		var rise: float = float(merc.stats.get(stat, 0)) - before
		if is_equal_approx(rise, 1.0):
			return true
		if attempt == 0:
			overshot = rise > 1.0
		_restore_key(merc.stat_bonuses, stat, bonus_was)
		_restore_key(merc.max_stats, max_key, max_was)
		StatCalculator.refresh(merc)
	return false


static func _restore_key(dict: Dictionary, key: String, was: Variant) -> void:
	if was == null:
		dict.erase(key)
	else:
		dict[key] = was


static func _tag_suffix(tag: String) -> String:
	return " (%s)" % tag if tag != "" else ""

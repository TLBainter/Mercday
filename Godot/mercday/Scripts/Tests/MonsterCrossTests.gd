class_name MonsterCrossTests

#Cases that span the monster parts: stat spread properties, battle AP by opposing count, area and footprint tables,
#the builder write-load-generate path and one battle turn per monster row of Actions.tsv.
#Run: godot --headless --path . -- --monster-cross-tests

const SUITE: String = "MONSTER CROSS"
const SCRATCH: String = "user://monster_cross_tests/Monsters.tsv"
const DRAFT_NAME: String = "Cross Gnawer"
const SPREAD_SEEDS: Array[int] = [1, 7, 23]
const LEVEL_LOW: int = 1
const LEVEL_HIGH: int = 30
const MAX_OPPOSING: int = 6
const MERC_LEVEL: int = 5
const MONSTER_SET: String = "monster"
#[Size, paces]; every Size 0-30 in the footprint band table.
const FOOTPRINT_TABLE: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 1), Vector2i(6, 1), Vector2i(7, 2),
	Vector2i(9, 2), Vector2i(10, 3), Vector2i(12, 3), Vector2i(13, 4), Vector2i(15, 4), Vector2i(16, 6), Vector2i(20, 6),
	Vector2i(21, 8), Vector2i(25, 8), Vector2i(26, 10), Vector2i(30, 10)]
const DIAMETERS: Array[float] = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 8.0, 10.0]
const OFFSETS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0), Vector2i(5, 0),
	Vector2i(1, 1), Vector2i(2, 2), Vector2i(3, 4)]
const AREA_CENTER: Vector2i = Vector2i(8, 8)
#Row key -> [field setup, escalation key the turn records ("" when it spends no AP), whether the row's own
#decision passes at turn start, travel: 1 away from the mercs, -1 toward them, 0 no check]. A monster row with no
#entry fails. Move Close is false: a lone monster with no melee weapon scores under its threshold and closes
#through the fallback move.
const ROW_TURNS: Dictionary = {
	"monster_attack": ["adjacent", "Monster Attack", true, 0],
	"move_close": ["far", "Move", false, -1],
	"move_far": ["bowman", "Move", true, 1],
	"seek_cover": ["cover", "seek_cover", true, 0],
	"pass": ["shocked", "", true, 0],
	"break_free": ["grappled", "break_free", true, 0],
	"get_up": ["deposed", "get_up", true, 0],
	"advantage_attack": ["adjacent", "", false, 0],
}


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var saved: bool = EncounterLogger.suppressed
	EncounterLogger.suppressed = true
	ActionSheet.reset()
	_case_spread_properties(res)
	_case_ap_by_opposing(res)
	_case_footprint_table(res)
	_case_area_tokens(res)
	_case_area_members(res)
	_case_builder_round_trip(res)
	await _case_monster_rows(res)
	await _case_monster_set_turn(res)
	ActionSheet.reset()
	EncounterLogger.suppressed = saved
	return TestFixtures.summarize(res, SUITE)


#One spread against the order rules, or "" when it holds.
static func _order_fault(weights: Dictionary, level: int, got: Dictionary) -> String:
	var points: int = MonsterStats.points_for(level)
	var total: int = 0
	var any_weight: bool = false
	for key: String in MonsterDef.WEIGHT_KEYS:
		total += int(got[key])
		any_weight = any_weight or int(weights[key]) > 0
	if total != points:
		return "sum %d of %d" % [total, points]
	for key: String in MonsterDef.WEIGHT_KEYS:
		if any_weight and int(weights[key]) == 0 and int(got[key]) != floori(points / float(MonsterStats.ZERO_WEIGHT_STEP)):
			return "zero weight %s=%d" % [key, int(got[key])]
		for other: String in MonsterDef.WEIGHT_KEYS:
			if int(weights[key]) > int(weights[other]) and int(got[key]) < int(got[other]):
				return "%s=%d below %s=%d" % [key, int(got[key]), other, int(got[other])]
	return ""


static func _case_spread_properties(res: Dictionary) -> void:
	var faults: Array[String] = []
	var tried: int = 0
	for s: int in SPREAD_SEEDS:
		seed(s)
		for weights: Dictionary in TestFixtures.monster_weight_sets():
			for level: int in range(LEVEL_LOW, LEVEL_HIGH + 1):
				tried += 1
				var fault: String = _order_fault(weights, level, MonsterStats.distribute(weights, level))
				if fault != "" and faults.size() < 3:
					faults.append("%s L%d: %s" % [str(weights), level, fault])
	TestFixtures.check(res, "levels 1-30 over every weight set: exact sum, zero weights 1 per 10, higher weight never lower",
		faults.is_empty() and tried > 0, "%d spreads; %s" % [tried, "; ".join(faults)])
	var table_ok: bool = true
	for level: int in range(LEVEL_LOW, LEVEL_HIGH + 1):
		table_ok = table_ok and MonsterStats.points_for(level) == 4 + floori(level / 2.0)
	TestFixtures.check(res, "points are 4 plus half the level at every level 1-30", table_ok)


static func _case_ap_by_opposing(res: Dictionary) -> void:
	var faults: Array[String] = []
	for n: int in range(1, MAX_OPPOSING + 1):
		var pair: Array[Monster] = [TestFixtures.monster("Ap A", MERC_LEVEL), TestFixtures.monster("Ap B", MERC_LEVEL)]
		var state: BattleState = BattleState.create(TestFixtures.generated_team(n, MERC_LEVEL), pair,
			TestFixtures.exterior_field())
		for mon: Monster in pair:
			state.start_of_turn(mon)
			if mon.battle_ap != n + 1 or mon.max_ap() != n + 1 or mon.current_ap != n + 1:
				faults.append("%d mercs: ap=%d max=%d now=%d" % [n, mon.battle_ap, mon.max_ap(), mon.current_ap])
		var attack: EffectAction = ActionSheet.action("Monster Attack") as EffectAction
		var costs: Array[int] = []
		for i: int in range(3):
			costs.append(attack.ap_now(pair[0], state))
			state.record_action(pair[0], attack.action_name)
		if costs != [1, 2, 3]:
			faults.append("%d mercs: attack costs %s" % [n, str(costs)])
	TestFixtures.check(res, "1 to 6 opposing mercs give each monster that many AP plus one, attacks cost 1 then climb",
		faults.is_empty(), "; ".join(faults))


static func _case_footprint_table(res: Dictionary) -> void:
	var faults: Array[String] = []
	for row: Vector2i in FOOTPRINT_TABLE:
		if MonsterFootprint.paces(row.x) != row.y:
			faults.append("size %d paces %d" % [row.x, MonsterFootprint.paces(row.x)])
	var last: int = 0
	for size: int in range(0, 31):
		var paces: int = MonsterFootprint.paces(size)
		if paces < last:
			faults.append("size %d drops to %d" % [size, paces])
		last = paces
	TestFixtures.check(res, "footprint paces follow the Size bands 0-30 and never drop", faults.is_empty(),
		"; ".join(faults))


static func _case_area_tokens(res: Dictionary) -> void:
	var good: Dictionary = {"point|area:sphere:4": 4.0, "point|area:sphere:1.5": 1.5,
		"enemy:1|area:sphere:10|area_from:self": 10.0, "point|area:sphere:6|allies_hit:no": 6.0}
	var faults: Array[String] = []
	for cell: String in good:
		var parsed: Dictionary = ActionTokens.parse_target(cell)
		var area: Dictionary = parsed["area"]
		if not (parsed["errors"] as Array).is_empty() or String(area.get("shape", "")) != "sphere" \
				or not is_equal_approx(float(area.get("diameter", 0.0)), float(good[cell])):
			faults.append("%s -> %s" % [cell, str(parsed)])
		var written: Dictionary = ActionTokens.parse_target(ActionTokenWriter.target_cell(parsed))
		if written["area"] != parsed["area"] or written["allies_hit"] != parsed["allies_hit"] \
				or written["area_from"] != parsed["area_from"]:
			faults.append("%s writes back as %s" % [cell, ActionTokenWriter.target_cell(parsed)])
	TestFixtures.check(res, "sphere area tokens parse and write back the same", faults.is_empty(), "; ".join(faults))
	var bad: Array[String] = ["point|area:hex:4", "point|area:sphere", "point|area:sphere:x", "point|area:sphere:0",
		"point|area_from:self", "point|allies_hit:no", "point|area:sphere:4:2"]
	var accepted: Array[String] = []
	for cell: String in bad:
		if (ActionTokens.parse_target(cell)["errors"] as Array).is_empty():
			accepted.append(cell)
	TestFixtures.check(res, "other shapes, missing or zero diameters and orphan area options are refused",
		accepted.is_empty(), str(accepted))


#A merc at the center cell anchors the sphere; a probe merc at each offset is inside when its largest per-axis gap in Paces is
#within half the diameter.
static func _case_area_members(res: Dictionary) -> void:
	var caster: Monster = TestFixtures.monster("Caster", MERC_LEVEL)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(2, MERC_LEVEL)
	var state: BattleState = BattleState.create(mercs, [caster] as Array[Monster], TestFixtures.exterior_field())
	TestFixtures.place(state, caster, Vector2i(1, 1))
	TestFixtures.place(state, mercs[0], AREA_CENTER)
	var center: Vector3 = TargetSpec.body_point(state, mercs[0])
	var faults: Array[String] = []
	var checked: int = 0
	for diameter: float in DIAMETERS:
		var spec: Dictionary = {"area": {"shape": "sphere", "diameter": diameter}, "allies_hit": false}
		for offset: Vector2i in OFFSETS:
			TestFixtures.place(state, mercs[1], AREA_CENTER + offset)
			var want: bool = maxi(absi(offset.x), absi(offset.y)) <= diameter / 2.0 + 0.001
			var got: bool = TargetSpec.area_members(caster, spec, state, center).has(mercs[1])
			checked += 1
			if got != want:
				faults.append("d%s %s got %s" % [str(diameter), str(offset), str(got)])
	TestFixtures.check(res, "sphere membership over 8 diameters and 8 offsets follows the largest per-axis gap",
		faults.is_empty() and checked == DIAMETERS.size() * OFFSETS.size(), "; ".join(faults))
	var spec_self: Dictionary = {"area": {"shape": "sphere", "diameter": 4.0}, "allies_hit": true}
	var around: Array[Battler] = TargetSpec.area_members(caster, spec_self, state, TargetSpec.body_point(state, caster))
	TestFixtures.check(res, "an ally-hitting sphere on the caster's own cell holds the caster", around.has(caster))
	caster.stats["pain_limit"] = 4
	caster.stats["level"] = 4.0
	caster.current_hp = 9
	TestFixtures.check(res, "a caster over twice its Pain Limit counts once against its own sphere",
		TargetSpec.area_score(caster, [caster, mercs[0], mercs[1]] as Array[Battler], state) == 1)
	caster.current_hp = 6
	TestFixtures.check(res, "a caster within twice its Pain Limit counts twice against its own sphere",
		TargetSpec.area_score(caster, [caster, mercs[0], mercs[1]] as Array[Battler], state) == 0)
	caster.current_hp = 4
	TestFixtures.check(res, "a caster a single hit could down spoils its own sphere",
		TargetSpec.area_score(caster, [caster, mercs[0], mercs[1], mercs[0]] as Array[Battler], state) == 0)
	caster.stats["level"] = 10.0
	caster.current_hp = 12
	TestFixtures.check(res, "a caster's own hit cap includes its level step when it scores its own sphere",
		TargetSpec.area_score(caster, [caster, mercs[0], mercs[1]] as Array[Battler], state) == 0)
	caster.current_hp = 13
	TestFixtures.check(res, "a caster over twice its raised hit cap counts once against its own sphere",
		TargetSpec.area_score(caster, [caster, mercs[0], mercs[1]] as Array[Battler], state) == 1)
	_case_wide_self_sphere(res)


#A sphere from a wide body reaches a creature pressed against the body's edge.
static func _case_wide_self_sphere(res: Dictionary) -> void:
	var maw: Monster = TestFixtures.monster("Maw", MERC_LEVEL)
	maw.stats["size"] = 16
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, MERC_LEVEL)
	var state: BattleState = BattleState.create(mercs, [maw] as Array[Monster], TestFixtures.exterior_field())
	TestFixtures.place(state, maw, AREA_CENTER)
	var edge: int = BattleFootprint.extent(maw.footprint_paces())
	TestFixtures.place(state, mercs[0], AREA_CENTER + Vector2i(edge + 1, 0))
	var spec: Dictionary = {"area": {"shape": "sphere", "diameter": 4.0}, "area_from": "self", "allies_hit": false}
	var hits: Array[Battler] = TargetSpec.area_members(maw, spec, state, TargetSpec.body_point(state, maw))
	TestFixtures.check(res, "a self sphere from a wide body holds a creature against its edge", hits.has(mercs[0]),
		"extent %d" % edge)
	TestFixtures.place(state, mercs[0], AREA_CENTER + Vector2i(edge + 3, 0))
	hits = TargetSpec.area_members(maw, spec, state, TargetSpec.body_point(state, maw))
	TestFixtures.check(res, "a self sphere from a wide body misses a creature past its radius", not hits.has(mercs[0]))
	var ranged_before: bool = not CoverSearch.ranged_enemies([maw]).is_empty()
	var spit := EffectAction.new()
	spit.action_name = "Spit"
	spit.target_spec = {"pick": "enemy", "count": 1, "seen": true, "range": 8, "reach": ""}
	if maw.action_set == null:
		maw.action_set = MercActionSet.new()
	maw.action_set.actions.append(spit)
	TestFixtures.check(res, "a sighted ranged effect row makes its holder a ranged threat",
		not ranged_before and not CoverSearch.ranged_enemies([maw]).is_empty())


static func _draft() -> MonsterDraft:
	var draft: MonsterDraft = MonsterDraft.new()
	draft.monster_name = DRAFT_NAME
	draft.types = [MonsterBuilderData.creature_types()[0]]
	draft.level_min = 2
	draft.level_max = 9
	draft.description = "Gnaws through doors."
	draft.weights = {"CGN": 0, "DEX": 2, "VGR": 2, "WIL": 1}
	draft.size = 8
	draft.movement = {"Walk": true, "Swim": false, "Fly": false, "Climb": true, "Burrow": false}
	var resist: Array[Dictionary] = MonsterBuilderData.resist_options()
	draft.immunities = [String(resist[0]["key"])]
	draft.protections = [String(resist[resist.size() - 1]["key"])]
	draft.actions = ["Monster Attack"]
	return draft


static func _case_builder_round_trip(res: Dictionary) -> void:
	var live_sum: String = FileAccess.get_md5(MonsterSheet.PATH)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SCRATCH.get_base_dir()))
	var header: String = "\t".join(MonsterSheet.COLUMNS) + "\n"
	if not SheetFixtures.store_bytes(SCRATCH, header.to_utf8_buffer()):
		TestFixtures.check(res, "builder round trip scratch sheet", false, SCRATCH)
		return
	MonsterBuilderData.monsters_path = SCRATCH
	var draft: MonsterDraft = _draft()
	var wrote: String = MonsterRowWriter.save(MonsterBuilderData.monsters_path, draft.cells(), "")
	MonsterSheet.reset()
	var loaded: bool = MonsterSheet.load_sheet(SCRATCH, false)
	var def: MonsterDef = MonsterSheet.def_named(DRAFT_NAME)
	TestFixtures.check(res, "a builder row writes and loads back as a sheet kind", wrote == "" and loaded and def != null,
		"%s %s" % [wrote, str(MonsterSheet.errors())])
	if def != null:
		var faults: Array[String] = []
		for pair: Vector2i in [Vector2i(1, 2), Vector2i(5, 5), Vector2i(20, 9)]:
			seed(pair.x)
			var mon: Monster = MonsterGenerator.generate(def, pair.x)
			var core: int = 0
			for key: String in MonsterDef.WEIGHT_KEYS:
				core += int(mon.stats.get(key, 0))
			if int(mon.stats.get("level", 0)) != pair.y:
				faults.append("asked %d got level %s" % [pair.x, str(mon.stats.get("level"))])
			if core != MonsterStats.points_for(pair.y):
				faults.append("level %d core %d" % [pair.y, core])
			if int(mon.stats.get("cognition", -1)) != floori(MonsterStats.points_for(pair.y) / 10.0):
				faults.append("level %d cognition %s" % [pair.y, str(mon.stats.get("cognition"))])
		TestFixtures.check(res, "the loaded kind generates clamped levels whose core stats spend the level's points",
			faults.is_empty(), "; ".join(faults))
		var mon: Monster = MonsterGenerator.generate(def, 5)
		var names: Array[String] = []
		for a: ActionData in mon.action_set.actions:
			names.append(a.action_name)
		var immune: bool = mon.passive_effects.any(func(t: Variant) -> bool: return String(t).begins_with("immune:"))
		var protected: bool = mon.passive_effects.any(func(t: Variant) -> bool: return String(t).begins_with("protected:"))
		TestFixtures.check(res, "the generated monster keeps size, footprint, climb, defenses and its action",
			int(mon.stats.get("size", 0)) == 8 and mon.footprint_paces() == 2 and int(mon.stats.get("climb", 0)) == 1
			and immune and protected and names.has("Monster Attack") and mon.kind == DRAFT_NAME,
			"size=%s climb=%s effects=%s actions=%s" % [mon.stats.get("size"), mon.stats.get("climb"),
			str(mon.passive_effects), str(names)])
	MonsterSheet.reset()
	MonsterBuilderData.reset_paths()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))
	TestFixtures.check(res, "the round trip leaves Monsters.tsv untouched", FileAccess.get_md5(MonsterSheet.PATH) == live_sum)


static func _monster_row_keys() -> Array[String]:
	var out: Array[String] = []
	for parsed: Dictionary in ActionSheet.rows():
		if (parsed["sets"] as Array).has(MONSTER_SET):
			out.append(String(parsed["key"]))
	return out


#One round with a lone monster holding only the given set against two mercs. Setups: adjacent, far, shocked
#(adjacent and Shocked), grappled and deposed (adjacent, held or knocked down by the first merc), cover (a bowman with a wall between him and a cell beside the monster) and bowman (a hurt
#monster with a drawn bow four cells from the mercs). Cover and bowman add a second monster, so the first is not
#a lone desperate fighter, and Shock every other battler so the field holds still.
#Returns the row gate read at the monster's turn start, its turn text, escalation and distance to the nearest merc.
static func _one_round(action_set: MercActionSet, setup: String) -> Dictionary:
	var mon: Monster = TestFixtures.monster("Rowling", MERC_LEVEL)
	mon.action_set = action_set
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(2, MERC_LEVEL)
	var field: BattlefieldArea = TestFixtures.exterior_field()
	var still: bool = setup == "cover" or setup == "bowman"
	var side: Array[Monster] = [mon]
	if still:
		side.append(TestFixtures.monster("Rowmate", MERC_LEVEL))
		side[1].action_set = action_set
	var state: BattleState = BattleState.create(mercs, side, field)
	state.hunt_opening = false
	if still:
		TestFixtures.place(state, side[1], Vector2i(22, 22))
		side[1].active_states[ConstStates.SHOCKED] = 9
	TestFixtures.place(state, mercs[0], Vector2i(10, 10))
	TestFixtures.place(state, mercs[1], Vector2i(11, 10))
	match setup:
		"far":
			TestFixtures.place(state, mon, Vector2i(10, 20))
		"cover":
			TestFixtures.place(state, mercs[0], Vector2i(10, 4))
			TestFixtures.place(state, mercs[1], Vector2i(2, 2))
			TestFixtures.place(state, mon, Vector2i(11, 16))
			for x: int in [8, 9, 10]:
				TestFixtures.attach(field, {"cell_type": "wall", "size": 4, "height": 4.0, "pos": Vector3i(x, 15, 0),
					"floor": 0})
			mercs[0].equipped_weapon = _bow()
		_:
			TestFixtures.place(state, mon, Vector2i(10, 11))
	if setup == "shocked":
		mon.active_states[ConstStates.SHOCKED] = 9
	elif setup == "grappled":
		StateCascade.apply_state(mon, ConstStates.GRAPPLED, mercs[0], "", "test")
	elif setup == "deposed":
		StateCascade.apply_state(mon, ConstStates.DEPOSED, mercs[0], "", "test")
	elif setup == "bowman":
		TestFixtures.place(state, mon, Vector2i(10, 14))
		mon.equipped_weapon = _bow()
		mon.ammo_loaded = 5
	if still:
		mon.current_hp = 1
	#Shocked mercs hold their cells, so an adjacent monster is still adjacent when its turn comes.
	if still or setup in ["adjacent", "grappled", "deposed"]:
		for m: MercenaryData in mercs:
			m.active_states[ConstStates.SHOCKED] = 9
	var lines: Array[String] = []
	var line_fn: Callable = func(l: String) -> void: lines.append(l)
	AutoBattle.setup(state, line_fn, "Hunt")
	mon.weapon_drawn = true
	var gate: String = _gate_read(action_set, mon, state)
	var before: int = _nearest(mon, state)
	var more: bool = await AutoBattle.step_round(state, line_fn)
	if more:
		AutoBattle.finalize(state, line_fn)
	var esc: Dictionary = state.escalation.get(mon, {})
	return {"text": "\n".join(lines), "round": state.round_number, "acted": not esc.is_empty(), "gate": gate,
		"escalation": esc, "before": before, "after": _nearest(mon, state)}


#Each action's decision at the monster's turn start: "passed" or "failed", then each facet score.
static func _gate_read(action_set: MercActionSet, mon: Monster, state: BattleState) -> String:
	state.start_of_turn(mon)
	var enemies: Array[Battler] = state.get_enemies(mon)
	var ctx: Dictionary = {"enemies": enemies, "allies": state.get_allies(mon), "valid_targets": enemies,
		"state": state, "current_target": null, "movement_blocked": false,
		"attack_base_ap": AutoBattle.ATTACK_BASE_AP, "move_base_ap": AutoBattle.MOVE_BASE_AP}
	var parts: Array[String] = []
	for a: ActionData in action_set.actions:
		var verbose: Dictionary = a.decision.evaluate_verbose(mon, ctx)
		var ok: bool = bool(verbose["passed"]) and float(verbose["score"]) >= a.decision.threshold
		parts.append("%s %.2f/%.2f" % ["passed" if ok else "failed", float(verbose["score"]), a.decision.threshold])
		for fd: Dictionary in verbose["facets"]:
			parts.append("%s=%.2f" % [fd["name"], fd["score"]])
	return " ".join(parts)


static func _nearest(mon: Monster, state: BattleState) -> int:
	return int(MovementDecider.nearest_enemy(mon, state.get_enemies(mon), state)["dist"])


static func _bow() -> WeaponData:
	var bow: WeaponData = TestFixtures.weapon("Recurve Bow")
	bow.is_ranged = true
	bow.ranged_intended_range = 10
	bow.ranged_extended_range = 20
	return bow


static func _case_monster_rows(res: Dictionary) -> void:
	var keys: Array[String] = _monster_row_keys()
	TestFixtures.check(res, "Actions.tsv has monster rows", not keys.is_empty(), str(keys))
	for key: String in keys:
		var action: ActionData = ActionSheet.action(key)
		TestFixtures.check(res, "monster row %s builds" % key, action != null)
		TestFixtures.check(res, "monster row %s states its one-turn outcome" % key, ROW_TURNS.has(key))
		if action == null or not ROW_TURNS.has(key):
			continue
		var only: Array[String] = [key]
		var turn: Array = ROW_TURNS[key]
		var setup: String = String(turn[0])
		var used: String = String(turn[1])
		var travel: int = int(turn[3])
		seed(11)
		var run: Dictionary = await _one_round(ActionSheet.set_for([] as Array[String], only), setup)
		var esc: Dictionary = run["escalation"]
		var why: String = "round=%d esc=%s nearest %d->%d gate: %s" % [int(run["round"]), str(esc),
			int(run["before"]), int(run["after"]), String(run["gate"])]
		if bool(turn[2]):
			TestFixtures.check(res, "monster row %s passes its own decision on the %s field" % [key, setup],
				String(run["gate"]).begins_with("passed"), why)
		if used == "":
			TestFixtures.check(res, "monster row %s ends the turn having spent no AP" % key,
				int(run["round"]) == 1 and not bool(run["acted"]), why)
		else:
			TestFixtures.check(res, "monster row %s records %s in one battle turn" % [key, used],
				int(run["round"]) == 1 and esc.has(used), why)
		if travel != 0:
			var moved: int = int(run["after"]) - int(run["before"])
			TestFixtures.check(res, "monster row %s moves %s the mercs" % [key, "away from" if travel > 0 else "toward"],
				moved * travel > 0, why)


static func _case_monster_set_turn(res: Dictionary) -> void:
	seed(13)
	var run: Dictionary = await _one_round(ActionSheet.build_set(MONSTER_SET), "adjacent")
	TestFixtures.check(res, "a monster with the whole monster set acts in its first turn", int(run["round"]) == 1
		and bool(run["acted"]), str(run["escalation"]))
	seed(13)
	var far: Dictionary = await _one_round(ActionSheet.build_set(MONSTER_SET), "far")
	TestFixtures.check(res, "a distant monster with the monster set closes in its first turn", bool(far["acted"])
		and (far["escalation"] as Dictionary).has("Move"), str(far["escalation"]))

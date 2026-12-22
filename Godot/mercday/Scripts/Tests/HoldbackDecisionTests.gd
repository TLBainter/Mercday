class_name HoldbackDecisionTests
#Run: godot --headless --path . -- --holdback-tests
#The hold watch, screen and hold back rows against an enemy the party saw closing that now hides behind a wall.

const HOLD_ROWS: Array[String] = ["hold_watch", "screen", "hold_back"]
const CLOSE_ROWS: Array[String] = ["Move Close", "Reposition To Ally"]
const WALL_X: int = 12
const WALL_TO_Y: int = 17
const WALL_H: float = 20.0
const FOE_FIRST := Vector2i(22, 4)
const FOE_KNOWN := Vector2i(18, 4)
const FOE_HIDDEN := Vector2i(20, 6)
const SHOOTER_CELL := Vector2i(3, 8)
const FRONT_CELL := Vector2i(5, 9)
const BOXED_CELL := Vector2i(4, 12)
const ANCHOR_CELL := Vector2i(9, 16)
const BOX: Array[Vector2i] = [Vector2i(5, 11), Vector2i(5, 12), Vector2i(5, 13), Vector2i(4, 13), Vector2i(3, 13)]
const WATCH_STEPS: int = 6
const OPEN_SLOTS: int = 50


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var saved: bool = EncounterLogger.suppressed
	EncounterLogger.suppressed = true
	ActionSheet.load_sheet(ActionSheet.PATH, false)
	seed(31)
	_case_hold_watch_holds_in_place(res)
	_case_hold_watch_moves_to_cell(res)
	_case_screen_durable_melee(res)
	_case_fragile_melee_holds_back(res)
	_case_melee_closes_when_no_shooters(res)
	_case_urgency_releases_hold(res)
	_case_open_field_unchanged(res)
	_case_seen_enemy_attacks_same_slot(res)
	_case_stalled_hold_ends_turn(res)
	_case_hold_that_moves_continues(res)
	_case_stale_sighting_ends_hold(res)
	EncounterLogger.suppressed = saved
	return TestFixtures.summarize(res, "HOLDBACK DECISION")


static func _melee_weapon() -> WeaponData:
	var w := TestFixtures.weapon("Dagger")
	w.melee_range = 1
	w.damage_formula_1 = "2d6"
	w.damage_types_1 = ["Impale"] as Array[String]
	return w


static func _gun() -> WeaponData:
	var w := TestFixtures.weapon("Pistol")
	w.is_ranged = true
	w.misfire = 0
	w.ranged_intended_range = 12
	w.ranged_extended_range = 24
	w.damage_formula_1 = "2d6"
	w.damage_types_1 = ["Impale"] as Array[String]
	return w


#A melee merc; armour dice and the Defend reduction set how much of the stalker's swing it turns aside.
static func _melee_merc(merc_name: String, hp: int, armour: int, reduction: int) -> MercenaryData:
	var m := TestFixtures.fixed_merc(merc_name, {"maximum_hit_points": hp, "action_points": 6,
		"melee_accuracy": 70.0, "ranged_accuracy": 0.0, "defend": 50.0 if armour + reduction > 0 else 0.0,
		"defend_reduction": reduction, "dodge": 0.0,
		"dodge_reduction": 0})
	m.equipped_weapon = _melee_weapon()
	m.weapon_drawn = true
	if armour > 0:
		m.equipped_armor = TestFixtures.armor({"armor_name": "Plate (test)", "armor_bonus": armour})
	return m


#A gunner; armour dice turn aside part of the stalker's swing when armour is above zero.
static func _shooter(merc_name: String, hp: int, armour: int = 0) -> MercenaryData:
	var m := TestFixtures.fixed_merc(merc_name, {"maximum_hit_points": hp, "action_points": 6,
		"melee_accuracy": 10.0, "ranged_accuracy": 70.0, "defend": 50.0 if armour > 0 else 0.0, "defend_reduction": 0,
		"dodge": 0.0, "dodge_reduction": 0})
	if armour > 0:
		m.equipped_armor = TestFixtures.armor({"armor_name": "Mail (test)", "armor_bonus": armour})
	m.equipped_weapon = _gun()
	m.weapon_drawn = true
	m.ammo_loaded = 4
	return m


static func _stalker() -> MercenaryData:
	var foe := TestFixtures.fixed_merc("Stalker", {"maximum_hit_points": 20, "action_points": 6,
		"melee_accuracy": 70.0, "defend": 0.0, "defend_reduction": 0, "dodge": 0.0, "dodge_reduction": 0})
	foe.equipped_weapon = _melee_weapon()
	foe.weapon_drawn = true
	return foe


#A wall splits the field with a gap at the south end. The party saw the stalker step from FOE_FIRST to FOE_KNOWN,
#then it slipped behind the wall; the first threat read marks the hold and the round moves on by wait.
static func _scene(party: Array[MercenaryData], cells: Array[Vector2i], wait: int = 0,
		blocks: Array[Vector2i] = []) -> Dictionary:
	var f := TestFixtures.exterior_field()
	for y: int in range(0, WALL_TO_Y + 1):
		TestFixtures.put(f, Vector3i(WALL_X, y, 0), {"cell_type": "wall", "height": WALL_H})
	for c: Vector2i in blocks:
		TestFixtures.put(f, Vector3i(c.x, c.y, 0), {"cell_type": "wall", "height": WALL_H})
	f.los_version += 1
	f.bump_path_version()
	var foe := _stalker()
	var team_b: Array[MercenaryData] = [foe]
	var state := BattleState.create(party, team_b, f)
	for i: int in range(party.size()):
		TestFixtures.place(state, party[i], cells[i])
	state.round_number = 0
	TestFixtures.place(state, foe, FOE_FIRST)
	UnseenThreat.record_sighting(foe, state)
	state.round_number = 1
	TestFixtures.place(state, foe, FOE_KNOWN)
	UnseenThreat.record_sighting(foe, state)
	TestFixtures.place(state, foe, FOE_HIDDEN)
	UnseenThreat.threats(party[0], state)
	state.round_number = 1 + wait
	return {"state": state, "foe": foe}


static func _decide(actor: Battler, scene: Dictionary, allies: Array, valid: Array[Battler] = []) -> Dictionary:
	var state: BattleState = scene["state"]
	var enemies: Array[Battler] = [scene["foe"] as Battler]
	var friends: Array[Battler] = []
	friends.assign(allies)
	state.start_of_turn(actor)
	return ActionDispatcher.choose_from_action_set(actor, enemies, valid, friends, null, state, false)


static func _is_hold_row(decision: Dictionary) -> bool:
	return HOLD_ROWS.has(str(decision.get("action_name", "")))


static func _cell(state: BattleState, kind: String, merc: Battler) -> Vector3i:
	match kind:
		"watch":
			return HoldbackScore.best_watch(merc, state)["cell"] as Vector3i
		"screen":
			return HoldbackScore.best_screen(merc, state)["cell"] as Vector3i
	return HoldbackScore.best_holdback(merc, state)["cell"] as Vector3i


#The stalker's damage profile against the merc, for failure details.
static func _profile(merc: Battler, scene: Dictionary) -> String:
	var state: BattleState = scene["state"]
	var foe: Battler = scene["foe"]
	var found: Array[Dictionary] = UnseenThreat.threats(merc, state)
	var urgency: float = HoldbackScore.urgency_for(found[0], state) if not found.is_empty() else -1.0
	return "threats=%d dpr=%.2f durability=%.2f avoidance=%.2f urgency=%.2f" % [found.size(),
		HoldbackScore.dpr(foe, merc, state), HoldbackScore.durability(foe, merc, state),
		HoldbackScore.avoidance(foe, merc, state), urgency]


#The shooter's cell after following best_watch until it names the cell the shooter already stands on.
static func _settled_watch_cell() -> Vector2i:
	var at: Vector2i = SHOOTER_CELL
	for i: int in range(WATCH_STEPS):
		var gun := _shooter("Gun", 6)
		var party: Array[MercenaryData] = [gun]
		var cells: Array[Vector2i] = [at]
		var scene := _scene(party, cells)
		var best: Vector3i = _cell(scene["state"], "watch", gun)
		if best == HoldbackScore.NO_CELL or Vector2i(best.x, best.y) == at:
			return at
		at = Vector2i(best.x, best.y)
	return at


static func _case_hold_watch_holds_in_place(res: Dictionary) -> void:
	var at := _settled_watch_cell()
	var gun := _shooter("Gun", 6)
	var party: Array[MercenaryData] = [gun]
	var cells: Array[Vector2i] = [at]
	var scene := _scene(party, cells)
	var state: BattleState = scene["state"]
	var decision := _decide(gun, scene, [gun])
	var gain: float = SightGainFacet.new().evaluate(gun, {"state": state})
	TestFixtures.check(res, "hold_watch_pass", decision["type"] == "pass" and decision["action_name"] == "hold_watch",
		"a shooter already on the best watch cell %s passes through the hold_watch row: %s gain=%.2f %s" \
		% [str(at), str(decision), gain, _profile(gun, scene)])
	var base: int = state.spendable_ap(gun)
	state.end_of_turn(gun)
	state.start_of_turn(gun)
	TestFixtures.check(res, "hold_watch_banks_ap", state.spendable_ap(gun) == base + gun.max_ap(),
		"a held turn adds its unspent AP to the next turn: %d vs %d" % [state.spendable_ap(gun), base + gun.max_ap()])


static func _case_hold_watch_moves_to_cell(res: Dictionary) -> void:
	var gun := _shooter("Gun", 6)
	var anchor := _melee_merc("Anchor", 12, 6, 3)
	var party: Array[MercenaryData] = [gun, anchor]
	var cells: Array[Vector2i] = [BOXED_CELL, ANCHOR_CELL]
	var scene := _scene(party, cells, 0, BOX)
	var state: BattleState = scene["state"]
	var decision := _decide(gun, scene, party)
	var gain: float = SightGainFacet.new().evaluate(gun, {"state": state})
	var watch: Vector3i = _cell(state, "watch", gun)
	var attack_ap: int = state.get_cost(gun, "Attack", AutoBattle.ATTACK_BASE_AP)
	TestFixtures.check(res, "hold_watch_move_type", decision["type"] == "move" and decision["action_name"] == "Move Close",
		"a better reachable watch cell %s yields a Move Close decision: %s gain=%.2f" % [str(watch), str(decision), gain])
	TestFixtures.check(res, "hold_watch_move_goal", decision.get("goal_cell") == watch and watch != state.pos3(gun)
		and bool(decision.get("watch", false)), "the move carries the watch cell as goal_cell and the watch flag")
	TestFixtures.check(res, "hold_watch_move_reserve", int(decision.get("reserve_ap", -1)) == attack_ap,
		"the move reserves the Attack cost: %s vs %d" % [str(decision.get("reserve_ap")), attack_ap])


#True when the cell touches a path cell nearer the known cell than the path cell nearest the shooter.
static func _ahead_of(cell: Vector3i, shooter_cell: Vector3i, route: Array) -> bool:
	var near_i: int = -1
	var near_d: int = 1 << 30
	for i: int in range(route.size()):
		var d: int = _flat(shooter_cell, route[i] as Vector3i)
		if d < near_d:
			near_d = d
			near_i = i
	for i: int in range(maxi(0, near_i)):
		if _flat(cell, route[i] as Vector3i) <= 1:
			return true
	return false


static func _flat(a: Vector3i, b: Vector3i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


static func _case_screen_durable_melee(res: Dictionary) -> void:
	var front := _melee_merc("Front", 12, 6, 3)
	var back := _shooter("Back", 5)
	var party: Array[MercenaryData] = [front, back]
	var cells: Array[Vector2i] = [FRONT_CELL, SHOOTER_CELL]
	var scene := _scene(party, cells)
	var state: BattleState = scene["state"]
	var decision := _decide(front, scene, party)
	var screen: Vector3i = _cell(state, "screen", front)
	TestFixtures.check(res, "screen_durable_melee_row", decision["type"] == "move" and decision.get("goal_cell") == screen
		and screen != state.pos3(front), "a durable melee merc with an exposed shooter walks to the screen cell %s: %s %s %s" \
		% [str(screen), str(decision), _profile(front, scene), _profile(back, scene)])
	TestFixtures.check(res, "screen_durable_melee_watch", bool(decision.get("watch", false)),
		"the screen move is flagged as a watch move")
	var found: Array[Dictionary] = UnseenThreat.threats(front, state)
	var route: Array = found[0]["path"] if not found.is_empty() else []
	TestFixtures.check(res, "screen_ahead_of_shooter", _ahead_of(screen, state.pos3(back), route),
		"the screen cell %s lies beside the path ahead of the shooter at %s" % [str(screen), str(state.pos3(back))])


static func _case_fragile_melee_holds_back(res: Dictionary) -> void:
	var front := _melee_merc("Front", 1, 0, 0)
	var back := _shooter("Back", 5, 4)
	var party: Array[MercenaryData] = [front, back]
	var cells: Array[Vector2i] = [FRONT_CELL, SHOOTER_CELL]
	var scene := _scene(party, cells)
	var state: BattleState = scene["state"]
	var decision := _decide(front, scene, party)
	var screen: Vector3i = _cell(state, "screen", front)
	var hold: Vector3i = _cell(state, "holdback", front)
	TestFixtures.check(res, "fragile_melee_not_screen", decision.get("goal_cell") != screen or screen == hold,
		"a one HP melee merc does not take the screen cell %s: %s %s %s" % [str(screen), str(decision),
		_profile(front, scene), _profile(back, scene)])
	TestFixtures.check(res, "fragile_melee_hold_back", (decision["type"] == "move" and decision.get("goal_cell") == hold)
		or (decision["type"] == "pass" and decision["action_name"] == "hold_back"),
		"a one HP melee merc takes the hold back cell %s: %s" % [str(hold), str(decision)])


static func _case_melee_closes_when_no_shooters(res: Dictionary) -> void:
	var front := _melee_merc("Front", 12, 6, 3)
	var party: Array[MercenaryData] = [front]
	var cells: Array[Vector2i] = [FRONT_CELL]
	var scene := _scene(party, cells)
	var decision := _decide(front, scene, party)
	TestFixtures.check(res, "no_shooters_no_hold_row", not _is_hold_row(decision) and not bool(decision.get("watch", false)),
		"without ranged allies neither screen nor hold back passes: %s %s" % [str(decision), _profile(front, scene)])
	TestFixtures.check(res, "no_shooters_closes", decision["type"] == "move"
		and CLOSE_ROWS.has(str(decision["action_name"])),
		"a durable melee merc with no shooters closes with a plain move: %s" % str(decision))


static func _case_urgency_releases_hold(res: Dictionary) -> void:
	var early_merc := _melee_merc("Middle", 5, 2, 1)
	var party: Array[MercenaryData] = [early_merc]
	var cells: Array[Vector2i] = [FRONT_CELL]
	var scene := _scene(party, cells, 0)
	var early := _decide(early_merc, scene, party)
	TestFixtures.check(res, "urgency_early_holds", _is_hold_row(early) or bool(early.get("watch", false)),
		"a middling merc holds while the enemy is not overdue: %s %s" % [str(early), _profile(early_merc, scene)])
	var late_merc := _melee_merc("Middle", 5, 2, 1)
	var late_party: Array[MercenaryData] = [late_merc]
	var late := _scene(late_party, cells, 6)
	var released := _decide(late_merc, late, late_party)
	TestFixtures.check(res, "urgency_releases", not _is_hold_row(released) and not bool(released.get("watch", false))
		and released["type"] == "move" and CLOSE_ROWS.has(str(released["action_name"])),
		"after six rounds of waiting the hold rows fail and the merc closes: %s %s" \
		% [str(released), _profile(late_merc, late)])


#A free standable ground cell drawn from rng with x between the bounds; (-1, -1) when none turns up.
static func _free_cell(f: BattlefieldArea, state: BattleState, rng: RandomNumberGenerator, x_from: int,
		x_to: int) -> Vector2i:
	for i: int in range(200):
		var c := Vector2i(rng.randi_range(x_from, x_to), rng.randi_range(1, f.length - 2))
		if PathHelper.is_standable(Vector3i(c.x, c.y, 0), f, 1) and not state.is_position_occupied(c, null, 0):
			return c
	return Vector2i(-1, -1)


static func _case_open_field_unchanged(res: Dictionary) -> void:
	var rng := TestFixtures.rng(4417)
	seed(4417)
	var f: BattlefieldArea = MonsterBalanceRunner.field_for("forest", 3)
	var base: MercActionSet = ActionSheet.default_set()
	var plain := MercActionSet.new()
	for a: ActionData in base.actions:
		if not HOLD_ROWS.has(a.action_name):
			plain.actions.append(a)
	TestFixtures.check(res, "open_field_rows_exist", base.actions.size() == plain.actions.size() + 3,
		"the default set carries exactly the three hold rows")
	var diffs: Array[String] = []
	var held := 0
	var slots := 0
	for i: int in range(OPEN_SLOTS * 4):
		if slots >= OPEN_SLOTS:
			break
		var actor: MercenaryData = _melee_merc("Actor", 10, 0, 0) if rng.randf() < 0.5 else _shooter("Actor", 10)
		var foe := _stalker()
		var team_a: Array[MercenaryData] = [actor]
		var team_b: Array[MercenaryData] = [foe]
		var state := BattleState.create(team_a, team_b, f)
		var a_cell := _free_cell(f, state, rng, 1, f.width / 3)
		TestFixtures.place(state, actor, a_cell)
		var far := _free_cell(f, state, rng, f.width * 2 / 3, f.width - 2)
		var near := _free_cell(f, state, rng, f.width / 3, f.width * 2 / 3)
		if a_cell.x < 0 or far.x < 0 or near.x < 0:
			continue
		TestFixtures.place(state, foe, near)
		if not bool(LineOfSight.check(state, actor, foe).get("visible", false)):
			continue
		slots += 1
		state.round_number = 0
		TestFixtures.place(state, foe, far)
		UnseenThreat.record_sighting(foe, state)
		state.round_number = 1
		TestFixtures.place(state, foe, near)
		UnseenThreat.record_sighting(foe, state)
		var scene: Dictionary = {"state": state, "foe": foe}
		var valid: Array[Battler] = []
		if rng.randf() < 0.5:
			valid.append(foe)
		actor.action_set = base
		var with_rows := _decide(actor, scene, [actor], valid)
		actor.action_set = plain
		var without_rows := _decide(actor, scene, [actor], valid)
		if _is_hold_row(with_rows) or bool(with_rows.get("watch", false)):
			held += 1
		if str(with_rows) != str(without_rows):
			diffs.append("%s vs %s" % [str(with_rows), str(without_rows)])
	TestFixtures.check(res, "open_field_slots", slots == OPEN_SLOTS,
		"%d of %d slots found a visible enemy on the forest field" % [slots, OPEN_SLOTS])
	TestFixtures.check(res, "open_field_no_hold_row", held == 0,
		"with the enemy in sight no hold row passes: %d slots held" % held)
	TestFixtures.check(res, "open_field_unchanged", diffs.is_empty(),
		"the decision matches the row set without the hold rows: %s" % TestFixtures.detail(diffs, slots, "slots"))


#The boxed shooter's hold move toward its watch cell, with the scene it was chosen in.
static func _boxed_hold() -> Dictionary:
	var gun := _shooter("Gun", 6)
	var anchor := _melee_merc("Anchor", 12, 6, 3)
	var party: Array[MercenaryData] = [gun, anchor]
	var cells: Array[Vector2i] = [BOXED_CELL, ANCHOR_CELL]
	var scene := _scene(party, cells, 0, BOX)
	scene["gun"] = gun
	scene["decision"] = _decide(gun, scene, party)
	return scene


static func _case_stalled_hold_ends_turn(res: Dictionary) -> void:
	var scene := _boxed_hold()
	var state: BattleState = scene["state"]
	var gun: Battler = scene["gun"]
	var decision: Dictionary = scene["decision"]
	var mark := AutoBattle.slot_mark(gun, state)
	TestFixtures.check(res, "stalled_hold_ends_turn", bool(decision.get("watch", false))
		and AutoBattle.hold_stalled(gun, decision, state, mark),
		"a hold walk that spent no AP and kept the cell ends the turn after its slot: %s" % str(decision))
	var plain: Dictionary = decision.duplicate()
	plain.erase("watch")
	TestFixtures.check(res, "stalled_plain_move_unchanged", not AutoBattle.hold_stalled(gun, plain, state, mark),
		"a move that is no hold row keeps the slot loop as it was")
	state.spend_ap(gun, 1)
	TestFixtures.check(res, "hold_spending_ap_continues", not AutoBattle.hold_stalled(gun, decision, state, mark),
		"a hold that spent AP keeps the turn going")


static func _case_hold_that_moves_continues(res: Dictionary) -> void:
	var scene := _boxed_hold()
	var state: BattleState = scene["state"]
	var gun: Battler = scene["gun"]
	var decision: Dictionary = scene["decision"]
	var mark := AutoBattle.slot_mark(gun, state)
	TestFixtures.place(state, gun, BOXED_CELL + Vector2i(-1, 0))
	TestFixtures.check(res, "hold_that_moves_continues", bool(decision.get("watch", false))
		and state.pos3(gun) != mark["cell"] and not AutoBattle.hold_stalled(gun, decision, state, mark),
		"a hold walk that leaves its cell keeps the turn going: %s to %s" % [str(mark["cell"]), str(state.pos3(gun))])


#A shooter that holds for a hidden enemy stops holding once the sighting is stale past the predicted arrival.
static func _case_stale_sighting_ends_hold(res: Dictionary) -> void:
	var at := _settled_watch_cell()
	var gun := _shooter("Gun", 6)
	var party: Array[MercenaryData] = [gun]
	var cells: Array[Vector2i] = [at]
	var scene := _scene(party, cells)
	var state: BattleState = scene["state"]
	var foe: Battler = scene["foe"]
	var before := _decide(gun, scene, [gun])
	TestFixtures.check(res, "stale_before_holds", _is_hold_row(before) or bool(before.get("watch", false)),
		"the shooter holds while the sighting is fresh: %s" % str(before))
	var eta: float = float((state.threat_paths.get(foe, {}) as Dictionary).get("eta", 0.0))
	state.round_number = 2 + ceili(eta) + FleeSystem.STALL_LIMIT
	var after := _decide(gun, scene, [gun])
	TestFixtures.check(res, "stale_sighting_ends_hold", UnseenThreat.threats(gun, state).is_empty()
		and not _is_hold_row(after) and not bool(after.get("watch", false)),
		"with no fresh sighting past the predicted arrival and the stall limit the hold ends: eta %.2f %s" \
		% [eta, str(after)])


static func _case_seen_enemy_attacks_same_slot(res: Dictionary) -> void:
	var at := _settled_watch_cell()
	var gun := _shooter("Gun", 6)
	var party: Array[MercenaryData] = [gun]
	var cells: Array[Vector2i] = [at]
	var scene := _scene(party, cells)
	var state: BattleState = scene["state"]
	var foe: Battler = scene["foe"]
	var before := _decide(gun, scene, [gun])
	TestFixtures.check(res, "seen_before_holds", before["action_name"] == "hold_watch",
		"the shooter holds while the enemy is unseen: %s" % str(before))
	TestFixtures.place(state, foe, Vector2i(mini(at.x + 6, WALL_X - 1), at.y))
	UnseenThreat.note_sightings(gun, state.get_enemies(gun), state)
	var valid: Array[Battler] = [foe]
	var after := _decide(gun, scene, [gun], valid)
	TestFixtures.check(res, "seen_enemy_attacks", after["type"] == "attack" and after["action_name"] == "Attack"
		and not _is_hold_row(after), "once the enemy is in sight the same slot attacks instead of holding: %s" % str(after))

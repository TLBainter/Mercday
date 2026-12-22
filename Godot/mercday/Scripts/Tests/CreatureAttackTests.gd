class_name CreatureAttackTests

#Covers creature attack rows. Run: godot --headless --path . -- --creature-attack-tests


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	TestFixtures.check(res, "flag is registered with its file",
		HarnessEntry.suite_registered("--creature-attack-tests", "res://Scripts/Tests/CreatureAttackTests.gd"), "--creature-attack-tests")
	_case_natural_keys(res)
	_case_held_weapon_ignored(res)
	_case_rolls(res)
	_case_stat_and_kind(res)
	_case_no_los(res)
	_case_effect_arm(res)
	_case_bonus_paths(res)
	_case_riders(res)
	_case_multi(res)
	_case_dive(res)
	_case_packets(res)
	_case_trade_halving(res)
	_case_small_trade_rider(res)
	_case_rooted_shove(res)
	_case_step_block(res)
	_case_pass_through(res)
	_case_loop_multi(res)
	_case_is_creature(res)
	_case_forced_close(res)
	_case_venom(res)
	_case_lash(res)
	_case_spit(res)
	_case_entangle(res)
	_case_curses(res)
	_case_kick(res)
	_case_hide(res)
	_case_shared_attack_cost(res)
	_case_shared_attack_pay(res)
	await _case_loop_close(res)
	CheckSystem.forced_rolls.clear()
	return TestFixtures.summarize(res, "CREATURE_ATTACK")


static func _creature(creature_name: String) -> Monster:
	var m: Monster = TestFixtures.monster(creature_name, 5)
	m.stats["dexterity"] = 2
	m.stats["vigor"] = 3
	return m


#A flat field with the creature at (2, 5) and one merc at (3, 5).
static func _field(creature: Monster, merc: MercenaryData) -> BattleState:
	var team_b: Array[Monster] = [creature]
	var state: BattleState = BattleState.create([merc] as Array[MercenaryData], team_b, null)
	state.battlefield = TestFixtures.exterior_field()
	TestFixtures.place(state, creature, Vector2i(2, 5))
	TestFixtures.place(state, merc, Vector2i(3, 5))
	return state


static func _natural_row(kind: String) -> EffectAction:
	var row := EffectAction.new()
	row.action_name = "Natural Probe"
	row.roll_spec = {"mode": "natural", "kind": kind}
	return row


static func _force(value: int) -> void:
	CheckSystem.forced_rolls.clear()
	TestFixtures.force_rolls(value, 200)


#Level dice are off in the weapon dice cases so only the weapon's own dice count.
static func _case_natural_keys(res: Dictionary) -> void:
	var dice_on: bool = MonsterDice.enabled
	MonsterDice.enabled = false
	var wolf: Monster = _creature("Wolf")
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(wolf, merc)
	_force(100)
	var r: Dictionary = AttackSystem.natural_attack(wolf, 0, merc, state, "melee")
	var missing: Array[String] = []
	for key: String in ["core_successes", "threshold", "weapon_die_successes", "flat_bonus", "critical", "no_los",
			"damage_type"]:
		if not r.has(key):
			missing.append(key)
	TestFixtures.check(res, "a natural attack returns every result key", missing.is_empty(), str(missing))
	TestFixtures.check(res, "a natural attack deals the Fight weapon's Strike", String(r["damage_type"]) == "Strike",
		str(r["damage_type"]))
	TestFixtures.check(res, "the Fight weapon adds no weapon dice and no flat bonus",
		int(r["weapon_die_successes"]) == 0 and int(r["flat_bonus"]) == 0, str(r))
	MonsterDice.enabled = dice_on


static func _case_held_weapon_ignored(res: Dictionary) -> void:
	var dice_on: bool = MonsterDice.enabled
	MonsterDice.enabled = false
	var archer: Monster = _creature("Archer")
	var bow := WeaponData.new()
	bow.item_name = "Test Bow"
	bow.is_ranged = true
	bow.misfire = 99
	bow.fragility = 3
	bow.current_fragility = 1
	bow.damage_types_1.assign(["Impale"])
	bow.damage_formula_1 = "3d6"
	archer.equipped_weapon = bow
	archer.ammo_loaded = 2
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(archer, merc)
	for kind: String in ["melee", "ranged"]:
		_force(100)
		var r: Dictionary = AttackSystem.natural_attack(archer, 0, merc, state, kind)
		TestFixtures.check(res, "a %s natural attack ignores the held bow" % kind,
			String(r["damage_type"]) == "Strike" and int(r["weapon_die_successes"]) == 0, str(r))
		TestFixtures.check(res, "a %s natural attack spends no ammunition, never misfires and never breaks" % kind,
			archer.ammo_loaded == 2 and not archer.weapon_misfired and bow.current_fragility == 1,
			"ammo=%d misfired=%s fragility=%d" % [archer.ammo_loaded, str(archer.weapon_misfired), bow.current_fragility])
	MonsterDice.enabled = dice_on


static func _case_rolls(res: Dictionary) -> void:
	var wolf: Monster = _creature("Wolf")
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(wolf, merc)
	_force(100)
	var miss: Dictionary = AttackSystem.natural_attack(wolf, 0, merc, state, "melee")
	TestFixtures.check(res, "a natural attack with every die failed has no successes",
		int(miss["core_successes"]) == 0 and not bool(miss["critical"]) and not bool(miss["no_los"]), str(miss))
	_force(1)
	var hit: Dictionary = AttackSystem.natural_attack(wolf, 0, merc, state, "melee")
	TestFixtures.check(res, "a natural attack with every die passed scores successes against a threshold",
		int(hit["core_successes"]) > 0 and float(hit["threshold"]) > 0.0, str(hit))
	_force(1)
	var more: Dictionary = AttackSystem.natural_attack(wolf, 2, merc, state, "melee")
	TestFixtures.check(res, "enhancements add dice to a natural attack",
		int(more["core_successes"]) > int(hit["core_successes"]),
		"%d vs %d" % [int(more["core_successes"]), int(hit["core_successes"])])


static func _case_stat_and_kind(res: Dictionary) -> void:
	var brute: Monster = _creature("Brute")
	brute.stats["dexterity"] = 1
	brute.stats["vigor"] = 6
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(brute, merc)
	_force(100)
	var r: Dictionary = AttackSystem.natural_attack(brute, 0, merc, state, "melee")
	TestFixtures.check(res, "a natural attack rolls the larger of dexterity and vigor",
		String(r["stat_used"]).to_lower().contains("vigor"), str(r["stat_used"]))
	brute.stats["melee_accuracy"] = 40.0
	brute.stats["ranged_accuracy"] = 10.0
	_force(100)
	var melee: float = float(AttackSystem.natural_attack(brute, 0, merc, state, "melee")["threshold"])
	_force(100)
	var ranged: float = float(AttackSystem.natural_attack(brute, 0, merc, state, "ranged")["threshold"])
	TestFixtures.check(res, "the ranged kind rolls ranged accuracy and the melee kind melee accuracy",
		melee > ranged, "melee=%.1f ranged=%.1f" % [melee, ranged])


static func _case_no_los(res: Dictionary) -> void:
	var lurker: Monster = _creature("Lurker")
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var team_b: Array[Monster] = [lurker]
	var state: BattleState = BattleState.create([merc] as Array[MercenaryData], team_b, null)
	state.battlefield = TestFixtures.cavern_field(9, 3, {Vector2i(1, 1): 5.0, Vector2i(7, 1): 5.0})
	TestFixtures.place(state, lurker, Vector2i(1, 1))
	TestFixtures.place(state, merc, Vector2i(7, 1))
	_force(1)
	var r: Dictionary = AttackSystem.natural_attack(lurker, 0, merc, state, "melee")
	TestFixtures.check(res, "a natural attack at an unseen target is refused with no successes",
		bool(r["no_los"]) and int(r["core_successes"]) == 0, str(r))
	_force(1)
	var e: Dictionary = EffectExecutor.roll(lurker, _natural_row("ranged"), merc, state, 0, {})
	TestFixtures.check(res, "the natural roll arm misses an unseen target", bool(e["no_los"]) and not bool(e["hit"]),
		str(e))


static func _case_effect_arm(res: Dictionary) -> void:
	var dice_on: bool = MonsterDice.enabled
	MonsterDice.enabled = false
	var wolf: Monster = _creature("Wolf")
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(wolf, merc)
	for kind: String in ["melee", "ranged"]:
		var turn: Dictionary = {"weapon_action_taken": false}
		_force(1)
		var hit: Dictionary = EffectExecutor.roll(wolf, _natural_row(kind), merc, state, 0, turn)
		TestFixtures.check(res, "the %s natural roll arm maps a hit as the weapon arm does" % kind,
			bool(hit["hit"]) and int(hit["successes"]) > 0 and float(hit["threshold"]) > 0.0
			and int(hit["weapon"]) == 0 and String(hit["weapon_type"]) == "Strike" and not bool(hit["no_ammo"]), str(hit))
		TestFixtures.check(res, "the %s natural roll arm takes no weapon action" % kind,
			not bool(turn["weapon_action_taken"]))
		_force(100)
		var miss: Dictionary = EffectExecutor.roll(wolf, _natural_row(kind), merc, state, 0, turn)
		TestFixtures.check(res, "the %s natural roll arm misses with no successes" % kind,
			not bool(miss["hit"]) and int(miss["successes"]) == 0, str(miss))
	_force(1)
	var area: Dictionary = EffectExecutor.roll(wolf, _natural_row("melee"), null, state, 0, {}, merc)
	TestFixtures.check(res, "an area natural roll with no target skips the sight test",
		bool(area["hit"]) and not bool(area["no_los"]), str(area))
	MonsterDice.enabled = dice_on


#Every attack path carries the bonus helper's success, Charging dice, level dice and reveal terms.
static func _case_bonus_paths(res: Dictionary) -> void:
	var dice_on: bool = MonsterDice.enabled
	MonsterDice.enabled = true
	var wolf: Monster = _creature("Wolf")
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(wolf, merc)
	var paths: Dictionary = {}
	_force(100)
	paths["execute_attack"] = AttackSystem.execute_attack(wolf, 0, 0, merc, false, state)
	_force(100)
	paths["natural_attack"] = AttackSystem.natural_attack(wolf, 0, merc, state, "melee")
	_force(100)
	var arm: Dictionary = EffectExecutor.roll(wolf, _natural_row("melee"), merc, state, 0, {})
	arm["core_successes"] = arm.get("successes", -1)
	paths["natural roll arm"] = arm
	var want: Dictionary = AttackSystem.attack_bonus(wolf, merc, "melee")
	var level_dice: Array[int] = MonsterDice.dice_for(int(wolf.stats.get("level", 0)), wolf.level_dice_shift)
	var natural_bonus: Dictionary = (paths["natural_attack"] as Dictionary).get("bonus", {})
	TestFixtures.check(res, "a level 5 natural attack carries its level dice in the bonus",
		int(wolf.stats.get("level", 0)) == 5 and not level_dice.is_empty()
		and (natural_bonus.get("level_dice", []) as Array) == (level_dice as Array), str(natural_bonus))
	for path: String in paths:
		var r: Dictionary = paths[path]
		var bonus: Dictionary = r.get("bonus", {})
		TestFixtures.check(res, "%s adds the success bonus to its successes" % path,
			bonus.has("success") and int(bonus["success"]) == int(want["success"])
			and int(r["core_successes"]) == int(bonus["success"]), str(r.get("bonus")))
		TestFixtures.check(res, "%s takes the Charging dice" % path,
			bonus.has("charge_dice") and int(bonus["charge_dice"]) == int(want["charge_dice"]), str(bonus))
		#The Fight weapon has no dice, so every weapon die success is a level die hit.
		var die_successes: int = int(r.get("weapon_die_successes", r.get("weapon", -1)))
		TestFixtures.check(res, "%s rolls the level dice with its weapon dice" % path,
			bonus.has("level_dice") and (bonus["level_dice"] as Array) == (level_dice as Array)
			and (want["level_dice"] as Array) == (level_dice as Array)
			and die_successes >= 0 and die_successes <= level_dice.size(), "%s successes=%d" % [str(bonus), die_successes])
		TestFixtures.check(res, "%s reports the reveal" % path,
			bonus.has("revealed") and bool(bonus["revealed"]) == bool(want["revealed"]), str(bonus))
	MonsterDice.enabled = dice_on


static func _rider_row(token: String) -> EffectAction:
	var row := _natural_row("melee")
	var parsed: Dictionary = ActionTokens.parse_inflict(token)
	row.inflicts = parsed["inflicts"]
	row.pushes = parsed["pushes"]
	return row


static func _case_riders(res: Dictionary) -> void:
	var wolf: Monster = _creature("Wolf")
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(wolf, merc)
	wolf.stats["size"] = 4
	merc.stats["size"] = 1
	var hold: EffectAction = _rider_row("inflict:Grappled:on:trade")
	TestFixtures.check(res, "a trade rider is never taken below amount 2", not RiderChoice.wants(wolf, hold, merc, 1, state))
	var healthy_hp: int = merc.current_hp
	TestFixtures.check(res, "a hold rider worth less than the halved loss is refused", healthy_hp > 6
		and not RiderChoice.wants(wolf, hold, merc, 7, state), "hp=%d gain=%.2f" % [healthy_hp,
		CreatureValue.trade_gain(wolf, hold, merc, 7, state)])
	TestFixtures.check(res, "a hold rider whose halved hit is 0 is refused", not RiderChoice.wants(wolf, hold, merc, 2, state)
		and int(CreatureValue.last_trade.get("half", -1)) == 0 and bool(CreatureValue.last_trade.get("no_injury", false)),
		str(CreatureValue.last_trade))
	merc.current_hp = 1
	TestFixtures.check(res, "a hold rider is taken on a smaller free target that either hit downs",
		RiderChoice.wants(wolf, hold, merc, 3, state), str(CreatureValue.last_trade))
	merc.stats["size"] = 9
	TestFixtures.check(res, "a hold rider is refused past the holder Size plus 4",
		not RiderChoice.wants(wolf, hold, merc, 3, state))
	merc.stats["size"] = 8
	TestFixtures.check(res, "a hold rider is allowed at the holder Size plus 4", RiderChoice.wants(wolf, hold, merc, 3, state))
	merc.current_hp = healthy_hp
	merc.stats["size"] = 1
	var shove: EffectAction = _rider_row("push:size_diff:on:trade")
	TestFixtures.check(res, "a Size difference push moves the difference",
		RiderChoice.push_paces(wolf, merc, shove.pushes[0]) == 3, str(shove.pushes))
	TestFixtures.check(res, "a push rider is taken when the preview moves the target",
		RiderChoice.wants(wolf, shove, merc, 3, state))
	merc.stats["size"] = 4
	TestFixtures.check(res, "a push rider is refused at no Size difference", not RiderChoice.wants(wolf, shove, merc, 3, state))
	var preview: Dictionary = ShoveResolver.preview_push(wolf, merc, 2, state)
	TestFixtures.check(res, "a push preview on open ground moves the full count", int(preview["paces"]) == 2
		and String(preview["hazard"]) == "", str(preview))
	TestFixtures.check(res, "a push preview leaves the target in place", state.get_position(merc) == Vector2i(3, 5))
	TestFixtures.check(res, "a row with no trade entry has no trade", not EffectExecutor.has_trade(_natural_row("melee")))
	TestFixtures.check(res, "a hold rider reads as a grapple", EffectExecutor._trade_word(hold) == "grapple")


static func _case_multi(res: Dictionary) -> void:
	var wolf: Monster = _creature("Wolf")
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(wolf, merc)
	var parse: Dictionary = ActionTokens.parse_damage("dmg:2:Strike")
	var rows: Array[EffectAction] = []
	for row_name: String in ["Bite", "Slash", "Guarded", "Costly", "Bite"]:
		var row := _natural_row("melee")
		row.action_name = row_name
		row.damage_packets = parse["packets"]
		row.target_spec = {"pick": "enemy", "reach": 1}
		rows.append(row)
	rows[2].is_reactive = true
	rows[3].ep_cost = 1
	var multi := MultiAction.new()
	multi.action_name = "Multistrike"
	wolf.action_set = MercActionSet.new()
	wolf.action_set.actions.append(multi)
	for row: EffectAction in rows:
		wolf.action_set.actions.append(row)
	var parts: Array[EffectAction] = MultiExecutor.components(wolf, multi)
	var names: Array[String] = []
	for p: EffectAction in parts:
		names.append(p.action_name)
	TestFixtures.check(res, "multi components are the free natural rows in sheet order with distinct names",
		names == ["Bite", "Slash"], str(names))
	wolf.action_set = null
	wolf.current_ep = 2
	var swung: Array[String] = ReactionScorer.react(wolf, merc, state, 0, 1)
	TestFixtures.check(res, "a creature with no action set swings no reaction row and pays no EP",
		swung.is_empty() and wolf.current_ep == 2, "%s ep %d" % [str(swung), wolf.current_ep])


static func _case_dive(res: Dictionary) -> void:
	var wolf: Monster = _creature("Wolf")
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(wolf, merc)
	TestFixtures.check(res, "a creature on the ground cannot dive", DiveLanding.cell_for(wolf, merc, state) == null)
	state.set_height(wolf, 5)
	TestFixtures.check(res, "a dive gains one die per 2 height", DiveLanding.momentum_dice(wolf, state) == 2,
		str(DiveLanding.momentum_dice(wolf, state)))
	var cell: Vector3i = state.pos3(merc)
	TestFixtures.check(res, "the struck space holds its occupant", DiveLanding.occupants(wolf, cell, state).has(merc))
	var spot: Variant = DiveLanding.beside(wolf, cell, state)
	TestFixtures.check(res, "the fallback cell is free and beside the space", spot != null
		and DiveLanding.occupants(wolf, spot as Vector3i, state).is_empty() and spot != cell, str(spot))
	DiveLanding.land(wolf, cell, state)
	TestFixtures.check(res, "a small flyer lands on open ground", state.get_height(wolf) == 0
		and state.pos3(wolf) == cell, "%s h%d" % [str(state.pos3(wolf)), state.get_height(wolf)])
	_case_dive_no_ground(res)


#A wide flyer diving on a merc in a one-cell pit walled by rock finds no ground for its body and stays aloft.
static func _case_dive_no_ground(res: Dictionary) -> void:
	var roc: Monster = FootprintTests._monster(14)
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var team_b: Array[Monster] = [roc]
	var state: BattleState = BattleState.create([merc] as Array[MercenaryData], team_b, null)
	var f: BattlefieldArea = TestFixtures.exterior_field(FootprintTests.DIM)
	state.battlefield = f
	var pit := Vector2i(12, 12)
	for x: int in range(pit.x - 6, pit.x + 7):
		for y: int in range(pit.y - 6, pit.y + 7):
			if Vector2i(x, y) != pit:
				FootprintTests._wall(f, Vector3i(x, y, 0))
	FootprintTests._bump(f)
	TestFixtures.place(state, merc, pit)
	TestFixtures.place(state, roc, Vector2i(2, 12))
	state.set_height(roc, 6)
	DiveLanding.land(roc, state.pos3(merc), state)
	TestFixtures.check(res, "a wide flyer does not land inside rock",
		roc.footprint_paces() > 1 and state.get_height(roc) == 6 and state.get_position(roc) == Vector2i(2, 12),
		"paces %d %s h%d" % [roc.footprint_paces(), str(state.pos3(roc)), state.get_height(roc)])


static func _case_packets(res: Dictionary) -> void:
	var wolf: Monster = _creature("Wolf")
	var row := _natural_row("melee")
	row.action_name = "Crush"
	row.damage_packets = [{"expr": "3", "terms": [], "type": "Elemental"}, {"expr": "2", "terms": [], "type": "Lacerate"}]
	var types: Array[String] = []
	for p: Dictionary in EffectExecutor.packets_for(wolf, row):
		types.append(String(p["type"]))
	TestFixtures.check(res, "a breath word with no series falls back to Strike", types == ["Strike", "Lacerate"], str(types))
	TestFixtures.check(res, "Strike stays Strike without the Elemental Strike trait",
		EffectExecutor.struck_type(wolf, row, "Strike") == "Strike")
	TestFixtures.check(res, "a Sonic packet lands direct", EffectExecutor.is_direct_on("Sonic", wolf))
	TestFixtures.check(res, "a Strike packet does not land direct", not EffectExecutor.is_direct_on("Strike", wolf))


#HP and excess HP the target loses to one apply_to call with every defence die failed.
static func _trade_loss(row: EffectAction, successes: int) -> Dictionary:
	var wolf: Monster = _creature("Wolf")
	wolf.stats["size"] = 4
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	merc.stats["size"] = 1
	var state: BattleState = _field(wolf, merc)
	var before: int = merc.current_hp + merc.excess_hp
	_force(100)
	var r: Dictionary = {"successes": successes, "weapon": 0}
	EffectExecutor.apply_to(wolf, row, merc, r, true, false, state)
	return {"loss": before - (merc.current_hp + merc.excess_hp), "r": r, "merc": merc}


static func _case_trade_halving(res: Dictionary) -> void:
	var knock: EffectAction = _rider_row("inflict:Deposed:on:trade")
	knock.roll_spec["defense"] = ["defend"] as Array[String]
	knock.damage_packets = ActionTokens.parse_damage("dmg:8:Strike")["packets"]
	var plain: Dictionary = _trade_loss(knock, 1)
	var traded: Dictionary = _trade_loss(knock, 3)
	var open_loss: int = int(plain["loss"])
	TestFixtures.check(res, "a hit below amount 2 takes no trade and the full loss",
		not (plain["r"] as Dictionary).has("halve_loss") and open_loss >= 2, str(plain))
	TestFixtures.check(res, "a traded hit marks the loss for halving", bool((traded["r"] as Dictionary).get("halve_loss", false)))
	TestFixtures.check(res, "a traded hit takes half the loss, rounded down", int(traded["loss"]) == floori(open_loss / 2.0),
		"traded=%d open=%d" % [int(traded["loss"]), open_loss])
	TestFixtures.check(res, "a traded hit that hurts lands its knockdown rider",
		ConstStates.has_state(traded["merc"] as Battler, "Deposed"))
	TestFixtures.check(res, "a hit with no trade never lands the knockdown rider",
		not ConstStates.has_state(plain["merc"] as Battler, "Deposed"))


#A knockdown trade row whose single Strike packet skips the defence roll.
static func _knockdown_row(damage: int) -> EffectAction:
	var row: EffectAction = _rider_row("inflict:Deposed:on:trade")
	row.roll_spec["defense"] = [] as Array[String]
	row.damage_packets = ActionTokens.parse_damage("dmg:%d:Strike" % damage)["packets"]
	return row


static func _case_small_trade_rider(res: Dictionary) -> void:
	var one: Dictionary = _trade_loss(_knockdown_row(1), 3)
	var two: Dictionary = _trade_loss(_knockdown_row(2), 3)
	var none: Dictionary = _trade_loss(_knockdown_row(0), 3)
	TestFixtures.check(res, "a traded 1 HP hit gives the whole point back",
		bool((one["r"] as Dictionary).get("halve_loss", false)) and int(one["loss"]) == 0, str(one))
	TestFixtures.check(res, "a traded 1 HP hit lands its knockdown rider",
		ConstStates.has_state(one["merc"] as Battler, "Deposed"), str(one))
	TestFixtures.check(res, "a traded 2 HP hit keeps 1 HP of loss and lands its knockdown rider",
		int(two["loss"]) == 1 and ConstStates.has_state(two["merc"] as Battler, "Deposed"), str(two))
	TestFixtures.check(res, "a traded hit that deals no loss lands no knockdown rider",
		bool((none["r"] as Dictionary).get("halve_loss", false)) and int(none["loss"]) == 0
		and int((none["r"] as Dictionary).get("loss_before_refund", -1)) == 0
		and not ConstStates.has_state(none["merc"] as Battler, "Deposed"), str(none))


static func _case_rooted_shove(res: Dictionary) -> void:
	var wolf: Monster = _creature("Wolf")
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(wolf, merc)
	TestFixtures.check(res, "a creature without Rooted can be pushed", not ShoveResolver.is_rooted(wolf)
		and int(ShoveResolver.preview_push(merc, wolf, 2, state)["paces"]) == 2)
	StateCascade.apply_state(wolf, ConstStates.ROOTED)
	TestFixtures.check(res, "a Rooted creature reads as rooted", ShoveResolver.is_rooted(wolf))
	var preview: Dictionary = ShoveResolver.preview_push(merc, wolf, 2, state)
	TestFixtures.check(res, "a push preview on a Rooted creature moves 0 Paces",
		int(preview["paces"]) == 0 and bool(preview["blocked"]), str(preview))
	ShoveResolver.forcible_move(merc, wolf, 3, state)
	TestFixtures.check(res, "a forced move leaves a Rooted creature in place", state.get_position(wolf) == Vector2i(2, 5),
		str(state.get_position(wolf)))
	merc.stats["size"] = 12
	wolf.stats["size"] = 1
	_force(1)
	ShoveResolver.shove(merc, wolf, state, 0)
	TestFixtures.check(res, "a won shove on a Rooted creature does not move it", state.get_position(wolf) == Vector2i(2, 5),
		str(state.get_position(wolf)))
	TestFixtures.check(res, "a won shove on a Rooted creature leaves it Deposed",
		ConstStates.has_state(wolf, ConstStates.DEPOSED))


static func _case_step_block(res: Dictionary) -> void:
	var wolf: Monster = _creature("Wolf")
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(wolf, merc)
	TestFixtures.check(res, "an open step has no block reason",
		MovementExecutor.step_block_reason(wolf, Vector3i(2, 5, 0), Vector3i(2, 6, 0), state) == "")
	TestFixtures.check(res, "a step to another floor is blocked as a floor change",
		MovementExecutor.step_block_reason(wolf, Vector3i(2, 5, 0), Vector3i(2, 6, 1), state) == "floor")
	var data := ObstacleData.new()
	data.interactable = true
	data.interaction_result = "Open/Close"
	TestFixtures.attach(state.battlefield, {"pos": Vector3i(2, 4, 0), "floor": 0, "cell_type": "door", "height": 10.0,
		"size": 10, "data": data, OpenCloseState.KEY: false})
	TestFixtures.check(res, "a step into a shut door is blocked as a door",
		MovementExecutor.step_block_reason(wolf, Vector3i(2, 5, 0), Vector3i(2, 4, 0), state) == "door")


#A tall obstacle row across a lane: a plain walker goes round it, an incorporeal one walks through.
static func _case_pass_through(res: Dictionary) -> void:
	var saved_penalty: int = MoverRouting.door_pace_penalty
	var ghost: Monster = _creature("Ghost")
	var wolf: Monster = _creature("Wolf")
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(wolf, merc)
	var field: BattlefieldArea = state.battlefield
	for y: int in range(0, 9):
		TestFixtures.attach(field, {"pos": Vector3i(10, y, 0), "floor": 0, "cell_type": "obstacle", "height": 10.0, "size": 10})
	var start := Vector3i(8, 4, 0)
	var goal := Vector3i(12, 4, 0)
	TestFixtures.check(res, "a creature without the trait does not pass through", not MoverRouting.passes_through(wolf))
	ghost.trait_names.append(MoverRouting.PASS_THROUGH_TRAIT)
	TestFixtures.check(res, "a creature with the Incorporeal trait passes through", MoverRouting.passes_through(ghost))
	MoverRouting.set_mover_doors(wolf, state)
	var plain_cost: int = PathCost.cell_pace_cost(Vector3i(9, 4, 0), Vector3i(10, 4, 0), field)
	var plain: Array[Vector3i] = Pathfinder.find_path(start, goal, field)
	TestFixtures.check(res, "a plain mover cannot enter a tall obstacle", plain_cost < 0, str(plain_cost))
	MoverRouting.set_mover_doors(ghost, state)
	TestFixtures.check(res, "routing an incorporeal mover sets the flag", MoverRouting.pass_through)
	var ghost_cost: int = PathCost.cell_pace_cost(Vector3i(9, 4, 0), Vector3i(10, 4, 0), field)
	var through: Array[Vector3i] = Pathfinder.find_path(start, goal, field)
	TestFixtures.check(res, "an incorporeal mover enters a tall obstacle at 1 Pace", ghost_cost == 1, str(ghost_cost))
	TestFixtures.check(res, "an incorporeal path cuts straight through the obstacle row",
		through.size() == 5 and plain.size() > through.size(), "through=%d plain=%d" % [through.size(), plain.size()])
	TestFixtures.check(res, "an incorporeal mover never stops inside an obstacle",
		not MoveWalk.can_end_on(Vector3i(10, 4, 0), field, 1, false))
	MoverRouting.set_mover_doors(wolf, state)
	TestFixtures.check(res, "routing a plain mover clears the flag", not MoverRouting.pass_through)
	TestFixtures.check(res, "a plain mover's path is the same after an incorporeal route",
		Pathfinder.find_path(start, goal, field) == plain, str(plain))
	MoverRouting.set_door_penalty(saved_penalty)


static func _multi_creature() -> Monster:
	var wolf: Monster = _creature("Wolf")
	var parse: Dictionary = ActionTokens.parse_damage("dmg:2:Strike")
	var multi := MultiAction.new()
	multi.action_name = "Multistrike"
	multi.ap_cost = 1
	multi.ep_cost = 1
	wolf.action_set = MercActionSet.new()
	wolf.action_set.actions.append(multi)
	for row_name: String in ["Slash", "Crush"]:
		var row := _natural_row("melee")
		row.action_name = row_name
		row.damage_packets = parse["packets"]
		row.target_spec = ActionTokens.parse_target("enemy:1|reach:1")
		wolf.action_set.actions.append(row)
	return wolf


static func _case_loop_multi(res: Dictionary) -> void:
	var wolf: Monster = _multi_creature()
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(wolf, merc)
	wolf.current_ap = 5
	wolf.current_ep = 3
	var turn: Dictionary = AutoBattle.new_turn(wolf, state)
	turn["action_slot"] = 1
	var lines: Array[String] = []
	var decision := {"type": "multi", "multi": wolf.action_set.actions[0], "target": merc}
	_force(100)
	var ran: bool = AutoBattle._run_slot(wolf, decision, state, 0, turn, lines)
	CheckSystem.forced_rolls.clear()
	TestFixtures.check(res, "the turn loop runs the multi arm", ran and TestFixtures.count_hits(lines, "uses Multistrike") == 1,
		str(lines))
	TestFixtures.check(res, "the multi arm pays its EP", wolf.current_ep == 2, str(wolf.current_ep))


static func _case_is_creature(res: Dictionary) -> void:
	TestFixtures.check(res, "a monster with a multi row is a creature", AutoBattle.is_creature(_multi_creature()), "")
	TestFixtures.check(res, "a merc is no creature", not AutoBattle.is_creature(TestFixtures.fixed_merc("Mark", {}, true)), "")
	var plain: Monster = _creature("Wolf")
	plain.action_set = MercActionSet.new()
	var row := EffectAction.new()
	row.action_name = "Weapon Probe"
	row.roll_spec = {"mode": "weapon"}
	plain.action_set.actions.append(row)
	TestFixtures.check(res, "a monster that rolls only with its weapon is no creature", not AutoBattle.is_creature(plain), "")


static func _case_forced_close(res: Dictionary) -> void:
	var wolf: Monster = _multi_creature()
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(wolf, merc)
	TestFixtures.place(state, merc, Vector2i(12, 5))
	wolf.current_ap = 5
	var enemies: Array[Battler] = [merc]
	var turn: Dictionary = AutoBattle.new_turn(wolf, state)
	var held := {"type": "pass", "action_name": "Hold"}
	TestFixtures.check(res, "a named hold stays a hold", AutoBattle._forced_close(wolf, held, enemies, state, turn) == held, "")
	var out: Dictionary = AutoBattle._forced_close(wolf, {"type": "pass", "action_name": ""}, enemies, state, turn)
	TestFixtures.check(res, "a creature with nothing to do walks toward a far enemy",
		String(out.get("type", "")) == "move" and String(out.get("action_name", "")) == "Move Close", str(out))
	out = AutoBattle._forced_close(wolf, {"type": "pass", "action_name": ""}, enemies, state, turn)
	TestFixtures.check(res, "the forced walk runs once a turn", String(out.get("type", "")) == "pass", str(out))
	TestFixtures.place(state, merc, Vector2i(3, 5))
	out = AutoBattle._forced_close(wolf, {"type": "none"}, enemies, state, AutoBattle.new_turn(wolf, state))
	TestFixtures.check(res, "a creature next to its enemy does not walk", String(out.get("type", "")) == "none", str(out))


static func _case_loop_close(res: Dictionary) -> void:
	var wolf: Monster = _multi_creature()
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(wolf, merc)
	TestFixtures.place(state, merc, Vector2i(12, 5))
	var before: int = state.distance_to(wolf, merc)
	await AutoBattle._execute_turn(wolf, state)
	TestFixtures.check(res, "a far creature closes on its enemy through the turn loop", state.distance_to(wolf, merc) < before,
		"%d to %d" % [before, state.distance_to(wolf, merc)])


static func _sheet_row(action_key: String) -> EffectAction:
	ActionSheet.load_sheet(ActionSheet.PATH, false)
	var row: EffectAction = ActionSheet.action(action_key) as EffectAction
	ActionSheet.reset()
	return row


static func _packet_types(creature: Monster, row: EffectAction) -> Array[String]:
	var types: Array[String] = []
	for p: Dictionary in EffectExecutor.packets_for(creature, row):
		types.append(String(p["type"]))
	return types


#One apply_to call on a hit with every roll forced to the value; true when the target ends with the state.
static func _lands(creature: Monster, row: EffectAction, state_name: String, roll: int) -> bool:
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(creature, merc)
	_force(roll)
	EffectExecutor.apply_to(creature, row, merc, {"successes": 6, "weapon": 4}, true, false, state)
	CheckSystem.forced_rolls.clear()
	return ConstStates.has_state(merc, state_name)


static func _case_venom(res: Dictionary) -> void:
	var row: EffectAction = _sheet_row("Venom")
	TestFixtures.check(res, "the Venom row loads", row != null)
	if row == null:
		return
	var wolf: Monster = _creature("Wolf")
	TestFixtures.check(res, "a Venom bite carries Impale and no Toxic packet", _packet_types(wolf, row) == ["Impale"],
		str(_packet_types(wolf, row)))
	TestFixtures.check(res, "a Venom bite costs 1 EP and rolls a natural melee attack", row.ep_cost == 1
		and String(row.roll_spec.get("mode", "")) == "natural" and TargetSpec.attack_kind(row.target_spec) == "melee")
	TestFixtures.check(res, "a Venom hit that hurts leaves the target Poisoned", _lands(wolf, row, "Poisoned", 100))
	var dry: EffectAction = row.duplicate() as EffectAction
	dry.damage_packets = ActionTokens.parse_damage("dmg:0:Impale")["packets"]
	TestFixtures.check(res, "a Venom hit that does not hurt leaves no poison", not _lands(_creature("Wolf"), dry, "Poisoned", 100))


static func _case_lash(res: Dictionary) -> void:
	var pairs: Array = [["Lash", 2], ["Lash Long", 3]]
	for pair: Array in pairs:
		var row: EffectAction = _sheet_row(String(pair[0]))
		TestFixtures.check(res, "the %s row loads" % pair[0], row != null)
		if row == null:
			continue
		var wolf: Monster = _creature("Wolf")
		var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
		var state: BattleState = _field(wolf, merc)
		TestFixtures.place(state, merc, Vector2i(2 + int(pair[1]), 5))
		var inside: bool = TargetSpec.can_target(wolf, merc, row.target_spec, state)
		TestFixtures.place(state, merc, Vector2i(3 + int(pair[1]), 5))
		TestFixtures.check(res, "%s reaches %d Paces and not %d" % [pair[0], pair[1], int(pair[1]) + 1],
			inside and not TargetSpec.can_target(wolf, merc, row.target_spec, state), str(row.target_spec))
		TestFixtures.check(res, "%s strikes for Strike damage" % pair[0], _packet_types(wolf, row) == ["Strike"])


static func _case_spit(res: Dictionary) -> void:
	var row: EffectAction = _sheet_row("Spit")
	TestFixtures.check(res, "the Spit row loads", row != null)
	if row == null:
		return
	var drake: Monster = _creature("Drake")
	drake.elemental_series = ["Fire"] as Array[String]
	TestFixtures.check(res, "Spit takes the creature's element", _packet_types(drake, row) == ["Fire"],
		str(_packet_types(drake, row)))
	drake.elemental_series = [] as Array[String]
	TestFixtures.check(res, "Spit with no element falls back to Strike", _packet_types(drake, row) == ["Strike"],
		str(_packet_types(drake, row)))
	TestFixtures.check(res, "Spit is a natural ranged attack", String(row.roll_spec.get("kind", "")) == "ranged"
		and TargetSpec.attack_kind(row.target_spec) == "ranged", str(row.roll_spec))


static func _case_entangle(res: Dictionary) -> void:
	var row: EffectAction = _sheet_row("Entangle")
	TestFixtures.check(res, "the Entangle row loads", row != null and row.inflicts.size() == 1)
	if row == null or row.inflicts.size() != 1:
		return
	TestFixtures.check(res, "an Entangle hit deals no damage", row.damage_packets.is_empty())
	var plan: Dictionary = EffectExecutor.inflict_plan(row.inflicts[0], 1)
	TestFixtures.check(res, "Entangle resists with Dexterity and lasts 1 Minute",
		String(plan["resist"]).to_lower().contains("dexterity") and String(plan["duration"]).to_lower().contains("minute"),
		str(plan))
	TestFixtures.check(res, "a failed resist leaves the target Hobbled", _lands(_creature("Vine"), row, "Hobbled", 100))
	TestFixtures.check(res, "a won resist leaves the target free", not _lands(_creature("Vine"), row, "Hobbled", 1))


static func _case_curses(res: Dictionary) -> void:
	for state_name: String in ["Slowed", "Debilitated", "Charmed", "Madness", "Fatigued", "Vulnerable"]:
		var row: EffectAction = _sheet_row("Curse (%s)" % state_name)
		TestFixtures.check(res, "the %s curse row loads" % state_name, row != null)
		if row == null:
			continue
		var hag: Monster = _creature("Hag")
		var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
		var state: BattleState = _field(hag, merc)
		TestFixtures.place(state, merc, Vector2i(10, 5))
		var inside: bool = TargetSpec.can_target(hag, merc, row.target_spec, state)
		TestFixtures.place(state, merc, Vector2i(11, 5))
		TestFixtures.check(res, "the %s curse reaches 8 Paces and not 9 for 1 MP" % state_name, inside and row.mp_cost == 1
			and not TargetSpec.can_target(hag, merc, row.target_spec, state))
		TestFixtures.check(res, "a failed resist leaves the target %s" % state_name, _lands(_creature("Hag"), row, state_name, 100))
		TestFixtures.check(res, "a won resist keeps the target free of %s" % state_name,
			not _lands(_creature("Hag"), row, state_name, 1))


static func _case_kick(res: Dictionary) -> void:
	var kick: EffectAction = _sheet_row("Kick")
	var brute: EffectAction = _sheet_row("Brute Force")
	TestFixtures.check(res, "the Kick and Brute Force rows load", kick != null and brute != null)
	if kick == null or brute == null:
		return
	TestFixtures.check(res, "Kick pushes, targets and costs as Brute Force", kick.pushes == brute.pushes
		and kick.target_spec == brute.target_spec and kick.ep_cost == brute.ep_cost and not kick.pushes.is_empty(),
		str(kick.pushes))
	var wolf: Monster = _creature("Wolf")
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	wolf.stats["size"] = 4
	merc.stats["size"] = 1
	TestFixtures.check(res, "a Kick push moves the Size difference", RiderChoice.push_paces(wolf, merc, kick.pushes[0]) == 3)


static func _case_hide(res: Dictionary) -> void:
	var row: EffectAction = _sheet_row("Hide")
	TestFixtures.check(res, "the Hide row loads as a self row for 1 EP", row != null and row.ep_cost == 1
		and String(row.target_spec.get("pick", "")) == "self")
	if row == null:
		return
	var fox: Monster = _creature("Fox")
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(fox, merc)
	TestFixtures.check(res, "a creature starts without Hidden", not ConstStates.has_state(fox, ConstStates.HIDDEN))
	EffectExecutor.apply_to(fox, row, fox, {"successes": 0, "weapon": 0}, true, false, state)
	TestFixtures.check(res, "Hide leaves the creature Hidden", ConstStates.has_state(fox, ConstStates.HIDDEN))


#The multi creature plus a weapon attack row, an MP breath, a roar and a reactive bite.
static func _escalation_creature() -> Monster:
	var wolf: Monster = _multi_creature()
	var parse: Dictionary = ActionTokens.parse_damage("dmg:2:Strike")
	var weapon_row := EffectAction.new()
	weapon_row.action_name = "Claw Swing"
	weapon_row.roll_spec = {"mode": "weapon"}
	weapon_row.damage_packets = parse["packets"]
	var breath := _natural_row("ranged")
	breath.action_name = "Breath Probe"
	breath.mp_cost = 1
	breath.damage_packets = parse["packets"]
	var roar := EffectAction.new()
	roar.action_name = "Roar Probe"
	roar.roll_spec = {"mode": "auto"}
	var bite := _natural_row("melee")
	bite.action_name = "Snap Probe"
	bite.is_reactive = true
	bite.damage_packets = parse["packets"]
	for row: EffectAction in [weapon_row, breath, roar, bite]:
		wolf.action_set.actions.append(row)
	return wolf


static func _case_shared_attack_cost(res: Dictionary) -> void:
	var wolf: Monster = _escalation_creature()
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(wolf, merc)
	state.start_of_turn(wolf)
	state.start_of_turn(merc)
	state.record_action(wolf, "Slash")
	TestFixtures.check(res, "a creature's second attack row in a turn costs one more AP",
		state.get_cost(wolf, "Crush", 1) == 2 and state.get_cost(wolf, "Slash", 1) == 2,
		"%d %d" % [state.get_cost(wolf, "Crush", 1), state.get_cost(wolf, "Slash", 1)])
	state.record_action(merc, "Slash")
	TestFixtures.check(res, "a merc's distinct rows keep their own counts while a creature's attack rows share one",
		state.get_cost(merc, "Crush", 1) == 1 and state.get_cost(wolf, "Crush", 1) == 2,
		"%d %d" % [state.get_cost(merc, "Crush", 1), state.get_cost(wolf, "Crush", 1)])
	state.record_action(wolf, "Crush")
	var third: Array[int] = [state.get_cost(wolf, "Breath Probe", 1), state.get_cost(wolf, "Multistrike", 1),
		state.get_cost(wolf, "Claw Swing", 1), state.get_cost(wolf, "Attack", 2), state.get_cost(wolf, "CalledShot", 2)]
	var plain: Array[int] = [state.get_cost(wolf, "Roar Probe", 1), state.get_cost(wolf, "Move Close", 1),
		state.get_cost(wolf, "Snap Probe", 1)]
	TestFixtures.check(res, "a creature's third attack row costs two more AP while its roar, moves and reactions stay at base",
		third == [3, 3, 3, 3, 3] and plain == [1, 1, 1], "%s %s" % [str(third), str(plain)])
	var other: BattleState = _field(wolf, TestFixtures.fixed_merc("Mark", {}, true))
	other.start_of_turn(wolf)
	other.record_action(wolf, "Attack")
	other.record_action(wolf, "Multistrike")
	TestFixtures.check(res, "an engine attack and a multi row count toward the creature's attack rows",
		other.get_cost(wolf, "Slash", 1) == 3 and int(other.escalation[wolf].get("Attack", 0)) == 1,
		"%d %s" % [other.get_cost(wolf, "Slash", 1), str(other.escalation[wolf])])


static func _case_shared_attack_pay(res: Dictionary) -> void:
	var wolf: Monster = _escalation_creature()
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(wolf, merc)
	state.start_of_turn(wolf)
	wolf.current_ap = 6
	wolf.excess_ap = 0
	var slash: EffectAction = wolf.action_set.actions[1] as EffectAction
	var crush: EffectAction = wolf.action_set.actions[2] as EffectAction
	slash.ap_cost = 1
	crush.ap_cost = 1
	var paid: bool = EffectExecutor._pay(wolf, slash, state) and EffectExecutor._pay(wolf, crush, state)
	var left: int = wolf.current_ap
	state.start_of_turn(wolf)
	TestFixtures.check(res, "a creature paying two attack rows spends 1 then 2 AP and starts over next turn",
		paid and left == 3 and state.get_cost(wolf, "Crush", 1) == 1,
		"%s %d %d" % [str(paid), left, state.get_cost(wolf, "Crush", 1)])

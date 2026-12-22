extends RefCounted

const MERCS := 20
const MAX_BYTES := 32768
const SEED := 5203
const OWED_BACKPAY := 9
const OWED_BONUS := 15


static func run(_host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	TestFixtures.new_game(11)
	SaveParts.clear()
	SaveParts.ensure()
	seed(SEED)
	var mercs: Array[MercenaryData] = _make_mercs()
	GameState.mercs.assign(mercs)
	_census(res)
	var restored: Dictionary = _merc_files(res, mercs)
	_owed(res, mercs, restored)
	_shared_rows(res, mercs, restored)
	_people(res, mercs, restored)
	_monster(res)
	_removed(res, mercs)
	return TestFixtures.summarize(res, "SAVE MERC")


static func _make_mercs() -> Array[MercenaryData]:
	var out: Array[MercenaryData] = []
	for i: int in MERCS:
		var merc: MercenaryData = MercGenerator.generate(i)
		merc.xp = 100 * (i % 5)
		LevelUpSystem.catch_up(merc)
		merc.campaign_states["Bleeding"] = 600 + i
		merc.max_hp_penalty = i % 3
		merc.armor_break = i % 2
		out.append(merc)
	for i: int in MERCS - 1:
		CampaignKnowledge.set_relation(out[i].merc_uid, out[i + 1].merc_uid, 3 + i % 5)
		CampaignKnowledge.learn(out[i].merc_uid, out[i + 1].merc_uid, "Brave")
	out[0].buddy_uid = out[1].merc_uid
	var row: WeaponData = DataManager.weapons.values()[0]
	out[0].equipped_weapon = row
	out[1].equipped_weapon = row
	ReturnPay.owe(out[2], "D31 08:00", ReturnPay.KIND_BACKPAY, OWED_BACKPAY)
	ReturnPay.owe(out[2], "Ridge Watch", ReturnPay.KIND_BONUS, OWED_BONUS)
	return out


static func _census(res: Dictionary) -> void:
	var problems := PackedStringArray()
	for script: Script in [MercenaryData, Battler, CharacterAppearance, WeaponData, ItemData, MercActionSet,
			ActionData, DecisionData, DecisionFacet]:
		problems.append_array(SaveWalk.census(script))
	for node: Node in [MercPool, CampaignKnowledge]:
		problems.append_array(SaveWalk.census(node.get_script()))
	TestFixtures.check(res, "census_clean", problems.is_empty(), ", ".join(problems))


static func _ctx(mercs: Array[MercenaryData]) -> SaveContext:
	var ctx := SaveContext.new()
	for merc: MercenaryData in mercs:
		ctx.mercs_by_uid[merc.merc_uid] = merc
	return ctx


#Pack, codec round trip, restore and pack again for every merc file; returns uid to restored merc.
static func _merc_files(res: Dictionary, mercs: Array[MercenaryData]) -> Dictionary:
	var ctx: SaveContext = _ctx(mercs)
	var back := SaveContext.new()
	var packed: Dictionary = {}
	var over: Array[String] = []
	var largest: Array = ["", 0]
	for merc: MercenaryData in mercs:
		var file := StringName("merc_%d" % merc.merc_uid)
		packed[file] = SaveParts.write_file(file, ctx)
		var size: int = SaveCodec.pack(packed[file]).size()
		if size > int(largest[1]):
			largest = [merc.merc_name, size]
		if size >= MAX_BYTES:
			over.append(merc.merc_name)
		SaveParts.read_file(file, SaveKit.round_trip(packed[file]), back)
	TestFixtures.check(res, "pack_problems_none", ctx.problems.is_empty(), ", ".join(ctx.problems))
	TestFixtures.check(res, "restore_problems_none", back.problems.is_empty(), ", ".join(back.problems))
	var room: int = MAX_BYTES - int(largest[1])
	TestFixtures.check(res, "merc_files_under_32kb", over.is_empty(), "largest %s %d bytes; headroom %d bytes (%.1f%%); over %s"
		% [largest[0], largest[1], room, 100.0 * room / MAX_BYTES, ", ".join(over)])
	var again := SaveContext.new()
	again.mercs_by_uid = back.mercs_by_uid
	for merc: MercenaryData in mercs:
		var file := StringName("merc_%d" % merc.merc_uid)
		var copy: MercenaryData = back.mercs_by_uid.get(merc.merc_uid)
		var diff: PackedStringArray = SaveKit.diff(packed[file], SaveParts.write_file(file, again)) \
			if copy != null else PackedStringArray(["not restored"])
		TestFixtures.check(res, "merc_%d_round_trip" % merc.merc_uid, diff.is_empty(), ", ".join(diff.slice(0, 3)))
	_gear(res, mercs, back.mercs_by_uid)
	return back.mercs_by_uid


#What a merc is owed and the item list behind it survive the save.
static func _owed(res: Dictionary, mercs: Array[MercenaryData], restored: Dictionary) -> void:
	var copy: MercenaryData = restored.get(mercs[2].merc_uid) as MercenaryData
	TestFixtures.check(res, "owed_items_round_trip", copy != null and copy != mercs[2]
		and copy.backpay == OWED_BACKPAY and copy.bonus_owed == OWED_BONUS
		and copy.owed_items == mercs[2].owed_items and copy.owed_items.size() == 2,
		"restored %s" % ("none" if copy == null else str(copy.owed_items)))


static func _gear(res: Dictionary, mercs: Array[MercenaryData], restored: Dictionary) -> void:
	var gear_bad: Array[String] = []
	var trait_bad: Array[String] = []
	var look_bad: Array[String] = []
	for merc: MercenaryData in mercs:
		var copy: MercenaryData = restored.get(merc.merc_uid)
		if copy == null:
			continue
		if _gear_key(merc) != _gear_key(copy):
			gear_bad.append(merc.merc_name)
		if copy.perks != merc.perks or copy.drawbacks != merc.drawbacks or copy.knowledges != merc.knowledges \
				or _path_names(copy) != _path_names(merc) or copy.tradition != merc.tradition:
			trait_bad.append(merc.merc_name)
		var look_a: Dictionary = merc.appearance.to_dict() if merc.appearance != null else {}
		var look_b: Dictionary = copy.appearance.to_dict() if copy.appearance != null else {}
		if not SaveKit.diff(look_a, look_b).is_empty() or (copy.appearance is CharacterAppearance) \
				!= (merc.appearance is CharacterAppearance):
			look_bad.append(merc.merc_name)
	TestFixtures.check(res, "gear_equal", gear_bad.is_empty(), ", ".join(gear_bad))
	TestFixtures.check(res, "traits_equal", trait_bad.is_empty(), ", ".join(trait_bad))
	TestFixtures.check(res, "appearance_equal", look_bad.is_empty(), ", ".join(look_bad))
	var plain: Array[String] = _set_names(ActionSheet.default_set())
	var rebuilt: bool = restored.values().all(func(m: MercenaryData) -> bool: return _action_names(m) == plain)
	TestFixtures.check(res, "action_set_rebuilt", rebuilt and not plain.is_empty())


static func _path_names(merc: MercenaryData) -> Array:
	return merc.lifepaths.map(func(row: LifepathData) -> String: return row.event_name if row != null else "")


static func _gear_key(merc: MercenaryData) -> String:
	var weapon: String = merc.equipped_weapon.item_name if merc.equipped_weapon != null else ""
	var armor: String = merc.equipped_armor.item_name if merc.equipped_armor != null else ""
	return "%s|%s|%d|%d" % [weapon, armor, merc.inventory.size(), merc.items.size()]


static func _shared_rows(res: Dictionary, mercs: Array[MercenaryData], restored: Dictionary) -> void:
	var a: MercenaryData = restored.get(mercs[0].merc_uid)
	var b: MercenaryData = restored.get(mercs[1].merc_uid)
	var same: bool = a != null and b != null and a.equipped_weapon == mercs[0].equipped_weapon \
		and b.equipped_weapon == a.equipped_weapon
	TestFixtures.check(res, "weapon_row_shared", same)
	var rows: bool = a != null and a.lifepaths.size() == mercs[0].lifepaths.size() and not a.lifepaths.is_empty()
	for i: int in a.lifepaths.size() if rows else 0:
		rows = rows and is_same(a.lifepaths[i], mercs[0].lifepaths[i])
	TestFixtures.check(res, "lifepath_rows_shared", rows)


#Pool, captives, roster order and knowledge through the people section.
static func _people(res: Dictionary, mercs: Array[MercenaryData], restored: Dictionary) -> void:
	MercPool.clear()
	MercPool.add(mercs[2])
	var captor: MercenaryData = MercGenerator.generate(0)
	captor.merc_uid = 0
	MercPool.add_captive(mercs[3], "Escort", "Rossade", "stamp", [captor], "Bandits")
	var next_uid: int = CampaignKnowledge._next_uid
	var ctx: SaveContext = _ctx(mercs)
	var packed: Dictionary = SaveParts.write_file(&"world", ctx)
	TestFixtures.check(res, "people_in_world", packed.has(&"people"))
	TestFixtures.check(res, "people_pack_problems_none", ctx.problems.is_empty(), ", ".join(ctx.problems))
	var order: Array = mercs.map(func(m: MercenaryData) -> int: return m.merc_uid)
	MercPool.clear()
	CampaignKnowledge.clear()
	CampaignKnowledge._next_uid = 0
	GameState.mercs.clear()
	var back := SaveContext.new()
	back.mercs_by_uid = restored
	SaveParts.read_file(&"world", SaveKit.round_trip(packed), back)
	TestFixtures.check(res, "people_restore_problems_none", back.problems.is_empty(), ", ".join(back.problems))
	var again := SaveContext.new()
	again.mercs_by_uid = restored
	var diff: PackedStringArray = SaveKit.diff(packed, SaveParts.write_file(&"world", again))
	TestFixtures.check(res, "people_round_trip", diff.is_empty(), ", ".join(diff.slice(0, 3)))
	TestFixtures.check(res, "next_uid_equal", CampaignKnowledge._next_uid == next_uid)
	var got: Array = GameState.mercs.map(func(m: MercenaryData) -> int: return m.merc_uid)
	TestFixtures.check(res, "roster_order_equal", got == order)
	TestFixtures.check(res, "pool_restored", MercPool.count() == 1 and MercPool.list()[0] == restored[mercs[2].merc_uid])
	var held: Dictionary = MercPool.captive_record(mercs[3].merc_uid)
	var crew: Array = held.get("crew", [])
	TestFixtures.check(res, "captive_restored", held.get("merc") == restored[mercs[3].merc_uid] \
		and crew.size() == 1 and crew[0] is MercenaryData and crew[0].merc_name == captor.merc_name, str(crew))
	TestFixtures.check(res, "captor_action_set_rebuilt", crew.size() == 1 \
		and _action_names(crew[0]) == _action_names(captor))
	var tokens: Array[String] = CampaignKnowledge.known(mercs[0].merc_uid, mercs[1].merc_uid)
	TestFixtures.check(res, "relations_equal", CampaignKnowledge.relation(mercs[0].merc_uid, mercs[1].merc_uid) \
		== 3 and tokens.size() == 1 and tokens[0] == "Brave")
	TestFixtures.check(res, "listed_mercs_complete", MercParts.all_mercs().has(restored[mercs[2].merc_uid]) \
		and MercParts.all_mercs().has(restored[mercs[3].merc_uid]))
	MercPool.clear()
	GameState.mercs.assign(mercs)


#A monster of a kind whose sheet action set differs from the default set round trips with that set.
static func _monster(res: Dictionary) -> void:
	var def: MonsterDef = _odd_def()
	var differs: bool = _set_names(def.action_set()) != _set_names(ActionSheet.default_set())
	TestFixtures.check(res, "monster_kind_set_differs", differs, def.kind)
	var beast: Monster = MonsterGenerator.generate(def, 3)
	var ctx := SaveContext.new()
	var packed: Dictionary = SaveKit.round_trip({"beast": SaveWalk.pack(beast, ctx)})
	var back: Variant = SaveWalk.restore(packed["beast"], ctx)
	var monster: Battler = back if back is Monster else null
	TestFixtures.check(res, "monster_action_set_rebuilt", monster != null and ctx.problems.is_empty() \
		and _action_names(monster) == _action_names(beast), "%s" % [_action_names(monster)])


#A monster kind whose sheet action set differs from the default set, so a default rebuild fails the check.
static func _odd_def() -> MonsterDef:
	var plain: Array[String] = _set_names(ActionSheet.default_set())
	for def: MonsterDef in MonsterSheet.defs():
		if _set_names(def.action_set()) != plain:
			return def
	return MonsterSheet.defs()[0]


static func _action_names(b: Battler) -> Array[String]:
	var none: Array[String] = []
	return _set_names(b.action_set) if b != null else none


static func _set_names(group: MercActionSet) -> Array[String]:
	var out: Array[String] = []
	if group != null:
		for action: ActionData in group.actions:
			out.append(action.action_name)
	return out


static func _removed(res: Dictionary, mercs: Array[MercenaryData]) -> void:
	var uid: int = mercs[5].merc_uid
	var file := StringName("merc_%d" % uid)
	TestFixtures.check(res, "roster_merc_has_file", SaveParts.files().has(file))
	GameState.remove_merc(uid, "test")
	TestFixtures.check(res, "removed_merc_has_no_file", not SaveParts.files().has(file))

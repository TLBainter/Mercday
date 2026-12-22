class_name SaveWalkTests

const PAIR_CLASSES: Array[StringName] = [&"CharacterAppearance", &"ApplicantData", &"BazaarItemData",
	&"CampaignData", &"CaptureData", &"FineData", &"LegalLocationData", &"OddJobData", &"OrderData",
	&"VacationPolicy"]
#The progress key that grows with the process clock, so two packs of one moment differ in it.
const CLOCK_KEY: String = "played_before_s"


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_plain(res)
	_case_fields(res)
	_case_shared(res)
	_case_refs(res)
	_case_mercs(res)
	_case_skip_keys(res)
	_case_object_keys(res)
	_case_nested_refs(res)
	_case_statics(res)
	_case_refusals(res)
	_case_census(res)
	_case_pairs(res)
	_case_real_merc(res)
	_case_registry(res)
	_case_family(res)
	_case_file_alone(res)
	SaveParts.clear()
	return TestFixtures.summarize(res, "SAVE WALK")


static func _case_plain(res: Dictionary) -> void:
	var ctx := SaveContext.new()
	var data: Dictionary = {"i": 1 << 40, "f": 0.1, &"s": &"tag", "v": Vector2i(3, 4), "p": PackedInt32Array([1, 2]),
		"nested": [{"a": [1, 2]}, "x"]}
	var packed: Variant = SaveWalk.pack(data, ctx)
	TestFixtures.check(res, "plain_pass_through", SaveKit.diff(data, packed).is_empty())
	TestFixtures.check(res, "plain_restore_equal", SaveKit.diff(data, SaveWalk.restore(packed, ctx)).is_empty())
	TestFixtures.check(res, "plain_no_problems", ctx.problems.is_empty(), "; ".join(ctx.problems))


static func _case_fields(res: Dictionary) -> void:
	var ctx := SaveContext.new()
	var obj := _fixture(7)
	obj.child = _fixture(8)
	obj.on_done = func() -> void: pass
	var packed: Dictionary = SaveWalk.pack(obj, ctx)
	TestFixtures.check(res, "class_tagged", packed.get("@class") == &"SaveWalkFixture" and packed.has("@id"))
	TestFixtures.check(res, "skip_not_packed", not packed.has("on_done") and not packed.has("cache"))
	var back: Variant = SaveWalk.restore(SaveKit.round_trip({"o": packed})["o"], SaveContext.new())
	TestFixtures.check(res, "class_restored", back is SaveWalkFixture)
	if not (back is SaveWalkFixture):
		return
	var got: SaveWalkFixture = back
	TestFixtures.check(res, "fields_equal", got.count == 7 and got.ratio == obj.ratio and got.tag == &"t7")
	TestFixtures.check(res, "nested_object", got.child != null and got.child.count == 8)
	TestFixtures.check(res, "typed_array_kept", got.names.is_typed() and got.names.get_typed_builtin() == TYPE_STRING
		and got.names == obj.names)
	TestFixtures.check(res, "typed_dict_kept", got.lookup.is_typed() and got.lookup.keys()[0] is StringName
		and got.lookup == obj.lookup)
	TestFixtures.check(res, "rng_state_kept", got.rng != null and got.rng.state == obj.rng.state
		and got.rng.randi() == obj.rng.randi())
	TestFixtures.check(res, "rng_packed_as_pair", packed["rng"] is Dictionary and (packed["rng"] as Dictionary).has("@rng"))
	var fresh := SaveWalkFixture.new()
	SaveWalk.restore_fields(fresh, {"count": 3, "unknown": 9}, SaveContext.new())
	TestFixtures.check(res, "unknown_key_ignored", fresh.count == 3 and fresh.ratio == 0.0)


static func _case_shared(res: Dictionary) -> void:
	var ctx := SaveContext.new()
	var obj := _fixture(1)
	var friend := _fixture(2)
	obj.friends.assign([friend, friend])
	var packed: Dictionary = SaveWalk.pack(obj, ctx)
	TestFixtures.check(res, "second_sight_same", (packed["friends"][1] as Dictionary).has("@same"))
	var back: SaveWalkFixture = SaveWalk.restore(packed, SaveContext.new())
	TestFixtures.check(res, "shared_restored_once", back.friends.size() == 2 and is_same(back.friends[0], back.friends[1]))
	TestFixtures.check(res, "typed_object_array_kept", back.friends.is_typed()
		and back.friends.get_typed_script() == SaveWalkFixture)


static func _case_refs(res: Dictionary) -> void:
	SaveRefs.rebuild()
	var key: Variant = DataManager.weapons.keys()[0] if not DataManager.weapons.is_empty() else ""
	var row: Object = DataManager.weapons.get(key)
	TestFixtures.check(res, "table_row_ref", SaveRefs.key_of(row) == ["weapons", key], str(SaveRefs.key_of(row)))
	var ctx := SaveContext.new()
	var obj := _fixture(1)
	obj.row = row
	var packed: Dictionary = SaveWalk.pack(obj, ctx)
	TestFixtures.check(res, "row_packed_as_ref", (packed["row"] as Dictionary).has("@ref"))
	var back: SaveWalkFixture = SaveWalk.restore(packed, ctx)
	TestFixtures.check(res, "row_restored_same", is_same(back.row, row))
	TestFixtures.check(res, "not_a_row_no_ref", SaveRefs.key_of(obj).is_empty())
	var gone := SaveContext.new()
	TestFixtures.check(res, "gone_row_null", SaveWalk.restore({"@ref": ["weapons", "no such weapon"]}, gone) == null
		and gone.problems.size() == 1)


static func _case_mercs(res: Dictionary) -> void:
	var merc := MercenaryData.new()
	merc.merc_uid = 41
	var ctx := SaveContext.new()
	ctx.mercs_by_uid[41] = merc
	var obj := _fixture(1)
	obj.merc = merc
	var packed: Dictionary = SaveWalk.pack(obj, ctx)
	TestFixtures.check(res, "listed_merc_ref", packed["merc"] == {"@merc": 41}, str(packed["merc"]))
	TestFixtures.check(res, "listed_merc_restored", is_same((SaveWalk.restore(packed, ctx) as SaveWalkFixture).merc, merc))
	var lost := SaveContext.new()
	TestFixtures.check(res, "missing_merc_null", SaveWalk.restore({"@merc": 9}, lost) == null and lost.problems.size() == 1)
	var loose := MercenaryData.new()
	obj.merc = loose
	var embedded: Dictionary = SaveWalk.pack(obj, SaveContext.new())
	TestFixtures.check(res, "unlisted_merc_embedded", (embedded["merc"] as Dictionary).get("@class") == &"MercenaryData")


static func _case_skip_keys(res: Dictionary) -> void:
	var merc := MercenaryData.new()
	merc.merc_uid = 42
	var ctx := SaveContext.new()
	ctx.mercs_by_uid[42] = merc
	var target := MercenaryData.new()
	merc.active_states = {"Bleeding": 2, "Prone": {"count": 1, "source": "trip"},
		"last_target": target, RangedPlanStore.KEY: {"weapon": null, "cell": Vector2i(3, 4), "round": 1}}
	var packed: Dictionary = SaveWalk.pack_fields(merc, ctx)
	var states: Dictionary = packed["active_states"]
	TestFixtures.check(res, "skip_keys_left_out", not states.has("last_target") and not states.has(RangedPlanStore.KEY),
		str(states.keys()))
	TestFixtures.check(res, "skip_keys_live_dict_kept",
		merc.active_states.has("last_target") and merc.active_states.size() == 4)
	var fresh := MercenaryData.new()
	SaveWalk.restore_fields(fresh, SaveKit.round_trip(packed), ctx)
	TestFixtures.check(res, "skip_keys_others_round_trip", fresh.active_states == {"Bleeding": 2,
		"Prone": {"count": 1, "source": "trip"}} and ctx.problems.is_empty(), str(fresh.active_states))
	TestFixtures.check(res, "skip_keys_census_clean", SaveWalk.census(Battler).is_empty()
		and SaveWalk.census(MercenaryData).is_empty())


static func _case_object_keys(res: Dictionary) -> void:
	var merc := MercenaryData.new()
	merc.merc_uid = 43
	var ctx := SaveContext.new()
	ctx.mercs_by_uid[43] = merc
	var row: Object = DataManager.weapons.values()[0] if not DataManager.weapons.is_empty() else null
	var obj := SaveWalkKeyFixture.new()
	obj.by_merc[merc] = 5
	obj.by_row[row] = [merc]
	var packed: Dictionary = SaveWalk.pack(obj, ctx)
	TestFixtures.check(res, "object_keys_as_pairs", (packed["by_merc"] as Dictionary).has("@pairs")
		and (packed["by_row"] as Dictionary).has("@pairs"), str(packed["by_merc"]))
	TestFixtures.check(res, "merc_key_as_merc", packed["by_merc"]["@pairs"][0][0] == {"@merc": 43})
	var back: SaveWalkKeyFixture = SaveWalk.restore(SaveKit.round_trip(packed), ctx)
	TestFixtures.check(res, "merc_key_restored", back != null and back.by_merc.size() == 1
		and is_same(back.by_merc.keys()[0], merc) and back.by_merc[merc] == 5)
	TestFixtures.check(res, "row_key_restored", back != null and back.by_row.has(row)
		and is_same((back.by_row[row] as Array)[0], merc))
	TestFixtures.check(res, "plain_keys_stay_plain", not (SaveWalk.pack({"a": 1, 2: 3}, ctx) as Dictionary).has("@pairs"))


static func _case_nested_refs(res: Dictionary) -> void:
	SaveRefs.rebuild()
	var cat: Variant = null
	for key: Variant in DataManager.lifepaths_by_category:
		if not (DataManager.lifepaths_by_category[key] as Array).is_empty():
			cat = key
			break
	TestFixtures.check(res, "nested_table_has_rows", cat != null)
	if cat == null:
		return
	var row: Object = DataManager.lifepaths_by_category[cat][0]
	var ref: Array = SaveRefs.key_of(row)
	TestFixtures.check(res, "nested_row_ref", not ref.is_empty() and is_same(SaveRefs.find(ref), row), str(ref))
	TestFixtures.check(res, "nested_ref_by_name", ref.size() == 3 and ref[2] is String
		and ref[2] == (row as LifepathData).event_name, str(ref))
	TestFixtures.check(res, "nested_name_gone_null",
		SaveRefs.find(["lifepaths_by_category", cat, "no such lifepath"]) == null)
	TestFixtures.check(res, "nested_path_found", is_same(SaveRefs.find(["lifepaths_by_category", cat, 0]), row))
	TestFixtures.check(res, "nested_path_out_of_range", SaveRefs.find(["lifepaths_by_category", cat, 1 << 20]) == null)
	var obj := _fixture(1)
	obj.row = row
	var back: SaveWalkFixture = SaveWalk.restore(SaveKit.round_trip(SaveWalk.pack(obj, SaveContext.new())),
		SaveContext.new())
	TestFixtures.check(res, "nested_row_restored_same", back != null and is_same(back.row, row))


static func _case_statics(res: Dictionary) -> void:
	SaveWalkKeyFixture.tally = 7
	SaveWalkKeyFixture.marks.assign(["a", "b"])
	var packed: Dictionary = SaveWalk.pack_statics(SaveWalkKeyFixture, SaveContext.new())
	TestFixtures.check(res, "statics_packed", packed == {&"tally": 7, &"marks": ["a", "b"]}, str(packed))
	SaveWalkKeyFixture.tally = 0
	SaveWalkKeyFixture.marks.clear()
	SaveWalk.restore_statics(SaveWalkKeyFixture, SaveKit.round_trip(packed), SaveContext.new())
	var marks: Array[String] = ["a", "b"]
	TestFixtures.check(res, "statics_restored", SaveWalkKeyFixture.tally == 7 and SaveWalkKeyFixture.marks == marks)
	SaveWalkKeyFixture.tally = 0
	SaveWalkKeyFixture.marks.clear()


static func _case_refusals(res: Dictionary) -> void:
	var ctx := SaveContext.new()
	TestFixtures.check(res, "callable_not_packed",
		SaveWalk.pack(func() -> void: pass, ctx) == null and ctx.problems.size() == 1)
	var node := Node.new()
	TestFixtures.check(res, "node_not_packed", SaveWalk.pack(node, ctx) == null and ctx.problems.size() == 2)
	node.free()
	TestFixtures.check(res, "builtin_resource_refused", SaveWalk.pack(Image.create(1, 1, false, Image.FORMAT_L8), ctx)
		== null and ctx.problems.size() == 3)
	var gone := SaveContext.new()
	TestFixtures.check(res, "gone_class_null", SaveWalk.restore({"@class": &"NoSuchClass", "@id": 1}, gone) == null
		and gone.problems.size() == 1)
	var args := SaveContext.new()
	var packed: Dictionary = SaveWalk.pack(SaveWalkBadFixture.new(3), args)
	TestFixtures.check(res, "init_args_reported", SaveWalk.restore(packed, args) == null
		and "; ".join(args.problems).contains("_init"), "; ".join(args.problems))


static func _case_census(res: Dictionary) -> void:
	TestFixtures.check(res, "census_clean_fixture", SaveWalk.census(SaveWalkFixture).is_empty(),
		"; ".join(SaveWalk.census(SaveWalkFixture)))
	var bad: String = "; ".join(SaveWalk.census(SaveWalkBadFixture))
	TestFixtures.check(res, "census_unlisted_callable", bad.contains("on_done"), bad)
	TestFixtures.check(res, "census_unlisted_builtin", bad.contains(".picture cannot"), bad)
	TestFixtures.check(res, "census_skip_names_no_var", bad.contains("gone"), bad)
	TestFixtures.check(res, "census_node_script_class", bad.contains("input"), bad)
	TestFixtures.check(res, "census_callable_array", bad.contains("hooks"), bad)
	TestFixtures.check(res, "census_signal_array", bad.contains("events"), bad)
	TestFixtures.check(res, "census_rid_array", bad.contains("handles"), bad)
	TestFixtures.check(res, "census_export_array", bad.contains(".pictures cannot"), bad)
	TestFixtures.check(res, "census_typed_dictionary", bad.contains("by_name"), bad)
	TestFixtures.check(res, "census_pair_and_skip", "; ".join(SaveWalk.census(SaveWalkBothFixture)).contains("pair"))
	var statics := GDScript.new()
	statics.source_code = "extends RefCounted
static var hook: Callable
static var count: int = 0
"
	statics.reload()
	var lines: PackedStringArray = SaveWalk.census(statics)
	TestFixtures.check(res, "census_static_callable", lines.size() == 1 and lines[0].contains(".hook cannot"),
		"; ".join(lines))


static func _case_pairs(res: Dictionary) -> void:
	var pair := SaveWalkPairFixture.new()
	pair.level = 4
	pair.title = "Captain"
	var packed: Dictionary = SaveWalk.pack(pair, SaveContext.new())
	TestFixtures.check(res, "pair_used", packed.has("@pair") and not packed.has("level"))
	var back: Variant = SaveWalk.restore(SaveKit.round_trip(packed), SaveContext.new())
	TestFixtures.check(res, "pair_round_trip", back is SaveWalkPairFixture and (back as SaveWalkPairFixture).level == 4
		and (back as SaveWalkPairFixture).title == "Captain")
	var fill := SaveWalkFillFixture.new()
	fill.level = 6
	fill.title = "Sergeant"
	var ctx := SaveContext.new()
	var filled: Variant = SaveWalk.restore(SaveKit.round_trip(SaveWalk.pack(fill, SaveContext.new())), ctx)
	TestFixtures.check(res, "instance_pair_round_trip", filled is SaveWalkFillFixture and ctx.problems.is_empty()
		and (filled as SaveWalkFillFixture).level == 6 and (filled as SaveWalkFillFixture).title == "Sergeant")
	var gone := SaveContext.new()
	SaveWalk.restore({"@class": "SaveWalkVoidFixture", "@id": 1, "@pair": {}}, gone)
	TestFixtures.check(res, "pair_without_object_reported", gone.problems.size() == 1
		and gone.problems[0].contains("gave no object"), "; ".join(gone.problems))
	var needy := SaveContext.new()
	SaveWalk.restore({"@class": "SaveWalkArgsFixture", "@id": 1, "@pair": {"level": 2}}, needy)
	TestFixtures.check(res, "pair_needing_init_arguments_reported", needy.problems.size() == 1
		and needy.problems[0].contains("needs _init arguments"), "; ".join(needy.problems))
	var flagged: Array[String] = []
	for cls: StringName in PAIR_CLASSES:
		var script: GDScript = _script_of(cls)
		if script == null or not SaveWalk.census(script).is_empty():
			flagged.append(cls)
	TestFixtures.check(res, "project_pairs_clean", flagged.is_empty(),
		TestFixtures.detail(flagged, PAIR_CLASSES.size(), "pair classes"))
	var partial: Array[String] = []
	for cls: StringName in PAIR_CLASSES:
		var script: GDScript = _script_of(cls)
		if script == null:
			continue
		var full: Object = _seeded_merc().appearance if cls == &"CharacterAppearance" else _filled(script)
		var again: Object = SaveWalk.from_pair(script, full.call("to_dict"))
		var lost: PackedStringArray = SaveKit.diff(SaveWalk.pack_fields(full, SaveContext.new()),
			SaveWalk.pack_fields(again, SaveContext.new()))
		if not lost.is_empty():
			partial.append("%s %s" % [cls, ", ".join(lost.slice(0, 3))])
	TestFixtures.check(res, "project_pairs_full", partial.is_empty(), "; ".join(partial))


static func _case_real_merc(res: Dictionary) -> void:
	var merc: MercenaryData = _seeded_merc()
	var ctx := SaveContext.new()
	var packed: Dictionary = SaveWalk.pack_fields(merc, ctx)
	TestFixtures.check(res, "merc_pack_no_problems", ctx.problems.is_empty(), "; ".join(ctx.problems.slice(0, 3)))
	var through: Dictionary = SaveKit.round_trip(packed)
	TestFixtures.check(res, "merc_codec_round_trip", not through.is_empty() and SaveKit.diff(packed, through).is_empty())
	var fresh := MercenaryData.new()
	var back := SaveContext.new()
	SaveWalk.restore_fields(fresh, through, back)
	var again: Dictionary = SaveWalk.pack_fields(fresh, SaveContext.new())
	var gaps: PackedStringArray = SaveKit.diff(packed, again)
	TestFixtures.check(res, "merc_packs_equal", gaps.is_empty() and back.problems.is_empty(), "; ".join(gaps.slice(0, 3)))
	ContractResourceBuilder.build_all()
	var contract: ContractData = ContractGenerator.generate()
	TestFixtures.check(res, "contract_generated", contract != null)
	if contract == null:
		return
	var run: ContractRun = ContractRun.make(contract, [merc] as Array[MercenaryData], Callable())
	ContractManager.depart(run)
	var classes: Dictionary = {}
	var contract_ctx := SaveContext.new()
	_embedded(packed, classes)
	_embedded(SaveWalk.pack_fields(run.contract, contract_ctx), classes)
	TestFixtures.check(res, "contract_pack_no_problems", contract_ctx.problems.is_empty(),
		"; ".join(contract_ctx.problems.slice(0, 3)))
	var flagged: Array[String] = []
	for cls: StringName in classes:
		var script: GDScript = _script_of(cls)
		if script == null or not SaveWalk.census(script).is_empty():
			flagged.append(cls)
	TestFixtures.check(res, "embedded_classes_census_clean", flagged.is_empty(),
		TestFixtures.detail(flagged, classes.size(), "embedded classes"))
	var paths: Array[String] = []
	for cls: StringName in classes:
		var script: GDScript = _script_of(cls)
		paths.append(script.resource_path if script != null else str(cls))
	paths.sort()
	TestFixtures.check(res, "embedded_class_paths", not paths.is_empty(), ", ".join(paths))


static func _case_registry(res: Dictionary) -> void:
	SaveParts.clear()
	SaveParts.register(&"onboarding", func(_c: SaveContext) -> Dictionary: return {}, func(_d: Dictionary,
		_c: SaveContext) -> void: pass)
	SaveParts.ensure()
	var want: Array[StringName] = []
	for row: Array in SaveParts.ORDER:
		want.append(row[0])
	var ids: Array[StringName] = SaveParts.ids()
	TestFixtures.check(res, "ids_in_restore_order", ids.slice(0, want.size()) == want, str(ids))
	TestFixtures.check(res, "early_id_after_order", ids.size() == want.size() + 1 and ids[-1] == &"onboarding")
	SaveParts.ensure()
	TestFixtures.check(res, "ensure_idempotent", SaveParts.ids() == ids)
	var named: bool = true
	for row: Array in SaveParts.ORDER:
		named = named and (row[1] != &"" or row[0] == &"merc_")
	TestFixtures.check(res, "every_section_names_file", named)
	SaveParts.register(&"clock", func(_c: SaveContext) -> Dictionary: return {"m": 1}, func(_d: Dictionary,
		_c: SaveContext) -> void: pass, &"world")
	SaveParts.register(&"clock", func(_c: SaveContext) -> Dictionary: return {"m": 2}, func(_d: Dictionary,
		_c: SaveContext) -> void: pass, &"world")
	TestFixtures.check(res, "repeat_register_keeps_place", SaveParts.ids() == ids)
	var world: Dictionary = SaveParts.write_file(&"world", SaveContext.new())
	TestFixtures.check(res, "repeat_register_replaces", world.get(&"clock") == {"m": 2} and world.has(&"people")
		and world.size() == 2, str(world.keys()))
	SaveParts.register(&"extra", func(_c: SaveContext) -> Dictionary: return {}, func(_d: Dictionary,
		_c: SaveContext) -> void: pass)
	TestFixtures.check(res, "new_id_appended", SaveParts.ids()[-1] == &"extra")
	var seen: Array = []
	SaveParts.register(&"weather", func(_c: SaveContext) -> Dictionary: return {"w": 1}, func(d: Dictionary,
		_c: SaveContext) -> void: seen.append(d), &"map")
	SaveParts.read_file(&"map", {&"stray": {"x": 1}}, SaveContext.new())
	TestFixtures.check(res, "unregistered_section_skipped", seen.is_empty())
	SaveParts.read_file(&"map", {&"weather": {"w": 5}, &"stray": 1}, SaveContext.new())
	TestFixtures.check(res, "registered_section_read", seen == [{"w": 5}])


static func _case_family(res: Dictionary) -> void:
	var got: Array = []
	SaveParts.register_family(&"merc_", func() -> Array: return [3, 41],
		func(key: String, _c: SaveContext) -> Dictionary: return {"uid": key},
		func(key: String, d: Dictionary, _c: SaveContext) -> void: got.append([key, d]))
	var files: Array[StringName] = SaveParts.files()
	TestFixtures.check(res, "family_expanded", files.has(&"merc_3") and files.has(&"merc_41"), str(files))
	TestFixtures.check(res, "family_after_guild", files.find(&"merc_3") > files.find(&"world")
		and files.find(&"merc_3") < files.find(&"map"), str(files))
	var data: Dictionary = SaveParts.write_file(&"merc_41", SaveContext.new())
	TestFixtures.check(res, "family_write", data == {&"merc_41": {"uid": "41"}}, str(data))
	SaveParts.read_file(&"merc_41", data, SaveContext.new())
	TestFixtures.check(res, "family_read", got == [["41", {"uid": "41"}]], str(got))
	TestFixtures.check(res, "shared_ids_per_section", _section_ids_restart())


static func _case_file_alone(res: Dictionary) -> void:
	var counter: Array[int] = [0]
	SaveParts.register(&"board", func(_c: SaveContext) -> Dictionary: return {"n": counter[0]},
		func(_d: Dictionary, _c: SaveContext) -> void: pass, &"contracts")
	var full: Dictionary = {}
	var ctx := SaveContext.new()
	for file: StringName in SaveParts.files():
		full[file] = SaveParts.write_file(file, ctx)
	var bad: Array[String] = []
	for file: StringName in SaveParts.files():
		if SaveKit.diff(_without_clock(full[file]), _without_clock(SaveParts.write_file(file, SaveContext.new()))).size() > 0:
			bad.append(str(file))
	TestFixtures.check(res, "file_alone_equal", bad.is_empty() and full.size() == SaveParts.files().size(),
		TestFixtures.detail(bad, full.size(), "files"))


static func _without_clock(pack: Dictionary) -> Dictionary:
	for section: Variant in pack:
		if pack[section] is Dictionary:
			(pack[section] as Dictionary).erase(CLOCK_KEY)
	return pack


#Two sections of one file each pack an object first, so each section numbers it 1.
static func _section_ids_restart() -> bool:
	var obj := _fixture(1)
	SaveParts.register(&"people", func(c: SaveContext) -> Dictionary: return SaveWalk.pack({"o": obj}, c),
		func(_d: Dictionary, _c: SaveContext) -> void: pass, &"world")
	SaveParts.register(&"clock", func(c: SaveContext) -> Dictionary: return SaveWalk.pack({"o": obj}, c),
		func(_d: Dictionary, _c: SaveContext) -> void: pass, &"world")
	var data: Dictionary = SaveParts.write_file(&"world", SaveContext.new())
	return data[&"clock"]["o"]["@id"] == 1 and data[&"people"]["o"]["@id"] == 1


static func _fixture(n: int) -> SaveWalkFixture:
	var obj := SaveWalkFixture.new()
	obj.count = n
	obj.ratio = n / 3.0
	obj.tag = StringName("t%d" % n)
	obj.names.assign(["a%d" % n, "b"])
	obj.lookup[StringName("k%d" % n)] = n
	obj.rng = RandomNumberGenerator.new()
	obj.rng.seed = 1000 + n
	obj.rng.randi()
	return obj


static func _seeded_merc() -> MercenaryData:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4177
	Rng.push(rng)
	var merc: MercenaryData = MercGenerator.generate(3)
	Rng.pop()
	return merc


static func _script_of(cls: StringName) -> GDScript:
	for row: Dictionary in ProjectSettings.get_global_class_list():
		if row["class"] == cls:
			return load(row["path"]) as GDScript
	return null


#A new instance with its plain script variables moved off their defaults, so a pair that drops a field shows.
#A text field with a default keeps it, since such fields hold one of a fixed set of words.
static func _filled(script: GDScript) -> Object:
	var obj: Object = script.new()
	for prop: Dictionary in obj.get_property_list():
		if not (int(prop["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var name: String = prop["name"]
		var now: Variant = obj.get(name)
		match typeof(now):
			TYPE_INT:
				obj.set(name, int(now) + 7)
			TYPE_FLOAT:
				obj.set(name, float(now) + 0.5)
			TYPE_BOOL:
				obj.set(name, not bool(now))
			TYPE_STRING, TYPE_STRING_NAME:
				if str(now).is_empty():
					obj.set(name, "probe")
			TYPE_ARRAY:
				var arr: Array = (now as Array).duplicate()
				var item: Variant = _sample(arr.get_typed_builtin() if arr.is_typed() else TYPE_STRING)
				if item != null:
					arr.append(item)
					obj.set(name, arr)
			TYPE_DICTIONARY:
				var dict: Dictionary = (now as Dictionary).duplicate()
				var key: Variant = _sample(dict.get_typed_key_builtin() if dict.is_typed_key() else TYPE_STRING)
				var value: Variant = _sample(dict.get_typed_value_builtin() if dict.is_typed_value() else TYPE_INT)
				if key != null and value != null:
					dict[key] = value
					obj.set(name, dict)
	return obj


static func _sample(type: int) -> Variant:
	match type:
		TYPE_INT:
			return 3
		TYPE_FLOAT:
			return 2.5
		TYPE_BOOL:
			return true
		TYPE_STRING:
			return "probe"
		TYPE_STRING_NAME:
			return &"probe"
	return null


static func _embedded(value: Variant, out: Dictionary) -> void:
	if value is Array:
		for item: Variant in value:
			_embedded(item, out)
	elif value is Dictionary:
		if (value as Dictionary).has("@class"):
			out[StringName(value["@class"])] = true
		for key: Variant in value:
			_embedded(value[key], out)

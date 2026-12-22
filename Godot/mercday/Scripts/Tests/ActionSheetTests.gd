class_name ActionSheetTests

#Actions.tsv token parsers, the facet factory, row parsing, set building, the writer round trips,
#the shipped sheet against the merc default set snapshot, special arm costs read from the rows,
#and the rule row values the engine reads.
#Run: godot --headless --path . -- --action-sheet-tests


const FIXTURE_SET: String = "sheet_fixture"
#Fields left out of a description while zero, so rows that never set them keep their snapshot lines.
const ZERO_OMITTED: Array[String] = ["mp_cost"]
const FALSE_OMITTED: Array[String] = ["dive", "charge", "shapeshift", "once_per_respite"]
#Row position on the sheet, not row content.
const UNCOMPARED: Array[String] = ["sheet_index"]


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_cost(res)
	_case_target(res)
	_case_require_flags(res)
	_case_facet_tokens(res)
	_case_facet_factory(res)
	_case_roll(res)
	_case_damage(res)
	_case_inflict(res)
	_case_remove(res)
	_case_row_errors(res)
	_case_effect_row_errors(res)
	_case_sheet_sets(res)
	_case_sheet_errors(res)
	_case_round_trip(res)
	_case_effect_round_trip(res)
	_case_snapshot(res)
	_case_special_cost(res)
	_case_state_gates(res)
	_case_creature_rows(res)
	_case_mp_cost(res)
	_case_mp_gate(res)
	_case_held_target(res)
	_case_holds_grapple(res)
	RuleRowTests.run(res)
	ActionSheet.reset()
	return TestFixtures.summarize(res, "ACTION SHEET")


static func _case_cost(res: Dictionary) -> void:
	var c: Dictionary = ActionTokens.parse_cost("ap:3:attack")
	TestFixtures.check(res, "cost attack base", c["ap_cost"] == 3 and c["ap_cost_mode"] == "attack_base"
		and c["errors"].is_empty(), str(c))
	c = ActionTokens.parse_cost("AP:2:Move")
	TestFixtures.check(res, "cost move base any case", c["ap_cost"] == 2 and c["ap_cost_mode"] == "move_base", str(c))
	c = ActionTokens.parse_cost("ap:1 | ep:1")
	TestFixtures.check(res, "cost ap and ep", c["ap_cost"] == 1 and c["ep_cost"] == 1 and c["ap_cost_mode"] == "fixed",
		str(c))
	c = ActionTokens.parse_cost("")
	TestFixtures.check(res, "cost blank", c["ap_cost"] == 0 and c["ep_cost"] == 0 and c["errors"].is_empty(), str(c))
	for bad: String in ["ap:x", "ap:2:fly", "hp:1", "ep:1:attack", "ap", "ap:2:", "ap:2|ap:3:attack", "ep:1|ep:2"]:
		c = ActionTokens.parse_cost(bad)
		TestFixtures.check(res, "cost error " + bad, c["errors"].size() == 1, str(c["errors"]))


static func _case_target(res: Dictionary) -> void:
	var t: Dictionary = ActionTokens.parse_target("mode:current_or_best")
	TestFixtures.check(res, "target engine mode", t["mode"] == "current_or_best" and t["errors"].is_empty(), str(t))
	t = ActionTokens.parse_target("")
	TestFixtures.check(res, "target blank is none", t["mode"] == "none" and t["pick"] == "", str(t))
	t = ActionTokens.parse_target("point|seen|range:12|area:sphere:4|allies_hit:no")
	TestFixtures.check(res, "target area point", t["pick"] == "point" and t["seen"] and t["range"] == 12
		and is_equal_approx(float(t["area"]["diameter"]), 4.0) and not t["allies_hit"] and t["errors"].is_empty(), str(t))
	t = ActionTokens.parse_target("enemy:1|seen|reach:1")
	TestFixtures.check(res, "target enemy reach", t["pick"] == "enemy" and t["count"] == 1 and t["reach"] == "1"
		and t["allies_hit"], str(t))
	t = ActionTokens.parse_target("self|area:sphere:3|area_from:self|reach:weapon")
	TestFixtures.check(res, "target self burst", t["pick"] == "self" and t["area_from"] == "self"
		and t["reach"] == "weapon", str(t))
	for bad: String in ["mode:sideways", "enemy:0", "range:far", "area:hex:3", "allies_hit:maybe", "wobble",
			"mode:mover|enemy:1", "enemy:1|seen:no", "self|enemy:2", "point|self", "range:-5", "reach:-2",
			"enemy:1|area_from:self", "enemy:1|allies_hit:no"]:
		t = ActionTokens.parse_target(bad)
		TestFixtures.check(res, "target error " + bad, t["errors"].size() == 1, str(t["errors"]))
	for flat: String in ["point|area:sphere:0", "point|area:sphere:-4"]:
		t = ActionTokens.parse_target(flat)
		TestFixtures.check(res, "target area diameter " + flat, t["errors"] == ["Target area diameter must be above 0"]
			and (t["area"] as Dictionary).is_empty(), str(t["errors"]))


static func _case_require_flags(res: Dictionary) -> void:
	var r: Dictionary = ActionTokens.parse_require("movement_blocked:no | weapon_is_ranged:YES")
	TestFixtures.check(res, "require bools", r["require"] == {"movement_blocked": false, "weapon_is_ranged": true}
		and r["errors"].is_empty(), str(r))
	r = ActionTokens.parse_require("enemy_adjacent|x:maybe")
	TestFixtures.check(res, "require errors", r["errors"].size() == 2 and r["require"].is_empty(), str(r["errors"]))
	var f: Dictionary = ActionTokens.parse_flags("Draw From Inventory")
	TestFixtures.check(res, "flag draw from inventory", f["draw_from_inventory"] and f["errors"].is_empty(), str(f))
	f = ActionTokens.parse_flags("fly")
	TestFixtures.check(res, "flag error", f["errors"].size() == 1 and not f["draw_from_inventory"], str(f))
	var e: Dictionary = ActionTokens.parse_enabled("false")
	TestFixtures.check(res, "enabled false", e["value"] == false and e["errors"].is_empty(), str(e))
	e = ActionTokens.parse_enabled("")
	TestFixtures.check(res, "enabled blank true", e["value"] == true, str(e))
	e = ActionTokens.parse_enabled("sometimes")
	TestFixtures.check(res, "enabled error", e["errors"].size() == 1, str(e))
	TestFixtures.check(res, "priority error", ActionTokens.parse_priority("high")["errors"].size() == 1, "high")
	TestFixtures.check(res, "threshold zero", is_equal_approx(float(ActionTokens.parse_threshold("0")["value"]), 0.0), "0")
	TestFixtures.check(res, "kind error", ActionTokens.parse_kind("dance")["errors"].size() == 1, "dance")
	TestFixtures.check(res, "sets list", ActionTokens.parse_sets("Default, Giant Spider,default")
		== ["default", "giant_spider"], str(ActionTokens.parse_sets("Default, Giant Spider,default")))
	var react: Dictionary = ActionTokens.parse_react("Merc Falls")
	TestFixtures.check(res, "react to trigger", react["is_reactive"] and react["trigger"] == "merc_falls", str(react))


static func _case_facet_tokens(res: Dictionary) -> void:
	var p: Dictionary = ActionTokens.parse_facets("CtxFlag:req:inv:key=movement_blocked | HpRatio:inv:w=0.7")
	var facets: Array = p["facets"]
	TestFixtures.check(res, "facet tokens count", facets.size() == 2 and p["errors"].is_empty(), str(p))
	if facets.size() == 2:
		TestFixtures.check(res, "facet token flags", facets[0]["class"] == "CtxFlag" and facets[0]["required"]
			and facets[0]["invert"] and facets[0]["exports"] == {"key": "movement_blocked"}, str(facets[0]))
		TestFixtures.check(res, "facet token weight", facets[1]["class"] == "HpRatio" and not facets[1]["required"]
			and is_equal_approx(float(facets[1]["weight"]), 0.7), str(facets[1]))
	for bad: String in ["CtxFlag:bogus", ":req", "HpRatio:w=heavy", "CtxFlag:=x"]:
		p = ActionTokens.parse_facets(bad)
		TestFixtures.check(res, "facet token error " + bad, p["errors"].size() == 1 and p["facets"].is_empty(),
			str(p["errors"]))


static func _case_facet_factory(res: Dictionary) -> void:
	for spelled: String in ["CtxFlag", "CtxFlagFacet", "ctxflag"]:
		TestFixtures.check(res, "facet lookup " + spelled, FacetFactory.lookup(spelled).get("class", "") == "CtxFlagFacet",
			str(FacetFactory.lookup(spelled)))
	TestFixtures.check(res, "facet lookup base class refused", FacetFactory.lookup("DecisionFacet").is_empty(), "")
	var b: Dictionary = _build_one("CtxFlag:req:inv:key=movement_blocked")
	var facet: DecisionFacet = b["facet"]
	TestFixtures.check(res, "facet build ctx flag", facet is CtxFlagFacet and facet.is_required and facet.invert
		and (facet as CtxFlagFacet).key == "movement_blocked", str(b["errors"]))
	b = _build_one("EnemyDistance:close_is_high=no:w=2.0")
	facet = b["facet"]
	TestFixtures.check(res, "facet build bool export", facet is EnemyDistanceFacet
		and not (facet as EnemyDistanceFacet).close_is_high and is_equal_approx(facet.weight, 2.0), str(b["errors"]))
	b = _build_one("WeaponType:req:require_ranged=yes")
	facet = b["facet"]
	TestFixtures.check(res, "facet build weapon type", facet is WeaponTypeFacet
		and (facet as WeaponTypeFacet).require_ranged and (facet as WeaponTypeFacet).require_drawn, str(b["errors"]))
	b = _build_one("AnyState:req:inv:states=Grappled,Terrified")
	facet = b["facet"]
	var states: PackedStringArray = (facet as AnyStateFacet).states if facet is AnyStateFacet else PackedStringArray()
	TestFixtures.check(res, "facet build string list", states == PackedStringArray(["Grappled", "Terrified"]), str(states))
	b = _build_one("AnyState:req")
	facet = b["facet"]
	TestFixtures.check(res, "facet build empty list", facet is AnyStateFacet and (facet as AnyStateFacet).states.is_empty(),
		str(b["errors"]))
	for bad: String in ["Nope:req", "CtxFlag:colour=red", "EnemyDistance:close_is_high=maybe", "CtxFlag:weight=2"]:
		b = _build_one(bad)
		TestFixtures.check(res, "facet build error " + bad, b["facet"] == null and b["errors"].size() == 1,
			str(b["errors"]))
	var written: DecisionFacet = _build_one("EnemyDistance:req:inv:w=0.75:close_is_high=no")["facet"]
	TestFixtures.check(res, "facet token writer", ActionTokenWriter.facet_token(written)
		== "EnemyDistance:req:inv:w=0.75:close_is_high=no", ActionTokenWriter.facet_token(written))


static func _build_one(token: String) -> Dictionary:
	var specs: Array = ActionTokens.parse_facets(token)["facets"]
	if specs.size() != 1:
		return {"facet": null, "errors": ["token unreadable"]}
	return FacetFactory.build(specs[0])


static func _case_roll(res: Dictionary) -> void:
	var r: Dictionary = ActionTokens.parse_roll("check:Dexterity,Vigor:melee_accuracy|circ:Attack (Dexterity),Attack (Vigor)"
		+ "|defense:defend,dodge")
	TestFixtures.check(res, "roll check", r["mode"] == "check" and r["stats"] == ["dexterity", "vigor"]
		and r["formula"] == "melee_accuracy" and r["circ"] == ["Attack (Dexterity)", "Attack (Vigor)"]
		and r["defense"] == ["defend", "dodge"] and r["errors"].is_empty(), str(r))
	r = ActionTokens.parse_roll("check:cognition:ranged_accuracy|avoid:avoid_aoe|defense:none")
	TestFixtures.check(res, "roll area", r["avoid"] == "avoid_aoe" and (r["defense"] as Array).is_empty(), str(r))
	r = ActionTokens.parse_roll("weapon")
	TestFixtures.check(res, "roll weapon", r["mode"] == "weapon" and r["defense"] == ["defend", "dodge"], str(r))
	r = ActionTokens.parse_roll("vs:vigor:15")
	TestFixtures.check(res, "roll opposed", r["mode"] == "vs" and r["formula"] == "15", str(r))
	r = ActionTokens.parse_roll("check:dex,VGR:15")
	TestFixtures.check(res, "roll stat aliases", r["stats"] == ["dexterity", "vigor"] and r["errors"].is_empty(), str(r))
	for bad: String in ["weapon|auto", "check:vigor", "defense:parry", "luck", "avoid", "check:vigr:15",
			"vs:dex,wobble:15"]:
		r = ActionTokens.parse_roll(bad)
		TestFixtures.check(res, "roll error " + bad, r["errors"].size() == 1, str(r["errors"]))


static func _case_damage(res: Dictionary) -> void:
	var d: Dictionary = ActionTokens.parse_damage("dmg:success+1d6:Lacerate")
	var terms: Array = d["packets"][0]["terms"] if d["packets"].size() == 1 else []
	TestFixtures.check(res, "damage success plus dice", terms.size() == 2 and terms[0]["atom"]["kind"] == "success"
		and terms[1]["atom"] == {"kind": "dice", "count": 1, "sides": 6} and d["packets"][0]["type"] == "Lacerate", str(d))
	d = ActionTokens.parse_damage("dmg:max(VGR,DEX)/2:Strike")
	terms = d["packets"][0]["terms"] if d["packets"].size() == 1 else []
	TestFixtures.check(res, "damage higher of over two", terms.size() == 1 and terms[0]["atom"]["kind"] == "max"
		and terms[0]["atom"]["a"]["stat"] == "vigor" and terms[0]["atom"]["b"]["stat"] == "dexterity"
		and terms[0]["div"] == {"kind": "int", "value": 2}, str(d))
	d = ActionTokens.parse_damage("dmg:3d6+min(CGN,WIL):Fire | dmg:weapon:Weapon")
	TestFixtures.check(res, "damage two packets", d["packets"].size() == 2 and d["packets"][1]["type"] == "weapon"
		and d["packets"][0]["terms"][1]["atom"]["kind"] == "min" and d["errors"].is_empty(), str(d))
	d = ActionTokens.parse_damage("dmg:LVL/10-1:Toxic")
	terms = d["packets"][0]["terms"] if d["packets"].size() == 1 else []
	TestFixtures.check(res, "damage signed terms", terms.size() == 2 and terms[0]["atom"]["stat"] == "level"
		and terms[1]["sign"] == -1 and terms[1]["atom"]["value"] == 1, str(d))
	d = ActionTokens.parse_damage("dmg:-2+vig+cog+size:Strike")
	TestFixtures.check(res, "damage aliases and leading minus", d["errors"].is_empty()
		and d["packets"][0]["terms"][0]["sign"] == -1 and d["packets"][0]["terms"][2]["atom"]["stat"] == "cognition", str(d))
	for bad: String in ["dmg:2x6:Fire", "dmg:max(VGR):Fire", "dmg:1d6", "dmg:(1:Fire", "dmg:0d6:Fire", "hit:1:Fire",
			"dmg:luck:Fire", "dmg:1+:Fire"]:
		d = ActionTokens.parse_damage(bad)
		TestFixtures.check(res, "damage error " + bad, d["errors"].size() == 1 and d["packets"].is_empty(),
			str(d["errors"]))


static func _case_inflict(res: Dictionary) -> void:
	var p: Dictionary = ActionTokens.parse_inflict("inflict:Poisoned:resist:vigor:2:retry:end_turn:for:1:minute:sev:LVL/10")
	var spec: Dictionary = p["inflicts"][0] if p["inflicts"].size() == 1 else {}
	TestFixtures.check(res, "inflict full", spec.get("state") == "Poisoned" and spec.get("resist") == {"stat": "vigor", "n": 2}
		and spec.get("retry") == "end_turn" and spec.get("duration") == "1 Minute" and (spec.get("sev", []) as Array).size() == 1
		and spec.get("on") == "hit" and p["errors"].is_empty(), str(p))
	p = ActionTokens.parse_inflict("inflict:Burning:default | inflict:Cursed:on:fail:until:respite:flaws:1")
	TestFixtures.check(res, "inflict default and on fail", p["inflicts"].size() == 2 and p["inflicts"][0]["default"]
		and p["inflicts"][1]["on"] == "fail" and p["inflicts"][1]["until"] == "respite", str(p))
	p = ActionTokens.parse_inflict("inflict:Grappled:resist:vigor:2:retry_check:dexterity:3")
	TestFixtures.check(res, "inflict retry check", p["inflicts"].size() == 1
		and p["inflicts"][0]["retry_check"] == {"stat": "dexterity", "n": 3}, str(p))
	for bad: String in ["inflict:Poisoned:soon", "inflict:Poisoned:for:x:minute", "inflict:Poisoned:retry:sometimes",
			"inflict:Poisoned:resist:vigor", "inflict", "apply:Poisoned", "inflict:Poisoned:until:never",
			"inflict:Poisoned:on:miss", "inflict:Poisoned:sev:lots", "inflict:Poisoned:for:1:week",
			"inflict:Poisoned:for:-2:round"]:
		p = ActionTokens.parse_inflict(bad)
		TestFixtures.check(res, "inflict error " + bad, p["errors"].size() == 1 and p["inflicts"].is_empty(),
			str(p["errors"]))


static func _case_remove(res: Dictionary) -> void:
	var p: Dictionary = ActionTokens.parse_remove("remove:Grappled:on:self:check:vigor:2 | remove:Burning")
	TestFixtures.check(res, "remove tokens", p["removes"].size() == 2 and p["removes"][0]["on"] == "self"
		and p["removes"][0]["check"] == {"stat": "vigor", "n": 2} and p["removes"][1]["on"] == "target"
		and (p["removes"][1]["check"] as Dictionary).is_empty(), str(p))
	for bad: String in ["remove", "remove:Grappled:on:ally", "remove:Grappled:check:vigor", "cure:Grappled",
			"remove:Grappled:check:vigor:0"]:
		p = ActionTokens.parse_remove(bad)
		TestFixtures.check(res, "remove error " + bad, p["errors"].size() == 1 and p["removes"].is_empty(),
			str(p["errors"]))


static func _case_row_errors(res: Dictionary) -> void:
	var parsed: Dictionary = ActionSheet.parse_row({"Action": "Lunge", "Class": "Teleport", "Kind": "dance",
		"Decide": "Nope:req"})
	TestFixtures.check(res, "row errors name columns", _has_prefix(parsed["errors"], "Class: ")
		and _has_prefix(parsed["errors"], "Kind: ") and _has_prefix(parsed["errors"], "Decide: "), str(parsed["errors"]))
	parsed = ActionSheet.parse_row({"Action": ""})
	TestFixtures.check(res, "row blank key", _has_prefix(parsed["errors"], "Action: "), str(parsed["errors"]))
	parsed = ActionSheet.parse_row({"Action": "Grab", "Kind": "rule", "Class": "Jump"})
	TestFixtures.check(res, "rule row takes no class", _has_prefix(parsed["errors"], "Class: "), str(parsed["errors"]))
	parsed = ActionSheet.parse_row({"Action": "Lunge", "Engine Name": ""})
	TestFixtures.check(res, "row engine defaults to action", parsed["engine"] == "Lunge" and parsed["key"] == "lunge"
		and parsed["errors"].is_empty(), str(parsed))
	if ConstStates.ALL.is_empty():
		TestFixtures.skip(res, "row unknown state", "States.tsv not loaded")
	else:
		parsed = ActionSheet.parse_row({"Action": "Hex", "Kind": "effect", "Inflict": "inflict:Gloomy",
			"Remove": "remove:Sparkly"})
		TestFixtures.check(res, "row unknown state", _has_prefix(parsed["errors"], "Inflict: ")
			and _has_prefix(parsed["errors"], "Remove: "), str(parsed["errors"]))
		parsed = ActionSheet.parse_row({"Action": "Hex", "Kind": "effect", "Target": "enemy:1|range:6", "Roll": "auto",
			"Inflict": "inflict:poisoned:default"})
		TestFixtures.check(res, "row state spelling from States.tsv", parsed["errors"].is_empty()
			and parsed["inflict"]["inflicts"][0]["state"] == "Poisoned", str(parsed["errors"]))
		parsed = ActionSheet.parse_row({"Action": "Hold", "Kind": "special", "Decide": "AnyState:req:inv:states=Grapled"})
		TestFixtures.check(res, "row unknown Decide state", _has_prefix(parsed["errors"], "Decide: "),
			str(parsed["errors"]))
		parsed = ActionSheet.parse_row({"Action": "Hold", "Kind": "special",
			"Decide": "AnyState:req:states=Climbing,grappled"})
		TestFixtures.check(res, "row engine and table Decide states", not _has_prefix(parsed["errors"], "Decide: "),
			str(parsed["errors"]))
	if ConstCircumstances.ALL.is_empty():
		TestFixtures.skip(res, "row unknown circumstance", "Circumstances.tsv not loaded")
	else:
		parsed = ActionSheet.parse_row({"Action": "Heave", "Kind": "rule", "Roll": "check:vigor:15|circ:Atheltics (Vigor)"})
		TestFixtures.check(res, "row unknown circumstance", _has_prefix(parsed["errors"], "Roll: "), str(parsed["errors"]))
		parsed = ActionSheet.parse_row({"Action": "Heave", "Kind": "rule", "Roll": "check:vigor:15|circ:Athletics (Vigor)"})
		TestFixtures.check(res, "row known circumstance", parsed["errors"].is_empty(), str(parsed["errors"]))
	if (DataManager.type_columns.get("DAMAGES", []) as Array).is_empty():
		TestFixtures.skip(res, "row unknown damage type", "Types.tsv not loaded")
	else:
		parsed = ActionSheet.parse_row({"Action": "Bite", "Kind": "effect", "Damage": "dmg:success:Gristle"})
		TestFixtures.check(res, "row unknown damage type", _has_prefix(parsed["errors"], "Damage: "), str(parsed["errors"]))
		parsed = ActionSheet.parse_row({"Action": "Bite", "Kind": "effect", "Target": "enemy:1|range:6", "Roll": "auto",
			"Damage": "dmg:success:impale"})
		TestFixtures.check(res, "row damage type spelling from Types.tsv", parsed["errors"].is_empty()
			and parsed["damage"]["packets"][0]["type"] == "Impale", str(parsed["errors"]))
		for word: String in ["elemental", "Esoteric"]:
			parsed = ActionSheet.parse_row({"Action": "Breath", "Kind": "effect", "Target": "enemy:1|range:6",
				"Roll": "auto", "Damage": "dmg:success:" + word})
			TestFixtures.check(res, "row series word %s passes" % word, parsed["errors"].is_empty()
				and parsed["damage"]["packets"][0]["type"] == word, str(parsed["errors"]))
		parsed = ActionSheet.parse_row({"Action": "Breath", "Kind": "effect", "Target": "enemy:1|range:6", "Roll": "auto",
			"Damage": "dmg:success:Elementals"})
		TestFixtures.check(res, "row series word near miss refused", _has_prefix(parsed["errors"], "Damage: "),
			str(parsed["errors"]))


static func _effect_errors(cells: Dictionary) -> Array:
	var row: Dictionary = {"Action": "Spit", "Kind": "effect", "Target": "enemy:1|range:6", "Roll": "auto"}
	row.merge(cells, true)
	return ActionSheet.parse_row(row)["errors"]


static func _case_effect_row_errors(res: Dictionary) -> void:
	TestFixtures.check(res, "a whole effect row parses clean", _effect_errors({}).is_empty(), str(_effect_errors({})))
	var errors: Array = _effect_errors({"Target": "range:6"})
	TestFixtures.check(res, "an effect row needs a pick", _has_prefix(errors, "Target: "), str(errors))
	errors = _effect_errors({"Target": "enemy:1|mode:current_or_best"})
	TestFixtures.check(res, "an effect row takes no engine mode", _has_prefix(errors, "Target: "), str(errors))
	errors = _effect_errors({"Roll": ""})
	TestFixtures.check(res, "an effect row needs a roll", _has_prefix(errors, "Roll: "), str(errors))
	errors = _effect_errors({"Cost": "ap:1:move"})
	TestFixtures.check(res, "an effect row refuses a move based cost", _has_prefix(errors, "Cost: "), str(errors))
	errors = _effect_errors({"Cost": "ap:1:attack"})
	TestFixtures.check(res, "an effect row takes an attack based cost", errors.is_empty(), str(errors))
	errors = _effect_errors({"Roll": "check:dexterity:15|avoid:avoid_aeo"})
	TestFixtures.check(res, "a misspelled avoid stat", _has_prefix(errors, "Roll: "), str(errors))
	errors = _effect_errors({"Roll": "check:dexterity:15|avoid:avoid_aoe"})
	TestFixtures.check(res, "a known avoid stat", errors.is_empty(), str(errors))
	errors = _effect_errors({"Inflict": "inflict:Burning:resist:vigor:0"})
	TestFixtures.check(res, "a resist trial below 1", _has_prefix(errors, "Inflict: "), str(errors))
	errors = _effect_errors({"Inflict": "inflict:Burning:resist:vigor:2:retry:end_turn:retry_check:vigor:-1"})
	TestFixtures.check(res, "a retry check trial below 1", _has_prefix(errors, "Inflict: "), str(errors))
	errors = _effect_errors({"Inflict": "inflict:Burning:resist:vigr:2"})
	TestFixtures.check(res, "a misspelled resist stat", _has_prefix(errors, "Inflict: "), str(errors))
	errors = _effect_errors({"Inflict": "inflict:Burning:retry:end_turn"})
	TestFixtures.check(res, "a retry with nothing to roll", _has_prefix(errors, "Inflict: "), str(errors))
	errors = _effect_errors({"Remove": "remove:Grappled:check:vigr:2"})
	TestFixtures.check(res, "a misspelled remove check stat", _has_prefix(errors, "Remove: "), str(errors))
	errors = _effect_errors({"Remove": "remove:Grappled:check:vigor:2"})
	TestFixtures.check(res, "a known remove check stat", errors.is_empty(), str(errors))
	errors = ActionSheet.parse_row({"Action": "Jab", "Kind": "attack", "Inflict": "inflict:Burning"})["errors"]
	TestFixtures.check(res, "only an effect row inflicts", _has_prefix(errors, "Inflict: "), str(errors))
	errors = ActionSheet.parse_row({"Action": "Jab", "Kind": "attack", "Remove": "remove:Burning"})["errors"]
	TestFixtures.check(res, "only an effect row removes", _has_prefix(errors, "Remove: "), str(errors))


static func _has_prefix(errors: Array, prefix: String) -> bool:
	return errors.any(func(e: String) -> bool: return e.begins_with(prefix))


static func _sheet_rows() -> Array[Dictionary]:
	return [
		{"Action": "Attack Melee", "Engine Name": "Attack", "Sets": "default", "Kind": "attack", "Priority": "45",
			"Cost": "ap:3:attack", "Target": "mode:current_or_best", "Threshold": "0.0", "Roll": "weapon",
			"Damage": "dmg:weapon:weapon", "Decide": "WeaponType:req | CtxFlag:req:key=valid_targets | NotMisfired:req"
			+ " | MeleeReach:req | WeaponFitness:inv", "_row": 2},
		{"Action": "Pick Lock", "Kind": "rule", "Cost": "ap:2", "_row": 3},
		{"Action": "Move Close", "Sets": "Default, wolf", "Class": "MoveClose", "Kind": "move", "Priority": "50",
			"Cost": "ap:2:move", "Target": "mode:nearest_enemy", "Require": "movement_blocked:no",
			"Decide": "CtxFlag:req:key=enemies | AnyState:req:inv | AnyState:req:inv | EnemyDistance:close_is_high=no",
			"_row": 4},
		{"Action": "Claw Attack", "Sets": "wolf", "Kind": "effect", "Cost": "ap:1", "Target": "enemy:1|seen|reach:1",
			"Roll": "check:dexterity,vigor:melee_accuracy", "Damage": "dmg:success+1d6:weapon", "_row": 5},
		{"Action": "Break Fall", "Engine Name": "break_fall", "Sets": "default", "Priority": "15", "Cost": "ep:1",
			"React To": "merc_falls", "Threshold": "0.0", "Enabled": "FALSE", "_row": 6},
	]


static func _case_sheet_sets(res: Dictionary) -> void:
	var ok: bool = ActionSheet.load_rows(ActionSheet.COLUMNS, _sheet_rows(), "fixture", false)
	TestFixtures.check(res, "sheet loads clean", ok and ActionSheet.errors().is_empty(), str(ActionSheet.errors()))
	var dset: MercActionSet = ActionSheet.default_set()
	var names: Array[String] = []
	for a: ActionData in dset.actions:
		names.append(a.action_name)
	TestFixtures.check(res, "default set rows in sheet order", names == ["Attack", "Move Close", "break_fall"], str(names))
	TestFixtures.check(res, "default set is shared", ActionSheet.default_set() == dset, "")
	if dset.actions.size() == 3:
		var melee: ActionData = dset.actions[0]
		TestFixtures.check(res, "attack row fields", melee.execution_type == "attack" and melee.ap_cost == 3
			and melee.ap_cost_mode == "attack_base" and melee.priority == 45 and melee.target_mode == "current_or_best"
			and is_equal_approx(melee.decision.threshold, 0.0) and melee.decision.facets.size() == 5
			and melee.decision.facets[4].invert and melee.get_script() == ActionData, "")
		var move: ActionData = dset.actions[1]
		TestFixtures.check(res, "move row class and require", move is MoveCloseAction
			and move.snap_require == {"movement_blocked": false} and move.ap_cost_mode == "move_base"
			and move.decision.facets[1] is AnyStateFacet and (move.decision.facets[1] as AnyStateFacet).states.is_empty()
			and move.decision.facets[1] != move.decision.facets[2], "")
		var fall: ActionData = dset.actions[2]
		TestFixtures.check(res, "reactive row", fall.is_reactive and fall.trigger == "merc_falls" and fall.ep_cost == 1
			and not fall.enabled and fall.decision.facets.is_empty(), "")
	var wolf: MercActionSet = ActionSheet.build_set("Wolf")
	TestFixtures.check(res, "monster set shares merc rows", wolf.actions.size() == 2
		and wolf.actions[0] == dset.actions[1] and wolf.actions[1] is EffectAction, str(wolf.actions.size()))
	var all_ids: Array[String] = ["default", "wolf"]
	TestFixtures.check(res, "set union keeps sheet order", ActionSheet.set_for(all_ids).actions.size() == 4, "")
	var lock_found: bool = false
	for a: ActionData in ActionSheet.set_for(all_ids).actions:
		lock_found = lock_found or a.action_name == "Pick Lock"
	TestFixtures.check(res, "rule row in no set", not lock_found and not ActionSheet.row("pick lock").is_empty()
		and ActionSheet.build_action(ActionSheet.row("Pick Lock")) == null, "")
	var claw: ActionData = ActionSheet.build_action(ActionSheet.row("Claw Attack"))
	TestFixtures.check(res, "effect row builds an effect action", claw is EffectAction and claw.execution_type == "effect"
		and (claw as EffectAction).target_spec["pick"] == "enemy" and claw.decision.facets.size() == 1
		and claw.decision.facets[0] is ActionRangeFacet, str(claw.decision.facets.size()) if claw != null else "")


static func _case_sheet_errors(res: Dictionary) -> void:
	var rows: Array[Dictionary] = _sheet_rows()
	rows.append({"Action": "attack melee", "Sets": "default", "Kind": "attack", "_row": 7})
	rows.append({"Action": "Swing", "Sets": "default", "Cost": "ap:lots", "Decide": "Nope", "_row": 8})
	var ok: bool = ActionSheet.load_rows(ActionSheet.COLUMNS, rows, "fixture", false)
	var errs: Array[String] = ActionSheet.errors()
	TestFixtures.check(res, "sheet errors reported", not ok and errs.size() == 3, str(errs))
	TestFixtures.check(res, "sheet error names row", errs.size() > 0 and errs[0].begins_with("fixture row 7 attack melee"),
		str(errs))
	TestFixtures.check(res, "bad rows skipped", ActionSheet.default_set().actions.size() == 3, "")
	for column: String in ["Action", "React To"]:
		var header: Array[String] = ActionSheet.COLUMNS.duplicate()
		header.erase(column)
		TestFixtures.check(res, "missing %s column" % column, not ActionSheet.load_rows(header, _sheet_rows(), "fixture", false)
			and ActionSheet.errors() == ["fixture has no %s column" % column], str(ActionSheet.errors()))
	var no_rows: Array[Dictionary] = []
	TestFixtures.check(res, "empty sheet is an error", not ActionSheet.load_rows(ActionSheet.COLUMNS, no_rows, "fixture",
		false) and ActionSheet.errors().size() == 1, str(ActionSheet.errors()))


#The shipped default set: its row keys and built actions in sheet order.
static func _shipped_default() -> Dictionary:
	ActionSheet.load_sheet(ActionSheet.PATH, false)
	var keys: Array[String] = []
	var actions: Array[ActionData] = []
	for parsed: Dictionary in ActionSheet.rows():
		if (parsed["sets"] as Array).has(ActionSheet.DEFAULT_SET):
			var built: ActionData = ActionSheet.build_action(parsed)
			if built != null:
				keys.append(String(parsed["action"]))
				actions.append(built)
	return {"keys": keys, "actions": actions}


#Every action of the shipped default set written to cells, parsed back and built, compares equal.
static func _case_round_trip(res: Dictionary) -> void:
	var shipped: Dictionary = _shipped_default()
	var keys: Array[String] = shipped["keys"]
	var source: Array[ActionData] = shipped["actions"]
	var rows: Array[Dictionary] = []
	for i: int in range(source.size()):
		var cells: Dictionary = ActionTokenWriter.write(source[i], keys[i], ActionSheet.DEFAULT_SET)
		cells["_row"] = i + 2
		rows.append(cells)
	var ok: bool = ActionSheet.load_rows(ActionSheet.COLUMNS, rows, "round trip", false)
	TestFixtures.check(res, "round trip loads clean", ok, str(ActionSheet.errors()))
	var built: MercActionSet = ActionSheet.default_set()
	TestFixtures.check(res, "round trip count", built.actions.size() == source.size() and not source.is_empty(),
		"%d vs %d" % [built.actions.size(), source.size()])
	var bad: Array[String] = []
	for i: int in range(mini(built.actions.size(), source.size())):
		var why: String = _action_diff(source[i], built.actions[i])
		if why != "":
			bad.append("%s %s" % [keys[i], why])
	TestFixtures.check(res, "round trip equal", bad.is_empty(), TestFixtures.detail(bad, source.size(), "actions"))
	if not source.is_empty():
		var line: String = ActionTokenWriter.write_line(source[0], "First", ActionSheet.DEFAULT_SET)
		TestFixtures.check(res, "writer line has every column", line.split("\t").size() == ActionSheet.COLUMNS.size(), line)


#Every effect row of the shipped sheet written to cells, parsed back and built, compares equal.
static func _case_effect_round_trip(res: Dictionary) -> void:
	ActionSheet.load_sheet(ActionSheet.PATH, false)
	var keys: Array[String] = []
	var source: Array[ActionData] = []
	var rows: Array[Dictionary] = []
	for parsed: Dictionary in ActionSheet.rows():
		var built: ActionData = ActionSheet.build_action(parsed)
		if built is EffectAction:
			keys.append(String(parsed["action"]))
			source.append(built)
			var cells: Dictionary = ActionTokenWriter.write(built, keys[-1], ",".join(PackedStringArray(parsed["sets"])))
			cells["_row"] = rows.size() + 2
			rows.append(cells)
	var ok: bool = ActionSheet.load_rows(ActionSheet.COLUMNS, rows, "effect round trip", false)
	TestFixtures.check(res, "effect round trip loads clean", ok and not rows.is_empty(), str(ActionSheet.errors()))
	var bad: Array[String] = []
	for i: int in range(source.size()):
		var back: ActionData = ActionSheet.build_action(ActionSheet.row(keys[i]))
		var why: String = "missing" if back == null else _action_diff(source[i], back)
		if why != "":
			bad.append("%s %s" % [keys[i], why])
	TestFixtures.check(res, "effect round trip equal", bad.is_empty(), TestFixtures.detail(bad, source.size(), "actions"))


#The shipped Actions.tsv builds the merc default set held in SNAPSHOT, field for field and in order.
static func _case_snapshot(res: Dictionary) -> void:
	var ok: bool = ActionSheet.load_sheet(ActionSheet.PATH, false)
	TestFixtures.check(res, "shipped sheet loads clean", ok, str(ActionSheet.errors()))
	var built: MercActionSet = ActionSheet.default_set()
	TestFixtures.check(res, "sheet default set count", built.actions.size() == SNAPSHOT.size(),
		"%d vs %d" % [built.actions.size(), SNAPSHOT.size()])
	var bad: Array[String] = []
	for i: int in range(mini(built.actions.size(), SNAPSHOT.size())):
		var have: PackedStringArray = describe_action(built.actions[i])
		var want: PackedStringArray = PackedStringArray(SNAPSHOT[i])
		if have != want:
			var at: int = 0
			while at < mini(have.size(), want.size()) and have[at] == want[at]:
				at += 1
			bad.append("%d %s line %d: %s" % [i, built.actions[i].action_name, at,
				have[at] if at < have.size() else "<none>"])
	TestFixtures.check(res, "sheet default set equals snapshot", bad.is_empty(),
		TestFixtures.detail(bad, SNAPSHOT.size(), "actions"))
	var outside: Array[String] = []
	var built_outside: Array[String] = []
	for parsed: Dictionary in ActionSheet.rows():
		if (parsed["sets"] as Array).is_empty():
			outside.append(String(parsed["action"]))
			if not ActionSheet.UNBUILT_KINDS.has(String(parsed["kind"]["value"])):
				built_outside.append(String(parsed["action"]))
	var wanted: Array[String] = ["Defend", "Dodge", "Use Item", "Assist", "Resist", "Death Test", "Pick Lock"]
	wanted.append_array(CREATURE_ROWS)
	TestFixtures.check(res, "sheet rule rows and creature rows outside every set",
		outside == wanted and built_outside == CREATURE_ROWS, "%s built kinds %s" % [outside, built_outside])
	var lock_found: bool = built.actions.any(func(a: ActionData) -> bool: return a.action_name == "Pick Lock")
	TestFixtures.check(res, "sheet default set has no Pick Lock", not lock_found, "")


#Creature rows a creature gains by naming them in its Actions cell, in sheet order.
const CREATURE_ROWS: Array[String] = ["Slash", "Gnash", "Crush", "Chuck", "Multistrike", "Bite", "Grasp", "Pulverize",
	"Brute Force", "Tail Whip", "Dive Bomb", "Breath Weapon (Elemental)", "Breath Weapon (Esoteric)", "Charge",
	"Shapeshift", "Rampage", "Noxious Cloud", "Dark Cloud", "Venom", "Lash", "Lash Long", "Curse (Slowed)",
	"Curse (Debilitated)", "Curse (Charmed)", "Curse (Madness)", "Curse (Fatigued)", "Curse (Vulnerable)", "Spit",
	"Entangle", "Roar", "Kick", "Hide", "Swallow"]


#Each shipped creature row loads and builds, reads the same cells as the builder fixture and parses its Target and
#Require cells.
static func _case_creature_rows(res: Dictionary) -> void:
	var ok: bool = ActionSheet.load_sheet(ActionSheet.PATH, false)
	TestFixtures.check(res, "shipped sheet with creature rows loads clean", ok, str(ActionSheet.errors()))
	var table: Array[PackedStringArray] = TsvReader.load_tsv(ActionSheet.PATH)
	var live: Dictionary = {}
	for raw: Dictionary in TsvReader.header_rows(table, ActionSheet.PATH.get_file()):
		live[String(raw.get("Action", ""))] = raw
	var fixture: Dictionary = BuilderFixtures.creature_action_table()
	var names: Array[String] = []
	for raw: Dictionary in fixture["rows"]:
		names.append(String(raw.get("Action", "")))
	TestFixtures.check(res, "the creature fixture names the creature rows in order", names == CREATURE_ROWS, str(names))
	for raw: Dictionary in fixture["rows"]:
		var name: String = String(raw.get("Action", ""))
		var differs: Array[String] = []
		for column: String in ActionSheet.COLUMNS:
			if not live.has(name) or String((live[name] as Dictionary).get(column, "")) != String(raw.get(column, "")):
				differs.append(column)
		TestFixtures.check(res, "creature row %s matches the fixture cell for cell" % name, differs.is_empty(),
			str(differs))
		var parsed: Dictionary = ActionSheet.row(name)
		var action: ActionData = ActionSheet.action(name)
		TestFixtures.check(res, "creature row %s loads and builds" % name, not parsed.is_empty() and action != null
			and (parsed["sets"] as Array).is_empty() and int(parsed["priority"]["value"]) == 45, str(parsed))
		if parsed.is_empty():
			continue
		var target: Dictionary = parsed["target"]
		var require: Dictionary = parsed["require"]
		var target_cell: String = String(raw.get("Target", ""))
		var require_cell: String = String(raw.get("Require", ""))
		TestFixtures.check(res, "creature row %s parses its Target and Require cells" % name,
			(target["errors"] as Array).is_empty() and (require["errors"] as Array).is_empty()
			and (target_cell == "") == (String(target["pick"]) == "")
			and (require_cell == "") == (require["require"] as Dictionary).is_empty(),
			"%s %s" % [target, require])
	ActionSheet.reset()


#Sheet rows that hold a required state list: action key, state to apply, whether the state gate passes with it.
#A merc holding no state gets the opposite result on every row.
const STATE_GATES: Array = [
	["Move Close", "Grappled", false], ["Move Close", "Terrified", false],
	["Move Far", "Grappled", false], ["Withdraw", "Grappled", false], ["Reposition To Ally", "Grappled", false],
	["Jump", "Grappled", false], ["Jump", "Terrified", false], ["Jump", "Deposed", false],
	["Climb", "Climbing", true], ["Initiate Climb", "Climbing", false],
	["Pass", "Shocked", true], ["Pass", "Debilitated", true], ["Pass", "Dying", true],
	["Break Free", "Grappled", true], ["Break Free", "Inhibited", true], ["Break Free", "Suffocating", true],
	["Get Up", "Deposed", true], ["End Burning", "Burning", true],
]


#The required AnyState facets of the sheet-built actions veto or admit a merc by the states it holds.
static func _case_state_gates(res: Dictionary) -> void:
	if ConstStates.ALL.is_empty():
		TestFixtures.skip(res, "sheet state gates", "States.tsv not loaded")
		return
	ActionSheet.load_sheet(ActionSheet.PATH, false)
	var plain := MercenaryData.new()
	plain.merc_name = "Gate Plain"
	var bad: Array[String] = []
	for gate: Array in STATE_GATES:
		var action: ActionData = ActionSheet.action(String(gate[0]))
		if action == null or not ActionSheet.default_set().actions.has(action):
			bad.append("%s not in the default set" % gate[0])
			continue
		var held := MercenaryData.new()
		held.merc_name = "Gate %s" % gate[1]
		StateCascade.apply_state(held, String(gate[1]), null, "", "", [], true)
		var with_state: Variant = _state_gate(action, held)
		var without: Variant = _state_gate(action, plain)
		if with_state == null:
			bad.append("%s has no required AnyState facet" % gate[0])
		elif with_state != bool(gate[2]) or without != (not bool(gate[2])):
			bad.append("%s %s: held %s, plain %s" % [gate[0], gate[1], with_state, without])
	TestFixtures.check(res, "sheet state gates veto and admit by held state", bad.is_empty(),
		TestFixtures.detail(bad, STATE_GATES.size(), "gates"))


#True when every required AnyState facet of the action passes for the merc; null when it has none.
static func _state_gate(action: ActionData, merc: Battler) -> Variant:
	var found: bool = false
	for facet: DecisionFacet in action.decision.facets:
		if facet is AnyStateFacet and facet.is_required:
			found = true
			if facet.score(merc, {}) == 0.0:
				return false
	return true if found else null


#Special arms take their base AP from the battler's row with that engine name, falling back to the default set.
static func _case_special_cost(res: Dictionary) -> void:
	ActionSheet.load_sheet(ActionSheet.PATH, false)
	var merc := MercenaryData.new()
	var shipped: Array[String] = []
	for engine: String in ["get_up", "end_burning", "aid_ally", "break_free", "aim", "shove", "attack_obstacle",
			"withdraw", "seek_cover"]:
		shipped.append("%s=%d" % [engine, SpecialActionSystem.row_ap(merc, engine)])
	TestFixtures.check(res, "special arm costs from the default set", shipped == ["get_up=2", "end_burning=2",
		"aid_ally=2", "break_free=2", "aim=2", "shove=3", "attack_obstacle=%d" % AutoBattle.ATTACK_BASE_AP,
		"withdraw=2", "seek_cover=2"], str(shipped))
	var rows: Array[Dictionary] = [
		{"Action": "Shove", "Engine Name": "shove", "Sets": "brute", "Kind": "special", "Cost": "ap:5", "_row": 2},
		{"Action": "Aim", "Engine Name": "aim", "Sets": "brute", "Kind": "special", "Cost": "ap:1", "_row": 3},
	]
	ActionSheet.load_rows(ActionSheet.COLUMNS, rows, "fixture", false)
	merc.action_set = ActionSheet.build_set("brute")
	ActionSheet.load_sheet(ActionSheet.PATH, false)
	TestFixtures.check(res, "special arm cost follows the battler's row", SpecialActionSystem.row_ap(merc, "shove") == 5
		and SpecialActionSystem.row_ap(merc, "aim") == 1 and SpecialActionSystem.row_ap(merc, "get_up") == 2, "")
	var state := BattleState.create([merc], [])
	merc.current_ap = 6
	merc.excess_ap = 0
	var lines: Array[String] = SpecialActionSystem.execute({"action_name": "aim"}, merc, state, {})
	TestFixtures.check(res, "aim pays its row cost under the Aim key", merc.current_ap == 5 and merc.aim_active
		and int(state.escalation[merc].get("Aim", 0)) == 1, "%d %s" % [merc.current_ap, str(lines)])
	SpecialActionSystem.execute({"action_name": "aim"}, merc, state, {})
	TestFixtures.check(res, "special arm cost escalates", merc.current_ap == 3, str(merc.current_ap))


#mp:<n> parses, writes back and lands on the built action; rows only in the monster set write ap:1.
static func _case_mp_cost(res: Dictionary) -> void:
	var c: Dictionary = ActionTokens.parse_cost("ap:1|ep:1|mp:2")
	TestFixtures.check(res, "parse_mp_cost", c["mp_cost"] == 2 and c["ep_cost"] == 1 and c["ap_cost"] == 1
		and c["errors"].is_empty(), str(c))
	for bad: String in ["mp:x", "mp:1:attack", "mp:1|mp:2"]:
		c = ActionTokens.parse_cost(bad)
		TestFixtures.check(res, "cost error " + bad, c["errors"].size() == 1, str(c["errors"]))
	var cell: String = ActionTokenWriter.cost_text(2, 0, "fixed", 3)
	var back: Dictionary = ActionTokens.parse_cost(cell)
	var row: Dictionary = {"Action": "Mana Bolt", "Sets": "", "Kind": "effect", "Cost": cell, "Target": "enemy:1|range:6",
		"Roll": "auto", "Damage": "dmg:1:Fire", "_row": 2}
	var action: ActionData = _fixture_action(row)
	var written: String = ActionTokenWriter.cost_cell(action) if action != null else ""
	TestFixtures.check(res, "mp_cost_round_trip", cell == "ap:2|mp:3" and back["mp_cost"] == 3 and action != null
		and action.mp_cost == 3 and written == cell, "%s %s" % [cell, written])
	var monster_cell: String = ActionTokenWriter.cost_cell(action, "monster") if action != null else ""
	var shared_cell: String = ActionTokenWriter.cost_cell(action, "default, monster") if action != null else ""
	TestFixtures.check(res, "monster set rows write a fixed 1 AP", monster_cell == "ap:1|mp:3" and shared_cell == cell,
		"%s %s" % [monster_cell, shared_cell])


#A row with an MP cost runs only for a caster holding the MP, and running it spends both its EP and its MP.
static func _case_mp_gate(res: Dictionary) -> void:
	var row: Dictionary = {"Action": "Mana Bolt", "Sets": "", "Kind": "effect", "Cost": "ap:1|ep:1|mp:2",
		"Target": "enemy:1|range:12", "Roll": "auto", "Damage": "dmg:1:Fire", "_row": 2}
	var bolt: EffectAction = _fixture_action(row) as EffectAction
	if bolt == null:
		TestFixtures.check(res, "mp_gate_blocks_when_short", false, "row did not build")
		return
	var mage: Monster = TestFixtures.monster("Mage", 5)
	var mercs: Array[MercenaryData] = [TestFixtures.fixed_merc("Mp Target", {}, true)]
	var state: BattleState = _two_sides(mage, mercs, [Vector2i(5, 5)])
	var ctx: Dictionary = {"state": state}
	mage.current_ap = 4
	mage.current_ep = 6
	mage.excess_ep = 0
	mage.excess_mp = 0
	mage.current_mp = 1
	var short_blocked: bool = not bolt.can_execute(mage, ctx)
	var ep_kept: int = mage.current_ep
	EffectExecutor.run(mage, bolt.to_decision_dict(mage, ctx), state, 0, {"stop": false, "weapon_action_taken": false})
	var short_kept: bool = mage.current_ep == ep_kept and mage.current_mp == 1 and mage.current_ap == 4
	mage.current_mp = 3
	var ready: bool = bolt.can_execute(mage, ctx)
	EffectExecutor.run(mage, bolt.to_decision_dict(mage, ctx), state, 0, {"stop": false, "weapon_action_taken": false})
	TestFixtures.check(res, "mp_gate_blocks_when_short", short_blocked and short_kept and ready
		and mage.current_mp == 1 and mage.current_ep == ep_kept - 1,
		"short %s kept %s ready %s mp %d ep %d" % [short_blocked, short_kept, ready, mage.current_mp, mage.current_ep])


#An enemy:1|held:yes row names only the enemy the actor holds, even when a free enemy stands nearer.
static func _case_held_target(res: Dictionary) -> void:
	var spec: Dictionary = ActionTokens.parse_target("enemy:1|held:yes|reach:1")
	TestFixtures.check(res, "held target token parses and writes back", bool(spec["held"])
		and spec["errors"].is_empty() and ActionTokenWriter.target_cell(spec) == "enemy:1|reach:1|held:yes",
		ActionTokenWriter.target_cell(spec))
	var bear: Monster = TestFixtures.monster("Bear", 5)
	var mercs: Array[MercenaryData] = [TestFixtures.fixed_merc("Free Merc", {}, true),
		TestFixtures.fixed_merc("Held Merc", {}, true)]
	var state: BattleState = _two_sides(bear, mercs, [Vector2i(3, 5), Vector2i(2, 6)])
	StateCascade.apply_state(mercs[1], ConstStates.GRAPPLED, bear, "", "", [], true)
	var plan: Dictionary = TargetSpec.resolve(bear, spec, state, null)
	var free_plan: Dictionary = TargetSpec.resolve(bear, ActionTokens.parse_target("enemy:1|reach:1"), state, mercs[0])
	TestFixtures.check(res, "held_target_only", (plan["hits"] as Array).size() == 1 and plan["hits"][0] == mercs[1]
		and not TargetSpec.can_target(bear, mercs[0], spec, state)
		and (free_plan["hits"] as Array).has(mercs[0]), str(plan["hits"]))


#holds_grapple reads true for the grappler and false for a bystander on the same side.
static func _case_holds_grapple(res: Dictionary) -> void:
	var bear: Monster = TestFixtures.monster("Bear", 5)
	var mercs: Array[MercenaryData] = [TestFixtures.fixed_merc("Grappler", {}, true),
		TestFixtures.fixed_merc("Bystander", {}, true)]
	var state: BattleState = _two_sides(bear, mercs, [Vector2i(3, 5), Vector2i(8, 8)])
	var foes: Array[Battler] = [bear]
	var before: bool = bool(ActionDispatcher.build_decision_snapshot(mercs[0], foes, [], state, {})["holds_grapple"])
	StateCascade.apply_state(bear, ConstStates.GRAPPLED, mercs[0], "", "", [], true)
	var grappler: bool = bool(ActionDispatcher.build_decision_snapshot(mercs[0], foes, [], state, {})["holds_grapple"])
	var bystander: bool = bool(ActionDispatcher.build_decision_snapshot(mercs[1], foes, [], state, {})["holds_grapple"])
	TestFixtures.check(res, "holds_grapple_snapshot", not before and grappler and not bystander
		and ActionDispatcher.snap_passes({"holds_grapple": grappler}, ActionTokens.parse_require("holds_grapple:yes")
			["require"]), "before %s grappler %s bystander %s" % [before, grappler, bystander])


#Builds one fixture row as an action of the fixture set, then reloads the shipped sheet.
static func _fixture_action(row: Dictionary) -> ActionData:
	var cells: Dictionary = row.duplicate()
	cells["Sets"] = FIXTURE_SET
	ActionSheet.load_rows(ActionSheet.COLUMNS, [cells] as Array[Dictionary], "fixture", false)
	var built: MercActionSet = ActionSheet.build_set(FIXTURE_SET)
	var action: ActionData = built.actions[0] if built != null and not built.actions.is_empty() else null
	ActionSheet.load_sheet(ActionSheet.PATH, false)
	return action


#A flat exterior field with the monster at (2, 5) facing the mercs at their cells.
static func _two_sides(monster: Monster, mercs: Array[MercenaryData], cells: Array[Vector2i]) -> BattleState:
	var state: BattleState = BattleState.create(mercs, [monster] as Array[Monster], TestFixtures.exterior_field())
	TestFixtures.place(state, monster, Vector2i(2, 5))
	for i: int in range(mercs.size()):
		TestFixtures.place(state, mercs[i], cells[i])
	return state


#The action's own fields, the threshold, then each facet in order; every object starts at a line naming its script.
static func describe_action(action: ActionData) -> PackedStringArray:
	var out: PackedStringArray = _describe(action)
	if action.decision == null:
		out.append("no decision")
		return out
	out.append("threshold=%.3f" % action.decision.threshold)
	for facet: DecisionFacet in action.decision.facets:
		out.append_array(_describe(facet))
	return out


#Script file name, then every non-object script variable in declaration order, four to a line; floats to three places.
static func _describe(res: Resource) -> PackedStringArray:
	var out: PackedStringArray = [(res.get_script() as Script).resource_path.get_file().get_basename()]
	var parts: PackedStringArray = []
	for prop: Dictionary in res.get_property_list():
		if not int(prop["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			continue
		var value: Variant = res.get(String(prop["name"]))
		if typeof(value) == TYPE_OBJECT:
			continue
		if ZERO_OMITTED.has(String(prop["name"])) and value == 0:
			continue
		if FALSE_OMITTED.has(String(prop["name"])) and value == false:
			continue
		if UNCOMPARED.has(String(prop["name"])):
			continue
		if typeof(value) == TYPE_FLOAT:
			parts.append("%s=%.3f" % [prop["name"], value])
		else:
			parts.append("%s=%s" % [prop["name"], str(value)])
		if parts.size() == 4:
			out.append(" ".join(parts))
			parts.clear()
	if not parts.is_empty():
		out.append(" ".join(parts))
	return out


static func _action_diff(want: ActionData, got: ActionData) -> String:
	if want.get_script() != got.get_script():
		return "script"
	var why: String = _props_diff(want, got)
	if why != "":
		return why
	if (want.decision == null) != (got.decision == null):
		return "decision presence"
	if want.decision == null:
		return ""
	if not is_equal_approx(want.decision.threshold, got.decision.threshold):
		return "threshold"
	if want.decision.facets.size() != got.decision.facets.size():
		return "facet count"
	for f: int in range(want.decision.facets.size()):
		var wf: DecisionFacet = want.decision.facets[f]
		var gf: DecisionFacet = got.decision.facets[f]
		if wf.get_script() != gf.get_script():
			return "facet %d script" % f
		why = _props_diff(wf, gf)
		if why != "":
			return "facet %d %s" % [f, why]
	return ""


#Script variables other than the decision compared by value; floats approximately.
static func _props_diff(want: Resource, got: Resource) -> String:
	for prop: Dictionary in want.get_property_list():
		if not int(prop["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			continue
		var key: String = String(prop["name"])
		if key == "decision" or UNCOMPARED.has(key):
			continue
		var a: Variant = want.get(key)
		var b: Variant = got.get(key)
		if typeof(a) == TYPE_FLOAT:
			if not is_equal_approx(float(a), float(b)):
				return key
		elif typeof(a) == TYPE_OBJECT:
			continue
		elif a != b:
			return key
	return ""


#describe_action of each merc default set action in order; a sheet edit that changes merc behaviour updates this.
const SNAPSHOT: Array = [
	[
		"ActionData",
		"action_name=attack_obstacle enabled=true ap_cost=3 ep_cost=0",
		"ap_cost_mode=attack_base priority=75 is_reactive=false trigger=",
		"execution_type=special target_mode=none draw_from_inventory=false snap_require={  }",
		"threshold=0.500",
		"ObstacleBlockingFacet",
		"weight=1.000 is_required=true invert=false",
		"WeaponTypeFacet",
		"require_ranged=false require_drawn=true weight=1.000 is_required=true",
		"invert=false",
	],
	[
		"ActionData",
		"action_name=pass enabled=true ap_cost=0 ep_cost=0",
		"ap_cost_mode=fixed priority=0 is_reactive=false trigger=",
		"execution_type=pass target_mode=none draw_from_inventory=false snap_require={  }",
		"threshold=0.500",
		"AnyStateFacet",
		"states=[\"Shocked\", \"Debilitated\", \"Dying\"] weight=1.000 is_required=true invert=false",
	],
	[
		"ActionData",
		"action_name=break_free enabled=true ap_cost=2 ep_cost=0",
		"ap_cost_mode=fixed priority=10 is_reactive=false trigger=",
		"execution_type=special target_mode=none draw_from_inventory=false snap_require={  }",
		"threshold=0.500",
		"AnyStateFacet",
		"states=[\"Grappled\", \"Inhibited\", \"Suffocating\"] weight=1.000 is_required=true invert=false",
		"StateReliefFacet",
		"action_key=break_free weight=1.000 is_required=false invert=false",
	],
	[
		"ActionData",
		"action_name=grapple enabled=true ap_cost=2 ep_cost=0",
		"ap_cost_mode=fixed priority=12 is_reactive=false trigger=",
		"execution_type=special target_mode=none draw_from_inventory=false snap_require={  }",
		"threshold=2.000",
	],
	[
		"ActionData",
		"action_name=get_up enabled=true ap_cost=2 ep_cost=0",
		"ap_cost_mode=fixed priority=20 is_reactive=false trigger=",
		"execution_type=special target_mode=none draw_from_inventory=false snap_require={  }",
		"threshold=0.500",
		"AnyStateFacet",
		"states=[\"Deposed\"] weight=1.000 is_required=true invert=false",
		"AnyStateFacet",
		"states=[\"Rooted\"] weight=1.000 is_required=true invert=true",
		"StateReliefFacet",
		"action_key=get_up weight=1.000 is_required=false invert=false",
	],
	[
		"ActionData",
		"action_name=end_burning enabled=true ap_cost=2 ep_cost=0",
		"ap_cost_mode=fixed priority=20 is_reactive=false trigger=",
		"execution_type=special target_mode=none draw_from_inventory=false snap_require={  }",
		"threshold=0.500",
		"AnyStateFacet",
		"states=[\"Burning\"] weight=1.000 is_required=true invert=false",
		"StateReliefFacet",
		"action_key=end_burning weight=1.000 is_required=false invert=false",
	],
	[
		"ActionData",
		"action_name=aid_ally enabled=true ap_cost=2 ep_cost=0",
		"ap_cost_mode=fixed priority=25 is_reactive=false trigger=",
		"execution_type=special target_mode=none draw_from_inventory=false snap_require={  }",
		"threshold=0.500",
		"StateReliefFacet",
		"action_key=aid_ally weight=1.000 is_required=false invert=false",
	],
	[
		"ActionData",
		"action_name=break_fall enabled=true ap_cost=0 ep_cost=1",
		"ap_cost_mode=fixed priority=15 is_reactive=true trigger=merc_falls",
		"execution_type=special target_mode=none draw_from_inventory=false snap_require={  }",
		"threshold=0.000",
	],
	[
		"ActionData",
		"action_name=seek_cover enabled=true ap_cost=2 ep_cost=0",
		"ap_cost_mode=fixed priority=30 is_reactive=false trigger=",
		"execution_type=special target_mode=none draw_from_inventory=false snap_require={ \"ranged_enemy_present\": true }",
		"threshold=0.500",
		"HpRatioFacet",
		"weight=0.700 is_required=false invert=true",
		"RangedEnemyFacet",
		"weight=1.000 is_required=true invert=false",
		"CoverNearbyFacet",
		"weight=2.000 is_required=true invert=false",
		"RangedThreatFacet",
		"weight=1.300 is_required=false invert=false",
		"CoverOnPathFacet",
		"weight=1.000 is_required=true invert=false",
		"AimActiveFacet",
		"weight=0.750 is_required=false invert=true",
		"CombatIdleFacet",
		"weight=0.750 is_required=false invert=false",
	],
	[
		"ActionData",
		"action_name=Interact enabled=true ap_cost=2 ep_cost=0",
		"ap_cost_mode=fixed priority=38 is_reactive=false trigger=",
		"execution_type=special target_mode=none draw_from_inventory=false snap_require={  }",
		"threshold=0.500",
		"InteractTargetFacet",
		"weight=1.000 is_required=true invert=false",
	],
	[
		"DrawAction",
		"action_name=Draw enabled=true ap_cost=0 ep_cost=0",
		"ap_cost_mode=fixed priority=40 is_reactive=false trigger=",
		"execution_type=draw target_mode=none draw_from_inventory=true snap_require={  }",
		"threshold=0.500",
		"WeaponDrawnFacet",
		"weight=1.000 is_required=false invert=true",
		"DrawnWeaponUselessFacet",
		"weight=1.000 is_required=false invert=false",
	],
	[
		"ClimbAction",
		"_climb_found={  } action_name=Climb enabled=true ap_cost=2",
		"ep_cost=0 ap_cost_mode=move_base priority=45 is_reactive=false",
		"trigger= execution_type=climb target_mode=none draw_from_inventory=false",
		"snap_require={  }",
		"threshold=0.500",
		"AnyStateFacet",
		"states=[\"Climbing\"] weight=1.000 is_required=true invert=false",
	],
	[
		"ActionData",
		"action_name=Move Far enabled=true ap_cost=2 ep_cost=0",
		"ap_cost_mode=move_base priority=50 is_reactive=false trigger=",
		"execution_type=move target_mode=nearest_enemy draw_from_inventory=false snap_require={ \"movement_blocked\": false }",
		"threshold=0.400",
		"EnemyApproachingFacet",
		"weight=1.000 is_required=true invert=false",
		"CtxFlagFacet",
		"key=movement_blocked weight=1.000 is_required=true invert=true",
		"AnyStateFacet",
		"states=[\"Grappled\"] weight=1.000 is_required=true invert=true",
		"HpRatioFacet",
		"weight=1.000 is_required=false invert=true",
		"NotAtOptimalRangeFacet",
		"weight=2.000 is_required=false invert=false",
		"CombatReadinessFacet",
		"weight=1.500 is_required=false invert=false",
		"OpenExitsFacet",
		"weight=0.500 is_required=false invert=false",
		"AimActiveFacet",
		"weight=0.750 is_required=false invert=true",
		"RangedRetreatViabilityFacet",
		"weight=4.000 is_required=false invert=false",
	],
	[
		"ActionData",
		"action_name=withdraw enabled=true ap_cost=2 ep_cost=0",
		"ap_cost_mode=fixed priority=49 is_reactive=false trigger=",
		"execution_type=special target_mode=nearest_enemy draw_from_inventory=false snap_require={ \"movement_blocked\": false }",
		"threshold=0.400",
		"CtxFlagFacet",
		"key=movement_blocked weight=1.000 is_required=true invert=true",
		"AnyStateFacet",
		"states=[\"Grappled\"] weight=1.000 is_required=true invert=true",
		"AdvantageThreatFacet",
		"weight=1.000 is_required=true invert=false",
		"HpRatioFacet",
		"weight=1.000 is_required=false invert=true",
		"NotAtOptimalRangeFacet",
		"weight=2.000 is_required=false invert=false",
		"CombatReadinessFacet",
		"weight=1.500 is_required=false invert=false",
		"OpenExitsFacet",
		"weight=0.500 is_required=false invert=false",
		"AimActiveFacet",
		"weight=0.750 is_required=false invert=true",
		"RangedRetreatViabilityFacet",
		"weight=4.000 is_required=false invert=false",
	],
	[
		"ActionData",
		"action_name=Move Close enabled=true ap_cost=2 ep_cost=0",
		"ap_cost_mode=move_base priority=45 is_reactive=false trigger=",
		"execution_type=move target_mode=strategic_advance draw_from_inventory=false snap_require={ \"movement_blocked\": false }",
		"threshold=0.500",
		"CtxFlagFacet",
		"key=movement_blocked weight=1.000 is_required=true invert=true",
		"AnyStateFacet",
		"states=[\"Grappled\"] weight=1.000 is_required=true invert=true",
		"NoClearShotFacet",
		"weight=1.000 is_required=true invert=false",
	],
	[
		"MoveCloseAction",
		"action_name=Move Close enabled=true ap_cost=2 ep_cost=0",
		"ap_cost_mode=move_base priority=50 is_reactive=false trigger=",
		"execution_type=move target_mode=nearest_enemy draw_from_inventory=false snap_require={ \"movement_blocked\": false }",
		"threshold=0.500",
		"CtxFlagFacet",
		"key=enemies weight=1.000 is_required=true invert=false",
		"NoClearShotFacet",
		"weight=1.000 is_required=false invert=false",
		"CtxFlagFacet",
		"key=movement_blocked weight=1.000 is_required=true invert=true",
		"AnyStateFacet",
		"states=[\"Grappled\"] weight=1.000 is_required=true invert=true",
		"AnyStateFacet",
		"states=[\"Terrified\"] weight=1.000 is_required=true invert=true",
		"MeleePreferredFacet",
		"weight=1.000 is_required=false invert=false",
		"EnemyDistanceFacet",
		"close_is_high=false weight=1.000 is_required=false invert=false",
		"CombatReadinessFacet",
		"weight=1.000 is_required=false invert=true",
		"LastSeenAvailableFacet",
		"weight=1.000 is_required=false invert=false",
		"HpRatioFacet",
		"weight=0.500 is_required=false invert=false",
		"RangedThreatFacet",
		"weight=0.500 is_required=false invert=true",
		"AimActiveFacet",
		"weight=0.750 is_required=false invert=true",
		"CombatIdleFacet",
		"weight=0.500 is_required=false invert=true",
		"PoorShotQualityFacet",
		"weight=1.000 is_required=false invert=false",
		"CanSeeTargetFacet",
		"weight=1.000 is_required=false invert=false",
	],
	[
		"ActionData",
		"action_name=shove enabled=true ap_cost=3 ep_cost=0",
		"ap_cost_mode=fixed priority=65 is_reactive=false trigger=",
		"execution_type=special target_mode=current_or_best draw_from_inventory=false snap_require={ \"enemy_adjacent\": true }",
		"threshold=0.400",
		"EnemyDistanceFacet",
		"close_is_high=true weight=1.000 is_required=true invert=false",
		"ShoveFeasibilityFacet",
		"weight=1.000 is_required=true invert=false",
		"ShoveOutcomeFacet",
		"weight=1.000 is_required=false invert=false",
	],
	[
		"ActionData",
		"action_name=evade enabled=true ap_cost=2 ep_cost=0",
		"ap_cost_mode=fixed priority=50 is_reactive=false trigger=",
		"execution_type=special target_mode=none draw_from_inventory=false snap_require={  }",
		"threshold=0.500",
		"AnyStateFacet",
		"states=[] weight=1.000 is_required=true invert=false",
	],
	[
		"JumpAction",
		"_jump_why= _jump_pick=(-9999, -9999, -9999) action_name=Jump enabled=true",
		"ap_cost=2 ep_cost=0 ap_cost_mode=move_base priority=50",
		"is_reactive=false trigger= execution_type=jump target_mode=nearest_enemy",
		"draw_from_inventory=false snap_require={  }",
		"threshold=0.500",
		"CtxFlagFacet",
		"key=enemies weight=1.000 is_required=true invert=false",
		"AnyStateFacet",
		"states=[\"Grappled\"] weight=1.000 is_required=true invert=true",
		"AnyStateFacet",
		"states=[\"Terrified\"] weight=1.000 is_required=true invert=true",
		"AnyStateFacet",
		"states=[\"Deposed\"] weight=1.000 is_required=true invert=true",
		"CtxFlagFacet",
		"key=valid_targets weight=1.000 is_required=true invert=true",
	],
	[
		"ClimbAction",
		"_climb_found={  } action_name=Initiate Climb enabled=true ap_cost=2",
		"ep_cost=0 ap_cost_mode=move_base priority=50 is_reactive=false",
		"trigger= execution_type=climb target_mode=none draw_from_inventory=false",
		"snap_require={  }",
		"threshold=0.500",
		"CanStartClimbFacet",
		"weight=1.000 is_required=true invert=false",
		"AnyStateFacet",
		"states=[\"Climbing\"] weight=1.000 is_required=true invert=true",
		"HasClimbStatFacet",
		"weight=1.000 is_required=false invert=false",
		"EnemyDistanceFacet",
		"close_is_high=false weight=2.000 is_required=false invert=false",
	],
	[
		"ActionData",
		"action_name=aim enabled=true ap_cost=2 ep_cost=0",
		"ap_cost_mode=fixed priority=60 is_reactive=false trigger=",
		"execution_type=special target_mode=none draw_from_inventory=false snap_require={ \"weapon_is_ranged\": true }",
		"threshold=0.500",
		"WeaponTypeFacet",
		"require_ranged=true require_drawn=true weight=1.000 is_required=true",
		"invert=false",
		"AmmoStatusFacet",
		"weight=1.000 is_required=true invert=false",
		"CtxFlagFacet",
		"key=valid_targets weight=1.000 is_required=true invert=false",
		"AimActiveFacet",
		"weight=1.000 is_required=true invert=true",
		"NotMisfiredFacet",
		"weight=1.000 is_required=true invert=false",
		"EffectiveHitChanceFacet",
		"weight=1.000 is_required=true invert=false",
		"AimPayoffFacet",
		"weight=1.000 is_required=true invert=false",
	],
	[
		"ActionData",
		"action_name=Attack enabled=true ap_cost=3 ep_cost=0",
		"ap_cost_mode=attack_base priority=35 is_reactive=false trigger=",
		"execution_type=attack target_mode=current_or_best draw_from_inventory=false snap_require={ \"weapon_is_ranged\": true }",
		"threshold=0.500",
		"WeaponTypeFacet",
		"require_ranged=true require_drawn=true weight=1.000 is_required=true",
		"invert=false",
		"AmmoStatusFacet",
		"weight=1.000 is_required=true invert=false",
		"CtxFlagFacet",
		"key=valid_targets weight=1.000 is_required=true invert=false",
		"NotMisfiredFacet",
		"weight=1.000 is_required=true invert=false",
		"FirearmReliabilityFacet",
		"weight=2.500 is_required=false invert=false",
		"AimActiveFacet",
		"weight=2.000 is_required=false invert=false",
		"EffectiveHitChanceFacet",
		"weight=1.000 is_required=true invert=false",
	],
	[
		"ActionData",
		"action_name=Attack enabled=true ap_cost=3 ep_cost=0",
		"ap_cost_mode=attack_base priority=45 is_reactive=false trigger=",
		"execution_type=attack target_mode=current_or_best draw_from_inventory=false snap_require={  }",
		"threshold=0.000",
		"WeaponTypeFacet",
		"require_ranged=false require_drawn=true weight=1.000 is_required=true",
		"invert=false",
		"CtxFlagFacet",
		"key=valid_targets weight=1.000 is_required=true invert=false",
		"NotMisfiredFacet",
		"weight=1.000 is_required=true invert=false",
		"MeleeReachFacet",
		"weight=1.000 is_required=true invert=false",
		"WeaponFitnessFacet",
		"weight=1.000 is_required=false invert=true",
	],
	[
		"ActionData",
		"action_name=AttackThrow enabled=true ap_cost=3 ep_cost=0",
		"ap_cost_mode=attack_base priority=44 is_reactive=false trigger=",
		"execution_type=attack target_mode=current_or_best draw_from_inventory=false snap_require={  }",
		"threshold=0.500",
		"WeaponThrowableFacet",
		"weight=1.000 is_required=true invert=false",
		"CtxFlagFacet",
		"key=valid_targets weight=1.000 is_required=true invert=false",
		"NotMisfiredFacet",
		"weight=1.000 is_required=true invert=false",
	],
	[
		"ActionData",
		"action_name=Advantage Attack enabled=true ap_cost=0 ep_cost=1",
		"ap_cost_mode=fixed priority=70 is_reactive=true trigger=enemy_leaves_melee_range",
		"execution_type=attack target_mode=mover draw_from_inventory=false snap_require={  }",
		"threshold=0.800",
		"WeaponTypeFacet",
		"require_ranged=false require_drawn=true weight=1.000 is_required=true",
		"invert=false",
		"WasInMeleeRangeFacet",
		"weight=1.000 is_required=true invert=false",
		"KillLikelihoodFacet",
		"weight=0.300 is_required=false invert=false",
		"AllyThreatFacet",
		"weight=0.250 is_required=false invert=false",
		"EpRatioFacet",
		"weight=0.200 is_required=false invert=false",
		"FocusFireFacet",
		"weight=0.150 is_required=false invert=false",
		"LastTargetFacet",
		"weight=0.100 is_required=false invert=false",
	],
	[
		"ActionData",
		"action_name=hold_watch enabled=true ap_cost=2 ep_cost=0",
		"ap_cost_mode=move_base priority=41 is_reactive=false trigger=",
		"execution_type=special target_mode=none draw_from_inventory=false snap_require={  }",
		"threshold=0.550",
		"UnseenThreatFacet",
		"weight=1.000 is_required=true invert=false",
		"WeaponTypeFacet",
		"require_ranged=true require_drawn=true weight=1.000 is_required=true",
		"invert=false",
		"AmmoStatusFacet",
		"weight=1.000 is_required=true invert=false",
		"MeleePreferredFacet",
		"weight=1.000 is_required=true invert=true",
		"SightGainFacet",
		"weight=2.000 is_required=false invert=false",
		"HoldUrgencyFacet",
		"weight=1.500 is_required=false invert=true",
		"ThreatLevelFacet",
		"weight=0.500 is_required=false invert=false",
		"SelfDurabilityFacet",
		"weight=0.500 is_required=false invert=true",
	],
	[
		"ActionData",
		"action_name=screen enabled=true ap_cost=2 ep_cost=0",
		"ap_cost_mode=move_base priority=42 is_reactive=false trigger=",
		"execution_type=special target_mode=none draw_from_inventory=false snap_require={  }",
		"threshold=0.550",
		"UnseenThreatFacet",
		"weight=1.000 is_required=true invert=false",
		"MeleePreferredFacet",
		"weight=1.000 is_required=true invert=false",
		"ShooterRiskFacet",
		"weight=1.500 is_required=false invert=false",
		"ScreenEdgeFacet",
		"weight=2.000 is_required=false invert=false",
		"SelfDurabilityFacet",
		"weight=1.000 is_required=false invert=false",
		"AvoidanceFacet",
		"weight=1.000 is_required=false invert=false",
		"ThreatLevelFacet",
		"weight=0.500 is_required=false invert=false",
		"HoldUrgencyFacet",
		"weight=1.000 is_required=false invert=true",
	],
	[
		"ActionData",
		"action_name=hold_back enabled=true ap_cost=2 ep_cost=0",
		"ap_cost_mode=move_base priority=43 is_reactive=false trigger=",
		"execution_type=special target_mode=none draw_from_inventory=false snap_require={  }",
		"threshold=0.550",
		"UnseenThreatFacet",
		"weight=1.000 is_required=true invert=false",
		"SelfDurabilityFacet",
		"weight=2.000 is_required=false invert=true",
		"AvoidanceFacet",
		"weight=1.000 is_required=false invert=true",
		"ThreatLevelFacet",
		"weight=1.000 is_required=false invert=false",
		"HoldUrgencyFacet",
		"weight=1.500 is_required=false invert=true",
	],
]

class_name RuleRowTests

#Rule rows of Actions.tsv against the engine values they drive: the shipped rows give the built-in values,
#an edited row changes the engine output, and a missing, wrong-kind or unreadable row warns and falls back.
#Runs inside --action-sheet-tests.

const DAMAGE_TYPE := "Strike"
const RAW_DAMAGE := 3
const EDITED_DODGE := "dodge+5"
const EDITED_RESIST := "12"
#Vigor Resist threshold of the fixed merc under the shipped formula.
const RESIST_THRESHOLD := 20.0
#The fixed merc carries no dodge stat, which the Dodge formula reads.
const MERC_EXTRAS: Dictionary = {"dodge": 0.0}


static func run(res: Dictionary) -> void:
	_case_shipped(res)
	_case_engine_snapshot(res)
	_case_edited_rows(res)
	_case_missing_rows(res)
	_case_bad_rule_rows(res)
	_case_unreadable_values(res)
	ActionSheet.reset()


static func _case_shipped(res: Dictionary) -> void:
	ActionSheet.reset()
	var got: String = "ep %d defend %s dodge %s resist %s pick %s" % [RuleRows.defense_ep_cost(),
		RuleRows.defend_formula(), RuleRows.dodge_formula(), RuleRows.resist_formula(),
		RuleRows.pick_lock_circumstances()]
	TestFixtures.check(res, "rule rows shipped values equal the built-in values",
		RuleRows.defense_ep_cost() == RuleRows.FALLBACK_EP
		and RuleRows.defend_formula() == RuleRows.FALLBACK_DEFEND_FORMULA
		and RuleRows.dodge_formula() == RuleRows.FALLBACK_DODGE_FORMULA
		and RuleRows.resist_formula() == RuleRows.FALLBACK_RESIST_FORMULA
		and RuleRows.pick_lock_circumstances() == RuleRows.FALLBACK_PICK_LOCK_CIRC, got)
	TestFixtures.check(res, "rule rows shipped sheet raises no warning", RuleRows.warnings().is_empty(),
		str(RuleRows.warnings()))


#The engine output the shipped rule rows give, written out literally so a changed row value fails it.
static func _case_engine_snapshot(res: Dictionary) -> void:
	ActionSheet.reset()
	var m: MercenaryData = TestFixtures.fixed_merc("Rule Guard", MERC_EXTRAS, true)
	var defend_def: Dictionary = PerkValuation.defend_check_def(m)
	var dodge_def: Dictionary = PerkValuation.dodge_check_def()
	TestFixtures.check(res, "rule rows snapshot defend and dodge formulas",
		defend_def["formula"] == "defend" and dodge_def["formula"] == "dodge",
		"%s %s" % [defend_def["formula"], dodge_def["formula"]])
	var resist: Dictionary = StateInfliction.resist_def("vigor")
	var threshold: float = CheckSystem.threshold_for(m, resist)
	TestFixtures.check(res, "rule rows snapshot resist trial is 15",
		resist["formula"] == "15" and is_equal_approx(threshold, RESIST_THRESHOLD),
		"formula %s threshold %.2f" % [resist["formula"], threshold])
	var pick: Array = DungeonLocks.pick_def()["circumstances"]
	TestFixtures.check(res, "rule rows snapshot pick lock circumstance",
		pick == [ConstCircumstances.FINESSE_DEXTERITY], str(pick))
	var spent: Dictionary = _defense_spend(m)
	TestFixtures.check(res, "rule rows snapshot a defence pays 1 EP",
		spent["ep_spent"] == 1 and spent["ep_left"] == spent["ep_before"] - 1, str(spent))


static func _case_edited_rows(res: Dictionary) -> void:
	var rows: Array[Dictionary] = _shipped_rows()
	_set_cell(rows, RuleRows.DEFEND, "Cost", "ep:2")
	_set_cell(rows, RuleRows.DODGE, "Roll", "check:dexterity:" + EDITED_DODGE)
	var resist_roll: String = String(_find(rows, RuleRows.RESIST).get("Roll", ""))
	_set_cell(rows, RuleRows.RESIST, "Roll", resist_roll.replace(":15|", ":%s|" % EDITED_RESIST))
	_set_cell(rows, RuleRows.PICK_LOCK, "Roll", "circ:" + ConstCircumstances.GRACE_DEXTERITY)
	ActionSheet.load_rows(ActionSheet.COLUMNS, rows, "Actions.tsv", false)
	var m: MercenaryData = TestFixtures.fixed_merc("Rule Edit", MERC_EXTRAS, true)
	var spent: Dictionary = _defense_spend(m)
	TestFixtures.check(res, "rule rows edited Defend cost makes a defence pay 2 EP",
		RuleRows.defense_ep_cost() == 2 and spent["ep_spent"] == 2, str(spent))
	var dodge: String = String(PerkValuation.dodge_check_def()["formula"])
	var resist: String = String(StateInfliction.resist_def("wile")["formula"])
	TestFixtures.check(res, "rule rows edited formulas reach the engine checks",
		dodge == EDITED_DODGE and resist == EDITED_RESIST, "dodge %s resist %s" % [dodge, resist])
	var pick: Array = DungeonLocks.pick_def()["circumstances"]
	TestFixtures.check(res, "rule rows edited Pick Lock circumstance reaches the pick check",
		pick == [ConstCircumstances.GRACE_DEXTERITY], str(pick))
	TestFixtures.check(res, "rule rows edited sheet raises no warning", RuleRows.warnings().is_empty(),
		str(RuleRows.warnings()))


static func _case_missing_rows(res: Dictionary) -> void:
	var dropped: Array[String] = [RuleRows.DEFEND, RuleRows.DODGE, RuleRows.RESIST, RuleRows.PICK_LOCK]
	var rows: Array[Dictionary] = []
	for row: Dictionary in _shipped_rows():
		if not dropped.has(String(row.get("Action", "")).strip_edges()):
			rows.append(row)
	ActionSheet.load_rows(ActionSheet.COLUMNS, rows, "Actions.tsv", false)
	var m: MercenaryData = TestFixtures.fixed_merc("Rule Fallback", MERC_EXTRAS, true)
	var spent: Dictionary = _defense_spend(m)
	TestFixtures.check(res, "rule rows missing fall back to the built-in values",
		spent["ep_spent"] == RuleRows.FALLBACK_EP
		and PerkValuation.defend_check_def(m)["formula"] == RuleRows.FALLBACK_DEFEND_FORMULA
		and PerkValuation.dodge_check_def()["formula"] == RuleRows.FALLBACK_DODGE_FORMULA
		and StateInfliction.resist_def("vigor")["formula"] == RuleRows.FALLBACK_RESIST_FORMULA
		and DungeonLocks.pick_def()["circumstances"] == RuleRows.FALLBACK_PICK_LOCK_CIRC, str(spent))
	var warned: Array[String] = []
	for action_key: String in dropped:
		if RuleRows.warnings().any(func(w: String) -> bool: return w.contains("no %s row" % action_key)):
			warned.append(action_key)
	TestFixtures.check(res, "rule rows missing warn once per row", warned == dropped
		and RuleRows.warnings().size() == dropped.size(), str(RuleRows.warnings()))


#A Defend row of another kind, a Dodge row with no formula and a Pick Lock row naming no circumstance each
#fall back and warn once, though the Defend row is read by both the EP cost and the formula.
static func _case_bad_rule_rows(res: Dictionary) -> void:
	var rows: Array[Dictionary] = _shipped_rows()
	_set_cell(rows, RuleRows.DEFEND, "Kind", "special")
	_set_cell(rows, RuleRows.DEFEND, "React To", "")
	_set_cell(rows, RuleRows.DODGE, "Roll", "auto")
	_set_cell(rows, RuleRows.PICK_LOCK, "Roll", "circ:")
	ActionSheet.load_rows(ActionSheet.COLUMNS, rows, "Actions.tsv", false)
	TestFixtures.check(res, "rule rows bad rows still load into the sheet", ActionSheet.errors().is_empty(),
		str(ActionSheet.errors()))
	TestFixtures.check(res, "rule rows bad rows fall back to the built-in values",
		RuleRows.defense_ep_cost() == RuleRows.FALLBACK_EP
		and RuleRows.defend_formula() == RuleRows.FALLBACK_DEFEND_FORMULA
		and RuleRows.dodge_formula() == RuleRows.FALLBACK_DODGE_FORMULA
		and RuleRows.pick_lock_circumstances() == RuleRows.FALLBACK_PICK_LOCK_CIRC, str(RuleRows.warnings()))
	var counts: Array[int] = [_warned(RuleRows.DEFEND + " row is not kind"),
		_warned(RuleRows.DODGE + " row has no check formula"), _warned(RuleRows.PICK_LOCK + " row names no circumstance")]
	TestFixtures.check(res, "rule rows bad rows warn once each",
		counts == [1, 1, 1] and RuleRows.warnings().size() == 3, str(RuleRows.warnings()))


#A misspelled or unparsable formula and a blank or negative EP cost fall back and warn.
static func _case_unreadable_values(res: Dictionary) -> void:
	var rows: Array[Dictionary] = _shipped_rows()
	_set_cell(rows, RuleRows.DEFEND, "Roll", "check:vigor:defnd")
	_set_cell(rows, RuleRows.DEFEND, "Cost", "")
	_set_cell(rows, RuleRows.DODGE, "Cost", "ep:-1")
	var resist_roll: String = String(_find(rows, RuleRows.RESIST).get("Roll", ""))
	_set_cell(rows, RuleRows.RESIST, "Roll", resist_roll.replace(":15|", ":15+|"))
	ActionSheet.load_rows(ActionSheet.COLUMNS, rows, "Actions.tsv", false)
	TestFixtures.check(res, "rule rows unreadable values still load into the sheet", ActionSheet.errors().is_empty(),
		str(ActionSheet.errors()))
	var m: MercenaryData = TestFixtures.fixed_merc("Rule Unreadable", MERC_EXTRAS, true)
	var spent: Dictionary = _defense_spend(m)
	TestFixtures.check(res, "rule rows blank and negative EP costs fall back to the built-in cost",
		RuleRows.defense_ep_cost() == RuleRows.FALLBACK_EP and spent["ep_spent"] == RuleRows.FALLBACK_EP
		and _warned(RuleRows.DEFEND + " row Cost has no positive ep") == 1
		and _warned(RuleRows.DODGE + " row Cost has no positive ep") == 1, "%s %s" % [spent, RuleRows.warnings()])
	TestFixtures.check(res, "rule rows unreadable formulas fall back to the built-in formulas",
		PerkValuation.defend_check_def(m)["formula"] == RuleRows.FALLBACK_DEFEND_FORMULA
		and StateInfliction.resist_def("vigor")["formula"] == RuleRows.FALLBACK_RESIST_FORMULA
		and _warned("formula 'defnd' is unreadable") == 1 and _warned("formula '15+' is unreadable") == 1,
		str(RuleRows.warnings()))
	TestFixtures.check(res, "rule rows readable formulas pass the formula check",
		CheckSystem.formula_is_readable("defend") and CheckSystem.formula_is_readable("dodge+5")
		and CheckSystem.formula_is_readable("max(vigor, 3) * rand_factor")
		and not CheckSystem.formula_is_readable("defnd") and not CheckSystem.formula_is_readable("15+"), "")


#Number of RuleRows warnings holding the text.
static func _warned(text: String) -> int:
	return RuleRows.warnings().filter(func(w: String) -> bool: return w.contains(text)).size()


#EP before, spent and left after one defended hit on a merc with EP to spare.
static func _defense_spend(m: MercenaryData) -> Dictionary:
	var before: int = ExcessPool.available_ep(m)
	var out: Dictionary = DefenseSystem.resolve(m, RAW_DAMAGE, DAMAGE_TYPE)
	return {"ep_before": before, "ep_spent": int(out["ep_spent"]), "ep_left": ExcessPool.available_ep(m)}


static func _shipped_rows() -> Array[Dictionary]:
	return TsvReader.load_header_rows(ActionSheet.PATH)


static func _find(rows: Array[Dictionary], action_key: String) -> Dictionary:
	for row: Dictionary in rows:
		if String(row.get("Action", "")).strip_edges() == action_key:
			return row
	return {}


static func _set_cell(rows: Array[Dictionary], action_key: String, column: String, value: String) -> void:
	_find(rows, action_key)[column] = value

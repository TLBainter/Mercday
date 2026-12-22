class_name RuleRows

#Engine values the rule rows of Actions.tsv hold: the Defend and Dodge EP cost and formulas, the Resist trial
#formula and the Pick Lock circumstances. A missing or unreadable row warns once and its built-in value is used.

const DEFEND := "Defend"
const DODGE := "Dodge"
const RESIST := "Resist"
const PICK_LOCK := "Pick Lock"
const RULE_KIND := "rule"

const FALLBACK_EP := 1
const FALLBACK_DEFEND_FORMULA := "defend"
const FALLBACK_DODGE_FORMULA := "dodge"
const FALLBACK_RESIST_FORMULA := "15"
const FALLBACK_PICK_LOCK_CIRC: Array[String] = [ConstCircumstances.FINESSE_DEXTERITY]

static var _values: Dictionary = {}
static var _warnings: Array[String] = []


#Clears the read values; ActionSheet calls it whenever the sheet reloads.
static func reset() -> void:
	_values.clear()
	_warnings.clear()


static func warnings() -> Array[String]:
	return _warnings.duplicate()


#EP one defence pays: Defend and Dodge roll together on one payment, so the dearer row sets it.
static func defense_ep_cost() -> int:
	if not _values.has("defense_ep"):
		_values["defense_ep"] = maxi(_ep_cost(DEFEND), _ep_cost(DODGE))
	return int(_values["defense_ep"])


static func defend_formula() -> String:
	return _formula(DEFEND, FALLBACK_DEFEND_FORMULA)


static func dodge_formula() -> String:
	return _formula(DODGE, FALLBACK_DODGE_FORMULA)


#Success chance formula of the Resist trial before the Resist (Stat) circumstance bonus.
static func resist_formula() -> String:
	return _formula(RESIST, FALLBACK_RESIST_FORMULA)


static func pick_lock_circumstances() -> Array[String]:
	var key: String = "circ:" + PICK_LOCK
	if not _values.has(key):
		var circ: Array[String] = FALLBACK_PICK_LOCK_CIRC.duplicate()
		var parsed: Dictionary = _rule_row(PICK_LOCK)
		if not parsed.is_empty():
			var named: Array = parsed["roll"]["circ"]
			if named.is_empty():
				_warn("%s row names no circumstance; using %s" % [PICK_LOCK, circ])
			else:
				circ.assign(named)
		_values[key] = circ
	return (_values[key] as Array[String]).duplicate()


#EP cost of one rule row; a cost below 1 (blank, ep:0 or negative) warns and gives the built-in cost.
static func _ep_cost(action_key: String) -> int:
	var parsed: Dictionary = _rule_row(action_key)
	if parsed.is_empty():
		return FALLBACK_EP
	var cost: int = int(parsed["cost"]["ep_cost"])
	if cost < 1:
		_warn("%s row Cost has no positive ep; using %d" % [action_key, FALLBACK_EP])
		return FALLBACK_EP
	return cost


static func _formula(action_key: String, fallback: String) -> String:
	var key: String = "formula:" + action_key
	if not _values.has(key):
		var formula: String = fallback
		var parsed: Dictionary = _rule_row(action_key)
		if not parsed.is_empty():
			var given: String = String(parsed["roll"]["formula"])
			if given == "":
				_warn("%s row has no check formula; using %s" % [action_key, fallback])
			elif not CheckSystem.formula_is_readable(given):
				_warn("%s row formula '%s' is unreadable; using %s" % [action_key, given, fallback])
			else:
				formula = given
		_values[key] = formula
	return String(_values[key])


#The parsed rule row of one action; {} with a warning when the sheet has none or the row is not a rule row.
static func _rule_row(action_key: String) -> Dictionary:
	var parsed: Dictionary = ActionSheet.row(action_key)
	if parsed.is_empty():
		_warn("Actions.tsv has no %s row; using the built-in value" % action_key)
		return {}
	if String(parsed["kind"]["value"]) != RULE_KIND:
		_warn("%s row is not kind %s; using the built-in value" % [action_key, RULE_KIND])
		return {}
	return parsed


static func _warn(text: String) -> void:
	if _warnings.has(text):
		return
	_warnings.append(text)
	push_warning("RuleRows: " + text)

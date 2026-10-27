class_name FormulaEventResolver

#Stub resolver for non-battle events: target and location terms read as zero until those systems exist.


static var _token_rx: RegEx = null


#One EventSheet.FORMULA_TOKEN regex: group 1 is team, target or location and group 2 the stat.
static func _ensure_rx() -> void:
	if _token_rx == null:
		_token_rx = RegEx.create_from_string(EventSheet.FORMULA_TOKEN)


#Every team.<stat> the formula names, in order of appearance; these are the event's check kinds.
static func check_kinds(formula: String) -> Array[String]:
	var out: Array[String] = []
	if formula.strip_edges() == "":
		return out
	_ensure_rx()
	for m: RegExMatch in _token_rx.search_all(formula):
		var kind: String = m.get_string(2)
		if m.get_string(1) == "team" and not out.has(kind):
			out.append(kind)
	return out


#team.<stat> reads the merc's stat; target and location terms read as 0.
static func evaluate(formula: String, merc: MercenaryData) -> float:
	if formula.strip_edges() == "":
		return 0.0
	_ensure_rx()
	var processed: String = formula
	var matches: Array[RegExMatch] = _token_rx.search_all(processed)
	for i: int in range(matches.size() - 1, -1, -1):
		var m: RegExMatch = matches[i]
		var text: String = "0.0"
		if m.get_string(1) == "team":
			text = "%.4f" % (float(merc.stats.get(m.get_string(2), 0.0)) if merc != null else 0.0)
		processed = processed.substr(0, m.get_start()) + text + processed.substr(m.get_end())
	var result: Variant = _eval_expression(processed, "FormulaEventResolver: bad formula '%s'" % formula)
	if result == null:
		return 0.0
	return float(result)


#Runs one fully substituted expression; null with the pushed message when it fails to parse or run.
static func _eval_expression(expr: String, message: String) -> Variant:
	var e := Expression.new()
	if e.parse(expr) != OK:
		push_error(message)
		return null
	var result: Variant = e.execute([])
	if e.has_execute_failed():
		push_error(message)
		return null
	return result


static func resolve(event: EventData, run: ContractRun) -> Dictionary:
	if event == null or run == null:
		return EventRunner.outcome(event)
	var out: Dictionary = EventRunner.outcome(event)
	var living: Array[MercenaryData] = run.living_team()
	run.emit("FORMULA STUB: target.<stat> and location.difficulty read as 0")
	var notes: Array[String] = ["formula stub"]
	out["notes"] = notes
	var parts: Array[String] = []
	var total: float = 0.0
	var leader: MercenaryData = run.leader()
	for merc: MercenaryData in living:
		var value: float = float(OverallSuccess.for_merc(run.contract, living, merc, event, leader)["value"]) \
			+ evaluate(event.success_formula, merc)
		total += value
		parts.append("%s %.1f" % [merc.merc_name, value])
	var target: float = total / float(living.size()) if not living.is_empty() else 0.0
	if not parts.is_empty():
		run.emit("EVENT VALUES: %s" % ", ".join(parts))
	var roll: int = randi_range(1, 100)
	var success: bool = float(roll) <= target
	out["success"] = success
	run.emit("GROUP CHECK: %s target %.1f roll %d -> %s" % [event.event_name, target, roll, "success" if success else "failure"])
	var kinds: Array[String] = check_kinds(event.success_formula)
	if not kinds.is_empty():
		for merc: MercenaryData in living:
			for kind: String in kinds:
				LifepathTally.record_check(merc, kind, 1 if success else 0, success, kind == kinds[0])
		run.emit("CONTRACT CHECK: %s recorded %s as %s for %d mercs"
			% [event.event_name, ", ".join(kinds), "success" if success else "failure", living.size()])
	return out

class_name ContractModifiers

#Applies a contract's stat and circumstance boosts to a team and reverts them from the same record.


static func stat_key(display: String) -> String:
	return display.to_lower().replace(" ", "_")


static func apply(contract: ContractData, team: Array[MercenaryData]) -> Dictionary:
	var record: Dictionary = {"stats": {}, "circ": {}, "lines": []}
	var lines: Array[String] = []
	if contract == null:
		record["lines"] = lines
		return record
	for merc: MercenaryData in team:
		if merc == null:
			continue
		var base_values: Dictionary = merc.stats.duplicate()
		var stat_deltas: Dictionary = (record["stats"] as Dictionary).get(merc, {})
		for display: String in contract.stat_boosts:
			var key: String = stat_key(display)
			if not merc.stats.has(key):
				lines.append("CONTRACT BOOST SKIPPED: %s %s (no stat)" % [merc.merc_name, display])
				continue
			var percent: float = float(contract.stat_boosts[display])
			var old_value: float = float(base_values.get(key, merc.stats[key]))
			#A contract boost is a percent of the computed value, so it rides the multiplier channel.
			var fraction: float = percent / 100.0
			StatCalculator.add_percent(merc, key, fraction)
			StatCalculator.refresh(merc)
			stat_deltas[key] = float(stat_deltas.get(key, 0.0)) + fraction
			lines.append("CONTRACT BOOST: %s %s +%s%% (%.1f -> %.1f)"
				% [merc.merc_name, display, _pct_text(percent), old_value, float(merc.stats[key])])
		if not stat_deltas.is_empty():
			(record["stats"] as Dictionary)[merc] = stat_deltas
		var circ_deltas: Dictionary = (record["circ"] as Dictionary).get(merc, {})
		for display: String in contract.circumstance_boosts:
			if not bool(merc.circumstance_flags.get(display, false)):
				continue
			var delta: float = add_circumstance(merc, display, float(contract.circumstance_boosts[display]))
			circ_deltas[display] = float(circ_deltas.get(display, 0.0)) + delta
			lines.append("CONTRACT CIRCUMSTANCE: %s %s +%.2f" % [merc.merc_name, display, delta])
		if not circ_deltas.is_empty():
			(record["circ"] as Dictionary)[merc] = circ_deltas
	record["lines"] = lines
	return record


static func revert(record: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	if record == null or record.is_empty():
		return lines
	var circ_map: Dictionary = record.get("circ", {}) as Dictionary
	for merc: MercenaryData in circ_map:
		if merc == null:
			continue
		lines.append_array(remove_circumstances(merc, circ_map[merc] as Dictionary, "CONTRACT BOOST REVERTED:"))
	var stat_map: Dictionary = record.get("stats", {}) as Dictionary
	for merc: MercenaryData in stat_map:
		if merc == null:
			continue
		var deltas: Dictionary = stat_map[merc] as Dictionary
		var keys: Array = deltas.keys()
		keys.reverse()
		for key: String in keys:
			var fraction: float = float(deltas[key])
			StatCalculator.add_percent(merc, key, -fraction)
			StatCalculator.refresh(merc)
			lines.append("CONTRACT BOOST REVERTED: %s %s -%s%%" % [merc.merc_name, key, _pct_text(fraction * 100.0)])
	record["stats"] = {}
	record["circ"] = {}
	return lines


#Adds percent of (15 + the current extra) to one circumstance bonus and returns the amount added.
static func add_circumstance(merc: MercenaryData, display: String, percent: float) -> float:
	var existing: float = float(merc.circumstance_additional_bonus.get(display, 0.0))
	var delta: float = percent / 100.0 * (15.0 + existing)
	StatCalculator.prime(merc)
	merc.circumstance_additional_bonus[display] = existing + delta
	StatCalculator.refresh(merc)
	return delta


#Takes each display's added amount back off, last added first; one prefixed log line per display.
static func remove_circumstances(merc: MercenaryData, deltas: Dictionary, prefix: String) -> Array[String]:
	var lines: Array[String] = []
	var displays: Array = deltas.keys()
	displays.reverse()
	for display: String in displays:
		var delta: float = float(deltas[display])
		StatCalculator.prime(merc)
		merc.circumstance_additional_bonus[display] = float(merc.circumstance_additional_bonus.get(display, 0.0)) - delta
		StatCalculator.refresh(merc)
		lines.append("%s %s %s -%.2f" % [prefix, merc.merc_name, display, delta])
	return lines


#Matched knowledge, tool and own-tradition values of a Checks.tsv row, summed as threshold points.
static func row_points(merc: MercenaryData, parsed: Dictionary) -> float:
	if merc == null or parsed.is_empty():
		return 0.0
	var total: float = 0.0
	for entry: Dictionary in parsed.get("knowledges", []):
		if knowledge_matches(merc, String(entry.get("name", ""))):
			total += float(entry.get("percent", 0))
	for entry: Dictionary in parsed.get("tools", []):
		if tool_matches(merc, String(entry.get("name", ""))):
			total += float(entry.get("percent", 0))
	for entry: Dictionary in parsed.get("traditions", []):
		if tradition_matches(merc, String(entry.get("name", ""))):
			total += float(entry.get("value", 0))
	return total


#A check row's points as one delta that never takes the stat below 0; then its circumstance percents.
static func apply_check_boosts(merc: MercenaryData, parsed: Dictionary, base0: float,
		floor_delta: float = 0.0) -> Dictionary:
	var lines: Array[String] = []
	var record: Dictionary = {"merc": merc, "delta": 0.0, "circ": {}, "lines": lines}
	if merc == null or parsed.is_empty():
		return record
	var points: float = row_points(merc, parsed)
	if points != 0.0:
		var delta: float = maxf(-(base0 + floor_delta), points)
		OverallSuccess.apply_delta(merc, delta)
		record["delta"] = delta
		lines.append("CHECK BOOST: %s row %+d points -> delta %.1f" % [merc.merc_name, roundi(points), delta])
	var circ: Dictionary = record["circ"]
	for entry: Dictionary in parsed.get("circumstances", []):
		var display: String = String(entry.get("name", ""))
		var circ_percent: float = float(entry.get("percent", 0))
		if circ_percent <= 0.0 or not bool(merc.circumstance_flags.get(display, false)):
			continue
		var circ_delta: float = add_circumstance(merc, display, circ_percent)
		circ[display] = float(circ.get(display, 0.0)) + circ_delta
		lines.append("CHECK CIRCUMSTANCE: %s %s +%.2f" % [merc.merc_name, display, circ_delta])
	return record


static func revert_check_boosts(record: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	if record.is_empty():
		return lines
	var merc: MercenaryData = record.get("merc") as MercenaryData
	if merc != null:
		lines.append_array(remove_circumstances(merc, record.get("circ", {}) as Dictionary, "CHECK BOOST REVERTED:"))
		var delta: float = float(record.get("delta", 0.0))
		if delta != 0.0:
			OverallSuccess.revert_event_delta({merc: delta})
			lines.append("CHECK BOOST REVERTED: %s row delta %.1f" % [merc.merc_name, delta])
	record.clear()
	return lines


static func knowledge_matches(merc: MercenaryData, name: String) -> bool:
	if merc == null:
		return false
	var want: String = name.to_lower()
	for k: UtilityTraitData in merc.knowledges:
		if k != null and k.utility_name.to_lower() == want:
			return true
	return false


static func tool_matches(merc: MercenaryData, name: String) -> bool:
	if merc == null or name == "":
		return false
	var want: String = name.to_lower()
	for t: UtilityTraitData in merc.tools:
		if t != null and t.utility_name.to_lower().begins_with(want):
			return true
	return false


static func tradition_matches(merc: MercenaryData, name: String) -> bool:
	if merc == null or merc.tradition == null:
		return false
	return merc.tradition.tradition_name.to_lower() == name.to_lower()


#Every knowledge, tool and tradition boost row the merc matches, as {kind, name, pct}.
static func matched_rows(contract: ContractData, merc: MercenaryData) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if contract == null or merc == null:
		return out
	for name: String in contract.knowledge_boosts:
		if knowledge_matches(merc, name):
			out.append({"kind": "knowledge", "name": name, "pct": float(contract.knowledge_boosts[name])})
	for name: String in contract.tool_boosts:
		if tool_matches(merc, name):
			out.append({"kind": "tool", "name": name, "pct": float(contract.tool_boosts[name])})
	for name: String in contract.tradition_boosts:
		if tradition_matches(merc, name):
			out.append({"kind": "tradition", "name": name, "pct": float(contract.tradition_boosts[name])})
	return out


#The merc's own matched rows plus each shared row it does not already match.
static func boost_percent(contract: ContractData, merc: MercenaryData, shared: Array[Dictionary] = []) -> float:
	if contract == null or merc == null:
		return 0.0
	var own: Array[Dictionary] = matched_rows(contract, merc)
	var total: float = 0.0
	for row: Dictionary in own:
		total += float(row["pct"])
	for row: Dictionary in shared:
		if not has_row(own, row):
			total += float(row["pct"])
	return total


static func has_row(rows: Array[Dictionary], row: Dictionary) -> bool:
	for other: Dictionary in rows:
		if String(other["kind"]) == String(row["kind"]) and String(other["name"]) == String(row["name"]):
			return true
	return false


static func _pct_text(percent: float) -> String:
	if is_equal_approx(percent, floor(percent)):
		return "%d" % int(percent)
	return "%.1f" % percent

class_name ActionTokenWriter

#Writes an ActionData back into Actions.tsv cells; ActionSheet.parse_row of the result rebuilds the same action.

const MODE_SUFFIX: Dictionary = {"fixed": "", "attack_base": ":attack", "move_base": ":move"}


#Column name to cell text for one action. action_key names the row; sets is the Sets cell.
static func write(action: ActionData, action_key: String = "", sets: String = "") -> Dictionary:
	var key: String = action_key if action_key != "" else action.action_name
	var decision: DecisionData = action.decision
	var effect: EffectAction = action as EffectAction
	var multi: MultiAction = action as MultiAction
	var target: Dictionary = {"mode": action.target_mode}
	if effect != null:
		target = effect.target_spec
	elif multi != null and not multi.target_spec.is_empty():
		target = multi.target_spec
	return {
		"Action": key,
		"Engine Name": action.action_name if action.action_name != key else "",
		"Sets": sets,
		"Enabled": "TRUE" if action.enabled else "FALSE",
		"Class": class_cell(action),
		"Kind": action.execution_type,
		"Priority": str(action.priority),
		"Cost": cost_cell(action, sets),
		"Target": target_cell(target),
		"Require": require_cell(action.snap_require),
		"Flags": flags_cell(action_flags(action)),
		"React To": action.trigger if action.is_reactive else "",
		"Threshold": FacetFactory.format_float(decision.threshold if decision != null else 0.5),
		"Decide": decide_cell(decision),
		"Roll": roll_cell(effect.roll_spec) if effect != null else "",
		"Damage": damage_cell(effect.damage_packets) if effect != null else "",
		"Inflict": inflict_cell(effect.inflicts, effect.pushes, effect.zones) if effect != null else "",
		"Remove": remove_cell(effect.removes) if effect != null else "",
		"Notes": "",
	}


#One TSV line in ActionSheet.COLUMNS order.
static func write_line(action: ActionData, action_key: String = "", sets: String = "") -> String:
	var cells: Dictionary = write(action, action_key, sets)
	var out: PackedStringArray = []
	for column: String in ActionSheet.COLUMNS:
		out.append(String(cells.get(column, "")))
	return "\t".join(out)


static func class_cell(action: ActionData) -> String:
	if action is MoveCloseAction:
		return "MoveClose"
	if action is DrawAction:
		return "Draw"
	if action is ClimbAction:
		return "Climb"
	if action is JumpAction:
		return "Jump"
	return ""


#A row in the monster set always costs a fixed 1 AP.
static func cost_cell(action: ActionData, sets: String = "") -> String:
	if in_monster_set(sets):
		return cost_text(1, action.ep_cost, "fixed", action.mp_cost)
	return cost_text(action.ap_cost, action.ep_cost, action.ap_cost_mode, action.mp_cost)


#ap_mode is an ActionTokens.COST_MODES value: fixed, attack_base or move_base.
static func cost_text(ap: int, ep: int, ap_mode: String, mp: int = 0) -> String:
	var tokens: Array[String] = []
	var suffix: String = String(MODE_SUFFIX.get(ap_mode, ""))
	if ap != 0 or suffix != "":
		tokens.append("ap:%d%s" % [ap, suffix])
	if ep != 0:
		tokens.append("ep:%d" % ep)
	if mp > 0:
		tokens.append("mp:%d" % mp)
	return "|".join(tokens)


#True when the monster set is the only set a Sets cell names; shared rows keep their own AP.
static func in_monster_set(sets: String) -> bool:
	var found: bool = false
	for set_id: String in sets.split(","):
		var id: String = set_id.strip_edges().to_lower()
		if id == "":
			continue
		if id != ActionSheet.MONSTER_SET:
			return false
		found = true
	return found


#A Target cell from a parse_target dictionary: the mode or the pick, then seen, range, reach, the area tokens and held.
static func target_cell(target: Dictionary) -> String:
	var tokens: Array[String] = []
	var mode: String = String(target.get("mode", "none"))
	var pick: String = String(target.get("pick", ""))
	if mode != "none" and mode != "":
		tokens.append("mode:" + mode)
	if pick == "self" or pick == "point":
		tokens.append(pick)
	elif pick != "":
		tokens.append("%s:%d" % [pick, int(target.get("count", 1))])
	if bool(target.get("seen", false)):
		tokens.append("seen")
	if int(target.get("range", -1)) >= 0:
		tokens.append("range:%d" % int(target["range"]))
	elif int(target.get("range_pace", 0)) > 0:
		tokens.append("range:pace:%d" % int(target["range_pace"]))
	if int(target.get("min_range", 0)) > 0:
		tokens.append("min_range:%d" % int(target["min_range"]))
	if String(target.get("reach", "")) != "":
		tokens.append("reach:" + String(target["reach"]))
	var areas: Array = target.get("areas", [])
	if areas.is_empty() and not (target.get("area", {}) as Dictionary).is_empty():
		areas = [target["area"]]
	tokens.append_array(area_tokens(areas))
	if String(target.get("area_from", "")) == "self":
		tokens.append("area_from:self")
	if bool(target.get("area_through", false)):
		tokens.append("area_through:yes")
	if not bool(target.get("allies_hit", true)):
		tokens.append("allies_hit:no")
	if bool(target.get("held", false)):
		tokens.append("held:yes")
	return "|".join(tokens)


#One area token per parse_target "areas" entry, in order.
static func area_tokens(entries: Array) -> Array[String]:
	var tokens: Array[String] = []
	for entry: Dictionary in entries:
		var shape: String = String(entry.get("shape", "sphere"))
		var dims: String = ""
		match shape:
			"sphere":
				dims = _number(float(entry.get("diameter", 0.0)))
			"cone":
				dims = str(int(entry.get("length", 0)))
			"rect":
				dims = "%dx%d" % [int(entry.get("a", 0)), int(entry.get("b", 0))]
			_:
				dims = str(int(entry.get("side", 0)))
		tokens.append("area:%s:%s%s" % [shape, dims, band_text(entry)])
	return tokens


#":<stat>:<lo>[:<hi>]" for a banded entry, "" for an unbanded one.
static func band_text(entry: Dictionary) -> String:
	var stat: String = String(entry.get("stat", ""))
	if stat == "":
		return ""
	var text: String = ":%s:%d" % [stat, int(entry.get("lo", 0))]
	if int(entry.get("hi", -1)) >= 0:
		text += ":%d" % int(entry["hi"])
	return text


#The set flags in ActionTokens.FLAGS order joined by "|".
static func flags_cell(flags: Array) -> String:
	var tokens: Array[String] = []
	for flag: String in ActionTokens.FLAGS:
		if flags.has(flag):
			tokens.append(flag)
	return "|".join(tokens)


#The Flags names an action carries.
static func action_flags(action: ActionData) -> Array[String]:
	var out: Array[String] = []
	for flag: String in ActionTokens.FLAGS:
		if bool(action.get(flag)):
			out.append(flag)
	return out


#push:<paces>|size_diff with :on:trade when it trades; hit writes no suffix.
static func push_token(push: Dictionary) -> String:
	var text: String = "push:" + ("size_diff" if bool(push.get("size_diff", false)) else str(int(push.get("paces", 0))))
	if String(push.get("on", "hit")) != "hit":
		text += ":on:" + String(push["on"])
	return text


#zone:<kind>:<diameter>:<life>[:<minutes>][:level:<lo>[:<hi>]].
static func zone_token(zone: Dictionary) -> String:
	var text: String = "zone:%s:%d:%s" % [String(zone.get("kind", "")), int(zone.get("diameter", 0)),
		String(zone.get("life", ""))]
	if String(zone.get("life", "")) == "minutes":
		text += ":%d" % int(zone.get("minutes", 0))
	return text + band_text(zone)


#A Roll cell from a parse_roll dictionary; the default defense (defend and dodge) writes no token.
static func roll_cell(roll: Dictionary) -> String:
	var tokens: Array[String] = []
	var mode: String = String(roll.get("mode", ""))
	if mode == "weapon" or mode == "auto":
		tokens.append(mode)
	elif mode == "natural":
		tokens.append("natural:ranged" if String(roll.get("kind", "melee")) == "ranged" else "natural")
	elif mode == "check" or mode == "vs":
		tokens.append("%s:%s:%s" % [mode, ",".join(PackedStringArray(roll.get("stats", []))), String(roll.get("formula", ""))])
	var circ: Array = roll.get("circ", [])
	if not circ.is_empty():
		tokens.append("circ:" + ",".join(PackedStringArray(circ)))
	var defense: Array = roll.get("defense", ActionTokens.DEFENSES)
	if defense.is_empty():
		tokens.append("defense:none")
	elif defense != ActionTokens.DEFENSES:
		tokens.append("defense:" + ",".join(PackedStringArray(defense)))
	if String(roll.get("avoid", "")) != "":
		tokens.append("avoid:" + String(roll["avoid"]))
	return "|".join(tokens)


#A Damage cell from parse_damage packets, one dmg token per packet in order.
static func damage_cell(packets: Array) -> String:
	var tokens: Array[String] = []
	for packet: Dictionary in packets:
		tokens.append("dmg:%s:%s" % [String(packet.get("expr", "")), String(packet.get("type", ""))])
	return " | ".join(tokens)


#An Inflict cell from parse_inflict lists: inflict, then push, then zone tokens; hit is the default on and writes no token.
static func inflict_cell(inflicts: Array, pushes: Array = [], zones: Array = []) -> String:
	var tokens: Array[String] = []
	for spec: Dictionary in inflicts:
		var parts: Array[String] = ["inflict", String(spec.get("state", ""))]
		if bool(spec.get("default", false)):
			parts.append("default")
		var resist: Dictionary = spec.get("resist", {})
		if not resist.is_empty():
			parts.append_array(["resist", String(resist["stat"]), str(int(resist["n"]))])
		if String(spec.get("retry", "")) != "":
			parts.append_array(["retry", String(spec["retry"])])
		var retry_check: Dictionary = spec.get("retry_check", {})
		if not retry_check.is_empty():
			parts.append_array(["retry_check", String(retry_check["stat"]), str(int(retry_check["n"]))])
		var duration: String = String(spec.get("duration", ""))
		if duration != "":
			parts.append_array(["for", duration.get_slice(" ", 0), duration.get_slice(" ", 1).to_lower()])
		if String(spec.get("until", "")) != "":
			parts.append_array(["until", String(spec["until"])])
		var sev: Array = spec.get("sev", [])
		if not sev.is_empty():
			parts.append_array(["sev", expr_text(sev)])
		if String(spec.get("on", "hit")) != "hit":
			parts.append_array(["on", String(spec["on"])])
		var flaws: Array = spec.get("flaws", [])
		if not flaws.is_empty():
			parts.append_array(["flaws", expr_text(flaws)])
		tokens.append(":".join(parts))
	for push: Dictionary in pushes:
		tokens.append(push_token(push))
	for zone: Dictionary in zones:
		tokens.append(zone_token(zone))
	return " | ".join(tokens)


#A Remove cell from parse_remove specs; on target is the default and writes no token.
static func remove_cell(removes: Array) -> String:
	var tokens: Array[String] = []
	for spec: Dictionary in removes:
		var parts: Array[String] = ["remove", String(spec.get("state", ""))]
		if String(spec.get("on", "target")) == "self":
			parts.append_array(["on", "self"])
		var check: Dictionary = spec.get("check", {})
		if not check.is_empty():
			parts.append_array(["check", String(check["stat"]), str(int(check["n"]))])
		tokens.append(":".join(parts))
	return " | ".join(tokens)


#A Decide cell from parse_facets specs, export values written as given.
static func facets_cell(specs: Array) -> String:
	var tokens: Array[String] = []
	for spec: Dictionary in specs:
		var parts: Array[String] = [String(spec.get("class", ""))]
		if bool(spec.get("required", false)):
			parts.append("req")
		if bool(spec.get("invert", false)):
			parts.append("inv")
		var weight: float = float(spec.get("weight", 1.0))
		if not is_equal_approx(weight, 1.0):
			parts.append("w=" + FacetFactory.format_float(weight))
		var exports: Dictionary = spec.get("exports", {})
		for key: String in exports:
			parts.append("%s=%s" % [key, String(exports[key])])
		tokens.append(":".join(parts))
	return " | ".join(tokens)


#The text of parse_expr terms; a stat alias prints in capitals (LVL), a raw stat key as written.
static func expr_text(terms: Array) -> String:
	var out: String = ""
	for i: int in range(terms.size()):
		var term: Dictionary = terms[i]
		if int(term.get("sign", 1)) < 0:
			out += "-"
		elif i > 0:
			out += "+"
		out += _atom_text(term.get("atom", {}))
		var div: Dictionary = term.get("div", {})
		if not div.is_empty():
			out += "/" + _atom_text(div)
	return out


static func _atom_text(atom: Dictionary) -> String:
	match String(atom.get("kind", "")):
		"int":
			return str(int(atom["value"]))
		"dice":
			return "%dd%d" % [int(atom["count"]), int(atom["sides"])]
		"success", "weapon":
			return String(atom["kind"])
		"max", "min":
			return "%s(%s,%s)" % [String(atom["kind"]), _atom_text(atom["a"]), _atom_text(atom["b"])]
		"stat":
			var text: String = String(atom.get("text", atom.get("stat", "")))
			return text.to_upper() if ActionTokens.STAT_ALIASES.has(text) else text
	return ""


#Whole numbers without a decimal point, as area diameters are usually written.
static func _number(value: float) -> String:
	return str(int(value)) if is_equal_approx(value, roundf(value)) else str(value)


static func require_cell(require: Dictionary) -> String:
	var tokens: Array[String] = []
	for key: String in require:
		tokens.append("%s:%s" % [key, "yes" if bool(require[key]) else "no"])
	return "|".join(tokens)


static func decide_cell(decision: DecisionData) -> String:
	if decision == null:
		return ""
	var tokens: Array[String] = []
	for facet: DecisionFacet in decision.facets:
		tokens.append(facet_token(facet))
	return " | ".join(tokens)


#<Facet>[:req][:inv][:w=<float>][:<export>=<value>]...
static func facet_token(facet: DecisionFacet) -> String:
	var parts: Array[String] = [FacetFactory.token_name(facet)]
	if facet.is_required:
		parts.append("req")
	if facet.invert:
		parts.append("inv")
	if not is_equal_approx(facet.weight, 1.0):
		parts.append("w=" + FacetFactory.format_float(facet.weight))
	parts.append_array(FacetFactory.export_tokens(facet))
	return ":".join(parts)

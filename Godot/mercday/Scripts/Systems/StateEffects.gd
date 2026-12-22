class_name StateEffects

#Verbs whose plain numeric arguments grow with the severity an effect row inflicted the state at.
const SEVERITY_VERBS: Array[String] = ["dot", "check", "attack", "attack_vs", "damage_taken"]
#Passive token a creature carries when it senses without sight.
const BLINDSIGHT_TOKEN := "sense:blindsight"


#One entry per effect token of every active state: state, token, parts, count and source.
#A non-empty verb keeps only that verb's tokens, so the caller does not parse the rest.
static func active_effects(merc: Battler, verb: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for state_name: String in ConstStates.held_state_names(merc):
		var count := ConstStates.get_count(merc, state_name)
		var severity: int = int(merc.state_severity.get(state_name, 1))
		for token: String in ConstStates.DATA[state_name]["effects"]:
			if not verb.is_empty() and token != verb and not token.begins_with(verb + ":"):
				continue
			var parts: PackedStringArray = StateTokens.token_parts(token)
			if severity > 1:
				parts = scale_parts(parts, severity)
			out.append({"state": state_name, "token": token, "parts": parts,
				"count": count, "source": ConstStates.get_source(merc, state_name)})
	return out


#Plain numeric arguments of a severity-scaled verb times severity; multipliers, "=" values and caps keep theirs.
static func scale_parts(parts: PackedStringArray, severity: int) -> PackedStringArray:
	if parts.is_empty() or not SEVERITY_VERBS.has(parts[0]):
		return parts
	var out := PackedStringArray(parts)
	for i: int in range(1, out.size()):
		var text: String = out[i]
		var plus: bool = text.begins_with("+")
		var bare: String = text.substr(1) if plus else text
		if not bare.is_valid_float():
			continue
		var scaled: float = bare.to_float() * float(severity)
		var shown: String = str(int(scaled)) if bare.is_valid_int() else str(scaled)
		out[i] = ("+" + shown) if plus else shown
	return out


#check:<stats|all>:<+n|-n|flaw:+n|enhance:+n|auto_fail>[:per_stack] on a check made with stat_key.
static func check_modifier(merc: Battler, stat_key: String) -> Dictionary:
	var out := {"threshold": 0.0, "flaws": 0, "enhancements": 0, "auto_fail": false, "states": []}
	for e: Dictionary in active_effects(merc, "check"):
		var p: PackedStringArray = e["parts"]
		if p.size() < 3 or not StateTokens.spec_matches(p[1], stat_key):
			continue
		var mult: int = int(e["count"]) if p.has("per_stack") else 1
		match p[2]:
			"flaw":
				out["flaws"] += int(StateTokens.num(p, 3)) * mult
			"enhance":
				out["enhancements"] += int(StateTokens.num(p, 3)) * mult
			"auto_fail":
				out["auto_fail"] = true
			"vs_source":
				continue
			_:
				out["threshold"] += StateTokens.num(p, 2) * float(mult)
		(out["states"] as Array).append(e["state"])
	return out


#attack:<kinds|all>:<flaw|enhance>:<+n> on the attacker; kind is melee, ranged or thrown.
static func attack_modifier(merc: Battler, kind: String) -> Dictionary:
	return _attack_tokens(merc, "attack", kind)


#attack_vs:<kinds|all>:<flaw|enhance>:<+n> on the target of an attack.
static func attack_vs_modifier(target: Battler, kind: String) -> Dictionary:
	return _attack_tokens(target, "attack_vs", kind)


#attack:<kinds|all>:success:+<n> summed; successes added to an attack roll, never counted as dice.
static func attack_success_bonus(battler: Battler, kind: String) -> int:
	var total := 0
	for e: Dictionary in active_effects(battler, "attack"):
		var p: PackedStringArray = e["parts"]
		if p.size() >= 4 and p[2] == "success" and StateTokens.spec_matches(p[1], kind):
			total += int(StateTokens.num(p, 3))
	return total


static func _attack_tokens(merc: Battler, verb: String, kind: String) -> Dictionary:
	var out := {"flaws": 0, "enhancements": 0, "states": []}
	for e: Dictionary in active_effects(merc, verb):
		var p: PackedStringArray = e["parts"]
		if p.size() < 4 or p[2] == "success" or not StateTokens.spec_matches(p[1], kind):
			continue
		if p[2] == "flaw":
			out["flaws"] += int(StateTokens.num(p, 3))
		elif p[2] == "enhance":
			out["enhancements"] += int(StateTokens.num(p, 3))
		(out["states"] as Array).append(e["state"])
	return out


#"immune", "susceptible", "protected" or "none" for a damage type from the active states.
static func damage_modifier(merc: Battler, damage_type: String) -> String:
	var type_lower := damage_type.to_lower()
	var found := "none"
	for e: Dictionary in active_effects(merc):
		var p: PackedStringArray = e["parts"]
		if p.size() < 2 or not StateTokens.spec_matches(p[1], type_lower):
			continue
		match p[0]:
			"immune":
				return "immune"
			"susceptible":
				found = "susceptible"
			"protected":
				if found == "none":
					found = "protected"
	return found


#cost:<ap|ep>:x<n>; the product of every multiplier, 1 when none applies.
static func cost_multiplier(merc: Battler, resource: String) -> int:
	var mult := 1
	for e: Dictionary in active_effects(merc, "cost"):
		var p: PackedStringArray = e["parts"]
		if p.size() >= 3 and StateTokens.spec_matches(p[1], resource) and p[2].begins_with("x"):
			mult *= maxi(1, p[2].substr(1).to_int())
	return mult


#block:<subject...>[:except:<a>,<b>]; queries read "action:move", "spend:ep:defend", "ability:fly".
static func is_blocked(merc: Battler, query: String) -> bool:
	var q := query.split(":")
	for e: Dictionary in active_effects(merc, "block"):
		var p: PackedStringArray = e["parts"]
		var subject := block_subject(p)
		var exceptions: Array[String] = []
		for i: int in range(subject.size() + 2, p.size()):
			if p[i] != "except":
				exceptions.append_array(p[i].split(","))
		if not _subject_matches(subject, q):
			continue
		if exceptions.has(q[q.size() - 1]):
			continue
		return true
	return false


#The parts of a block token between the verb and "except".
static func block_subject(parts: PackedStringArray) -> Array[String]:
	var subject: Array[String] = []
	for i: int in range(1, parts.size()):
		if parts[i] == "except":
			break
		subject.append(parts[i])
	return subject


static func _subject_matches(subject: Array[String], q: PackedStringArray) -> bool:
	if subject.size() > q.size():
		return false
	for i: int in range(subject.size()):
		if subject[i] == "all":
			return true
		if subject[i] != q[i]:
			return false
	return true


#dot:<type>:<n>; damage taken at the start of the merc's turn.
static func dot_effects(merc: Battler) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in active_effects(merc, "dot"):
		var p: PackedStringArray = e["parts"]
		if p.size() >= 3:
			out.append({"state": e["state"], "type": p[1].capitalize(), "amount": int(StateTokens.num(p, 2))})
	return out


#The "suffocate" token shares one breath countdown between Suffocating and Drowning.
static func is_suffocating(merc: Battler) -> bool:
	return not active_effects(merc, "suffocate").is_empty()


#move:max_paces:<n> and stat:speed:=0; -1 when the merc's paces are not capped.
#A crawling merc is Deposed for the combat modifiers only, so that state's pace cap is ignored.
static func max_paces(merc: Battler) -> int:
	var cap := -1
	for e: Dictionary in active_effects(merc):
		var p: PackedStringArray = e["parts"]
		var value := -1
		if p[0] == "move" and p.size() >= 3 and p[1] == "max_paces":
			if merc.crawling and str(e["state"]) == ConstStates.DEPOSED:
				continue
			value = int(StateTokens.num(p, 2))
		elif p[0] == "stat" and p.size() >= 3 and p[1] == "speed" and p[2] == "=0":
			value = 0
		if value >= 0 and (cap < 0 or value < cap):
			cap = value
	return cap


#move:pace:<n> summed over the held states; 0 when none.
static func pace_modifier(merc: Battler) -> int:
	var total := 0
	for e: Dictionary in active_effects(merc, "move"):
		var p: PackedStringArray = e["parts"]
		if p.size() >= 3 and p[1] == "pace":
			total += int(StateTokens.num(p, 2))
	return total


#damage_taken:direct and damage_taken:+n.
static func damage_taken(merc: Battler) -> Dictionary:
	var out := {"direct": false, "bonus": 0}
	for e: Dictionary in active_effects(merc, "damage_taken"):
		var p: PackedStringArray = e["parts"]
		if p.size() < 2:
			continue
		if p[1] == "direct":
			out["direct"] = true
		else:
			out["bonus"] += int(StateTokens.num(p, 1))
	return out


#target:block:source; enemies the merc may not target.
static func blocked_targets(merc: Battler) -> Array[Battler]:
	var out: Array[Battler] = []
	for e: Dictionary in active_effects(merc, "target"):
		var p: PackedStringArray = e["parts"]
		if p.size() >= 3 and p[1] == "block" and p[2] == "source":
			var src: Battler = e["source"]
			if src != null and not out.has(src):
				out.append(src)
	return out


#"passive" when a passive_effects token grants immunity, "state" when an active state token does, else "".
static func immune_source(merc: Battler, state_name: String) -> String:
	if state_name in ConstStates.NEVER_IMMUNE:
		return ""
	var want := StateTokens.normalize_token(state_name)
	if merc.passive_effects.has("immune:" + want):
		return "passive"
	return "state" if _active_state_token(merc, "immune", want) else ""


static func is_immune(merc: Battler, state_name: String) -> bool:
	return immune_source(merc, state_name) != ""


#Paces within which the merc senses creatures that darkness hides; 0 without the sense or while a state sets it to 0.
static func blindsight_range(merc: Battler) -> int:
	if merc == null or not merc.passive_effects.has(BLINDSIGHT_TOKEN):
		return 0
	for e: Dictionary in active_effects(merc, "stat"):
		var p: PackedStringArray = e["parts"]
		if p.size() >= 3 and p[1] == "blindsight" and p[2] == "=0":
			return 0
	return maxi(0, int(merc.stats.get("blindsight", 0)))


#True when a passive_effects token or an active effect reads "<verb>:<state_name>".
static func has_state_token(merc: Battler, verb: String, state_name: String) -> bool:
	var want := StateTokens.normalize_token(state_name)
	for tok: String in merc.passive_effects:
		var pp := tok.split(":")
		if pp.size() >= 2 and pp[0] == verb and pp[1].split(",").has(want):
			return true
	return _active_state_token(merc, verb, want)


static func _active_state_token(merc: Battler, verb: String, want: String) -> bool:
	for e: Dictionary in StateEffects.active_effects(merc, verb):
		var p: PackedStringArray = e["parts"]
		if p.size() >= 2 and p[1].split(",").has(want):
			return true
	return false


#susceptible:<state> flaws the resist roll, protected:<state> enhances it; susceptible wins, nothing stacks.
static func resist_bias(merc: Battler, state_name: String) -> Dictionary:
	if has_state_token(merc, "susceptible", state_name):
		return {"enhancements": 0, "flaws": 1, "token": "susceptible"}
	if has_state_token(merc, "protected", state_name):
		return {"enhancements": 1, "flaws": 0, "token": "protected"}
	return {"enhancements": 0, "flaws": 0, "token": ""}


#False with a warning when an immune:<x> token names Dying or Climbing; other tokens pass.
static func immune_token_allowed(token: String, where: String) -> bool:
	var parts := token.split(":")
	if parts.size() < 2 or parts[0] != "immune":
		return true
	for spec: String in parts[1].split(","):
		var named := ConstStates.state_from_token(spec)
		if named == "":
			named = _never_immune_name(spec)
		if named in ConstStates.NEVER_IMMUNE:
			push_warning("%s: immunity to %s is not allowed, token %s ignored" % [where, named, token])
			return false
	return true


#Matches a NEVER_IMMUNE state by token before States.tsv has finished filling ALL.
static func _never_immune_name(spec: String) -> String:
	var wanted := StateTokens.normalize_token(spec)
	for state_name: String in ConstStates.NEVER_IMMUNE:
		if StateTokens.normalize_token(state_name) == wanted:
			return state_name
	return ""

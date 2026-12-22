class_name ActionTokens

#Parsers for the Actions.tsv cells. Each returns a dictionary holding the parsed fields and an "errors" list;
#nothing here touches the engine. Tokens are separated by "|", parts by ":", lists inside a part by ",".

const KINDS: Array[String] = ["pass", "special", "attack", "move", "draw", "climb", "jump", "effect", "rule", "multi"]
const TARGET_MODES: Array[String] = ["none", "current_or_best", "nearest_enemy", "mover", "strategic_advance"]
#Picks that take a creature count.
const TARGET_PICKS: Array[String] = ["enemy", "ally", "creature"]
#draw_from_inventory stays first; the rest follow in the order the Flags cell is written.
const FLAGS: Array[String] = ["draw_from_inventory", "dive", "charge", "shapeshift", "once_per_respite"]
const COST_MODES: Dictionary = {"": "fixed", "attack": "attack_base", "move": "move_base"}
const DURATION_UNITS: Array[String] = ["round", "minute", "hour", "day"]
const RETRY_WHEN: Array[String] = ["end_turn", "interact", "none"]
const INFLICT_ON: Array[String] = ["hit", "always", "fail", "trade"]
const PUSH_ON: Array[String] = ["hit", "trade"]
const AREA_SHAPES: Array[String] = ["sphere", "cone", "rect", "square", "cube"]
#Stats an area or zone band may name.
const BAND_STATS: Array[String] = ["size", "level"]
const ZONE_KINDS: Array[String] = ["noxious", "dark"]
const ZONE_LIVES: Array[String] = ["turn_start", "turn_end", "minutes"]
const DEFENSES: Array[String] = ["defend", "dodge"]
#React To triggers the engine fires for built rows.
const TRIGGERS: Array[String] = ["enemy_leaves_melee_range", "merc_falls", "takes_damage", "ally_takes_damage",
	"enemy_enters_reach", "turn_start"]
#Kinds of built row each ReactionHooks trigger can run; a trigger missing here runs any built kind.
const TRIGGER_KINDS: Dictionary = {"takes_damage": ["effect", "attack"], "ally_takes_damage": ["effect", "attack"],
	"enemy_enters_reach": ["effect", "attack"], "turn_start": ["effect"]}
#React To labels of rule rows, which the engine reads by row instead of firing.
const RULE_TRIGGERS: Array[String] = ["take_damage", "ally_fails", "resist_effect", "dying"]
#Inflict keywords and the number of parts each one takes.
const INFLICT_ARGS: Dictionary = {"default": 0, "resist": 2, "retry": 1, "retry_check": 2, "for": 2, "until": 1,
	"sev": 1, "on": 1, "flaws": 1}
const STAT_ALIASES: Dictionary = {"vgr": "vigor", "vig": "vigor", "dex": "dexterity", "cgn": "cognition",
	"cog": "cognition", "wil": "wile", "lvl": "level"}
const STAT_KEYS: Array[String] = ["vigor", "dexterity", "cognition", "wile", "speed", "level", "size"]
#Percent-chance stats a Roll avoid token may name.
const AVOID_KEYS: Array[String] = LifepathRequirements.CHECK_STATS


static func split_cell(cell: String) -> Array[String]:
	var out: Array[String] = []
	for raw: String in cell.split("|"):
		var token: String = raw.strip_edges()
		if token != "":
			out.append(token)
	return out


#The STAT_KEYS name of a stat or its alias; "" when it names no stat.
static func stat_key(text: String) -> String:
	var stat: String = String(STAT_ALIASES.get(norm(text), norm(text)))
	return stat if STAT_KEYS.has(stat) else ""


static func norm(text: String) -> String:
	return StateTokens.normalize_token(text)


#{"ok", "value"} for yes/no/true/false in any case.
static func parse_bool(text: String) -> Dictionary:
	match norm(text):
		"yes", "true":
			return {"ok": true, "value": true}
		"no", "false":
			return {"ok": true, "value": false}
	return {"ok": false, "value": false}


static func parse_enabled(cell: String) -> Dictionary:
	if cell.strip_edges() == "":
		return {"value": true, "errors": []}
	var b: Dictionary = parse_bool(cell)
	return {"value": b["value"], "errors": [] if b["ok"] else ["Enabled '%s' is not TRUE or FALSE" % cell]}


static func parse_kind(cell: String) -> Dictionary:
	var kind: String = norm(cell)
	if kind == "":
		kind = "special"
	return {"value": kind, "errors": [] if KINDS.has(kind) else ["unknown Kind '%s'" % cell]}


static func parse_priority(cell: String) -> Dictionary:
	var text: String = cell.strip_edges()
	if text == "":
		return {"value": 99, "errors": []}
	if text.is_valid_int():
		return {"value": text.to_int(), "errors": []}
	return {"value": 99, "errors": ["Priority '%s' is not a whole number" % cell]}


static func parse_threshold(cell: String) -> Dictionary:
	var text: String = cell.strip_edges()
	if text == "":
		return {"value": 0.5, "errors": []}
	if text.is_valid_float():
		return {"value": text.to_float(), "errors": []}
	return {"value": 0.5, "errors": ["Threshold '%s' is not a number" % cell]}


static func parse_sets(cell: String) -> Array[String]:
	var out: Array[String] = []
	for part: String in cell.split(","):
		var set_id: String = norm(part)
		if set_id != "" and not out.has(set_id):
			out.append(set_id)
	return out


static func parse_react(cell: String) -> Dictionary:
	var trigger: String = norm(cell)
	var errors: Array = []
	if trigger != "" and not TRIGGERS.has(trigger) and not RULE_TRIGGERS.has(trigger):
		errors.append("unknown trigger '%s'" % cell)
	return {"is_reactive": trigger != "", "trigger": trigger, "errors": errors}


#ap:<n>[:attack|:move], ep:<n> and mp:<n>.
static func parse_cost(cell: String) -> Dictionary:
	var out: Dictionary = {"ap_cost": 0, "ep_cost": 0, "mp_cost": 0, "ap_cost_mode": "fixed", "errors": []}
	var named: Array[String] = []
	for token: String in split_cell(cell):
		var parts: PackedStringArray = norm(token).split(":")
		var verb: String = parts[0]
		if not ["ap", "ep", "mp"].has(verb) or parts.size() < 2 or not parts[1].is_valid_int():
			out["errors"].append("unreadable Cost token '%s'" % token)
			continue
		if named.has(verb):
			out["errors"].append("Cost names %s twice" % verb)
			continue
		named.append(verb)
		if verb != "ap":
			if parts.size() != 2:
				out["errors"].append("unreadable Cost token '%s'" % token)
				continue
			out[verb + "_cost"] = parts[1].to_int()
			continue
		var suffix: String = parts[2] if parts.size() == 3 else ""
		if parts.size() > 3 or (parts.size() == 3 and suffix == "") or not COST_MODES.has(suffix):
			out["errors"].append("unreadable Cost token '%s'" % token)
			continue
		out["ap_cost"] = parts[1].to_int()
		out["ap_cost_mode"] = COST_MODES[suffix]
	return out


#Engine rows name a mode; effect rows pick creatures or a point and add range, reach and area limits.
static func parse_target(cell: String) -> Dictionary:
	var out: Dictionary = {"mode": "none", "pick": "", "count": 0, "seen": false, "range": -1, "range_pace": 0,
		"min_range": 0, "reach": "", "area": {}, "areas": [], "area_from": "", "area_through": false, "allies_hit": true,
		"held": false, "errors": []}
	var errors: Array = out["errors"]
	var has_mode: bool = false
	for token: String in split_cell(cell):
		var parts: PackedStringArray = norm(token).split(":")
		var verb: String = parts[0]
		var count: int = parts.size()
		var is_pick: bool = TARGET_PICKS.has(verb) or verb == "self" or verb == "point"
		if is_pick and out["pick"] != "":
			errors.append("Target has more than one pick")
			continue
		if TARGET_PICKS.has(verb):
			if count == 2 and parts[1].is_valid_int() and parts[1].to_int() > 0:
				out["pick"] = verb
				out["count"] = parts[1].to_int()
			else:
				errors.append("unreadable Target token '%s'" % token)
			continue
		match verb:
			"mode":
				if count == 2 and TARGET_MODES.has(parts[1]):
					out["mode"] = parts[1]
					has_mode = true
				else:
					errors.append("unknown target mode '%s'" % token)
			"self", "point":
				if count == 1:
					out["pick"] = verb
					out["count"] = 1
				else:
					errors.append("unreadable Target token '%s'" % token)
			"seen":
				if count == 1:
					out["seen"] = true
				else:
					errors.append("unreadable Target token '%s'" % token)
			"range":
				if count == 2 and parts[1].is_valid_int() and parts[1].to_int() >= 0:
					out["range"] = parts[1].to_int()
				elif count == 3 and parts[1] == "pace" and parts[2].is_valid_int() and parts[2].to_int() > 0:
					out["range_pace"] = parts[2].to_int()
				else:
					errors.append("unreadable Target token '%s'" % token)
			"min_range":
				if count == 2 and parts[1].is_valid_int() and parts[1].to_int() > 0:
					out["min_range"] = parts[1].to_int()
				else:
					errors.append("unreadable Target token '%s'" % token)
			"reach":
				if count == 2 and (parts[1] == "weapon" or (parts[1].is_valid_int() and parts[1].to_int() >= 0)):
					out["reach"] = parts[1]
				else:
					errors.append("unreadable Target token '%s'" % token)
			"area":
				_parse_area(parts, token, out["areas"], errors)
			"area_from":
				if count == 2 and parts[1] == "self":
					out["area_from"] = "self"
				else:
					errors.append("unreadable Target token '%s'" % token)
			"area_through":
				var through: Dictionary = parse_bool(parts[1] if count == 2 else "")
				if through["ok"]:
					out["area_through"] = through["value"]
				else:
					errors.append("unreadable Target token '%s'" % token)
			"allies_hit":
				var b: Dictionary = parse_bool(parts[1] if count == 2 else "")
				if b["ok"]:
					out["allies_hit"] = b["value"]
				else:
					errors.append("unreadable Target token '%s'" % token)
			"held":
				var held: Dictionary = parse_bool(parts[1] if count == 2 else "")
				if held["ok"]:
					out["held"] = held["value"]
				else:
					errors.append("unreadable Target token '%s'" % token)
			_:
				errors.append("unknown Target token '%s'" % token)
	if has_mode and out["pick"] != "":
		errors.append("Target mixes an engine mode with a %s pick" % out["pick"])
	var areas: Array = out["areas"]
	if areas.is_empty() and (out["area_from"] != "" or not bool(out["allies_hit"])):
		errors.append("Target area_from and allies_hit need an area")
	if areas.is_empty() and bool(out["area_through"]):
		errors.append("Target area_through needs an area")
	var band_error: String = band_errors(areas, "Target", "areas")
	if band_error != "":
		errors.append(band_error)
	for entry: Dictionary in areas:
		if String(entry["stat"]) == "":
			out["area"] = entry
	if areas.any(func(e: Dictionary) -> bool: return e["shape"] == "cone") and out["area_from"] != "self":
		errors.append("Target cone needs area_from:self")
	if areas.any(func(e: Dictionary) -> bool: return e["shape"] == "rect") and not (TARGET_PICKS.has(out["pick"]) \
			or out["pick"] == "point"):
		errors.append("Target rect needs a creature pick or point")
	if int(out["range"]) >= 0 and int(out["min_range"]) > int(out["range"]):
		errors.append("Target min_range is above its range")
	return out


#area:<shape>:<dims>[:<stat>:<lo>[:<hi>]] appended to entries; dims are D, L, AxB or N by shape.
static func _parse_area(parts: PackedStringArray, token: String, entries: Array, errors: Array) -> void:
	var count: int = parts.size()
	if count < 3 or not AREA_SHAPES.has(parts[1]):
		if count >= 2 and parts[1] != "" and not AREA_SHAPES.has(parts[1]):
			errors.append("unknown Target area shape '%s'" % parts[1])
		else:
			errors.append("unreadable Target token '%s'" % token)
		return
	var entry: Dictionary = {"shape": parts[1]}
	var dims: String = parts[2]
	match parts[1]:
		"sphere":
			if not dims.is_valid_float():
				errors.append("unreadable Target token '%s'" % token)
				return
			if dims.to_float() <= 0.0:
				errors.append("Target area diameter must be above 0")
				return
			entry["diameter"] = dims.to_float()
		"cone":
			if not _positive_int(dims):
				errors.append("unreadable Target token '%s'" % token)
				return
			entry["length"] = dims.to_int()
		"rect":
			var sides: PackedStringArray = dims.split("x")
			if sides.size() != 2 or not _positive_int(sides[0]) or not _positive_int(sides[1]):
				errors.append("unreadable Target token '%s'" % token)
				return
			entry["a"] = sides[0].to_int()
			entry["b"] = sides[1].to_int()
		_:
			if not _positive_int(dims):
				errors.append("unreadable Target token '%s'" % token)
				return
			entry["side"] = dims.to_int()
	var band: Dictionary = parse_band(parts, 3)
	if not band["ok"]:
		errors.append("unreadable Target token '%s'" % token)
		return
	entry.merge(band["band"])
	entries.append(entry)


#The band from parts[start]: <stat>:<lo>[:<hi>] or nothing; {"ok", "band": {stat, lo, hi}}, hi -1 when open.
static func parse_band(parts: PackedStringArray, start: int) -> Dictionary:
	var count: int = parts.size() - start
	var band: Dictionary = {"stat": "", "lo": 0, "hi": -1}
	if count == 0:
		return {"ok": true, "band": band}
	if count > 3 or count < 2 or not BAND_STATS.has(parts[start]) or not _whole(parts[start + 1]):
		return {"ok": false, "band": band}
	band["stat"] = parts[start]
	band["lo"] = parts[start + 1].to_int()
	if count == 3:
		if not _whole(parts[start + 2]) or parts[start + 2].to_int() < int(band["lo"]):
			return {"ok": false, "band": band}
		band["hi"] = parts[start + 2].to_int()
	return {"ok": true, "band": band}


#"" or the reason a list of banded entries is unusable: one unbanded entry alone, or bands on one stat that never overlap.
static func band_errors(entries: Array, cell: String, noun: String) -> String:
	if entries.size() < 2:
		return ""
	var stats: Dictionary = {}
	for entry: Dictionary in entries:
		stats[String(entry["stat"])] = true
	if stats.has(""):
		return "%s mixes banded and unbanded %s" % [cell, noun]
	if stats.size() > 1:
		return "%s %s band on more than one stat" % [cell, noun]
	for i: int in range(entries.size()):
		for j: int in range(i + 1, entries.size()):
			if _bands_overlap(entries[i], entries[j]):
				return "%s %s bands overlap" % [cell, noun.trim_suffix("s")]
	return ""


static func _bands_overlap(a: Dictionary, b: Dictionary) -> bool:
	var a_hi: int = int(a["hi"]) if int(a["hi"]) >= 0 else 1 << 30
	var b_hi: int = int(b["hi"]) if int(b["hi"]) >= 0 else 1 << 30
	return int(a["lo"]) <= b_hi and int(b["lo"]) <= a_hi


static func _positive_int(text: String) -> bool:
	return text.is_valid_int() and text.to_int() > 0


static func _whole(text: String) -> bool:
	return text.is_valid_int() and text.to_int() >= 0


#<snap_key>:yes|no into the snap_require dictionary.
static func parse_require(cell: String) -> Dictionary:
	var require: Dictionary = {}
	var errors: Array = []
	for token: String in split_cell(cell):
		var parts: PackedStringArray = norm(token).split(":")
		var b: Dictionary = parse_bool(parts[1] if parts.size() == 2 else "")
		if parts.size() != 2 or parts[0] == "" or not b["ok"]:
			errors.append("unreadable Require token '%s'" % token)
			continue
		require[parts[0]] = b["value"]
	return {"require": require, "errors": errors}


static func parse_flags(cell: String) -> Dictionary:
	var out: Dictionary = {"errors": []}
	for flag: String in FLAGS:
		out[flag] = false
	for token: String in split_cell(cell):
		var flag: String = norm(token)
		if FLAGS.has(flag):
			out[flag] = true
		else:
			out["errors"].append("unknown flag '%s'" % token)
	return out


#<Facet>[:req][:inv][:w=<float>][:<export>=<value>]; the class name and export values keep their case.
static func parse_facets(cell: String) -> Dictionary:
	var facets: Array = []
	var errors: Array = []
	for token: String in split_cell(cell):
		var parts: PackedStringArray = token.split(":")
		var spec: Dictionary = {"class": parts[0].strip_edges(), "required": false, "invert": false, "weight": 1.0,
			"exports": {}}
		var bad: String = ""
		for i: int in range(1, parts.size()):
			var part: String = parts[i].strip_edges()
			var key: String = norm(part.get_slice("=", 0))
			if part.find("=") < 0:
				if key == "req":
					spec["required"] = true
				elif key == "inv":
					spec["invert"] = true
				else:
					bad = part
			elif key == "w":
				var w: String = part.get_slice("=", 1).strip_edges()
				if w.is_valid_float():
					spec["weight"] = w.to_float()
				else:
					bad = part
			elif key != "":
				spec["exports"][key] = part.substr(part.find("=") + 1).strip_edges()
			else:
				bad = part
		if spec["class"] == "" or bad != "":
			errors.append("unreadable Decide token '%s'" % token)
			continue
		facets.append(spec)
	return {"facets": facets, "errors": errors}


#weapon | auto | natural[:ranged] | check:<stats>:<formula> | vs:<stats>:<formula>, plus circ, defense and avoid.
static func parse_roll(cell: String) -> Dictionary:
	var out: Dictionary = {"mode": "", "stats": [], "formula": "", "circ": [], "defense": DEFENSES.duplicate(),
		"avoid": "", "errors": []}
	var errors: Array = out["errors"]
	for token: String in split_cell(cell):
		var parts: PackedStringArray = token.split(":")
		var verb: String = norm(parts[0])
		var count: int = parts.size()
		match verb:
			"weapon", "auto":
				if count != 1 or out["mode"] != "":
					errors.append("unreadable Roll token '%s'" % token)
				else:
					out["mode"] = verb
			"natural":
				if count > 2 or out["mode"] != "" or (count == 2 and norm(parts[1]) != "ranged"):
					errors.append("unreadable Roll token '%s'" % token)
					continue
				out["mode"] = verb
				out["kind"] = "ranged" if count == 2 else "melee"
			"check", "vs":
				if count != 3 or out["mode"] != "" or norm(parts[1]) == "" or norm(parts[2]) == "":
					errors.append("unreadable Roll token '%s'" % token)
					continue
				out["mode"] = verb
				var stats: Array[String] = []
				for item: String in _norm_list(parts[1]):
					var stat: String = stat_key(item)
					if stat != "":
						stats.append(stat)
					else:
						errors.append("unknown Roll stat '%s'" % item)
				out["stats"] = stats
				out["formula"] = norm(parts[2])
			"circ":
				if count != 2:
					errors.append("unreadable Roll token '%s'" % token)
					continue
				var names: Array[String] = []
				for part: String in parts[1].split(","):
					if part.strip_edges() != "":
						names.append(part.strip_edges())
				out["circ"] = names
			"defense":
				var picks: Array[String] = _norm_list(parts[1] if count == 2 else "")
				if picks == ["none"]:
					picks = []
				elif picks.is_empty() or picks.any(func(d: String) -> bool: return not DEFENSES.has(d)):
					errors.append("unreadable Roll token '%s'" % token)
					continue
				out["defense"] = picks
			"avoid":
				if count != 2 or norm(parts[1]) == "":
					errors.append("unreadable Roll token '%s'" % token)
				elif not AVOID_KEYS.has(norm(parts[1])):
					errors.append("unknown Roll avoid stat '%s'" % parts[1])
				else:
					out["avoid"] = norm(parts[1])
			_:
				errors.append("unknown Roll token '%s'" % token)
	return out


#dmg:<expr>:<type>, one packet per token in listed order.
static func parse_damage(cell: String) -> Dictionary:
	var packets: Array = []
	var errors: Array = []
	for token: String in split_cell(cell):
		var parts: PackedStringArray = token.split(":")
		if parts.size() != 3 or norm(parts[0]) != "dmg" or parts[2].strip_edges() == "":
			errors.append("unreadable Damage token '%s'" % token)
			continue
		var expr: Dictionary = parse_expr(parts[1])
		if expr["error"] != "":
			errors.append("Damage '%s': %s" % [token, expr["error"]])
			continue
		var damage_type: String = parts[2].strip_edges()
		if norm(damage_type) == "weapon":
			damage_type = "weapon"
		packets.append({"expr": parts[1].strip_edges(), "terms": expr["terms"], "type": damage_type})
	return {"packets": packets, "errors": errors}


#inflict:<State>[:<keyword>:<args>]..., keyword part counts from INFLICT_ARGS; push and zone tokens fill their own lists.
static func parse_inflict(cell: String) -> Dictionary:
	var inflicts: Array = []
	var pushes: Array = []
	var zones: Array = []
	var errors: Array = []
	for token: String in split_cell(cell):
		var parts: PackedStringArray = token.split(":")
		var verb: String = norm(parts[0])
		if verb == "push":
			_parse_push(parts, token, pushes, errors)
			continue
		if verb == "zone":
			_parse_zone(parts, token, zones, errors)
			continue
		if parts.size() < 2 or verb != "inflict" or parts[1].strip_edges() == "":
			errors.append("unreadable Inflict token '%s'" % token)
			continue
		var spec: Dictionary = {"state": parts[1].strip_edges(), "default": false, "resist": {}, "retry": "",
			"retry_check": {}, "duration": "", "until": "", "sev": [], "on": "hit", "flaws": []}
		var bad: String = ""
		var i: int = 2
		while i < parts.size() and bad == "":
			var key: String = norm(parts[i])
			var need: int = int(INFLICT_ARGS.get(key, -1))
			if need < 0 or i + need >= parts.size():
				bad = "keyword '%s' is unknown or short of parts" % parts[i]
				break
			var args: Array[String] = []
			for a: int in range(need):
				args.append(parts[i + 1 + a].strip_edges())
			bad = _inflict_keyword(spec, key, args)
			i += 1 + args.size()
		if bad == "" and ["end_turn", "interact"].has(spec["retry"]) and (spec["resist"] as Dictionary).is_empty() \
				and (spec["retry_check"] as Dictionary).is_empty() and not bool(spec["default"]):
			bad = "retry %s needs a resist, a retry_check or default" % spec["retry"]
		if bad != "":
			errors.append("Inflict '%s': %s" % [token, bad])
			continue
		inflicts.append(spec)
	var band_error: String = band_errors(zones, "Inflict", "zones")
	if band_error != "":
		errors.append(band_error)
	return {"inflicts": inflicts, "pushes": pushes, "zones": zones, "errors": errors}


#push:<paces>|size_diff[:on:hit|trade] into {"paces", "size_diff", "on"}; paces is 0 for size_diff.
static func _parse_push(parts: PackedStringArray, token: String, pushes: Array, errors: Array) -> void:
	var count: int = parts.size()
	var amount: String = norm(parts[1]) if count >= 2 else ""
	var on: String = norm(parts[3]) if count == 4 else "hit"
	if (count != 2 and count != 4) or (count == 4 and norm(parts[2]) != "on") or not PUSH_ON.has(on) \
			or (amount != "size_diff" and not _positive_int(amount)):
		errors.append("unreadable Inflict token '%s'" % token)
		return
	var size_diff: bool = amount == "size_diff"
	pushes.append({"paces": 0 if size_diff else amount.to_int(), "size_diff": size_diff, "on": on})


#zone:<kind>:<diameter>:turn_start|turn_end|minutes:<n>[:level:<lo>[:<hi>]] into
#{kind, diameter, life, minutes, stat, lo, hi}; minutes is 0 unless life is minutes.
static func _parse_zone(parts: PackedStringArray, token: String, zones: Array, errors: Array) -> void:
	var p: PackedStringArray = []
	for part: String in parts:
		p.append(norm(part))
	if p.size() < 4 or not _positive_int(p[2]):
		errors.append("unreadable Inflict token '%s'" % token)
		return
	if not ZONE_KINDS.has(p[1]):
		errors.append("unknown zone kind '%s'" % parts[1])
		return
	if not ZONE_LIVES.has(p[3]):
		errors.append("unknown zone life '%s'" % parts[3])
		return
	var zone: Dictionary = {"kind": p[1], "diameter": p[2].to_int(), "life": p[3], "minutes": 0}
	var band_at: int = 4
	if p[3] == "minutes":
		if p.size() < 5 or not _positive_int(p[4]):
			errors.append("zone minutes must be a whole number above 0 in '%s'" % token)
			return
		zone["minutes"] = p[4].to_int()
		band_at = 5
	var band: Dictionary = parse_band(p, band_at)
	if not band["ok"] or not ["", "level"].has(String(band["band"]["stat"])):
		errors.append("unreadable Inflict token '%s'" % token)
		return
	zone.merge(band["band"])
	zones.append(zone)


#Fills one inflict keyword into spec; returns "" or the reason it is unreadable.
static func _inflict_keyword(spec: Dictionary, key: String, args: Array[String]) -> String:
	match key:
		"default":
			spec["default"] = true
		"resist", "retry_check":
			if not args[1].is_valid_int() or args[1].to_int() < 1:
				return "%s needs a stat and a number of 1 or more" % key
			var stat: String = stat_key(args[0])
			if stat == "":
				return "%s stat '%s' is unknown" % [key, args[0]]
			spec[key] = {"stat": stat, "n": args[1].to_int()}
		"retry":
			if not RETRY_WHEN.has(norm(args[0])):
				return "retry '%s' is not end_turn, interact or none" % args[0]
			spec["retry"] = norm(args[0])
		"for":
			if not args[0].is_valid_int() or args[0].to_int() < 1 or not DURATION_UNITS.has(norm(args[1])):
				return "for needs a number of 1 or more and round, minute, hour or day"
			spec["duration"] = "%d %s" % [args[0].to_int(), norm(args[1]).capitalize()]
		"until":
			if not ConstStates.UNTIL_REMOVAL.has(norm(args[0])):
				return "until '%s' is not a removal verb" % args[0]
			spec["until"] = norm(args[0])
		"sev", "flaws":
			var expr: Dictionary = parse_expr(args[0])
			if expr["error"] != "":
				return "%s %s" % [key, expr["error"]]
			spec[key] = expr["terms"]
		"on":
			if not INFLICT_ON.has(norm(args[0])):
				return "on '%s' is not hit, always, fail or trade" % args[0]
			spec["on"] = norm(args[0])
	return ""


#remove:<State>[:on:self|target][:check:<Stat>:<N>].
static func parse_remove(cell: String) -> Dictionary:
	var removes: Array = []
	var errors: Array = []
	for token: String in split_cell(cell):
		var parts: PackedStringArray = token.split(":")
		if parts.size() < 2 or norm(parts[0]) != "remove" or parts[1].strip_edges() == "":
			errors.append("unreadable Remove token '%s'" % token)
			continue
		var spec: Dictionary = {"state": parts[1].strip_edges(), "on": "target", "check": {}}
		var ok: bool = true
		var i: int = 2
		while i < parts.size() and ok:
			var key: String = norm(parts[i])
			if key == "on" and i + 1 < parts.size() and ["self", "target"].has(norm(parts[i + 1])):
				spec["on"] = norm(parts[i + 1])
				i += 2
			elif key == "check" and i + 2 < parts.size() and stat_key(parts[i + 1]) != "" and parts[i + 2].is_valid_int() \
					and parts[i + 2].to_int() >= 1:
				spec["check"] = {"stat": stat_key(parts[i + 1]), "n": parts[i + 2].to_int()}
				i += 3
			else:
				ok = false
		if not ok:
			errors.append("unreadable Remove token '%s'" % token)
			continue
		removes.append(spec)
	return {"removes": removes, "errors": errors}


#A sum of terms joined by + or -; each term is an atom with an optional "/<atom>" divisor.
#Returns {"terms": [{"sign", "atom", "div"}], "error"}.
static func parse_expr(text: String) -> Dictionary:
	var src: String = text.strip_edges().to_lower().replace(" ", "")
	if src == "":
		return {"terms": [], "error": "empty formula"}
	var pieces: Array[String] = []
	var signs: Array[int] = []
	var depth: int = 0
	var start: int = 0
	var term_sign: int = 1
	for i: int in range(src.length()):
		var ch: String = src[i]
		if ch == "(":
			depth += 1
		elif ch == ")":
			depth -= 1
		elif depth == 0 and (ch == "+" or ch == "-"):
			if i == 0 and ch == "-":
				term_sign = -1
				start = 1
				continue
			pieces.append(src.substr(start, i - start))
			signs.append(term_sign)
			term_sign = -1 if ch == "-" else 1
			start = i + 1
	if depth != 0:
		return {"terms": [], "error": "unbalanced brackets in '%s'" % text}
	pieces.append(src.substr(start))
	signs.append(term_sign)
	var terms: Array = []
	for p: int in range(pieces.size()):
		var term: Dictionary = _parse_term(pieces[p])
		if term.is_empty():
			return {"terms": [], "error": "unreadable term '%s'" % pieces[p]}
		term["sign"] = signs[p]
		terms.append(term)
	return {"terms": terms, "error": ""}


static func _parse_term(text: String) -> Dictionary:
	var slash: int = _top_level_index(text, "/")
	if slash < 0:
		var atom: Dictionary = _parse_atom(text)
		return {} if atom.is_empty() else {"atom": atom, "div": {}}
	var head: Dictionary = _parse_atom(text.substr(0, slash))
	var tail: Dictionary = _parse_atom(text.substr(slash + 1))
	if head.is_empty() or tail.is_empty():
		return {}
	return {"atom": head, "div": tail}


#dice, int, success, weapon, a stat, or max(a,b) / min(a,b).
static func _parse_atom(text: String) -> Dictionary:
	if text == "":
		return {}
	if text.is_valid_int():
		return {"kind": "int", "value": text.to_int()}
	if text == "success" or text == "weapon":
		return {"kind": text}
	var dice := RegEx.create_from_string("^(\\d+)d(\\d+)$").search(text)
	if dice != null:
		var n: int = dice.get_string(1).to_int()
		var sides: int = dice.get_string(2).to_int()
		return {} if n <= 0 or sides <= 0 else {"kind": "dice", "count": n, "sides": sides}
	if (text.begins_with("max(") or text.begins_with("min(")) and text.ends_with(")"):
		var inner: String = text.substr(4, text.length() - 5)
		var comma: int = _top_level_index(inner, ",")
		if comma < 0:
			return {}
		var a: Dictionary = _parse_atom(inner.substr(0, comma))
		var b: Dictionary = _parse_atom(inner.substr(comma + 1))
		if a.is_empty() or b.is_empty():
			return {}
		return {"kind": text.substr(0, 3), "a": a, "b": b}
	var stat: String = stat_key(text)
	if stat != "":
		return {"kind": "stat", "stat": stat, "text": text}
	return {}


static func _top_level_index(text: String, ch: String) -> int:
	var depth: int = 0
	for i: int in range(text.length()):
		if text[i] == "(":
			depth += 1
		elif text[i] == ")":
			depth -= 1
		elif depth == 0 and text[i] == ch:
			return i
	return -1


static func _norm_list(text: String) -> Array[String]:
	var out: Array[String] = []
	for part: String in text.split(","):
		var item: String = norm(part)
		if item != "":
			out.append(item)
	return out

class_name MonsterPreview extends RefCounted

#Plain text lines the Review page shows for a draft: levels, level dice, size band, the areas and zones of the picked
#actions at the draft's Size and level range, the breath series, the alternate form and the start states.

const SIZE_BAND_WIDTH: int = 5
const SIZE_BAND_TOP: int = 15


#The Size band a size falls in: 0-4, 5-9, 10-14 or 15+.
static func size_band(size: int) -> String:
	if size >= SIZE_BAND_TOP:
		return "%d+" % SIZE_BAND_TOP
	var low: int = maxi(0, size) - maxi(0, size) % SIZE_BAND_WIDTH
	return "%d-%d" % [low, low + SIZE_BAND_WIDTH - 1]


#actions maps an action name to its parsed Actions.tsv row; an entry is shown when the draft picks its name or a set
#it belongs to.
static func lines(draft: MonsterDraft, actions: Dictionary) -> Array[String]:
	var levels: Vector2i = MonsterStatsPage.preview_levels(draft.level_min, draft.level_max)
	var out: Array[String] = []
	out.append("Levels %d to %d" % [levels.x, levels.y])
	var dice: Array[String] = MonsterDice.band_lines(levels.x, levels.y, draft.level_dice)
	out.append("Level dice shift %s: %s" % [_signed(draft.level_dice),
		"; ".join(dice) if not dice.is_empty() else MonsterStatsPage.NO_DICE])
	out.append("Size %d, band %s" % [draft.size, size_band(draft.size)])
	var picked: Array[String] = []
	for entry: String in draft.actions:
		picked.append(ActionTokens.norm(entry))
	for action_name: String in actions:
		var parsed: Dictionary = actions[action_name]
		var sets: Array = parsed.get("sets", [])
		if not picked.has(ActionTokens.norm(action_name)) and not sets.any(func(s: String) -> bool: return picked.has(s)):
			continue
		var line: String = action_line(action_name, parsed, draft.size, levels)
		if line != "":
			out.append(line)
	if not draft.elemental.is_empty():
		out.append("Elemental: " + " | ".join(draft.elemental))
	if not draft.esoteric.is_empty():
		out.append("Esoteric: " + " | ".join(draft.esoteric))
	var form: String = form_line(draft.form)
	if form != "":
		out.append(form)
	if not draft.states.is_empty():
		out.append("Starts with: " + ", ".join(draft.states))
	return out


#"<Action>: <shape>" for the area and zone entries that apply at size and at the low and high level; "" when none.
static func action_line(action_name: String, parsed: Dictionary, size: int, levels: Vector2i) -> String:
	var target: Dictionary = parsed.get("target", {})
	var areas: Array = AreaShape.entries(target)
	var zones: Array = (parsed.get("inflict", {}) as Dictionary).get("zones", [])
	if areas.is_empty() and zones.is_empty():
		return ""
	var low: String = _at(areas, zones, size, levels.x)
	var high: String = _at(areas, zones, size, levels.y)
	if low == high:
		return "%s: %s" % [action_name, low] if low != "" else ""
	return "%s: %s at level %d, %s at level %d" % [action_name, low if low != "" else "none", levels.x,
		high if high != "" else "none", levels.y]


static func form_line(cell: String) -> String:
	if cell.strip_edges() == "":
		return ""
	var parts: Dictionary = MonsterBuilderData.form_parts(cell)
	match String(parts["role"]):
		"alt":
			var start: int = int(parts["start"])
			return "Alternate form: %s%s" % [parts["partner"], " at %d%% health" % start if start > 0 else ""]
		"of":
			return "Alternate form of: %s%s" % [parts["partner"], ", harmless" if bool(parts["harmless"]) else ""]
	return ""


static func _at(areas: Array, zones: Array, size: int, level: int) -> String:
	var parts: Array[String] = []
	var area: Dictionary = _band_entry(areas, size, level)
	if not area.is_empty():
		parts.append(_area_text(area))
	var zone: Dictionary = _band_entry(zones, size, level)
	if not zone.is_empty():
		parts.append("%d Paces" % int(zone["diameter"]))
	return ", ".join(parts)


#The first entry whose band holds size or level, or the unbanded entry; {} when none applies.
static func _band_entry(entries: Array, size: int, level: int) -> Dictionary:
	for entry: Dictionary in entries:
		var stat: String = String(entry.get("stat", ""))
		if stat == "":
			return entry
		var value: int = size if stat == "size" else level
		var hi: int = int(entry.get("hi", -1))
		if value >= int(entry.get("lo", 0)) and (hi < 0 or value <= hi):
			return entry
	return {}


static func _area_text(area: Dictionary) -> String:
	var shape: String = String(area.get("shape", ""))
	match shape:
		"sphere":
			return "sphere %s" % String.num(float(area["diameter"]))
		"cone":
			return "cone %d" % int(area["length"])
		"rect":
			return "rect %dx%d" % [int(area["a"]), int(area["b"])]
	return "%s %d" % [shape, int(area.get("side", 0))]


static func _signed(value: int) -> String:
	return "%+d" % value if value != 0 else "0"

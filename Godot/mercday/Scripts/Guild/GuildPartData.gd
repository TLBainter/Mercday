class_name GuildPartData
extends Resource

#One guild hall part from Guild Parts.tsv with its level rows from Guild Part Levels.tsv. Rects are tile rects
#inside the hall reserve; a level row may add rects to the part or set its rect outright.

const PARTS_TSV: String = "res://TSVs/Guild Parts.tsv"
const LEVELS_TSV: String = "res://TSVs/Guild Part Levels.tsv"
const COST_FREE: String = "Free"
const RECT_ADD: StringName = &"add"
const RECT_SET: StringName = &"set"

@export var id: StringName = &""
@export var part_name: String = ""
@export var section: StringName = &""
@export var max_level: int = 0
#Part id -> level that must stand before this part can be built.
@export var requires: Dictionary = {}
@export var rect: Rect2i = Rect2i()
@export var description: String = ""
#Index level - 1: {level, text, cost, cost_text, minutes, rect_op, rects: Array[Rect2i]}.
@export var levels: Array[Dictionary] = []


#The row of a level; {} when the sheet has none.
func level_row(level: int) -> Dictionary:
	if level < 1 or level > levels.size():
		return {}
	return levels[level - 1]


func level_text(level: int) -> String:
	return str(level_row(level).get("text", ""))


#Game minutes to reach level; fallback when the sheet has no row for it.
func minutes_to(level: int, fallback: int) -> int:
	var row: Dictionary = level_row(level)
	return int(row["minutes"]) if not row.is_empty() else fallback


func cost_to(level: int) -> int:
	return int(level_row(level).get("cost", 0))


func cost_text_to(level: int) -> String:
	return str(level_row(level).get("cost_text", COST_FREE))


#Tile rects the part covers at level, after every add and set up to it; empty at level 0 unless a base part.
func rects_at(level: int) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	if level < 0 or (level == 0 and not GuildBuild.BASE_PARTS.has(id)):
		return out
	if rect.size != Vector2i.ZERO:
		out.append(rect)
	for i: int in range(1, mini(level, levels.size()) + 1):
		var row: Dictionary = levels[i - 1]
		var op: StringName = row.get("rect_op", &"") as StringName
		if op == RECT_SET:
			out.clear()
		if op != &"":
			out.append_array(row["rects"] as Array[Rect2i])
	return out


#Part id -> GuildPartData in sheet order.
static func load_all(parts_path: String = PARTS_TSV, levels_path: String = LEVELS_TSV) -> Dictionary:
	var out: Dictionary = {}
	for row: Dictionary in TsvReader.load_header_rows(parts_path):
		var part: GuildPartData = GuildPartData.new()
		part.id = StringName(str(row.get("id", "")).strip_edges())
		if part.id == &"":
			continue
		part.part_name = str(row.get("name", "")).strip_edges()
		part.section = StringName(str(row.get("section", "")).strip_edges())
		part.max_level = int(str(row.get("max", "0")))
		part.requires = _parse_requires(str(row.get("requires", "")))
		var rects: Array[Rect2i] = _parse_rects(str(row.get("rect", "")))
		part.rect = rects[0] if not rects.is_empty() else Rect2i()
		part.description = str(row.get("description", "")).strip_edges()
		out[part.id] = part
	for row: Dictionary in TsvReader.load_header_rows(levels_path):
		var part: GuildPartData = out.get(StringName(str(row.get("part", "")).strip_edges())) as GuildPartData
		if part == null:
			push_warning("GuildPartData: level row for unknown part '%s'" % str(row.get("part", "")))
			continue
		part.levels.append(_parse_level(row))
	for part: GuildPartData in out.values():
		part.levels.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["level"]) < int(b["level"]))
		if part.levels.size() != part.max_level:
			push_warning("GuildPartData: %s has %d level rows for max %d" % [part.id, part.levels.size(), part.max_level])
		for req: StringName in part.requires:
			if not out.has(req):
				push_warning("GuildPartData: %s requires unknown part '%s'" % [part.id, req])
	return out


static func _parse_level(row: Dictionary) -> Dictionary:
	var cost_text: String = str(row.get("cost", "")).strip_edges()
	if cost_text == "":
		cost_text = COST_FREE
	var change: String = str(row.get("rect change", "")).strip_edges()
	var op: StringName = &""
	var rects: Array[Rect2i] = []
	if change != "":
		var head: String = change.get_slice(" ", 0).to_lower()
		if head == String(RECT_ADD) or head == String(RECT_SET):
			op = StringName(head)
			rects = _parse_rects(change.substr(head.length()))
	return {"level": int(str(row.get("level", "0"))), "text": str(row.get("text", "")).strip_edges(),
		"cost": int(cost_text) if cost_text.is_valid_int() else 0, "cost_text": cost_text,
		"minutes": int(str(row.get("minutes", "0"))), "rect_op": op, "rects": rects}


#"skydocks:1 library:1" -> {skydocks: 1, library: 1}.
static func _parse_requires(text: String) -> Dictionary:
	var out: Dictionary = {}
	for token: String in text.strip_edges().split(" ", false):
		var bits: PackedStringArray = token.split(":")
		out[StringName(bits[0])] = int(bits[1]) if bits.size() > 1 and bits[1].is_valid_int() else 1
	return out


#"12,18,7,2;14,20,5,2" -> rects; malformed entries are skipped.
static func _parse_rects(text: String) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	for chunk: String in text.strip_edges().split(";", false):
		var n: PackedStringArray = chunk.strip_edges().split(",")
		if n.size() == 4:
			out.append(Rect2i(int(n[0]), int(n[1]), int(n[2]), int(n[3])))
	return out

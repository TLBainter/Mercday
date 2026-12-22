class_name RosterCoverage

#Level coverage of the creature sheet from RosterAudit.covering. Run: godot --headless --path . --
#--roster-coverage[=sheet=<path>,top=<n>,hard=<n>,soft=<n>,out=<dir>]. Writes coverage.csv and coverage.txt.

const FLAG: String = "--roster-coverage"


#One CSV line per level 0..top: level, total, a count per creature type, names joined with "/".
static func csv_lines(defs: Array, top: int) -> Array[String]:
	var lines: Array[String] = ["level,total,%s,names" % ",".join(RosterAudit.KNOWN_TYPES)]
	for level: int in range(0, top + 1):
		var found: Array[MonsterDef] = RosterAudit.covering(defs, level)
		var cells: Array[String] = [str(level), str(found.size())]
		for type_name: String in RosterAudit.KNOWN_TYPES:
			cells.append(str(found.filter(func(d: MonsterDef) -> bool: return d.has_type(type_name)).size()))
		cells.append("/".join(PackedStringArray(found.map(func(d: MonsterDef) -> String: return d.kind))))
		lines.append(",".join(cells))
	return lines


#Rows of "type band band band" with the count of rows that reach each band.
static func matrix_lines(defs: Array) -> Array[String]:
	var head: Array[String] = ["type".rpad(10)]
	for band: Array in RosterAudit.BANDS:
		head.append(RosterAudit.band_text(band).lpad(7))
	var lines: Array[String] = ["".join(head)]
	for type_name: String in RosterAudit.KNOWN_TYPES:
		var row: Array[String] = [type_name.rpad(10)]
		for band: Array in RosterAudit.BANDS:
			var n: int = defs.filter(func(d: MonsterDef) -> bool:
				return d.has_type(type_name) and RosterAudit._overlaps(d, int(band[0]), int(band[1]))).size()
			row.append(str(n).lpad(7))
		lines.append("".join(row))
	return lines


#Levels 0..top whose covering count is under limit, as one comma list.
static func levels_under(defs: Array, top: int, limit: int) -> Array[int]:
	var out: Array[int] = []
	for level: int in range(0, top + 1):
		if RosterAudit.covering(defs, level).size() < limit:
			out.append(level)
	return out


static func creature_lines(defs: Array) -> Array[String]:
	var lines: Array[String] = []
	for def: MonsterDef in defs:
		lines.append("%s | %s | %s | %d actions" % [def.kind, "/".join(def.creature_types), RosterAudit.level_text(def),
			def.action_keys.size()])
	return lines


static func _join_ints(values: Array[int]) -> String:
	return ",".join(PackedStringArray(values.map(func(v: int) -> String: return str(v)))) if not values.is_empty() else "none"


static func run(spec_text: String) -> bool:
	var spec: Dictionary = RosterAudit.parse_spec(spec_text)
	if not (spec["errors"] as Array).is_empty():
		print("ROSTER COVERAGE: bad spec: %s" % "; ".join(PackedStringArray(spec["errors"])))
		return false
	var defs: Array = RosterAudit.load_roster(String(spec["sheet"]))["defs"]
	var top: int = int(spec["top"])
	var matrix: Array[String] = matrix_lines(defs)
	var hard_line: String = "under hard %d: %s" % [int(spec["hard"]), _join_ints(levels_under(defs, top, int(spec["hard"])))]
	var soft_line: String = "under soft %d: %s" % [int(spec["soft"]), _join_ints(levels_under(defs, top, int(spec["soft"])))]
	var text: Array[String] = matrix.duplicate()
	text.append_array([hard_line, soft_line])
	text.append_array(creature_lines(defs))
	var dir: String = ProjectSettings.globalize_path(String(spec["out"]))
	DirAccess.make_dir_recursive_absolute(dir)
	var ok: bool = _write(dir.path_join("coverage.csv"), csv_lines(defs, top)) and _write(dir.path_join("coverage.txt"), text)
	var shown: Array[String] = matrix.duplicate()
	shown.append_array([hard_line.left(200), soft_line.left(200)])
	for i: int in range(mini(RosterAudit.PRINT_CAP, shown.size())):
		print("ROSTER COVERAGE: %s" % shown[i])
	print("ROSTER COVERAGE: %d rows, files in %s" % [defs.size(), dir])
	return ok


static func _write(path: String, lines: Array[String]) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string("\n".join(lines) + "\n")
	f.close()
	return true

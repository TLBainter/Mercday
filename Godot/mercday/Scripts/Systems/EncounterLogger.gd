class_name EncounterLogger

const LOG_DIR := "user://encounter_logs"

static var _file: FileAccess = null
static var _bbcode_rx: RegEx = null
static var _buffer: PackedStringArray = []
static var _current_stem: String = ""
static var _log_path: String = ""
static var _field: BattlefieldArea = null
#While true a battle writes no file at all; the harness clears it under --include_log or --view_map.
static var suppressed := true
#While not suppressed, true opens each battle's text log; the harness sets it under --include_log.
static var text_log := false
#While not suppressed, true writes each battle's 3D viewer pages and level dump; the harness sets it under --view_map.
static var view_map := false
#Folder each battle's files go to.
static var log_dir: String = LOG_DIR


#Sets the switches from the user args: the text log under --include_log, the viewer and dump under --view_map.
static func apply_flags(args: PackedStringArray) -> void:
	text_log = args.has("--include_log")
	view_map = args.has("--view_map")
	suppressed = not (text_log or view_map)


static func begin(encounter_type: String, state: BattleState) -> void:
	_current_stem = ""
	_log_path = ""
	if suppressed:
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(log_dir))
	#The session id comes from the clock so the switches never move the seeded random stream.
	var session := "%06x" % (Time.get_ticks_usec() & 0xFFFFFF)
	var safe_type := encounter_type.replace(" ", "-").to_lower()
	var when: PackedStringArray = stamp()
	var filename := "%s_log_%s_%s_%s.txt" % [safe_type, session, when[0], when[1]]
	_current_stem = log_dir + "/" + filename.get_basename()
	if not text_log:
		return
	_log_path = log_dir + "/" + filename
	_file = FileAccess.open(_log_path, FileAccess.WRITE)
	if _file == null:
		push_warning("EncounterLogger: could not open %s" % filename)
		_log_path = ""
		return
	_field = null
	if state != null and state.battlefield != null:
		_field = state.battlefield
	_buffer.clear()
	_buffer.append("=== MercManager Encounter Log ===")
	_buffer.append("Type: %s   Session: %s   Date: %s %s" % [
		encounter_type, session, when[0], when[1].replace("-", ":")])
	if state != null:
		for i in state.teams.size():
			var names: Array[String] = []
			for m: Battler in state.teams[i]:
				names.append(m.merc_name)
			_buffer.append("Team %d: %s" % [i, ", ".join(names)])
		for i in state.teams.size():
			_buffer.append("Team %d gear: %s" % [i, ", ".join(_gear_notes(state.teams[i]))])
	_buffer.append("=================================")
	_buffer.append("")


#Per merc: fly when the merc can fly, then the weapons held and packed.
static func _gear_notes(team: Array) -> Array[String]:
	var notes: Array[String] = []
	for m: Battler in team:
		var parts: Array[String] = []
		if int(m.stats.get("fly", 0)) > 0:
			parts.append("fly")
		if m.equipped_weapon != null and not m.equipped_weapon.is_virtual:
			parts.append(m.equipped_weapon.item_name)
		for w: WeaponData in m.inventory_weapons():
			parts.append(w.item_name)
		notes.append("%s [%s] %s" % [m.merc_name, " / ".join(parts), Encumbrance.short_text(m)])
	return notes


static func end(result: Dictionary) -> void:
	if _file == null:
		return
	_buffer.append("")
	var winner: int = result.get("winner", -1)
	var rounds: int = result.get("rounds", 0)
	var winner_str := "Draw" if winner < 0 else ("Team %d wins" % winner)
	_buffer.append("=== RESULT: %s in %d round(s) ===" % [winner_str, rounds])
	flush()
	_file.close()
	_file = null


static func flush() -> void:
	if _file == null:
		return
	if _buffer.is_empty():
		return
	_file.store_string("\n".join(_buffer) + "\n")
	_buffer.clear()


static func is_active() -> bool:
	return _file != null


#Full path of the text log the last begin() opened; empty when that begin opened none.
static func current_log_path() -> String:
	return _log_path


#Path stem of the latest battle's viewer pages and level dump; "" when suppressed, view_map is off or no battle began.
static func map_stem() -> String:
	return "" if suppressed or not view_map else _current_stem


#Buffers one already stripped line; a no-op while no log file is open.
static func _append(line: String) -> void:
	if _file == null:
		return
	_buffer.append(line)


#Per-floor map with every merc's starting cell marked by team number.
static func log_spawn_map(state: BattleState) -> void:
	if _field == null or state == null:
		return
	var spawns: Array[Dictionary] = []
	for i: int in state.teams.size():
		for m: Battler in state.teams[i]:
			spawns.append({"team": i, "floor": state.get_floor(m), "pos": state.get_position(m)})
	_append("SPAWN MAP")
	_append(BattlefieldRender.to_spawn_map_string(_field, spawns))


static func log_line(text: String) -> void:
	if _file != null:
		_append(_strip_bbcode(text))


static func log_verbose(text: String) -> void:
	if _file != null:
		_append("  >> " + _strip_bbcode(text))


static func log_cover_scan(merc_name: String, search_range: int, candidates: Array, best_score: float) -> void:
	if candidates.is_empty():
		_append("  [cover-scan] %s  radius=%d  -> no candidates in range" % [merc_name, search_range])
		return
	var parts: Array[String] = []
	for c: Dictionary in candidates:
		var pos: Vector2i = c["pos"]
		var dist: int = c["dist"]
		var skip: String = c.get("skip", "")
		if skip != "":
			parts.append("(%d,%d) d=%d skipped:%s" % [pos.x, pos.y, dist, skip])
		else:
			parts.append("(%d,%d) d=%d score=%.2f" % [pos.x, pos.y, dist, c.get("score", 0.0)])
	var result_str := "no usable cover" if best_score <= 0.0 else ("best=%.2f" % best_score)
	_append("  [cover-scan] %s  radius=%d  %s  -> %s" % [
		merc_name, search_range, " | ".join(parts), result_str])


static func log_misfire_check(merc_name: String, weapon_name: String, threshold: int, roll: int, misfired: bool,
		crit_saved: bool = false) -> void:
	var outcome := "MISFIRE" if misfired else "clear"
	if crit_saved:
		outcome = "clear (crit)"
	_append("  [misfire-check] %s / %s  threshold=%d  roll=%d  -> %s" % [
		merc_name, weapon_name, threshold, roll, outcome])


static func log_generation(field: BattlefieldArea) -> void:
	if _file == null:
		return
	_buffer.append_array(BattlefieldSummary.lines(field))
	for entry: String in field.generation_log:
		log_verbose(entry)


#The system clock now as [YYYY-MM-DD, HH-MM-SS], the date and time every log file name carries.
static func stamp() -> PackedStringArray:
	var dt := Time.get_datetime_dict_from_system()
	return PackedStringArray(["%04d-%02d-%02d" % [dt["year"], dt["month"], dt["day"]],
		"%02d-%02d-%02d" % [dt["hour"], dt["minute"], dt["second"]]])


static func ensure_dir() -> void:
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(LOG_DIR)):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(LOG_DIR))


static func _strip_bbcode(text: String) -> String:
	if _bbcode_rx == null:
		_bbcode_rx = RegEx.new()
		_bbcode_rx.compile("\\[/?(color|b|i|u|s|url|img|font|font_size|bgcolor|fgcolor|outline_color|outline_size"
				+ "|center|right|left|fill"
				+ "|indent|code|p|lb|rb|wave|tornado|shake"
				+ "|fade|rainbow|pulse|hint|table|cell|ul|ol|char)(=[^\\]]*)?\\]")
	return _bbcode_rx.sub(text, "", true)

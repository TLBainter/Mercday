class_name MonsterBalanceReport

#Writes balance sweep rows as a CSV of one line per battle and a summary table of one line per monster, merc
#level and star rating, with the action histogram of each side. win% and mwin% are decisive party and monster
#victories only: the beaten side fell. Every other end is tallied apart and never counts as a win: esc (the beaten
#side fled alive), cap (round cap), stale (idle or no-target stalemate) and other; draw counts battles with no
#winner. The magic column counts caster tradition mercs in the crew, not spell uses. asleep counts battles where
#the monster slept during the hunt opening, spot is the mean round the party was spotted in (battles never spotted
#left out) and unspot counts battles that ended unspotted.

#The end_reason a decisive victory reports, and the end types the report tallies.
const END_VICTORY: String = "kill"
const END_TYPES: Array[String] = ["victory", "escape", "round_cap", "stalemate", "other"]
const CSV_COLUMNS: Array[String] = ["monster", "merc_level", "stars", "index", "seed", "terrain", "area",
	"monster_level", "magic", "winner", "party_won", "draw", "end", "end_type", "rounds", "hour", "asleep",
	"spotted_round",
	"merc_deaths", "monster_hp", "monster_max_hp",
	"monster_hp_left_pct", "ms", "merc_actions", "monster_actions", "log", "party_size", "below_range",
	"pack", "creatures_fled"]
const TOP_ACTIONS: int = 5
#Flag stars and the party win shares of FLAG_BASE battles at or past which a creature is flagged.
const FLAG_STARS: int = 3
const FLAG_BASE: int = 10
const FLAG_LOW: int = 1
const FLAG_HIGH: int = 9
#Battle ends the decision check counts as a fault: round cap and both stalemates.
const BAD_ENDS: Array[String] = ["round_cap", "stalemate_idle", "stalemate_no_target"]
#Actions allowed at most once per battle.
const ONCE_PER_BATTLE: Array[String] = ["Rampage"]


#{"csv", "table"} paths written under dir; failed holds {"monster", "stars", "error"} for battles with no row.
static func write(rows: Array[Dictionary], dir: String, seconds: float, failed: Array[Dictionary] = []) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(dir)
	var csv_path: String = dir.path_join("monster_balance.csv")
	var table_path: String = dir.path_join("monster_balance_summary.txt")
	_store(csv_path, csv_text(rows))
	_store(table_path, summary_text(rows, seconds, failed))
	return {"csv": csv_path, "table": table_path}


static func _store(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("MonsterBalanceReport: cannot write %s" % path)
		return
	f.store_string(text)
	f.close()


static func csv_text(rows: Array[Dictionary]) -> String:
	var lines: PackedStringArray = [",".join(CSV_COLUMNS)]
	for row: Dictionary in rows:
		lines.append(csv_line(row))
	return "\n".join(lines) + "\n"


static func csv_line(row: Dictionary) -> String:
	var cells: PackedStringArray = []
	for column: String in CSV_COLUMNS:
		var value: Variant = end_type(row) if column == "end_type" else row.get(column, "")
		var text: String
		if value is Dictionary:
			text = histogram_text(value, 0)
		elif value is float:
			text = "%.1f" % value
		elif value is bool:
			text = "1" if value else "0"
		else:
			text = str(value)
		cells.append(_csv_cell(text))
	return ",".join(cells)


static func _csv_cell(text: String) -> String:
	if text.contains(",") or text.contains("\"") or text.contains("\n"):
		return "\"%s\"" % text.replace("\"", "\"\"")
	return text


#"name:count;name:count" by count, then name; limit 0 keeps every entry.
static func histogram_text(tally: Dictionary, limit: int) -> String:
	var names: Array = tally.keys()
	names.sort_custom(func(a: Variant, b: Variant) -> bool:
		var ca: int = int(tally[a])
		var cb: int = int(tally[b])
		return ca > cb or (ca == cb and str(a) < str(b)))
	var parts: PackedStringArray = []
	for i: int in range(names.size()):
		if limit > 0 and i >= limit:
			break
		parts.append("%s:%d" % [names[i], int(tally[names[i]])])
	return ";".join(parts)


#Rows grouped by monster, merc level and star rating in first seen order.
static func groups(rows: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var by_key: Dictionary = {}
	for row: Dictionary in rows:
		var key: String = "%s|%d|%d" % [row["monster"], int(row["merc_level"]), int(row["stars"])]
		if not by_key.has(key):
			by_key[key] = {"monster": row["monster"], "merc_level": int(row["merc_level"]),
				"stars": int(row["stars"]), "rows": [] as Array[Dictionary]}
			out.append(by_key[key])
		(by_key[key]["rows"] as Array).append(row)
	return out


#Win rate, means and histograms of one group's rows.
static func group_stats(rows: Array) -> Dictionary:
	var n: int = maxi(1, rows.size())
	var wins: int = 0
	var monster_wins: int = 0
	var draws: int = 0
	var ends: Dictionary = {}
	for end_kind: String in END_TYPES:
		ends[end_kind] = 0
	var rounds: int = 0
	var deaths: int = 0
	var hp_left: float = 0.0
	var levels: int = 0
	var asleep: int = 0
	var spotted: int = 0
	var spot_rounds: int = 0
	var merc_uses: Dictionary = {}
	var monster_uses: Dictionary = {}
	for row: Dictionary in rows:
		var winner: int = int(row.get("winner", 0 if bool(row["party_won"]) else 1))
		var end_kind: String = end_type(row)
		ends[end_kind] = int(ends[end_kind]) + 1
		wins += 1 if party_victory(row) else 0
		monster_wins += 1 if winner == 1 and end_kind == "victory" else 0
		draws += 1 if winner < 0 else 0
		rounds += int(row["rounds"])
		deaths += int(row["merc_deaths"])
		hp_left += float(row["monster_hp_left_pct"])
		levels += int(row["monster_level"])
		asleep += 1 if bool(row.get("asleep", false)) else 0
		var spot: int = int(row.get("spotted_round", -1))
		if spot >= 0:
			spotted += 1
			spot_rounds += spot
		_add_tally(merc_uses, row.get("merc_actions", {}))
		_add_tally(monster_uses, row.get("monster_actions", {}))
	return {"battles": rows.size(), "win_pct": 100.0 * wins / n, "monster_win_pct": 100.0 * monster_wins / n,
		"draws": draws, "ends": ends, "rounds": float(rounds) / n,
		"deaths": float(deaths) / n, "hp_left": hp_left / n, "monster_level": float(levels) / n,
		"asleep": asleep, "spotted": spotted, "unspotted": rows.size() - spotted,
		"spot_round": float(spot_rounds) / spotted if spotted > 0 else -1.0,
		"merc_uses": merc_uses, "monster_uses": monster_uses}


#victory when the beaten side fell, escape when it fled alive, round_cap, stalemate for either stalemate, else other.
#A row with no end reads as a victory.
static func end_type(row: Dictionary) -> String:
	var end: String = String(row.get("end", END_VICTORY))
	if end == END_VICTORY:
		return "victory"
	if end == "escape" or end == "round_cap":
		return end
	if end.begins_with("stalemate"):
		return "stalemate"
	return "other"


#True when the party won and the monster side fell; a default win, an escape or a draw is no victory.
static func party_victory(row: Dictionary) -> bool:
	return bool(row.get("party_won", false)) and int(row.get("winner", 0)) == 0 and end_type(row) == "victory"


#"victory 3, escape 1, round cap 0, stalemate 0, other 0" from an end type tally.
static func ends_text(ends: Dictionary) -> String:
	var parts: PackedStringArray = []
	for end_kind: String in END_TYPES:
		parts.append("%s %d" % [end_kind.replace("_", " "), int(ends.get(end_kind, 0))])
	return ", ".join(parts)


static func _add_tally(into: Dictionary, tally: Dictionary) -> void:
	for key: Variant in tally:
		into[key] = int(into.get(key, 0)) + int(tally[key])


static func summary_text(rows: Array[Dictionary], seconds: float, failed: Array[Dictionary] = []) -> String:
	var lines: PackedStringArray = []
	lines.append("Monster balance sweep: %d battles in %.1f s (%.3f battles/s)" % [rows.size(), seconds,
		rows.size() / maxf(0.001, seconds)])
	lines.append("Targets: 1 star 90%, 3 stars 50%, 5 stars 5% party wins")
	lines.append("")
	lines.append("%-22s %5s %4s %4s %6s %6s %5s %4s %4s %5s %5s %7s %6s %6s %6s %6s %5s %6s" % ["monster", "level",
		"star", "n", "win%", "mwin%", "draw", "esc", "cap", "stale", "other", "rounds", "deaths", "hp%", "mlvl", "asleep",
		"spot", "unspot"])
	var all_merc: Dictionary = {}
	var all_monster: Dictionary = {}
	for group: Dictionary in groups(rows):
		var s: Dictionary = group_stats(group["rows"])
		var ends: Dictionary = s["ends"]
		lines.append("%-22s %5d %4d %4d %5.0f%% %5.0f%% %5d %4d %4d %5d %5d %7.1f %6.2f %5.0f%% %6.1f %6d %5s %6d" % [
			group["monster"], group["merc_level"], group["stars"], s["battles"], s["win_pct"], s["monster_win_pct"],
			s["draws"], ends["escape"], ends["round_cap"], ends["stalemate"], ends["other"], s["rounds"], s["deaths"],
			s["hp_left"], s["monster_level"], s["asleep"], _round_text(s["spot_round"]), s["unspotted"]])
		lines.append("    merc actions: %s" % histogram_text(s["merc_uses"], TOP_ACTIONS))
		lines.append("    monster actions: %s" % histogram_text(s["monster_uses"], TOP_ACTIONS))
		_add_tally(all_merc, s["merc_uses"])
		_add_tally(all_monster, s["monster_uses"])
	var all: Dictionary = group_stats(rows)
	lines.append("")
	lines.append("Hunt: %d asleep, %d spotted (mean round %s), %d never spotted" % [all["asleep"], all["spotted"],
		_round_text(all["spot_round"]), all["unspotted"]])
	lines.append("Fight ends: %s" % ends_text(all["ends"]))
	lines.append("Battle hours: %s" % hour_text(rows))
	lines.append("All merc actions: %s" % histogram_text(all_merc, 0))
	lines.append("All monster actions: %s" % histogram_text(all_monster, 0))
	lines.append("")
	lines.append(pooled_text(rows))
	lines.append("%-22s %4s %5s %8s %6s %6s %s" % ["creature", "n", "wins", "badend", "once", "ms/rd", "flag | unused | fled"])
	var all_rows: Array[Dictionary] = rows.duplicate()
	all_rows.append_array(failed)
	for line: String in creature_lines(all_rows):
		lines.append(line)
	return "\n".join(lines) + "\n"


#Party wins over every FLAG_STARS battle of every terrain; a draw counts as no party win.
static func pooled_text(rows: Array[Dictionary]) -> String:
	var star_rows: Array = rows.filter(func(r: Dictionary) -> bool: return int(r["stars"]) == FLAG_STARS)
	var wins: int = star_rows.filter(MonsterBalanceReport.party_victory).size()
	return "Pooled %d star party wins: %d of %d (%s)" % [FLAG_STARS, wins, star_rows.size(),
		"%.0f%%" % (100.0 * wins / star_rows.size()) if not star_rows.is_empty() else "-"]


#"below range" when any battle of the creature ran below its range, "flagged" when its FLAG_STARS party wins scaled to
#FLAG_BASE battles sit at FLAG_LOW or under or FLAG_HIGH or over, else "".
static func flag_for(creature_rows: Array) -> String:
	if creature_rows.any(func(r: Dictionary) -> bool: return bool(r.get("error", false))):
		return "error"
	if creature_rows.any(func(r: Dictionary) -> bool: return bool(r.get("below_range", false))):
		return "below range"
	var star_rows: Array = _star_rows(creature_rows)
	if star_rows.is_empty():
		return ""
	var wins: int = star_rows.filter(MonsterBalanceReport.party_victory).size()
	var scaled: float = float(wins) * FLAG_BASE / star_rows.size()
	return "flagged" if scaled <= FLAG_LOW or scaled >= FLAG_HIGH else ""


#One line per creature in first seen order: FLAG_STARS battles, party wins, the flag and creatures fled over every battle.
static func creature_lines(rows: Array[Dictionary]) -> Array[String]:
	var order: Array[String] = []
	var by_kind: Dictionary = {}
	for row: Dictionary in rows:
		var kind: String = String(row["monster"])
		if not by_kind.has(kind):
			by_kind[kind] = []
			order.append(kind)
		(by_kind[kind] as Array).append(row)
	var out: Array[String] = []
	for kind: String in order:
		var kind_rows: Array = by_kind[kind]
		var star_rows: Array = _star_rows(kind_rows)
		var wins: int = star_rows.filter(MonsterBalanceReport.party_victory).size()
		out.append("%-22s %4d %5d %8d %6d %6s %s | %s | fled %d" % [kind, star_rows.size(), wins, bad_end_count(kind_rows),
			once_breaks(kind_rows), _ms_text(ms_per_round(kind_rows)), flag_for(kind_rows), "/".join(unused_actions(kind_rows)),
			fled_count(kind_rows)])
	return out


static func fled_count(creature_rows: Array) -> int:
	var total: int = 0
	for row: Dictionary in creature_rows:
		total += int(row.get("creatures_fled", 0))
	return total


static func _star_rows(creature_rows: Array) -> Array:
	return creature_rows.filter(func(r: Dictionary) -> bool:
		return not bool(r.get("error", false)) and int(r["stars"]) == FLAG_STARS)


#Owned action keys (the row's owned_actions) with no use over every battle of the creature.
static func unused_actions(creature_rows: Array) -> Array[String]:
	var owned: Array[String] = []
	var used: Dictionary = {}
	for row: Dictionary in creature_rows:
		for key: String in row.get("owned_actions", []):
			if not owned.has(key):
				owned.append(key)
		for action: String in (row.get("monster_actions", {}) as Dictionary):
			used[ActionTokens.norm(action)] = true
	var out: Array[String] = []
	for key: String in owned:
		if not used.has(ActionTokens.norm(key)):
			out.append(key)
	return out


#Battles that ended by round cap or stalemate.
static func bad_end_count(creature_rows: Array) -> int:
	return creature_rows.filter(func(r: Dictionary) -> bool: return BAD_ENDS.has(String(r.get("end", "")))).size()


#Battles in which a ONCE_PER_BATTLE action ran more than once.
static func once_breaks(creature_rows: Array) -> int:
	return creature_rows.filter(func(r: Dictionary) -> bool:
		var uses: Dictionary = r.get("monster_actions", {})
		return ONCE_PER_BATTLE.any(func(a: String) -> bool: return int(uses.get(a, 0)) > 1)).size()


#Mean battle ms per round over the creature's battles; -1 when no round ran.
static func ms_per_round(creature_rows: Array) -> float:
	var ms: int = 0
	var rounds: int = 0
	for row: Dictionary in creature_rows:
		ms += int(row.get("ms", 0))
		rounds += int(row.get("rounds", 0))
	return float(ms) / rounds if rounds > 0 else -1.0


static func _ms_text(value: float) -> String:
	return "%.1f" % value if value >= 0.0 else "-"


static func _round_text(mean: float) -> String:
	return "%.1f" % mean if mean >= 0.0 else "-"


#"hour:count" for each battle hour in hour order; hour -1 is a battle with no hour set.
static func hour_text(rows: Array) -> String:
	var tally: Dictionary = {}
	for row: Dictionary in rows:
		var hour: int = int(row.get("hour", -1))
		tally[hour] = int(tally.get(hour, 0)) + 1
	var hours: Array = tally.keys()
	hours.sort()
	var parts: PackedStringArray = []
	for hour: int in hours:
		parts.append("%d:%d" % [hour, int(tally[hour])])
	return ";".join(parts)

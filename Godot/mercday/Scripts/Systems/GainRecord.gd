class_name GainRecord

#What a merc gained at one level, in the order the GUI shows it: one record per level gained and one
#per lifepath event taken without a level. The records live on the merc beside level_up_log.

#The arrays a record carries; a record with all of them empty holds nothing worth showing.
const CONTENT_FIELDS: PackedStringArray = ["changes", "lifepaths", "perks", "drawbacks",
	"skills", "notes"]

#Where a whitelisted value lives: a merc.stats key, a merc.max_stats key, or an array the merc
#appends a utility trait to.
const SRC_STATS: String = "stats"
const SRC_MAX: String = "max_stats"
const SRC_NAMED: String = "named"

const ABBR: Dictionary = MercLocks.ATTR_ABBREVIATIONS

#A row no plan gates. MercLocks tables no such key, so entitled() passes it and no lock is drawn.
const NO_LOCK: String = ""

#Every value a change row may name, in the order the dialog lists them. Nothing outside this table
#is ever a row: one attribute point moves a dozen derived stats the player never picked.
const SHOWN: Dictionary = {
	"cognition": {"label": ABBR["cognition"], "lock": MercLocks.K_COGNITION, "source": SRC_STATS},
	"dexterity": {"label": ABBR["dexterity"], "lock": MercLocks.K_DEXTERITY, "source": SRC_STATS},
	"vigor": {"label": ABBR["vigor"], "lock": MercLocks.K_VIGOR, "source": SRC_STATS},
	"wile": {"label": ABBR["wile"], "lock": MercLocks.K_WILE, "source": SRC_STATS},
	"max_cognition": {"label": ABBR["cognition"] + " MAX", "lock": MercLocks.K_COGNITION,
		"source": SRC_MAX},
	"max_dexterity": {"label": ABBR["dexterity"] + " MAX", "lock": MercLocks.K_DEXTERITY,
		"source": SRC_MAX},
	"max_vigor": {"label": ABBR["vigor"] + " MAX", "lock": MercLocks.K_VIGOR, "source": SRC_MAX},
	"max_wile": {"label": ABBR["wile"] + " MAX", "lock": MercLocks.K_WILE, "source": SRC_MAX},
	#The five pools carry no lock key: the contract result row behind the dialog prints HP, EP and
	#MP in the open, so gating them here would hide a number already on the same screen.
	"maximum_hit_points": {"label": "HP", "lock": NO_LOCK, "source": SRC_STATS},
	"maximum_endurance_points": {"label": "EP", "lock": NO_LOCK, "source": SRC_STATS},
	"maximum_magic_points": {"label": "MP", "lock": NO_LOCK, "source": SRC_STATS},
	"action_points": {"label": "AP", "lock": NO_LOCK, "source": SRC_STATS},
	"pace": {"label": "PACE", "lock": NO_LOCK, "source": SRC_STATS},
	"tools": {"label": "TOOL", "lock": MercLocks.K_TOOLS, "source": SRC_NAMED},
	"knowledges": {"label": "KNOW", "lock": MercLocks.K_KNOWLEDGES, "source": SRC_NAMED},
}

#Values Stats.tsv computes from the four attributes, so one point in an attribute lifts all of
#them. One of these is a row only when the caller names it as a key it granted directly.
const DERIVED: PackedStringArray = ["maximum_hit_points", "maximum_endurance_points",
	"maximum_magic_points", "action_points", "pace"]


#Starts a record for this level and returns it; the one before it is closed first.
static func open(merc: MercenaryData, level: int, fanfare: bool) -> Dictionary:
	if merc == null:
		return {}
	close(merc)
	var changes: Array[Dictionary] = []
	var lifepaths: Array[String] = []
	var perks: Array[String] = []
	var drawbacks: Array[String] = []
	var skills: Array[String] = []
	var notes: Array[String] = []
	var record: Dictionary = {
		"level": level,
		"fanfare": fanfare,
		"open": true,
		"changes": changes,
		"lifepaths": lifepaths,
		"perks": perks,
		"drawbacks": drawbacks,
		"skills": skills,
		"notes": notes,
	}
	merc.gain_records.append(record)
	return record


#The record still taking writes, or {} when the last one is closed or there is none.
static func current(merc: MercenaryData) -> Dictionary:
	if merc == null or merc.gain_records.is_empty():
		return {}
	var record: Dictionary = merc.gain_records[merc.gain_records.size() - 1]
	if not bool(record.get("open", false)):
		return {}
	return record


#What the lifepath and perk writers call: the open record for this level, else a new quiet one.
static func ensure(merc: MercenaryData, level: int) -> Dictionary:
	if merc == null:
		return {}
	var record: Dictionary = current(merc)
	if not record.is_empty() and int(record.get("level", -1)) == level:
		return record
	return open(merc, level, false)


#A numeric row. A key outside SHOWN is not player facing and never becomes a row.
static func stat(merc: MercenaryData, key: String, before: int, after: int) -> void:
	if merc == null or before == after or not SHOWN.has(key):
		return
	_add_change(merc, {"key": key, "label": label_of(key), "before": before, "after": after})


#A row that names what was gained instead of carrying numbers, for tools and knowledges.
static func named(merc: MercenaryData, key: String, gained_name: String) -> void:
	if merc == null or gained_name == "" or not SHOWN.has(key):
		return
	_add_change(merc, {"key": key, "label": label_of(key), "name": gained_name})


static func lifepath(merc: MercenaryData, event_name: String) -> void:
	_add_name(merc, "lifepaths", event_name)


static func perk(merc: MercenaryData, perk_name: String) -> void:
	_add_name(merc, "perks", perk_name)


static func drawback(merc: MercenaryData, drawback_name: String) -> void:
	_add_name(merc, "drawbacks", drawback_name)


static func skill(merc: MercenaryData, skill_name: String) -> void:
	_add_name(merc, "skills", skill_name)


static func note(merc: MercenaryData, text: String) -> void:
	_add_name(merc, "notes", text)


#The whitelisted values a later diff compares against, from both stat stores plus the two counts.
static func snapshot(merc: MercenaryData) -> Dictionary:
	var stats: Dictionary = {}
	var maximums: Dictionary = {}
	var snap: Dictionary = {"stats": stats, "max_stats": maximums, "tools": 0, "knowledges": 0}
	if merc == null:
		return snap
	for key: String in SHOWN:
		var source: String = source_of(key)
		if source == SRC_STATS:
			stats[key] = int(merc.stats.get(key, 0))
		elif source == SRC_MAX:
			maximums[key] = int(merc.max_stats.get(key, 0))
	snap["tools"] = merc.tools.size()
	snap["knowledges"] = merc.knowledges.size()
	return snap


#A row for every whitelisted value that moved away from the snapshot, and one per trait appended.
#targets holds the keys the caller granted itself; a DERIVED key that is absent from it followed
#from another row and is never one of its own.
static func diff(merc: MercenaryData, snap: Dictionary, targets: Dictionary = {}) -> void:
	if merc == null:
		return
	var stats: Dictionary = snap.get("stats", {})
	var maximums: Dictionary = snap.get("max_stats", {})
	for key: String in SHOWN:
		if DERIVED.has(key) and not targets.has(key):
			continue
		var source: String = source_of(key)
		if source == SRC_STATS:
			var after: int = int(merc.stats.get(key, 0))
			stat(merc, key, int(stats.get(key, after)), after)
		elif source == SRC_MAX:
			var after_max: int = int(merc.max_stats.get(key, 0))
			stat(merc, key, int(maximums.get(key, after_max)), after_max)
	_diff_named(merc, "tools", merc.tools, int(snap.get("tools", merc.tools.size())))
	_diff_named(merc, "knowledges", merc.knowledges,
		int(snap.get("knowledges", merc.knowledges.size())))


static func label_of(key: String) -> String:
	return String(_entry(key).get("label", ""))


#The entitlement key the dialog gates this row on, or NO_LOCK when every plan may read it.
static func lock_of(key: String) -> String:
	return String(_entry(key).get("lock", ""))


static func source_of(key: String) -> String:
	return String(_entry(key).get("source", SRC_STATS))


#Stops the last record taking writes and drops it when it is quiet and holds nothing.
static func close(merc: MercenaryData) -> void:
	if merc == null or merc.gain_records.is_empty():
		return
	var last: int = merc.gain_records.size() - 1
	var record: Dictionary = merc.gain_records[last]
	record["open"] = false
	if bool(record.get("fanfare", false)) or not _is_quiet(record):
		return
	merc.gain_records.remove_at(last)


static func _entry(key: String) -> Dictionary:
	return SHOWN.get(key, {}) as Dictionary


#Rows sit in SHOWN order whatever order the systems wrote them in.
static func _add_change(merc: MercenaryData, row: Dictionary) -> void:
	var record: Dictionary = current(merc)
	if record.is_empty():
		return
	var changes: Array[Dictionary] = record["changes"]
	if changes.has(row):
		return
	var order: int = _order_of(String(row.get("key", "")))
	for index: int in range(changes.size()):
		if _order_of(String((changes[index] as Dictionary).get("key", ""))) > order:
			changes.insert(index, row)
			return
	changes.append(row)


static func _order_of(key: String) -> int:
	return SHOWN.keys().find(key)


#One named row per utility trait appended since the snapshot was taken.
static func _diff_named(merc: MercenaryData, key: String, entries: Array[UtilityTraitData],
		had: int) -> void:
	for index: int in range(maxi(had, 0), entries.size()):
		var data: UtilityTraitData = entries[index]
		if data == null:
			continue
		named(merc, key, data.utility_name)


static func _add_name(merc: MercenaryData, field: String, value: String) -> void:
	if merc == null or value == "":
		return
	var record: Dictionary = current(merc)
	if record.is_empty():
		return
	var names: Array[String] = record[field]
	if names.has(value):
		return
	names.append(value)


static func _is_quiet(record: Dictionary) -> bool:
	for field: String in CONTENT_FIELDS:
		var rows: Array = record.get(field, [])
		if not rows.is_empty():
			return false
	return true

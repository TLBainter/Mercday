extends Node

#One sample per in-game day for the metrics viewer. GameState sets the three source callables and
#calls record_day once per day boundary; each callable returns a Dictionary of key to float for
#that day. Keys are opaque: the Merc source prefixes "<merc uid>/" and the Contract source prefixes
#"<contract type>/" and repeats the totals under the bare key. An EVENT_AVG metric stores the day
#sum under its key and the day count under "<key>_n". MetricsPreviewSeeder fills a second, separate store
#with a deterministic sample history; use_preview picks which of
#the two stores days(), first_day(), series() and combined_series() read, and the live campaign
#keeps recording into its own store either way.

const SOURCES: Array[String] = ["Guild", "Contract", "Merc"]
#Trynn week and the mean Trynn month (330 days over 10 months); a quarter is three months.
const DAYS_PER_WEEK := 10
const DAYS_PER_MONTH := 33
const DAYS_PER_QUARTER := 99

#The metric table, the source callables and the preview store are rebuilt at startup.
const SAVE_SKIP: Array[StringName] = [&"defs", &"merc_source", &"contract_source", &"guild_source",
	&"_preview_rows", &"_preview_first", &"_use_preview"]

var defs: Array[MetricDef] = []
var merc_source: Callable = Callable()
var contract_source: Callable = Callable()
var guild_source: Callable = Callable()

var _rows: Dictionary = {}
var _first_day: int = -1
var _preview_rows: Dictionary = {}
var _preview_first: int = -1
var _use_preview: bool = false


func _init() -> void:
	defs = _build_defs()
	clear()
	clear_preview()


#Empties the live store; the preview store keeps whatever MetricsPreviewSeeder left in it.
func clear() -> void:
	_rows = _blank()
	_first_day = -1


#Empties the preview store and hands the reads back to the live one.
func clear_preview() -> void:
	_preview_rows = _blank()
	_preview_first = -1
	_use_preview = false


#Restores the saved days, then rebuilds the typed stores the readers cast.
func load_state(d: Dictionary, ctx: SaveContext) -> void:
	SaveWalk.restore_fields(self, d, ctx)
	var saved: Dictionary = _rows
	_rows = _blank()
	for source: String in SOURCES:
		(_rows[source] as Array[Dictionary]).assign(saved.get(source, []))


#Test hook: picks which store days(), first_day(), series() and combined_series() read.
func use_preview(on: bool) -> void:
	_use_preview = on


func using_preview() -> bool:
	return _use_preview


static func _blank() -> Dictionary:
	var store: Dictionary = {}
	for source: String in SOURCES:
		var rows: Array[Dictionary] = []
		store[source] = rows
	return store


func _store() -> Dictionary:
	return _preview_rows if _use_preview else _rows


#Appends one day of samples from the three sources.
func record_day(day_index: int) -> void:
	if _first_day < 0:
		_first_day = day_index
	_append("Merc", merc_source, day_index)
	_append("Contract", contract_source, day_index)
	_append("Guild", guild_source, day_index)


func days() -> int:
	return (_store()["Guild"] as Array[Dictionary]).size()


#The day index of the first recorded day; -1 while nothing is recorded.
func first_day() -> int:
	return _preview_first if _use_preview else _first_day


#The scales the viewer may offer for a history that many days long.
func scales(day_count: int) -> Array[String]:
	var out: Array[String] = ["Days"]
	if day_count >= 10 * DAYS_PER_WEEK:
		out.append("Weeks")
	if day_count >= 10 * DAYS_PER_MONTH:
		out.append("Months")
	if day_count >= 100 * DAYS_PER_MONTH:
		out.append("Quarters")
	return out


#Buckets one key of one source into {day, value} points; day is the first recorded day of the
#bucket, counted from the start of the record. An EVENT_AVG bucket with no events carries the
#previous value forward, and leading empty buckets take the first value that exists. day_count
#windows the read to that many recorded days from from_day; -1 reads to the end of the record.
func series(source: String, key: String, from_day: int, bucket_days: int,
		day_count: int = -1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var store: Dictionary = _store()
	if not store.has(source):
		return out
	var keys: Array[String] = [key]
	return _bucketed(store[source], keys, _agg_for(source, key), from_day, bucket_days, day_count)


#The same buckets over several contract types at once, plotted when more than one type is picked.
#SUM and LAST add the per type keys together. AVG divides the summed values by the summed
#"<key>_n" counts when the record keeps them, else by one weight per type present in the row per
#day (a type the row does not carry adds no weight), which makes it the plain mean of the per
#type averages that are present. EVENT_AVG divides the summed values by the summed
#"<key>_n" counts and carries the previous bucket value forward when a bucket holds none.
func combined_series(source: String, key: String, types: Array[String], from_day: int,
		bucket_days: int, day_count: int = -1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var store: Dictionary = _store()
	if not store.has(source):
		return out
	var keys: Array[String] = []
	for type_name: String in types:
		keys.append("%s/%s" % [type_name, key])
	if keys.is_empty():
		keys.append(key)
	return _bucketed(store[source], keys, _agg_for(source, key), from_day, bucket_days, day_count)


#The distinct merc uids the Merc keys of the store on show carry, ascending.
func merc_uids() -> Array[int]:
	var seen: Dictionary = {}
	var rows: Array[Dictionary] = _store()["Merc"]
	for row: Dictionary in rows:
		for key: String in row:
			var cut: int = key.find("/")
			if cut <= 0:
				continue
			var head: String = key.substr(0, cut)
			if head.is_valid_int():
				seen[int(head)] = true
	var out: Array[int] = []
	for uid: int in seen:
		out.append(uid)
	out.sort()
	return out


#The first recorded day this merc drew a wage on; -1 while the record never held one.
func hire_day(uid: int) -> int:
	var key: String = "%d/salary" % uid
	var rows: Array[Dictionary] = _store()["Merc"]
	for day: int in rows.size():
		if _cell(rows[day], key) > 0.0:
			return day
	return -1


#The mean of one merc metric over the mercs employed in each bucket, bucketed like series(). A
#bucket no merc was hired in yet carries NAN, and exclude_uid is left out of the mean.
func team_average(key: String, from_day: int, bucket_days: int, exclude_uid: int = -1,
		day_count: int = -1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var size: int = maxi(1, bucket_days)
	var lists: Array[Array] = []
	var hires: Array[int] = []
	for uid: int in merc_uids():
		if uid == exclude_uid:
			continue
		lists.append(series("Merc", "%d/%s" % [uid, key], from_day, size, day_count))
		hires.append(hire_day(uid))
	var count: int = 0
	for list: Array in lists:
		count = maxi(count, list.size())
	for i: int in count:
		var sum: float = 0.0
		var seen: int = 0
		var day: int = 0
		for j: int in lists.size():
			var list: Array = lists[j]
			if i >= list.size():
				continue
			day = int((list[i] as Dictionary).get("day", 0))
			if hires[j] < 0 or hires[j] >= day + size:
				continue
			sum += float((list[i] as Dictionary).get("value", 0.0))
			seen += 1
		var value: float = NAN
		if seen > 0:
			value = sum / float(seen)
		out.append({"day": day, "value": value})
	return out


func _bucketed(rows: Array[Dictionary], keys: Array[String], agg: String, from_day: int,
		bucket_days: int, day_count: int = -1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var size: int = maxi(1, bucket_days)
	var start: int = clampi(from_day, 0, rows.size())
	var end: int = rows.size()
	if day_count >= 0:
		end = mini(rows.size(), start + maxi(0, day_count))
	var folds: Dictionary = {"EVENT_AVG": _event_avg_of, "AVG": _avg_of, "LAST": _last_of}
	var fold: Callable = folds.get(agg, _sum_of)
	var previous: Variant = null
	var missing: Array[int] = []
	var bucket: int = start
	while bucket < end:
		var stop: int = mini(end, bucket + size)
		var value: Variant = fold.call(rows, keys, bucket, stop)
		if value != null:
			previous = value
		elif previous != null:
			value = previous
		else:
			missing.append(out.size())
			value = 0.0
		out.append({"day": bucket, "value": float(value)})
		bucket += size
	if not missing.is_empty() and missing.size() < out.size():
		var first: float = float(out[missing.size()]["value"])
		for i: int in missing:
			out[i]["value"] = first
	return out


#EVENT_AVG: the summed values of a bucket over its summed event counts; null when the counts sum to zero.
func _event_avg_of(rows: Array[Dictionary], keys: Array[String], bucket: int, stop: int) -> Variant:
	var sum: float = 0.0
	var count: float = 0.0
	for d: int in range(bucket, stop):
		for key: String in keys:
			sum += _cell(rows[d], key)
			count += _cell(rows[d], key + "_n")
	if count > 0.0:
		return sum / count
	return null


#AVG: the mean of the cells a bucket holds, each weighted by its _n cell or else by one; null when the weights sum to zero.
func _avg_of(rows: Array[Dictionary], keys: Array[String], bucket: int, stop: int) -> Variant:
	var sum: float = 0.0
	var count: float = 0.0
	for d: int in range(bucket, stop):
		for key: String in keys:
			if not rows[d].has(key):
				continue
			var weight: float = _cell(rows[d], key + "_n") if rows[d].has(key + "_n") else 1.0
			sum += _cell(rows[d], key) * weight
			count += weight
	if count > 0.0:
		return sum / count
	return null


#LAST: the keys summed on the last day of a bucket.
func _last_of(rows: Array[Dictionary], keys: Array[String], _bucket: int, stop: int) -> Variant:
	var last: float = 0.0
	for key: String in keys:
		last += _cell(rows[stop - 1], key)
	return last


#Any other agg: the keys summed over every day of a bucket.
func _sum_of(rows: Array[Dictionary], keys: Array[String], bucket: int, stop: int) -> Variant:
	var sum: float = 0.0
	for d: int in range(bucket, stop):
		for key: String in keys:
			sum += _cell(rows[d], key)
	return sum


#Replaces the preview store with the sample day columns and switches the reads to it.
func store_preview(guild: Dictionary, types: Array[Dictionary], mercs: Array[Dictionary],
		span: int, type_names: Array[String], uids: Array[int] = []) -> void:
	_preview_rows = _blank()
	_preview_first = -1
	_use_preview = true
	var tags: Array[String] = []
	for i: int in mercs.size():
		tags.append(str(uids[i]) if i < uids.size() else str(i))
	var type_tags: Array[String] = []
	for t: int in types.size():
		type_tags.append(type_names[t] if t < type_names.size() else str(t + 1))
	for day: int in span:
		var guild_row: Dictionary = {}
		for key: String in guild:
			guild_row[key] = float(guild[key][day])
		var merc_row: Dictionary = {}
		for i: int in mercs.size():
			for key: String in mercs[i]:
				merc_row["%s/%s" % [tags[i], key]] = float(mercs[i][key][day])
		var contract_row: Dictionary = {}
		for t: int in types.size():
			for key: String in types[t]:
				var value: float = float(types[t][key][day])
				contract_row["%s/%s" % [type_tags[t], key]] = value
				contract_row[key] = float(contract_row.get(key, 0.0)) + value
		(_preview_rows["Merc"] as Array[Dictionary]).append(merc_row)
		(_preview_rows["Contract"] as Array[Dictionary]).append(contract_row)
		(_preview_rows["Guild"] as Array[Dictionary]).append(guild_row)
	_preview_first = 0


func _append(source: String, callable: Callable, day_index: int) -> void:
	var row: Dictionary = {}
	if callable.is_valid():
		row = callable.call(day_index)
	(_rows[source] as Array[Dictionary]).append(row)


static func _cell(row: Dictionary, key: String) -> float:
	return float(row.get(key, 0.0))


#The aggregation of the metric behind a stored key; the "<uid>/" or "<type>/" prefix is dropped.
func _agg_for(source: String, key: String) -> String:
	var bare: String = key.substr(key.rfind("/") + 1)
	for def: MetricDef in defs:
		if def.source == source and def.key == bare:
			return def.agg
	return "SUM"


func _build_defs() -> Array[MetricDef]:
	var out: Array[MetricDef] = []
	for row: Array in [
		["salary", "Salary", "Merc", "LAST", true,
			"The monthly wage this merc was owed on the last day of the bucket.", "money"],
		["xp", "Experience Gain", "Merc", "SUM", false,
			"Experience this merc earned over the bucket, from contracts and from daily gain.", "int"],
		["level", "Level", "Merc", "LAST", true,
			"The level this merc held on the last day of the bucket.", "int"],
		["wins", "Successful Contracts", "Merc", "SUM", true,
			"Contracts this merc worked that the guild completed successfully in the bucket.", "int"],
		["losses", "Failed Contracts", "Merc", "SUM", false,
			"Contracts this merc worked that ended in failure in the bucket.", "int"],
		["sRoll", "Successes Rolled (Avg / Contract)", "Merc", "EVENT_AVG", false,
			"Successes this merc rolled per contract worked, averaged over the bucket.", "float"],
		["fRoll", "Failures Rolled (Avg / Contract)", "Merc", "EVENT_AVG", false,
			"Failures this merc rolled per contract worked, averaged over the bucket.", "float"],
		["kills", "Enemies Defeated", "Merc", "SUM", false,
			"Enemies this merc put down over the bucket.", "int"],
		["op", "Guild Opinion", "Merc", "AVG", false,
			"How this merc felt about the guild, averaged over the bucket, from -5 to 5.", "op",
			"guildOpinion", "survey"],
		["vac", "Vacation Days Taken", "Merc", "SUM", false,
			"Days this merc spent on vacation over the bucket.", "int"],
		["count", "Contract #", "Contract", "SUM", true,
			"Contracts of the selected types the guild took on over the bucket.", "int"],
		["wins", "Successful Contracts", "Contract", "SUM", true,
			"Contracts of the selected types the guild completed successfully in the bucket.", "int"],
		["losses", "Failed Contracts", "Contract", "SUM", true,
			"Contracts of the selected types the guild failed in the bucket.", "int"],
		["i1", "Issuer Type 1", "Contract", "SUM", false,
			"Contracts in the bucket handed out by an issuer of the first type.", "int"],
		["i2", "Issuer Type 2", "Contract", "SUM", false,
			"Contracts in the bucket handed out by an issuer of the second type.", "int"],
		["i3", "Issuer Type 3", "Contract", "SUM", false,
			"Contracts in the bucket handed out by an issuer of the third type.", "int"],
		["i4", "Issuer Type 4", "Contract", "SUM", false,
			"Contracts in the bucket handed out by an issuer of the fourth type.", "int"],
		["diff", "Average Difficulty", "Contract", "EVENT_AVG", false,
			"Average difficulty of the contracts taken in the bucket, on the half star scale.",
			"float"],
		["reward", "Average Reward", "Contract", "EVENT_AVG", false,
			"Average coin paid out per contract taken in the bucket.", "money"],
		["expense", "Average Expense", "Contract", "EVENT_AVG", false,
			"Average coin the guild spent per contract taken in the bucket.", "money"],
		["time", "Average Time (incl. Travel)", "Contract", "EVENT_AVG", false,
			"Average days a contract took in the bucket, travel time included.", "float"],
		["bank", "Guild Bank Value", "Guild", "LAST", true,
			"Coin in the guild bank on the last day of the bucket.", "money"],
		["exp", "Guild Expenses", "Guild", "SUM", true,
			"Coin the guild paid out over the bucket, wages and contract costs together.", "money"],
		["count", "Mercenary #", "Guild", "LAST", false,
			"Mercs on the roster on the last day of the bucket.", "int"],
		["dead", "Merc Casualties", "Guild", "SUM", false,
			"Mercs the guild lost over the bucket.", "int"],
		["mop", "Merc Guild Opinion", "Guild", "AVG", false,
			"How the roster felt about the guild, averaged over the bucket, from -5 to 5.", "op",
			"guildOpinion", "survey"],
		["cop", "Client Guild Opinion", "Guild", "AVG", false,
			"How clients felt about the guild, averaged over the bucket, from -5 to 5.", "op",
			"clientOpinion", "customer"],
		["port", "Investment Portfolio", "Guild", "LAST", false,
			"Market value of the guild's held shares at the close of the bucket's last day.",
			"money"],
	]:
		var lock_text: String = str(row[7]) if row.size() > 7 else ""
		var upgrade_text: String = str(row[8]) if row.size() > 8 else ""
		out.append(MetricDef.make(str(row[0]), str(row[1]), str(row[2]), str(row[3]), bool(row[4]),
			str(row[5]), str(row[6]), lock_text, upgrade_text))
	return out

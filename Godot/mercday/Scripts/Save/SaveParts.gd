class_name SaveParts

#Ordered registry of save sections grouped into part files. ensure() reserves the fixed sections in restore order,
#so a section keeps its place whichever part script registers it first; a reserved section with no writer is not
#packed and is not read. register() replaces the file of an id along with its writer and reader, so a part script
#that registers a reserved section passes the file named in ORDER.

const ORDER: Array[Array] = [
	[&"options", &"options"], [&"clock", &"world"], [&"hall", &"guild"], [&"campaign", &"guild"],
	[&"merc_", &""], [&"people", &"world"], [&"board", &"contracts"], [&"results", &"history"],
	[&"finance", &"finance"], [&"services", &"mercday"], [&"inbox", &"inbox"], [&"metrics", &"history"],
	[&"weather", &"map"], [&"progress", &"progress"],
]

static var _entries: Array[Dictionary] = []
static var _ensured: bool = false


static func register(id: StringName, writer: Callable, reader: Callable, file: StringName = &"") -> void:
	_put({"id": id, "file": file if file != &"" else id, "writer": writer, "reader": reader, "lister": Callable()})


#One file per key: the file is prefix plus the key, and writer and reader take that key as a String first.
static func register_family(prefix: StringName, lister: Callable, writer: Callable, reader: Callable) -> void:
	_put({"id": prefix, "file": &"", "writer": writer, "reader": reader, "lister": lister})


static func ensure() -> void:
	if _ensured:
		return
	_ensured = true
	var early: Array[Dictionary] = _entries.duplicate()
	_entries.clear()
	for row: Array in ORDER:
		_entries.append({"id": row[0], "file": row[1], "writer": Callable(), "reader": Callable(),
			"lister": Callable()})
	for entry: Dictionary in early:
		_put(entry)
	CampaignParts.register()
	GuildParts.register()
	StateParts.register()
	MercParts.register()
	ContractParts.register()
	HistoryParts.register()
	FinanceParts.register()
	ServiceParts.register()
	InboxParts.register()
	MetricsParts.register()
	WorldParts.register()


#Empties the registry; the next ensure() builds it again.
static func clear() -> void:
	_entries.clear()
	_ensured = false


static func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for entry: Dictionary in _entries:
		out.append(entry["id"])
	return out


static func files() -> Array[StringName]:
	var out: Array[StringName] = []
	for entry: Dictionary in _entries:
		if not (entry["writer"] as Callable).is_valid():
			continue
		for file: StringName in _files_of(entry):
			if not out.has(file):
				out.append(file)
	return out


static func write_file(file: StringName, ctx: SaveContext) -> Dictionary:
	var out: Dictionary = {}
	for entry: Dictionary in _entries:
		var writer: Callable = entry["writer"]
		if not writer.is_valid() or not _files_of(entry).has(file):
			continue
		ctx.shared.clear()
		if (entry["lister"] as Callable).is_valid():
			out[file] = writer.call(_key_of(entry, file), ctx)
		else:
			out[entry["id"]] = writer.call(ctx)
	return out


static func read_file(file: StringName, data: Dictionary, ctx: SaveContext) -> void:
	for entry: Dictionary in _entries:
		var reader: Callable = entry["reader"]
		if not reader.is_valid():
			continue
		ctx.shared.clear()
		if (entry["lister"] as Callable).is_valid():
			if file.begins_with(entry["id"]) and data.has(file):
				reader.call(_key_of(entry, file), data[file], ctx)
		elif entry["file"] == file and data.has(entry["id"]):
			reader.call(data[entry["id"]], ctx)


static func _put(entry: Dictionary) -> void:
	var at: int = _find(entry["id"])
	if at < 0:
		_entries.append(entry)
	else:
		_entries[at] = entry


static func _find(id: StringName) -> int:
	for i: int in _entries.size():
		if _entries[i]["id"] == id:
			return i
	return -1


static func _files_of(entry: Dictionary) -> Array[StringName]:
	var lister: Callable = entry["lister"]
	if not lister.is_valid():
		return [entry["file"]]
	var out: Array[StringName] = []
	for key: Variant in lister.call():
		out.append(StringName("%s%s" % [entry["id"], key]))
	return out


static func _key_of(entry: Dictionary, file: StringName) -> String:
	return String(file).substr(String(entry["id"]).length())

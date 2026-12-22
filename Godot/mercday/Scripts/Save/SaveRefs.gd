class_name SaveRefs

#Table rows of DataManager are saved by [table, key] instead of by content. A row inside nested arrays or
#dictionaries of a table adds one step per level: [table, key, step, ...]. An array step is the row name, so rows
#added to a sheet move no saved reference; a row with no name, or one whose name repeats in its list, keeps its index.

const ROW_NAMES: Array[StringName] = [&"event_name", &"trait_name"]

static var _index: Dictionary = {}


#The reference of a DataManager table row, [] for any other object.
static func key_of(obj: Object) -> Array:
	if obj == null:
		return []
	if _index.is_empty():
		rebuild()
	return _index.get(obj.get_instance_id(), [])


#The row a reference names, null when the table, the key or the named row is gone.
static func find(ref: Array) -> Object:
	if ref.size() < 2:
		return null
	var at: Variant = DataManager.get(str(ref[0]))
	if not (at is Dictionary):
		return null
	for step: Variant in ref.slice(1):
		if at is Dictionary and (at as Dictionary).has(step):
			at = at[step]
		elif at is Array and step is String:
			at = _named(at, step)
		elif at is Array and step is int and int(step) >= 0 and int(step) < (at as Array).size():
			at = at[step]
		else:
			return null
	return at if at is Object else null


static func rebuild() -> void:
	_index.clear()
	for prop: Dictionary in DataManager.get_property_list():
		if int(prop["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE == 0 or int(prop["type"]) != TYPE_DICTIONARY:
			continue
		var table: Dictionary = DataManager.get(prop["name"])
		for key: Variant in table:
			_add(table[key], [str(prop["name"]), key])


#A row reachable by several paths keeps the shortest one, the first found among equals.
static func _add(value: Variant, path: Array) -> void:
	if value is Object:
		var id: int = (value as Object).get_instance_id()
		if not _index.has(id) or (_index[id] as Array).size() > path.size():
			_index[id] = path
	elif value is Array:
		var list: Array = value
		for i: int in list.size():
			var name: String = _name_of(list[i])
			_add(list[i], path + [name if not name.is_empty() and _named(list, name) == list[i] else i])
	elif value is Dictionary:
		for key: Variant in value:
			_add(value[key], path + [key])


static func _name_of(row: Variant) -> String:
	if not (row is Object):
		return ""
	for field: StringName in ROW_NAMES:
		if field in (row as Object):
			return str((row as Object).get(field))
	return ""


#The one row of list with this name; null when none or more than one carries it.
static func _named(list: Array, name: String) -> Object:
	var found: Object = null
	for row: Variant in list:
		if _name_of(row) == name:
			if found != null:
				return null
			found = row
	return found

class_name SaveWalk

#Turns object graphs into plain Variant data and back. Table rows become {"@ref"}, listed mercs {"@merc"},
#generators {"@rng"}, script classes {"@class"} with their fields or their dict pair, and repeats {"@same"}.
#A dictionary with an object key becomes {"@pairs": [[key, value], ...]}.

#Classes whose to_dict and from_dict pair is partial or tool-only; they are saved through fields. A class with a
#full pair is saved through the pair, so census checks only that it declares no SAVE_SKIP.
const WALKED: Array[StringName] = []

static var _fields_of: Dictionary = {}
static var _skip_keys: Dictionary = {}
static var _pairs: Dictionary = {}
static var _classes: Dictionary = {}


static func pack(value: Variant, ctx: SaveContext) -> Variant:
	match typeof(value):
		TYPE_DICTIONARY:
			for probe: Variant in value:
				if probe is Object:
					var pairs: Array = []
					for key: Variant in value:
						pairs.append([pack(key, ctx), pack(value[key], ctx)])
					return {"@pairs": pairs}
			var out: Dictionary = {}
			for key: Variant in value:
				out[key] = pack(value[key], ctx)
			return out
		TYPE_ARRAY:
			var out: Array = []
			for item: Variant in value:
				out.append(pack(item, ctx))
			return out
		TYPE_OBJECT:
			return _pack_object(value, ctx)
		TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			ctx.problems.append("%s not packed" % type_string(typeof(value)))
			return null
	return value


static func restore(data: Variant, ctx: SaveContext) -> Variant:
	if data is Array:
		var out: Array = []
		for item: Variant in data:
			out.append(restore(item, ctx))
		return out
	if not (data is Dictionary):
		return data
	var d: Dictionary = data
	if d.has("@ref"):
		var row: Object = SaveRefs.find(d["@ref"])
		if row == null:
			ctx.problems.append("table row %s is gone" % str(d["@ref"]))
		return row
	if d.has("@merc"):
		if not ctx.mercs_by_uid.has(d["@merc"]):
			ctx.problems.append("merc %s is missing" % str(d["@merc"]))
		return ctx.mercs_by_uid.get(d["@merc"])
	if d.has("@rng"):
		var rng := RandomNumberGenerator.new()
		rng.seed = d["@rng"][0]
		rng.state = d["@rng"][1]
		return rng
	if d.has("@same"):
		if not ctx.shared.has(d["@same"]):
			ctx.problems.append("shared object %s is missing" % str(d["@same"]))
		return ctx.shared.get(d["@same"])
	if d.has("@class"):
		return _restore_object(d, ctx)
	var out: Dictionary = {}
	if d.has("@pairs"):
		for pair: Array in d["@pairs"]:
			out[restore(pair[0], ctx)] = restore(pair[1], ctx)
		return out
	for key: Variant in d:
		out[key] = restore(d[key], ctx)
	return out


static func pack_fields(obj: Object, ctx: SaveContext) -> Dictionary:
	var out: Dictionary = {}
	var skip_keys: Dictionary = _skip_keys_of(obj.get_script())
	for name: StringName in _fields(obj.get_script()):
		var value: Variant = obj.get(name)
		if skip_keys.has(name) and value is Dictionary:
			value = (value as Dictionary).duplicate()
			for key: Variant in skip_keys[name]:
				(value as Dictionary).erase(key)
		out[name] = pack(value, ctx)
	return out


#Typed arrays and dictionaries are filled in place so the element type stays; unknown keys are ignored.
#An object with an _after_restore method rebuilds its skipped derived fields there once its fields are set.
static func restore_fields(obj: Object, data: Dictionary, ctx: SaveContext) -> void:
	for name: StringName in _fields(obj.get_script()):
		if not data.has(name):
			continue
		var value: Variant = restore(data[name], ctx)
		var current: Variant = obj.get(name)
		if current is Array and (current as Array).is_typed() and value is Array:
			(current as Array).assign(value)
		elif current is Dictionary and (current as Dictionary).is_typed() and value is Dictionary:
			(current as Dictionary).assign(value)
		else:
			obj.set(name, value)
	if obj.has_method(&"_after_restore"):
		obj.call(&"_after_restore")


#Static variables of a class not named in its SAVE_SKIP, which the field walk of an instance does not see.
static func pack_statics(script: Script, ctx: SaveContext) -> Dictionary:
	var out: Dictionary = {}
	for name: StringName in _static_names(script):
		out[name] = pack(script.get(name), ctx)
	return out


static func restore_statics(script: Script, data: Dictionary, ctx: SaveContext) -> void:
	for name: StringName in _static_names(script):
		if not data.has(name):
			continue
		var value: Variant = restore(data[name], ctx)
		var current: Variant = script.get(name)
		if current is Array and (current as Array).is_typed() and value is Array:
			(current as Array).assign(value)
		elif current is Dictionary and (current as Dictionary).is_typed() and value is Dictionary:
			(current as Dictionary).assign(value)
		else:
			script.set(name, value)


static func _static_names(script: Script) -> Array[StringName]:
	var out: Array[StringName] = []
	var skip: Array[StringName] = _skip_of(script)
	for prop: Dictionary in script.get_property_list():
		if int(prop["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and not skip.has(StringName(prop["name"])):
			out.append(StringName(prop["name"]))
	return out


static func census(script: Script) -> PackedStringArray:
	var out := PackedStringArray()
	var cls: String = script.get_global_name()
	if _has_pair(script):
		if _declares_skip(script):
			out.append("%s has a dict pair and SAVE_SKIP" % cls)
		return out
	var skip: Array[StringName] = _skip_of(script)
	var names: Array[StringName] = []
	for prop: Dictionary in _vars(script):
		names.append(StringName(prop["name"]))
		if not skip.has(StringName(prop["name"])) and not _packable(prop):
			out.append("%s.%s cannot be packed" % [cls, prop["name"]])
	var statics: Array[StringName] = _static_names(script)
	for prop: Dictionary in script.get_property_list():
		if int(prop["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			names.append(StringName(prop["name"]))
			if statics.has(StringName(prop["name"])) and not _packable(prop):
				out.append("%s.%s cannot be packed" % [cls, prop["name"]])
	for name: StringName in skip:
		if not names.has(name):
			out.append("%s SAVE_SKIP names no variable %s" % [cls, name])
	for name: StringName in _skip_keys_of(script):
		if not names.has(name):
			out.append("%s SAVE_SKIP_KEYS names no variable %s" % [cls, name])
	return out


static func _pack_object(obj: Object, ctx: SaveContext) -> Variant:
	if not is_instance_valid(obj):
		return null
	if obj is Node:
		ctx.problems.append("node %s not packed" % obj.get_class())
		return null
	var ref: Array = SaveRefs.key_of(obj)
	if not ref.is_empty():
		return {"@ref": ref}
	if obj is MercenaryData and (obj as MercenaryData).merc_uid > 0 \
			and ctx.mercs_by_uid.get((obj as MercenaryData).merc_uid) == obj:
		return {"@merc": (obj as MercenaryData).merc_uid}
	if obj is RandomNumberGenerator:
		return {"@rng": [(obj as RandomNumberGenerator).seed, (obj as RandomNumberGenerator).state]}
	var script: Script = obj.get_script()
	var cls: StringName = script.get_global_name() if script != null else &""
	if cls == &"":
		ctx.problems.append("built-in %s not packed" % obj.get_class())
		return null
	var id: int = obj.get_instance_id()
	if ctx.shared.has(id):
		return {"@same": ctx.shared[id]}
	var n: int = ctx.shared.size() + 1
	ctx.shared[id] = n
	if _has_pair(script):
		var pair: Variant = obj.call("to_dict")
		if not _plain(pair):
			ctx.problems.append("%s.to_dict holds a value that is not plain data" % cls)
			return null
		return {"@class": cls, "@id": n, "@pair": pair}
	var out: Dictionary = pack_fields(obj, ctx)
	out["@class"] = cls
	out["@id"] = n
	return out


static func _restore_object(d: Dictionary, ctx: SaveContext) -> Object:
	var script: GDScript = _class_script(StringName(d["@class"]))
	if script == null:
		ctx.problems.append("class %s is gone" % str(d["@class"]))
		return null
	var obj: Object
	if d.has("@pair"):
		obj = from_pair(script, d["@pair"])
		if obj == null:
			var why: String = "needs _init arguments" if _pair_needs_args(script) else "from_dict gave no object"
			ctx.problems.append("class %s %s" % [str(d["@class"]), why])
		ctx.shared[d.get("@id", 0)] = obj
		return obj
	if _init_args(script) > 0:
		ctx.problems.append("class %s needs _init arguments" % str(d["@class"]))
		return null
	obj = script.new()
	ctx.shared[d.get("@id", 0)] = obj
	restore_fields(obj, d, ctx)
	return obj


#A static from_dict returns the object; an instance from_dict fills a new one.
static func from_pair(script: GDScript, pair: Variant) -> Object:
	if _pair_is_static(script):
		return script.call("from_dict", pair) as Object
	if _init_args(script) > 0:
		return null
	var obj: Object = script.new()
	obj.call("from_dict", pair)
	return obj


#An instance from_dict needs a new object first, which cannot be built when _init takes arguments.
static func _pair_needs_args(script: Script) -> bool:
	return not _pair_is_static(script) and _init_args(script) > 0


static func _pair_is_static(script: Script) -> bool:
	var at: Script = script
	while at != null:
		for method: Dictionary in at.get_script_method_list():
			if method["name"] == "from_dict":
				return (int(method["flags"]) & METHOD_FLAG_STATIC) != 0
		at = at.get_base_script()
	return false


static func _class_script(cls: StringName) -> GDScript:
	if _classes.is_empty():
		for row: Dictionary in ProjectSettings.get_global_class_list():
			_classes[StringName(row["class"])] = str(row["path"])
	if not _classes.has(cls):
		return null
	return load(_classes[cls]) as GDScript


static func _init_args(script: Script) -> int:
	for method: Dictionary in script.get_script_method_list():
		if method["name"] == "_init":
			return (method["args"] as Array).size() - (method["default_args"] as Array).size()
	return 0


static func _fields(script: Script) -> Array[StringName]:
	if _fields_of.has(script):
		return _fields_of[script]
	var skip: Array[StringName] = _skip_of(script)
	var out: Array[StringName] = []
	for prop: Dictionary in _vars(script):
		if not skip.has(StringName(prop["name"])):
			out.append(StringName(prop["name"]))
	_fields_of[script] = out
	return out


#Script variables of the script and its script parents.
static func _vars(script: Script) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen: Dictionary = {}
	var at: Script = script
	while at != null:
		for prop: Dictionary in at.get_script_property_list():
			if int(prop["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and not seen.has(prop["name"]):
				seen[prop["name"]] = true
				out.append(prop)
		at = at.get_base_script()
	return out


static func _skip_of(script: Script) -> Array[StringName]:
	var out: Array[StringName] = []
	var at: Script = script
	while at != null:
		for name: Variant in at.get_script_constant_map().get("SAVE_SKIP", []):
			out.append(StringName(name))
		at = at.get_base_script()
	return out


#{variable: [dictionary keys left out when the variable is packed]} from SAVE_SKIP_KEYS of the script and its parents.
static func _skip_keys_of(script: Script) -> Dictionary:
	if _skip_keys.has(script):
		return _skip_keys[script]
	var out: Dictionary = {}
	var at: Script = script
	while at != null:
		var own: Dictionary = at.get_script_constant_map().get("SAVE_SKIP_KEYS", {})
		for name: Variant in own:
			out[StringName(name)] = own[name]
		at = at.get_base_script()
	_skip_keys[script] = out
	return out


static func _declares_skip(script: Script) -> bool:
	var at: Script = script
	while at != null:
		if at.get_script_constant_map().has("SAVE_SKIP"):
			return true
		at = at.get_base_script()
	return false


static func _has_pair(script: Script) -> bool:
	if not _pairs.has(script):
		_pairs[script] = _declares_pair(script)
	return _pairs[script]


static func _declares_pair(script: Script) -> bool:
	if WALKED.has(script.get_global_name()):
		return false
	var found: Dictionary = {}
	var at: Script = script
	while at != null:
		for method: Dictionary in at.get_script_method_list():
			found[method["name"]] = true
		at = at.get_base_script()
	return found.has("to_dict") and found.has("from_dict")


static func _packable(prop: Dictionary) -> bool:
	match int(prop["type"]):
		TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			return false
		TYPE_OBJECT:
			return _packable_class(str(prop["class_name"]))
		TYPE_ARRAY:
			if int(prop["hint"]) in [PROPERTY_HINT_ARRAY_TYPE, PROPERTY_HINT_TYPE_STRING]:
				return _packable_element(str(prop["hint_string"]))
		TYPE_DICTIONARY:
			if int(prop["hint"]) == PROPERTY_HINT_DICTIONARY_TYPE:
				for half: String in str(prop["hint_string"]).split(";"):
					if not _packable_element(half):
						return false
	return true


#An element hint is a class name or, on an exported field, "type/hint:class".
static func _packable_element(hint: String) -> bool:
	if not hint.contains(":"):
		return _packable_class(hint)
	if hint.get_slice(":", 0).get_slice("/", 0).to_int() in [TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID]:
		return false
	return _packable_class(hint.get_slice(":", hint.get_slice_count(":") - 1))


#A typed object field packs when it is untyped, a script class or a generator; nodes and built-in resources do not.
static func _packable_class(cls: String) -> bool:
	if cls in ["Callable", "Signal", "RID"]:
		return false
	if cls == "" or cls == "Object" or cls == "RandomNumberGenerator":
		return true
	if ClassDB.class_exists(cls):
		return false
	var script: GDScript = _class_script(StringName(cls))
	if script == null:
		return true
	var base: StringName = script.get_instance_base_type()
	return not (base == &"Node" or ClassDB.is_parent_class(base, &"Node"))


static func _plain(value: Variant) -> bool:
	match typeof(value):
		TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			return false
		TYPE_DICTIONARY:
			for key: Variant in value:
				if not _plain(key) or not _plain(value[key]):
					return false
		TYPE_ARRAY:
			for item: Variant in value:
				if not _plain(item):
					return false
	return true

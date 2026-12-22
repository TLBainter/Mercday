class_name FacetFactory

#Builds DecisionFacet instances by class name from the global class list and sets their exports by type.

const BASE_CLASS: String = "DecisionFacet"
const SUFFIX: String = "Facet"
#Exports every facet carries; the Decide token sets them through req, inv and w= instead.
const BASE_EXPORTS: Array[String] = ["weight", "is_required", "invert"]

#Lowercase short name (no Facet suffix) to {"class", "path"}.
static var _by_name: Dictionary = {}


static func _ensure() -> void:
	if not _by_name.is_empty():
		return
	var bases: Dictionary = {}
	var paths: Dictionary = {}
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		bases[String(entry["class"])] = String(entry["base"])
		paths[String(entry["class"])] = String(entry["path"])
	for cls: String in bases:
		if cls != BASE_CLASS and _descends(cls, bases):
			_by_name[short_name(cls).to_lower()] = {"class": cls, "path": paths[cls]}


static func _descends(cls: String, bases: Dictionary) -> bool:
	var at: String = String(bases.get(cls, ""))
	for _hop: int in range(32):
		if at == BASE_CLASS:
			return true
		if not bases.has(at):
			return false
		at = String(bases[at])
	return false


static func short_name(cls: String) -> String:
	return cls.trim_suffix(SUFFIX) if cls.ends_with(SUFFIX) and cls != SUFFIX else cls


#Every facet class name, sorted.
static func class_names() -> Array[String]:
	_ensure()
	var out: Array[String] = []
	for entry: Dictionary in _by_name.values():
		out.append(String(entry["class"]))
	out.sort()
	return out


#{"class", "path"} for CtxFlag, CtxFlagFacet or any case of either; {} when no facet class matches.
static func lookup(facet_name: String) -> Dictionary:
	_ensure()
	var key: String = facet_name.strip_edges().to_lower()
	if _by_name.has(key):
		return _by_name[key]
	if key.ends_with(SUFFIX.to_lower()):
		return _by_name.get(key.trim_suffix(SUFFIX.to_lower()), {})
	return {}


#The short class name of a built facet, as a Decide token writes it.
static func token_name(facet: DecisionFacet) -> String:
	var sc: Script = facet.get_script() as Script
	return short_name(String(sc.get_global_name()))


#Builds one facet from an ActionTokens.parse_facets spec; returns {"facet", "errors"}.
static func build(spec: Dictionary) -> Dictionary:
	var found: Dictionary = lookup(String(spec["class"]))
	if found.is_empty():
		return {"facet": null, "errors": ["unknown facet '%s'" % spec["class"]]}
	var facet_script: Script = load(String(found["path"])) as Script
	var facet: DecisionFacet = facet_script.new() as DecisionFacet
	facet.is_required = bool(spec.get("required", false))
	facet.invert = bool(spec.get("invert", false))
	facet.weight = float(spec.get("weight", 1.0))
	var errors: Array = []
	var props: Dictionary = export_types(facet)
	var exports: Dictionary = spec.get("exports", {})
	for key: String in exports:
		if not props.has(key) or BASE_EXPORTS.has(key):
			errors.append("facet %s has no export '%s'" % [found["class"], key])
			continue
		var coerced: Dictionary = coerce(String(exports[key]), int(props[key]))
		if not coerced["ok"]:
			errors.append("facet %s export %s: '%s' is the wrong type" % [found["class"], key, exports[key]])
			continue
		facet.set(key, coerced["value"])
	return {"facet": facet if errors.is_empty() else null, "errors": errors}


#Script variable name to Variant type for every export of the facet, the base ones included.
static func export_types(facet: DecisionFacet) -> Dictionary:
	var out: Dictionary = {}
	for prop: Dictionary in facet.get_property_list():
		var usage: int = int(prop["usage"])
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE and usage & PROPERTY_USAGE_STORAGE:
			out[String(prop["name"])] = int(prop["type"])
	return out


#{"ok", "value"} for a cell value read as the given Variant type.
static func coerce(text: String, type_id: int) -> Dictionary:
	var raw: String = text.strip_edges()
	match type_id:
		TYPE_BOOL:
			return ActionTokens.parse_bool(raw)
		TYPE_FLOAT:
			return {"ok": raw.is_valid_float(), "value": raw.to_float()}
		TYPE_INT:
			return {"ok": raw.is_valid_int(), "value": raw.to_int()}
		TYPE_STRING:
			return {"ok": true, "value": raw}
		TYPE_STRING_NAME:
			return {"ok": true, "value": StringName(raw)}
		TYPE_PACKED_STRING_ARRAY:
			var items := PackedStringArray()
			for part: String in raw.split(","):
				if part.strip_edges() != "":
					items.append(_state_or_text(part.strip_edges()))
			return {"ok": true, "value": items}
	return {"ok": false, "value": null}


#State names keep their States.tsv spelling once the state table is loaded.
static func _state_or_text(text: String) -> String:
	var named: String = ConstStates.state_from_token(text)
	return named if named != "" else text


#Export tokens ("key=value") for every non-base export that differs from a fresh instance of the same class.
static func export_tokens(facet: DecisionFacet) -> Array[String]:
	var out: Array[String] = []
	var facet_script: Script = facet.get_script() as Script
	var fresh: DecisionFacet = facet_script.new() as DecisionFacet
	var props: Dictionary = export_types(facet)
	for key: String in props:
		if BASE_EXPORTS.has(key):
			continue
		var value: Variant = facet.get(key)
		if value == fresh.get(key):
			continue
		out.append("%s=%s" % [key, format_value(value)])
	return out


static func format_value(value: Variant) -> String:
	match typeof(value):
		TYPE_BOOL:
			return "yes" if value else "no"
		TYPE_PACKED_STRING_ARRAY:
			return ",".join(value as PackedStringArray)
		TYPE_FLOAT:
			return format_float(float(value))
	return str(value)


#Shortest text that reads back to the same float, always with a decimal point.
static func format_float(value: float) -> String:
	var text: String = str(value)
	return text if text.contains(".") or text.contains("e") else text + ".0"

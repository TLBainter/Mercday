@tool
class_name EventCell

#The data cell of an event row: key=value pairs joined by semicolons.


#Splits on semicolons and then on the first equals sign; both sides are stripped, a part without a key is dropped.
static func parse(cell: String) -> Dictionary:
	var out: Dictionary = {}
	for part: String in cell.split(";"):
		var pair: PackedStringArray = part.split("=", true, 1)
		var key: String = pair[0].strip_edges()
		if pair.size() == 2 and key != "":
			out[key] = pair[1].strip_edges()
	return out


#The cell text of d in key order; a key whose value equals the one in defaults is left out.
static func format(d: Dictionary, defaults: Dictionary = {}) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for key: Variant in d:
		if defaults.has(key) and str(defaults[key]) == str(d[key]):
			continue
		parts.append("%s=%s" % [key, d[key]])
	return ";".join(parts)

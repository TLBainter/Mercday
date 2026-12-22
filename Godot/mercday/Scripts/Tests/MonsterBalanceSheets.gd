class_name MonsterBalanceSheets

#The shipped Actions and Monsters sheets as the balance sweep reads them.


static func reset() -> void:
	ActionSheet.reset()
	MonsterSheet.reset()


#Live sheet defs in sheet order, limited to the names and creature types given when any are. Call reset first so the
#shipped sheets load.
static func live_defs(names: Array[String] = [], types: Array[String] = []) -> Array[MonsterDef]:
	var out: Array[MonsterDef] = []
	for def: MonsterDef in MonsterSheet.defs():
		if not names.is_empty() and not names.any(func(n: String) -> bool: return _same(n, def.kind)):
			continue
		if not types.is_empty() and not types.any(func(t: String) -> bool: return def.has_type(t)):
			continue
		out.append(def)
	return out


static func _same(wanted: String, kind: String) -> bool:
	return wanted.strip_edges().to_lower().replace("_", " ") == kind.to_lower().replace("_", " ")

class_name MonsterBalanceGen

#The star anchor creatures of the balance suite: one shipped Monsters row per star rating whose level band holds the
#lone creature level that rating gives parties of 3 to 5 mercs. write() copies their Monsters rows and the Actions
#rows they fight with into dir for reading.
#Run: godot --headless --path . -- --monster-balance-gen

const FLAG: String = "--monster-balance-gen"
const DIR: String = "user://monster_balance"
const MONSTERS_FILE: String = "Anchor_Monsters.tsv"
const ACTIONS_FILE: String = "Anchor_Actions.tsv"
const ANCHORS: Dictionary = {1: "Thrall", 3: "Valkyrie", 5: "Mammoth"}


#Writes both sheets into dir for reading; true when both files were written.
static func write(dir: String = DIR) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var ok: bool = _write_table(dir.path_join(ACTIONS_FILE), ActionSheet.COLUMNS, action_rows())
	ok = _write_table(dir.path_join(MONSTERS_FILE), MonsterSheet.COLUMNS, monster_rows()) and ok
	print("MONSTER BALANCE GEN: %d monsters, %d actions -> %s" % [monster_rows().size(), action_rows().size(), dir])
	return ok


static func _write_table(path: String, columns: Array[String], rows: Array[Dictionary]) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("MonsterBalanceGen: cannot write %s" % path)
		return false
	var lines: PackedStringArray = ["\t".join(columns)]
	for row: Dictionary in rows:
		var cells: PackedStringArray = []
		for column: String in columns:
			cells.append(String(row.get(column, "")))
		lines.append("\t".join(cells))
	f.store_string("\n".join(lines) + "\n")
	f.close()
	return true


#The anchor defs in star order; an anchor the sheet lacks is left out.
static func anchor_defs() -> Array[MonsterDef]:
	var out: Array[MonsterDef] = []
	for star: int in ANCHORS:
		var def: MonsterDef = MonsterSheet.def_named(String(ANCHORS[star]))
		if def != null:
			out.append(def)
	return out


#The shipped Monsters rows of the anchors, in sheet order.
static func monster_rows() -> Array[Dictionary]:
	var names: Array = ANCHORS.values().map(func(n: String) -> String: return n.to_lower())
	var out: Array[Dictionary] = []
	out.assign(TsvReader.load_header_rows(MonsterSheet.PATH).filter(func(r: Dictionary) -> bool:
		return names.has(String(r.get("Name", "")).strip_edges().to_lower())))
	return out


#The shipped Actions rows the anchors name or join by set, in sheet order.
static func action_rows() -> Array[Dictionary]:
	var keys: Array[String] = []
	var sets: Array[String] = []
	for def: MonsterDef in anchor_defs():
		for key: String in def.action_keys:
			keys.append(ActionTokens.norm(key))
		sets.append_array(def.action_set_ids())
	var out: Array[Dictionary] = []
	out.assign(TsvReader.load_header_rows(ActionSheet.PATH).filter(func(r: Dictionary) -> bool:
		var joined: bool = ActionTokens.parse_sets(String(r.get("Sets", ""))).any(func(s: String) -> bool:
			return sets.has(s))
		return joined or keys.has(ActionTokens.norm(String(r.get("Action", ""))))))
	return out

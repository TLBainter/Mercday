class_name MonsterRowWriter

#Writes one monster row into Monsters.tsv: a row saved under the name it was loaded with replaces that row while any
#other name appends a new one.

const KEY_COLUMN: String = "Name"


#"" when written, else the reason. editing_key is the Name cell the form was loaded from, "" for a new monster.
static func save(path: String, cells: Dictionary, editing_key: String) -> String:
	return TsvRowWriter.save_keyed(path, KEY_COLUMN, cells, editing_key)


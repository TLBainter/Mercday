class_name ActionRowWriter

#Writes one action builder row into Actions.tsv: a row saved under the name it was loaded with replaces that row while
#any other name appends a new one. Names compare as ActionSheet keys rows, so "Fire Bolt" and "fire_bolt" are one name.

const KEY_COLUMN: String = "Action"


#"" when written, else the reason. editing_key is the Action cell the form was loaded from, "" for a new action.
static func save(path: String, cells: Dictionary, editing_key: String) -> String:
	return TsvRowWriter.save_keyed(path, KEY_COLUMN, cells, editing_key, func(text: String) -> String:
		return ActionTokens.norm(text))

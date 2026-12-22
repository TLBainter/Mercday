class_name TsvReader


#Sheets are plain TSV: a double quote is an ordinary character and a cell never holds a tab.
static func load_tsv(path: String) -> Array[PackedStringArray]:
	var rows: Array[PackedStringArray] = []
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		push_error("TsvReader: cannot open %s" % path)
		return rows
	var source: String = path.get_file()
	AsciiNormalizer.reset_count()
	var row_index: int = 0
	while not file.eof_reached():
		var row: PackedStringArray = file.get_line().split("\t")
		for c: int in range(row.size()):
			row[c] = AsciiNormalizer.normalize(row[c], source, row_index)
		rows.append(row)
		row_index += 1
	file.close()
	AsciiNormalizer.report_file(source)
	return rows


#Reads a TSV into one dictionary per data row, keyed by the header cell text.
static func load_header_rows(path: String) -> Array[Dictionary]:
	return header_rows(load_tsv(path), path.get_file())


#The first row's cells as written; empty when the table is.
static func header(rows: Array[PackedStringArray]) -> Array[String]:
	var out: Array[String] = []
	if rows.is_empty():
		return out
	for c: int in range(rows[0].size()):
		out.append(row_get(rows[0], c))
	return out


#The columns the header lacks, in the order given.
static func missing_columns(cells: Array[String], columns: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for column: String in columns:
		if not cells.has(column):
			out.append(column)
	return out


#Header-keyed rows; a repeated header keeps its first column. Without keep a blank first cell skips the row,
#with keep a row stays when keep returns true for its dictionary.
static func header_rows(rows: Array[PackedStringArray], source: String,
		keep: Callable = Callable()) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if rows.size() < 2:
		return out
	var keys: Array[String] = []
	for cell: String in header(rows):
		var key: String = cell
		if key != "" and keys.has(key):
			push_warning("TsvReader: %s duplicate column %s" % [source, key])
			key = ""
		keys.append(key)
	for i: int in range(1, rows.size()):
		var row: PackedStringArray = rows[i]
		if not keep.is_valid() and row_get(row, 0) == "":
			continue
		var d: Dictionary = {}
		for c: int in range(keys.size()):
			if keys[c] != "":
				d[keys[c]] = row_get(row, c)
		if keep.is_valid() and not keep.call(d):
			continue
		d["_row"] = i + 1
		out.append(d)
	return out


static func split_field(value: String, sep: String = ",") -> Array[String]:
	var result: Array[String] = []
	if value.strip_edges() == "":
		return result
	for part: String in value.split(sep):
		var t: String = part.strip_edges()
		if t != "":
			result.append(t)
	return result


static func row_get(row: PackedStringArray, idx: int) -> String:
	return row[idx].strip_edges() if idx < row.size() else ""


#Typed cell reads: a blank or unparsable cell falls back to the default.
static func cell_int(row: PackedStringArray, idx: int, default_value: int) -> int:
	var raw: String = row_get(row, idx)
	return int(raw) if raw.is_valid_int() else default_value


static func cell_float(row: PackedStringArray, idx: int, default_value: float) -> float:
	var raw: String = row_get(row, idx)
	return float(raw) if raw.is_valid_float() else default_value


static func cell_bool(row: PackedStringArray, idx: int) -> bool:
	return row_get(row, idx).to_upper() == "TRUE"


#Data rows of a sheet: the header is dropped and rows with a blank key cell are skipped.
static func data_rows(path: String, key_col: int) -> Array[PackedStringArray]:
	var out: Array[PackedStringArray] = []
	var rows: Array[PackedStringArray] = load_tsv(path)
	for i: int in range(1, rows.size()):
		if row_get(rows[i], key_col) == "":
			continue
		out.append(rows[i])
	return out


#Splits an "intended/extended" range cell; the extended value falls back to the intended one.
static func parse_range(text: String) -> Array[int]:
	var parts: PackedStringArray = text.split("/")
	var intended: int = int(parts[0]) if parts.size() > 0 else 0
	var extended: int = int(parts[1]) if parts.size() > 1 else intended
	var out: Array[int] = [intended, extended]
	return out

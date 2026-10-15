class_name CheckSheet

#The Checks.tsv cell grammar: the contract builder writes the rows and the stage 5 check consumer reads them.

const NAME := 0
const ATTRIBUTES := 1
const CIRCUMSTANCES := 2
const KNOWLEDGES := 3
const TOOLS := 4
const TRADITIONS := 5
const MULTIPLIER := 6
const TIME := 7
const OPPOSED := 8
const OPPOSED_CHECK := 9
const CONSEQUENCE := 10
const UNSAVORY := 11
const WIDTH := 12
const HEADER: Array[String] = ["Check Name", "Attributes", "Circumstances", "Knowledges", "Tools", "Traditions",
	"Multiplier", "Time", "Opposed", "Opposed Check", "Consequence", "Unsavory"]
const LIST_SEP := ", "
const PERCENT_STOPS: Array[int] = [0, 5, 10, 15]
const TRADITION_MIN := -15
const TRADITION_MAX := 15
const TRADITION_STEP := 5
const SIDE_CAP := 50
const MULTIPLIER_MIN := 0.5
const MULTIPLIER_MAX := 4.0
const MULTIPLIER_STEP := 0.5
const TIME_DEFAULT := 60
const CONSEQUENCE_KINDS: Array[String] = ["retry", "hp", "ep", "mp", "guild", "flaws"]
const CONSEQUENCE_MIN := -9
const CONSEQUENCE_RANGE: Dictionary = {"flaws": Vector2i(1, 9)}
const CONSEQUENCE_SCOPES: Array[String] = ["roller", "all"]
const SCOPED_KINDS: Array[String] = ["hp", "ep", "mp"]
const OPPOSED_YES := "Yes"
const OPPOSED_NO := "No"
const MODE_NO := "no"
const MODE_SAME := "same"
const MODE_DIFFERENT := "different"
const UNSAVORY_MAX := 100
const NAME_MAX := 40


static func format_names(names: Array[String]) -> String:
	return LIST_SEP.join(PackedStringArray(names))


static func parse_names(cell: String) -> Array[String]:
	return TsvReader.split_field(cell)


#"<name> <percent>" per entry; every entry carries its number, 0 included.
static func format_percents(entries: Array[Dictionary]) -> String:
	var parts: PackedStringArray = []
	for entry: Dictionary in entries:
		parts.append("%s %d" % [String(entry.get("name", "")), int(entry.get("percent", 0))])
	return LIST_SEP.join(parts)


static func parse_percents(cell: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: String in TsvReader.split_field(cell):
		out.append(_entry(entry, "percent"))
	return out


#Nonzero entries only, each with its sign: "Mage -5, Warrior +15".
static func format_signed(entries: Array[Dictionary]) -> String:
	var parts: PackedStringArray = []
	for entry: Dictionary in entries:
		var value: int = int(entry.get("value", 0))
		if value != 0:
			parts.append("%s %+d" % [String(entry.get("name", "")), value])
	return LIST_SEP.join(parts)


static func parse_signed(cell: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: String in TsvReader.split_field(cell):
		out.append(_entry(entry, "value"))
	return out


#"1" for a whole number, else one decimal: "1.5".
static func format_multiplier(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(roundi(value))
	return "%.1f" % value


#A blank or invalid cell reads as 1; any other value is clamped into the slider range.
static func parse_multiplier(cell: String) -> float:
	var text: String = cell.strip_edges()
	if not text.is_valid_float():
		return 1.0
	return clampf(float(text), MULTIPLIER_MIN, MULTIPLIER_MAX)


static func format_time(minutes: int) -> String:
	return str(minutes) if minutes > 0 else ""


static func parse_time(cell: String) -> int:
	var text: String = cell.strip_edges()
	if text.is_valid_int() and int(text) > 0:
		return int(text)
	return 0


static func format_opposed(yes: bool) -> String:
	return OPPOSED_YES if yes else OPPOSED_NO


static func parse_opposed(cell: String) -> bool:
	return cell.strip_edges().to_lower() == OPPOSED_YES.to_lower()


#MODE_NO when not opposed, MODE_SAME for Yes with a blank Opposed Check, else the rival check's name.
static func parse_opposed_mode(opposed: String, opposed_check: String) -> String:
	if not parse_opposed(opposed):
		return MODE_NO
	var rival: String = opposed_check.strip_edges()
	return MODE_SAME if rival == "" else rival


#[Opposed, Opposed Check] for a mode; MODE_DIFFERENT takes rival_name, any other mode string is itself the rival name.
static func format_opposed_cells(mode: String, rival_name: String) -> Array[String]:
	var out: Array[String] = [OPPOSED_YES, ""]
	if mode == MODE_NO:
		out[0] = OPPOSED_NO
	elif mode != MODE_SAME:
		out[1] = rival_name.strip_edges()
		if out[1] == "" and mode != MODE_DIFFERENT:
			out[1] = mode.strip_edges()
	return out


#Blank reads 0; old TRUE/YES cells read 100 as in Contracts.tsv; a number is clamped to 0..UNSAVORY_MAX.
static func parse_unsavory(cell: String) -> int:
	return clampi(ContractResourceBuilder.unsavory_percent(cell), 0, UNSAVORY_MAX)


static func format_unsavory(value: int) -> String:
	var v: int = clampi(value, 0, UNSAVORY_MAX)
	return "" if v == 0 else str(v)


#Nonzero kinds in CONSEQUENCE_KINDS order: "hp -2 all, guild -1"; a kind whose scope is "all" writes it after the int.
static func format_consequence(values: Dictionary, scopes: Dictionary = {}) -> String:
	var parts: PackedStringArray = []
	for kind: String in CONSEQUENCE_KINDS:
		var n: int = int(values.get(kind, 0))
		if n == 0:
			continue
		if String(scopes.get(kind, "")) == "all" and kind in SCOPED_KINDS:
			parts.append("%s %d all" % [kind, n])
		else:
			parts.append("%s %d" % [kind, n])
	return LIST_SEP.join(parts)


#Allowed nonzero values of one kind: flaws counts up 1..9, every other kind counts down CONSEQUENCE_MIN..-1.
static func consequence_bounds(kind: String) -> Vector2i:
	return CONSEQUENCE_RANGE.get(kind, Vector2i(CONSEQUENCE_MIN, -1))


#Every kind at 0 (unset), then "<kind> <n>[ <scope>]" tokens with n clamped into the kind's bounds or 0; a bare kind
#reads as -1, or 1 for flaws, as the validator reads it; unknown kinds and misplaced scopes are ignored.
static func parse_consequence(cell: String) -> Dictionary:
	var out: Dictionary = {}
	for kind: String in CONSEQUENCE_KINDS:
		out[kind] = 0
	for token: String in TsvReader.split_field(cell):
		var parts: PackedStringArray = _consequence_parts(token)
		if parts.is_empty() or not out.has(parts[0]):
			continue
		var bounds: Vector2i = consequence_bounds(parts[0])
		if parts.size() == 1:
			out[parts[0]] = bounds.y if bounds.y < 0 else bounds.x
		elif parts[1].is_valid_int():
			out[parts[0]] = clampi(int(parts[1]), mini(bounds.x, 0), maxi(bounds.y, 0))
	return out


#{kind: "all"} for each token that carries the "all" scope; roller is the default and is not stored.
static func parse_consequence_scopes(cell: String) -> Dictionary:
	var out: Dictionary = {}
	for token: String in TsvReader.split_field(cell):
		var parts: PackedStringArray = _consequence_parts(token)
		if parts.size() == 3 and parts[2] == "all":
			out[parts[0]] = "all"
	return out


#"<kind>", "<kind> <n>" or "<kind> <n> <scope>": n inside the kind's bounds, a scope only on SCOPED_KINDS.
static func consequence_token_ok(token: String) -> bool:
	var parts: PackedStringArray = _consequence_parts(token)
	if parts.is_empty() or not CONSEQUENCE_KINDS.has(parts[0]):
		return false
	if parts.size() == 1:
		return true
	var bounds: Vector2i = consequence_bounds(parts[0])
	return parts[1].is_valid_int() and int(parts[1]) >= bounds.x and int(parts[1]) <= bounds.y


#The words of one token, or empty when it has too many words or a scope word on a kind that takes none.
static func _consequence_parts(token: String) -> PackedStringArray:
	var parts: PackedStringArray = token.split(" ", false)
	if parts.is_empty() or parts.size() > 3:
		return PackedStringArray()
	if parts.size() == 3 and (not (parts[0] in SCOPED_KINDS) or not (parts[2] in CONSEQUENCE_SCOPES)):
		return PackedStringArray()
	return parts


static func blank_row() -> Array[String]:
	var out: Array[String] = []
	for _i: int in range(WIDTH):
		out.append("")
	return out


#One "<Header>: <cell>" line per nonblank column after the name; the two opposed cells fold into one line when opposed.
static func summary(cells: Array[String]) -> String:
	var lines: PackedStringArray = []
	for c: int in range(1, mini(cells.size(), WIDTH)):
		var cell: String = cells[c].strip_edges()
		if c == OPPOSED:
			var rival: String = cells[OPPOSED_CHECK] if cells.size() > OPPOSED_CHECK else ""
			var mode: String = parse_opposed_mode(cell, rival)
			if mode != MODE_NO:
				lines.append("%s: %s" % [HEADER[c], "same check" if mode == MODE_SAME else mode])
		elif c == UNSAVORY and cell != "":
			lines.append("%s: %d%%" % [HEADER[c], parse_unsavory(cell)])
		elif c != OPPOSED_CHECK and cell != "":
			lines.append("%s: %s" % [HEADER[c], cell])
	return "\n".join(lines)


#A check name is a lookup key, so it keeps to ASCII 32 to 126 without the double quote.
static func is_ascii(text: String) -> bool:
	for i: int in range(text.length()):
		var code: int = text.unicode_at(i)
		if code < 32 or code > 126 or code == 34:
			return false
	return true


#Splits "<name> <int>" at the last space; without a trailing int the whole text is the name and the number is 0.
static func _entry(text: String, number_key: String) -> Dictionary:
	var cut: int = text.rfind(" ")
	if cut > 0 and text.substr(cut + 1).is_valid_int():
		return {"name": text.left(cut).strip_edges(), number_key: int(text.substr(cut + 1))}
	return {"name": text, number_key: 0}

@tool
class_name ActionBuilderEntry extends VBoxContainer

#One entry module of the action builder: an area, a damage packet, an inflict, a push, a zone, a remove or a Decide facet.
#spec() gives the ActionTokens parser shape the ActionTokenWriter cell functions take; error() names the first bad field.

signal remove_requested(entry: ActionBuilderEntry)

const AREA: String = "area"
const DAMAGE: String = "damage"
const INFLICT: String = "inflict"
const PUSH: String = "push"
const ZONE: String = "zone"
const REMOVE: String = "remove"
const FACET: String = "facet"
const KINDS: Array[String] = [AREA, DAMAGE, INFLICT, PUSH, ZONE, REMOVE, FACET]
const TITLES: Dictionary = {AREA: "Area", DAMAGE: "Damage", INFLICT: "Inflict", PUSH: "Push", ZONE: "Zone",
	REMOVE: "Remove", FACET: "Facet"}
const DIM_CAPTIONS: Dictionary = {"sphere": "Diameter", "cone": "Length", "rect": "A x B", "square": "Side", "cube": "Side"}
const SIZE_DIFF: String = "size_diff"
const PUSH_DISTANCES: Dictionary = {"paces": "Paces", SIZE_DIFF: "Size difference"}
const ZONE_LIFE_LABELS: Dictionary = {"turn_start": "Start of next turn", "turn_end": "End of next turn",
	"minutes": "Minutes"}
const CAPTION_WIDTH: float = 70.0
const REMOVE_SIZE: Vector2 = Vector2(84.0, 30.0)
const CHECK_SIZE: Vector2 = Vector2(86.0, 20.0)
const SHORT_WIDTH: float = 52.0
const PICK_WIDTH: float = 118.0
const LABEL_WIDTH: float = 52.0
const WEAPON: String = "weapon"

var kind: String = DAMAGE

var _host: BuilderModal = null
var _edits: Dictionary = {}
var _drops: Dictionary = {}
var _checks: Dictionary = {}
var _captions: Dictionary = {}
var _facet_help: Label = null


static func make(host: BuilderModal, entry_kind: String, damage_types: Array[String]) -> ActionBuilderEntry:
	var entry: ActionBuilderEntry = ActionBuilderEntry.new()
	entry.kind = entry_kind
	entry._host = host
	entry.name = TITLES.get(entry_kind, "Entry") + "Entry"
	entry.add_theme_constant_override(&"separation", 4)
	entry._build(damage_types)
	return entry


func edit(field: String) -> LineEdit:
	return _edits.get(field) as LineEdit


func dropdown(field: String) -> ToolOptionDropdown:
	return _drops.get(field) as ToolOptionDropdown


func check(field: String) -> ToolFilterCheckRow:
	return _checks.get(field) as ToolFilterCheckRow


#The caption label built beside a field; it shows and hides with the field.
func caption_label(field: String) -> Label:
	return _captions.get(field) as Label


#The help line of the facet class in the class field; "" for other kinds or an unknown class.
func facet_help_text() -> String:
	return _facet_help.text if _facet_help != null else ""


#Picks a facet class from the dropdown into the class field.
func pick_facet(facet_class: StringName) -> void:
	if facet_class == &"":
		return
	edit("class").text = String(facet_class)
	_show_facet_help()
	_host._on_form_changed()


#Fills the fields from one parser spec without emitting changed.
func load_spec(spec: Dictionary) -> void:
	match kind:
		AREA:
			_select("shape", String(spec.get("shape", "sphere")))
			edit("dims").text = ActionTokenWriter.area_tokens([spec])[0].get_slice(":", 2)
			_select("band", String(spec.get("stat", "")))
			_load_band(spec)
		PUSH:
			var size_diff: bool = bool(spec.get("size_diff", false))
			_select("distance", SIZE_DIFF if size_diff else "paces")
			edit("paces").text = "" if size_diff else str(int(spec.get("paces", 0)))
			_select("on", String(spec.get("on", "hit")))
		ZONE:
			_select("zone_kind", String(spec.get("kind", "")))
			edit("diameter").text = str(int(spec.get("diameter", 0)))
			_select("life", String(spec.get("life", "")))
			edit("minutes").text = str(int(spec.get("minutes", 0))) if String(spec.get("life", "")) == "minutes" else ""
			_load_band(spec)
		DAMAGE:
			edit("expr").text = String(spec.get("expr", ""))
			_select("type", String(spec.get("type", WEAPON)))
		INFLICT:
			edit("state").text = String(spec.get("state", ""))
			_set_check("default", bool(spec.get("default", false)))
			edit("sev").text = ActionTokenWriter.expr_text(spec.get("sev", []))
			edit("flaws").text = ActionTokenWriter.expr_text(spec.get("flaws", []))
			_select("on", String(spec.get("on", "hit")))
			var duration: String = String(spec.get("duration", ""))
			edit("for").text = duration.get_slice(" ", 0) if duration != "" else ""
			_select("unit", duration.get_slice(" ", 1).to_lower() if duration != "" else "")
			edit("until").text = String(spec.get("until", ""))
			_load_check_pair("resist", spec.get("resist", {}))
			_select("retry", String(spec.get("retry", "")))
			_load_check_pair("retry_check", spec.get("retry_check", {}))
		REMOVE:
			edit("state").text = String(spec.get("state", ""))
			_select("on", String(spec.get("on", "target")))
			_load_check_pair("check", spec.get("check", {}))
		FACET:
			edit("class").text = String(spec.get("class", ""))
			_show_facet_help()
			_set_check("req", bool(spec.get("required", false)))
			_set_check("inv", bool(spec.get("invert", false)))
			var weight: float = float(spec.get("weight", 1.0))
			edit("weight").text = "" if is_equal_approx(weight, 1.0) else FacetFactory.format_float(weight)
			var parts: Array[String] = []
			var exports: Dictionary = spec.get("exports", {})
			for key: String in exports:
				parts.append("%s=%s" % [key, String(exports[key])])
			edit("exports").text = ":".join(parts)
	_refresh()


#The first field that cannot be written, or "".
func error() -> String:
	var head: String = "%s %d: " % [TITLES[kind], number()]
	match kind:
		AREA:
			var reason: String = _dims_error()
			if reason == "":
				reason = _band_error(dropdown("band").selected != &"")
			if reason != "":
				return head + reason
		PUSH:
			if dropdown("distance").selected != StringName(SIZE_DIFF) and not _positive(edit("paces").text):
				return head + "Paces must be a whole number above 0"
		ZONE:
			if not _positive(edit("diameter").text):
				return head + "Diameter must be a whole number above 0"
			if dropdown("life").selected == &"minutes" and not _positive(edit("minutes").text):
				return head + "Minutes must be a whole number above 0"
			var lo: String = edit("lo").text.strip_edges()
			var reason: String = _band_error(lo != "" or edit("hi").text.strip_edges() != "")
			if reason != "":
				return head + reason
		DAMAGE:
			var damage: Dictionary = ActionTokens.parse_expr(edit("expr").text)
			if damage["error"] != "":
				return "Damage formula: %s" % damage["error"]
		INFLICT:
			if edit("state").text.strip_edges() == "":
				return "Inflict needs a state"
			for field: String in ["sev", "flaws"]:
				var text: String = edit(field).text.strip_edges()
				var reason: String = String(ActionTokens.parse_expr(text)["error"]) if text != "" else ""
				if reason != "":
					return "Inflict %s: %s" % [field, reason]
			var span: String = edit("for").text.strip_edges()
			if (span != "") != (dropdown("unit").selected != &""):
				return "Inflict for needs a number and a unit"
			if span != "" and (not span.is_valid_int() or span.to_int() < 1):
				return "Inflict for '%s' is not a whole number of 1 or more" % span
			for field: String in ["resist", "retry_check"]:
				var reason: String = _check_pair_error(field)
				if reason != "":
					return "Inflict %s" % reason
		REMOVE:
			if edit("state").text.strip_edges() == "":
				return "Remove needs a state"
			var reason: String = _check_pair_error("check")
			if reason != "":
				return "Remove %s" % reason
		FACET:
			if edit("class").text.strip_edges() == "":
				return "Facet needs a class"
			var weight: String = edit("weight").text.strip_edges()
			if weight != "" and not weight.is_valid_float():
				return "Facet weight '%s' is not a number" % weight
			for part: String in _export_parts():
				if part.find("=") <= 0:
					return "Facet export '%s' is not key=value" % part
				if ActionTokens.norm(part.get_slice("=", 0)) == "w":
					return "Facet export key 'w' is reserved for the weight"
	return ""


#The parser-shaped spec of the fields; call error() first, as unreadable numbers read as 0.
func spec() -> Dictionary:
	match kind:
		AREA:
			var shape: String = String(dropdown("shape").selected)
			var dims: String = edit("dims").text.strip_edges()
			var out: Dictionary = {"shape": shape}
			match shape:
				"sphere":
					out["diameter"] = dims.to_float()
				"cone":
					out["length"] = dims.to_int()
				"rect":
					out["a"] = dims.get_slice("x", 0).to_int()
					out["b"] = dims.get_slice("x", 1).to_int()
				_:
					out["side"] = dims.to_int()
			out.merge(_band(String(dropdown("band").selected)))
			return out
		PUSH:
			var size_diff: bool = dropdown("distance").selected == StringName(SIZE_DIFF)
			return {"paces": 0 if size_diff else edit("paces").text.strip_edges().to_int(), "size_diff": size_diff,
				"on": String(dropdown("on").selected)}
		ZONE:
			var life: String = String(dropdown("life").selected)
			var out: Dictionary = {"kind": String(dropdown("zone_kind").selected),
				"diameter": edit("diameter").text.strip_edges().to_int(), "life": life,
				"minutes": edit("minutes").text.strip_edges().to_int() if life == "minutes" else 0}
			out.merge(_band("level" if edit("lo").text.strip_edges() != "" else ""))
			return out
		DAMAGE:
			return {"expr": edit("expr").text.strip_edges(), "type": String(dropdown("type").selected)}
		INFLICT:
			var span: String = edit("for").text.strip_edges()
			var unit: String = String(dropdown("unit").selected)
			return {"state": edit("state").text.strip_edges(), "default": check("default").button_pressed,
				"resist": _check_pair("resist"), "retry": String(dropdown("retry").selected),
				"retry_check": _check_pair("retry_check"),
				"duration": "%d %s" % [span.to_int(), unit.capitalize()] if span != "" and unit != "" else "",
				"until": edit("until").text.strip_edges(), "sev": _terms("sev"), "on": String(dropdown("on").selected),
				"flaws": _terms("flaws")}
		REMOVE:
			return {"state": edit("state").text.strip_edges(), "on": String(dropdown("on").selected),
				"check": _check_pair("check")}
		FACET:
			var weight: String = edit("weight").text.strip_edges()
			var exports: Dictionary = {}
			for part: String in _export_parts():
				exports[ActionTokens.norm(part.get_slice("=", 0))] = part.substr(part.find("=") + 1).strip_edges()
			return {"class": edit("class").text.strip_edges(), "required": check("req").button_pressed,
				"invert": check("inv").button_pressed, "weight": weight.to_float() if weight != "" else 1.0,
				"exports": exports}
	return {}


func _build(damage_types: Array[String]) -> void:
	var head: HBoxContainer = _line()
	var title: Label = BuilderModal._label(String(TITLES[kind]), &"CaptionLabel")
	title.custom_minimum_size = Vector2(LABEL_WIDTH + 18.0, BuilderModal.ROW_HEIGHT)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(title)
	match kind:
		AREA:
			_add_drop(head, "shape", ActionTokens.AREA_SHAPES, 100.0, false)
			_add_captioned_edit(head, "dims", "Diameter", "n", SHORT_WIDTH)
			var band: HBoxContainer = _line()
			_add_drop(_captioned(band, "Band"), "band", ActionTokens.BAND_STATS, 90.0, true)
			_add_captioned_edit(band, "lo", "From", "n", SHORT_WIDTH)
			_add_captioned_edit(band, "hi", "To", "open", SHORT_WIDTH)
		PUSH:
			_add_options(_captioned(head, "Distance", CAPTION_WIDTH), "distance", PUSH_DISTANCES, 150.0)
			_add_captioned_edit(head, "paces", "Paces", "n", SHORT_WIDTH)
			_add_drop(_captioned(_line(), "On", CAPTION_WIDTH + 18.0), "on", ActionTokens.PUSH_ON, 90.0, false)
		ZONE:
			_add_drop(_captioned(head, "Kind"), "zone_kind", ActionTokens.ZONE_KINDS, 100.0, false)
			_add_captioned_edit(head, "diameter", "Diameter", "n", SHORT_WIDTH)
			var life: HBoxContainer = _line()
			_add_options(_captioned(life, "Life", CAPTION_WIDTH + 18.0), "life", ZONE_LIFE_LABELS, 210.0)
			_add_captioned_edit(life, "minutes", "Minutes", "n", SHORT_WIDTH)
			var levels: HBoxContainer = _line()
			_add_captioned_edit(levels, "lo", "Level from", "n", SHORT_WIDTH)
			_add_captioned_edit(levels, "hi", "To", "open", SHORT_WIDTH)
		DAMAGE:
			_add_edit(head, "expr", "Formula, e.g. 2d6+VGR", 0)
			var types: Array[String] = [WEAPON, ConstDamageTypes.ELEMENTAL.to_lower(), ConstDamageTypes.ESOTERIC.to_lower()]
			types.append_array(damage_types)
			_add_drop(head, "type", types, PICK_WIDTH, false)
		INFLICT:
			_add_edit(head, "state", "State", 0)
			_add_check(head, "default", "Default")
			var sev: HBoxContainer = _line()
			_add_edit(_captioned(sev, "Sev"), "sev", "e.g. LVL/2", 0)
			_add_edit(_captioned(sev, "Flaws"), "flaws", "optional", 0)
			_add_drop(_captioned(sev, "On"), "on", ActionTokens.INFLICT_ON, 90.0, false)
			var span: HBoxContainer = _line()
			_add_edit(_captioned(span, "For"), "for", "n", SHORT_WIDTH)
			_add_drop(span, "unit", ActionTokens.DURATION_UNITS, 100.0, true)
			_add_edit(_captioned(span, "Until"), "until", "removal verb", 0)
			var resist: HBoxContainer = _line()
			_add_check_pair(_captioned(resist, "Resist"), "resist")
			_add_drop(_captioned(resist, "Retry"), "retry", ActionTokens.RETRY_WHEN, 110.0, true)
			var retry: HBoxContainer = _line()
			_add_check_pair(_captioned(retry, "Retry check", 96.0), "retry_check")
		REMOVE:
			_add_edit(head, "state", "State", 0)
			var targets: Array[String] = ["target", "self"]
			_add_drop(_captioned(head, "On"), "on", targets, 90.0, false)
			var checked: HBoxContainer = _line()
			_add_check_pair(_captioned(checked, "Check"), "check")
		FACET:
			_add_edit(head, "class", "Facet class, e.g. ActionRange", 0)
			edit("class").text_changed.connect(_on_class_typed)
			var picked: HBoxContainer = _line()
			_add_drop(_captioned(picked, "Pick"), "class_pick", ActionBuilderData.facet_classes(), PICK_WIDTH * 2.0, true)
			dropdown("class_pick").option_selected.connect(pick_facet)
			_facet_help = BuilderModal._label("", &"DescriptionLabel")
			_facet_help.name = "FacetHelp"
			_facet_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			add_child(_facet_help)
			var weighted: HBoxContainer = _line()
			_add_edit(_captioned(weighted, "Weight"), "weight", "1.0", SHORT_WIDTH + 12.0)
			_add_check(weighted, "req", "Required")
			_add_check(weighted, "inv", "Invert")
			_add_edit(_captioned(_line(), "Exports"), "exports", "key=value:key=value", 0)
	var remove: ToolBevelButton = ToolBevelButton.make_tool("Remove", &"danger", REMOVE_SIZE)
	remove.name = "RemoveButton"
	remove.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	remove.pressed.connect(func() -> void: remove_requested.emit(self))
	head.add_child(remove)
	_refresh()


#The 1-based place of this entry among the host's entries of its kind.
func number() -> int:
	var host: ActionBuilder = _host as ActionBuilder
	return host.entries(kind).find(self) + 1 if host != null else 1


#Captions and fields that follow a dropdown: the dims caption names the shape's size, Paces hides for size
#difference and Minutes shows for a minutes zone.
func _refresh() -> void:
	match kind:
		AREA:
			caption_label("dims").text = String(DIM_CAPTIONS.get(String(dropdown("shape").selected), "Size"))
		PUSH:
			var paces: bool = dropdown("distance").selected != StringName(SIZE_DIFF)
			edit("paces").visible = paces
			caption_label("paces").visible = paces
		ZONE:
			var minutes: bool = dropdown("life").selected == &"minutes"
			edit("minutes").visible = minutes
			caption_label("minutes").visible = minutes


func _dims_error() -> String:
	var dims: String = edit("dims").text.strip_edges()
	match String(dropdown("shape").selected):
		"sphere":
			if not dims.is_valid_float() or dims.to_float() <= 0.0:
				return "Diameter must be a number above 0"
		"cone":
			if not _positive(dims):
				return "Length must be a whole number above 0"
		"rect":
			var sides: PackedStringArray = dims.split("x")
			if sides.size() != 2 or not _positive(sides[0]) or not _positive(sides[1]):
				return "A x B must look like 1x2"
		_:
			if not _positive(dims):
				return "Side must be a whole number above 0"
	return ""


#The From and To edits: a band needs a whole From and a To that is blank or not below From; no band takes neither.
func _band_error(banded: bool) -> String:
	var lo: String = edit("lo").text.strip_edges()
	var hi: String = edit("hi").text.strip_edges()
	if not banded:
		return "From and To need a Band" if lo != "" or hi != "" else ""
	if not lo.is_valid_int() or lo.to_int() < 0:
		return "From must be a whole number"
	if hi != "" and (not hi.is_valid_int() or hi.to_int() < lo.to_int()):
		return "To is below From"
	return ""


func _band(stat: String) -> Dictionary:
	var hi: String = edit("hi").text.strip_edges()
	if stat == "":
		return {"stat": "", "lo": 0, "hi": -1}
	return {"stat": stat, "lo": edit("lo").text.strip_edges().to_int(), "hi": hi.to_int() if hi != "" else -1}


func _load_band(spec: Dictionary) -> void:
	var banded: bool = String(spec.get("stat", "")) != ""
	edit("lo").text = str(int(spec.get("lo", 0))) if banded else ""
	edit("hi").text = str(int(spec["hi"])) if banded and int(spec.get("hi", -1)) >= 0 else ""


static func _positive(text: String) -> bool:
	return text.strip_edges().is_valid_int() and text.strip_edges().to_int() > 0


#The class field's help line; the dropdown follows a class it lists and shows blank otherwise.
func _show_facet_help() -> void:
	var typed: String = edit("class").text.strip_edges()
	var help: String = ActionBuilderData.facet_help(typed)
	_facet_help.text = help if help != "" or typed == "" else "No facet class is named %s." % typed
	var found: Dictionary = FacetFactory.lookup(typed)
	var short: StringName = StringName(FacetFactory.short_name(String(found["class"]))) if not found.is_empty() else &""
	var drop: ToolOptionDropdown = dropdown("class_pick")
	for option: Dictionary in drop.options:
		if option["key"] == short:
			drop.select(short, false)
			return
	drop.select(&"", false)


func _on_class_typed(_text: String) -> void:
	_show_facet_help()


func _line() -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override(&"separation", BuilderModal.ITEM_GAP)
	add_child(line)
	return line


#Adds a caption label to line and returns line, so the field after it sits beside the caption.
func _captioned(line: HBoxContainer, caption: String, width: float = LABEL_WIDTH) -> HBoxContainer:
	var label: Label = BuilderModal._label(caption, &"CaptionLabel")
	label.custom_minimum_size = Vector2(width, BuilderModal.ROW_HEIGHT)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(label)
	return line


func _add_edit(line: HBoxContainer, field: String, hint: String, width: float) -> void:
	var made: LineEdit = _host._line_edit(field.capitalize().replace(" ", "") + "Edit", hint, 0)
	if width > 0.0:
		made.custom_minimum_size.x = width
		made.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	line.add_child(made)
	_edits[field] = made


#A blank option first when blank_first; the option keys are the values the spec carries.
func _add_drop(line: HBoxContainer, field: String, values: Array[String], width: float, blank_first: bool) -> void:
	var labels: Dictionary = {}
	if blank_first:
		labels[""] = "(none)"
	for value: String in values:
		labels[value] = value.replace("_", " ")
	_add_options(line, field, labels, width)


#A dropdown over value to label pairs in their order; picking one refreshes the entry and the form.
func _add_options(line: HBoxContainer, field: String, labels: Dictionary, width: float) -> void:
	var made: ToolOptionDropdown = _host._dropdown(line, width)
	var options: Array[Dictionary] = []
	for value: String in labels:
		options.append({"key": StringName(value), "label": String(labels[value])})
	made.set_options(options)
	made.select(options[0]["key"], false)
	made.option_selected.connect(_refresh.unbind(1))
	made.option_selected.connect(_host._on_form_changed.unbind(1))
	_drops[field] = made


#A caption and an edit that show and hide together.
func _add_captioned_edit(line: HBoxContainer, field: String, caption_text: String, hint: String, width: float) -> void:
	_captioned(line, caption_text)
	_captions[field] = line.get_child(line.get_child_count() - 1)
	_add_edit(line, field, hint, width)


func _add_check(line: HBoxContainer, field: String, caption: String) -> void:
	var made: ToolFilterCheckRow = ToolFilterCheckRow.make_row(caption, false)
	made.custom_minimum_size = CHECK_SIZE
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	made.toggled.connect(_host._on_form_changed.unbind(1))
	line.add_child(made)
	_checks[field] = made


#A stat dropdown and a number edit read together as {stat, n}.
func _add_check_pair(line: HBoxContainer, field: String) -> void:
	_add_drop(line, field, ActionTokens.STAT_KEYS, PICK_WIDTH, true)
	_add_edit(line, field + "_n", "n", SHORT_WIDTH)


func _check_pair(field: String) -> Dictionary:
	var stat: String = String(dropdown(field).selected)
	if stat == "":
		return {}
	return {"stat": stat, "n": edit(field + "_n").text.strip_edges().to_int()}


func _check_pair_error(field: String) -> String:
	var stat: String = String(dropdown(field).selected)
	var n: String = edit(field + "_n").text.strip_edges()
	if stat == "" and n == "":
		return ""
	if stat == "" or not n.is_valid_int() or n.to_int() < 1:
		return "%s needs a stat and a number of 1 or more" % field.replace("_", " ")
	return ""


func _load_check_pair(field: String, pair: Dictionary) -> void:
	_select(field, String(pair.get("stat", "")))
	edit(field + "_n").text = str(int(pair["n"])) if pair.has("n") else ""


func _terms(field: String) -> Array:
	var text: String = edit(field).text.strip_edges()
	return [] if text == "" else ActionTokens.parse_expr(text)["terms"]


func _export_parts() -> Array[String]:
	var out: Array[String] = []
	for part: String in edit("exports").text.split(":"):
		if part.strip_edges() != "":
			out.append(part.strip_edges())
	return out


#Matches the option keys case-insensitively; a value no option names joins the list, so a loaded row keeps it.
func _select(field: String, value: String) -> void:
	var drop: ToolOptionDropdown = dropdown(field)
	for option: Dictionary in drop.options:
		if String(option["key"]).to_lower() == value.to_lower():
			drop.select(option["key"], false)
			return
	var options: Array[Dictionary] = drop.options.duplicate()
	options.append({"key": StringName(value), "label": value})
	drop.set_options(options)
	drop.select(StringName(value), false)


func _set_check(field: String, on_now: bool) -> void:
	check(field).set_pressed_no_signal(on_now)
	check(field).on = on_now

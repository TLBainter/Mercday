@tool
class_name TimelineCompletionPanel extends VBoxContainer

#The Completion page's timeline Style: the TimelineEditor, the Checks.tsv and Events.tsv Mishap rows its steps build,
#and the MishapBuilder. CompletionPage keeps the CheckBuilder, which check steps share with the check Style.

#A built mishap or check row reached a step; the page refreshes the sources and the status.
signal row_built

var _editor: TimelineEditor = null
var _mishap_builder: MishapBuilder = null
#Checks.tsv rows (CheckSheet.WIDTH cells) the timeline's check steps build, one per distinct name.
var _checks: Array = []
#Events.tsv Mishap rows (EventSheet.WIDTH cells) the timeline's mishap steps build, one per distinct name.
var _mishaps: Array = []
var _mishap_names: Array[String] = []
var _roles: Array[String] = []
var _build_index: int = -1
var _build_old: String = ""


func _init() -> void:
	name = "TimelinePanel"
	add_theme_constant_override(&"separation", BuilderPage.ROW_GAP)
	visible = false
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_editor = TimelineEditor.new()
	add_child(_editor)
	#The page adds the builder to its body; loaded, not preloaded, as CompletionPage loads the CheckBuilder.
	_mishap_builder = (load(MishapBuilder.SCENE_PATH) as PackedScene).instantiate() as MishapBuilder
	_mishap_builder.mishap_built.connect(_on_mishap_built)
	_mishap_builder.cancelled.connect(_on_mishap_cancelled)


#Nothing emits; the page sets the sources and then calls editor().load.
func load_rows(check_rows: Array, mishap_rows: Array, draft_roles: Array[String]) -> void:
	_checks = check_rows.duplicate(true)
	_mishaps = mishap_rows.duplicate(true)
	_mishap_names = ContractBuilderData.mishap_names()
	_roles = _offered_roles(draft_roles)


func clear_rows() -> void:
	_checks.clear()
	_mishaps.clear()


#The sheet names a check step may pick and every name a sheet edit touches come from the page.
func set_sources(event_options: Array[Dictionary], sheet: Array[String], touched: Array[String]) -> void:
	_editor.set_edited_names(touched)
	_editor.set_pending_mishap_names(mishap_names())
	_editor.set_sources(event_options, sheet, check_names(), _roles, _mishap_names)


func editor() -> TimelineEditor:
	return _editor


func mishap_builder() -> MishapBuilder:
	return _mishap_builder


func checks() -> Array:
	return _checks.duplicate(true)


func mishaps() -> Array:
	return _mishaps.duplicate(true)


#A blank cell is incomplete; unknown event and check names pass; a role off the offered list does not.
func is_complete(cell: String) -> bool:
	if cell == "" or TimelineGrammar.error(cell) != "":
		return false
	for step: TimelineGrammar.Step in TimelineGrammar.parse(cell):
		if step.role != "" and not _roles.has(step.role):
			return false
	return true


#Leader and Support, then the draft roles ContractDataValidator.ROLES knows, in draft order.
static func _offered_roles(draft_roles: Array[String]) -> Array[String]:
	var out: Array[String] = []
	out.assign(OverviewPage.FIXED_ROLES)
	for role: String in draft_roles:
		if ContractDataValidator.ROLES.has(role) and not out.has(role):
			out.append(role)
	return out


func check_names() -> Array[String]:
	return _row_names(_checks)


func mishap_names() -> Array[String]:
	return _row_names(_mishaps)


#Checks.tsv and Events.tsv rows both carry the name in cell 0.
func _row_names(rows: Array) -> Array[String]:
	var out: Array[String] = []
	for row: Variant in rows:
		var cells: Array = row
		var row_name: String = String(cells[0]).strip_edges()
		if row_name != "" and not out.has(row_name):
			out.append(row_name)
	return out


#Rows no step of kind names are dropped, except while an unreadable cell is kept; cell is "" under another Style.
func kept_rows(kind: String, cell: String) -> Array:
	var rows: Array = _checks if kind == "check" else _mishaps
	if cell != "" and TimelineGrammar.syntax_error(cell) != "":
		return rows.duplicate(true)
	var named: Array[String] = []
	for step: TimelineGrammar.Step in TimelineGrammar.parse(cell):
		if step.kind == kind and step.name != "":
			named.append(step.name)
	var out: Array = []
	for row: Variant in rows:
		var cells: Array = row
		if named.has(String(cells[0]).strip_edges()):
			out.append(cells.duplicate())
	return out


#The step the open builder builds for, and the pending row name it replaces ("" for a new row).
func begin_build(index: int, old_name: String) -> void:
	_build_index = index
	_build_old = old_name


#The pending check row named by begin_build is returned; every other pending check name joins taken.
func own_check_row(taken: Array[String]) -> Array[String]:
	return _own_row_and_taken(_checks, taken)


#A mishap step's Build new or Edit new: taken names are every Events.tsv row and every other pending mishap.
func open_mishap_builder(index: int, step_name: String) -> void:
	begin_build(index, step_name if mishap_names().has(step_name) else "")
	var taken: Array[String] = ContractBuilderData.event_names_all()
	var row: Array[String] = _own_row_and_taken(_mishaps, taken)
	_mishap_builder.set_taken_names(taken)
	CompletionPage._feed_sources(_mishap_builder)
	if row.size() == EventSheet.WIDTH:
		_mishap_builder.load_cells(row)
	else:
		_mishap_builder.reset()
	_mishap_builder.present()


#The pending row named _build_old is returned; every other pending name joins taken.
func _own_row_and_taken(rows: Array, taken: Array[String]) -> Array[String]:
	var own: Array[String] = []
	for pending_row: Variant in rows:
		var cells: Array = pending_row
		var row_name: String = String(cells[0]).strip_edges()
		if _build_old != "" and row_name == _build_old and own.is_empty():
			own.assign(cells)
		else:
			taken.append(row_name)
	return own


#A sheet edit renames the step it was built for; false when the name did not change.
func rename_built(new_name: String) -> bool:
	if new_name == _build_old:
		return false
	_editor.apply_built(_build_index, new_name, _build_old)
	return true


func add_check(cells: Array[String]) -> void:
	_upsert_row(_checks, cells)


func _on_mishap_built(cells: Array[String]) -> void:
	if cells.size() != EventSheet.WIDTH:
		return
	_upsert_row(_mishaps, cells)


#The built row replaces the pending row named _build_old, or appends, then renames the step.
func _upsert_row(rows: Array, cells: Array[String]) -> void:
	var replaced: bool = false
	for i: int in range(rows.size()):
		if _build_old != "" and String((rows[i] as Array)[0]).strip_edges() == _build_old:
			rows[i] = cells.duplicate()
			replaced = true
			break
	if not replaced:
		rows.append(cells.duplicate())
	_editor.apply_built(_build_index, cells[0].strip_edges(), _build_old)
	row_built.emit()


func _on_mishap_cancelled() -> void:
	_build_index = -1
	_build_old = ""

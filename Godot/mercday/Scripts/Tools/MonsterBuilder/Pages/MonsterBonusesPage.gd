@tool
class_name MonsterBonusesPage extends BuilderPage

#Flat stat bonuses written stat:<key>:<amount>, one per stat, the circumstances the kind holds and the knowledge that
#counters the monster's types.

const LIST_WIDTH: float = 480.0
const TOKEN: String = "%s:%s:%s"

var bonus_list: MonsterCheckPick = null
var circumstance_list: MonsterPickList = null
var knowledge_label: Label = null

var _loading: bool = false
var _types: Array[String] = []


func _init() -> void:
	page_title = "Bonuses"
	summary = "Flat bonuses added to a stat after levelling. A merc whose knowledge matches a monster type gains " \
		+ "%d percentage points on rolls against it. A circumstance adds %d to the kind's checks on its stat." \
		% [int(MonsterKnowledge.ROLL_BONUS), int(CheckSystem.CIRCUMSTANCE_BONUS)]


func _build() -> void:
	bonus_list = MonsterCheckPick.make("Stat bonuses", LIST_WIDTH, true)
	bonus_list.set_groups(MonsterBuilderData.stat_groups())
	bonus_list.edited.connect(_on_edited)
	body.add_child(bonus_list)
	circumstance_list = MonsterPickList.make("Circumstances", "No circumstances.", LIST_WIDTH)
	circumstance_list.custom_minimum_size.x = LIST_WIDTH
	circumstance_list.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var circumstance_opts: Array[Dictionary] = []
	for display_name: String in MonsterBuilderData.circumstance_names():
		circumstance_opts.append({"key": StringName(display_name), "label": display_name})
	circumstance_list.set_options(circumstance_opts)
	circumstance_list.edited.connect(_on_circumstances_edited)
	body.add_child(circumstance_list)
	var knowledge_row: HBoxContainer = _row(body, "Countered by")
	knowledge_label = _label("", &"DescriptionLabel")
	knowledge_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	knowledge_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	knowledge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	knowledge_row.add_child(knowledge_label)
	_refresh_knowledge()


func is_complete() -> bool:
	return true


func load_draft(builder_draft: BuilderDraft) -> void:
	var draft: MonsterDraft = builder_draft as MonsterDraft
	_loading = true
	bonus_list.set_entries(_amounts(draft.bonuses))
	circumstance_list.set_entries(draft.circumstances)
	_types = draft.types.duplicate()
	_loading = false
	_refresh_knowledge()


func store_draft(builder_draft: BuilderDraft) -> void:
	(builder_draft as MonsterDraft).bonuses = _tokens(bonus_list.entries())
	(builder_draft as MonsterDraft).circumstances = circumstance_list.entries()


#The stat:<key>:<amount> tokens as key:amount entries; a token of another shape stays as it is.
func _amounts(tokens: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for token: String in tokens:
		var parts: PackedStringArray = token.split(":")
		if parts.size() == 3 and parts[0].strip_edges() == MonsterRowParser.BONUS_VERB:
			out.append("%s:%s" % [parts[1].strip_edges(), parts[2].strip_edges()])
		else:
			out.append(token)
	return out


func _tokens(entries: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for entry: String in entries:
		var parts: PackedStringArray = entry.rsplit(":", true, 1)
		var amount: int = int(parts[1]) if parts.size() == 2 else 1
		out.append(TOKEN % [MonsterRowParser.BONUS_VERB, parts[0], ("+%d" % amount) if amount > 0 else str(amount)])
	return out


func _refresh_knowledge() -> void:
	var matched: Array[String] = MonsterKnowledge.for_types(_types)
	knowledge_label.text = "No merc knowledge counters these types." if matched.is_empty() else ", ".join(matched)


func _on_edited() -> void:
	if not _loading:
		notify_changed()


func _on_circumstances_edited() -> void:
	if not _loading:
		notify_changed()

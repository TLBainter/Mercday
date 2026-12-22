@tool
class_name MonsterDefensesPage extends BuilderPage

#Immunities, Susceptibilities and Protections, each a popup of check rows over damage types and states. An entry
#sits in one column only.

const LIST_WIDTH: float = 360.0

var immunity_list: MonsterCheckPick = null
var susceptibility_list: MonsterCheckPick = null
var protection_list: MonsterCheckPick = null

var _loading: bool = false


func _init() -> void:
	page_title = "Defenses"
	summary = "Immune ignores the source, susceptible takes more from it, protected takes less. Entries name a damage " \
		+ "type, a damage category or a state."


func _build() -> void:
	var columns: HBoxContainer = HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", 24)
	body.add_child(columns)
	immunity_list = _list(columns, "Immunities", true)
	susceptibility_list = _list(columns, "Susceptibilities", false)
	protection_list = _list(columns, "Protections", false)


func _list(parent: HBoxContainer, caption: String, immunity: bool) -> MonsterCheckPick:
	var list: MonsterCheckPick = MonsterCheckPick.make(caption, LIST_WIDTH)
	list.set_groups(_groups(immunity))
	list.edited.connect(_on_edited.bind(list))
	parent.add_child(list)
	return list


#The immunity column leaves out the states that can never be immune.
func _groups(immunity: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = MonsterBuilderData.resist_groups()
	if not immunity:
		return out
	for group: Dictionary in out:
		var kept: Array[Dictionary] = []
		for opt: Dictionary in group["options"]:
			if opt["kind"] != "state" or not ConstStates.NEVER_IMMUNE.has(String(opt["name"])):
				kept.append(opt)
		group["options"] = kept
	return out


func is_complete() -> bool:
	return true


func load_draft(builder_draft: BuilderDraft) -> void:
	var draft: MonsterDraft = builder_draft as MonsterDraft
	_loading = true
	immunity_list.set_entries(draft.immunities)
	susceptibility_list.set_entries(draft.susceptibilities)
	protection_list.set_entries(draft.protections)
	_loading = false


func store_draft(builder_draft: BuilderDraft) -> void:
	var draft: MonsterDraft = builder_draft as MonsterDraft
	draft.immunities = immunity_list.entries()
	draft.susceptibilities = susceptibility_list.entries()
	draft.protections = protection_list.entries()


func _on_edited(source: MonsterCheckPick) -> void:
	for other: MonsterCheckPick in [immunity_list, susceptibility_list, protection_list]:
		if other == source:
			continue
		for key: String in source.entries():
			other.remove_entry(key)
	if not _loading:
		notify_changed()

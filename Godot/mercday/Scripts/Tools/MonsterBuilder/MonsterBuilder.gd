@tool
class_name MonsterBuilder extends BuilderShell

#The Monster Builder: seven pages over one MonsterDraft. Confirm writes the row to Monsters.tsv, clears the draft and
#shows page 1.

const SCENE_PATH: String = "res://Scenes/Tools/MonsterBuilder.tscn"
const PAGE_KEYS: Array[StringName] = [&"details", &"stats", &"movement", &"defenses", &"actions", &"bonuses",
	&"review"]
const STATUS_WROTE: String = "Wrote %s"
const STATUS_REPLACED: String = "Replaced %s"

var draft: MonsterDraft = MonsterDraft.new()


func _page_keys() -> Array[StringName]:
	return PAGE_KEYS


func _make_pages() -> Array[BuilderPage]:
	var made: Array[BuilderPage] = [MonsterDetailsPage.new(), MonsterStatsPage.new(), MonsterMovementPage.new(),
		MonsterDefensesPage.new(), MonsterActionsPage.new(), MonsterBonusesPage.new(), MonsterReviewPage.new()]
	(made[4] as MonsterActionsPage).form_row_made.connect(open_row)
	return made


#Loads a written row as the draft and shows page 1.
func open_row(cells: Dictionary) -> void:
	MonsterSheet.reset()
	draft.from_cells(cells)
	for page: BuilderPage in pages:
		page.load_draft(draft)
	show_page(0)


func current_draft() -> BuilderDraft:
	return draft


func _tool_title() -> String:
	return "Monster Builder"


#A source row gone from the sheet makes the draft a new row, as the Review write line reads.
func _commit() -> void:
	if draft.source_name != "" and MonsterBuilderData.row(draft.source_name).is_empty():
		draft.source_name = ""
	var problems: Array[String] = MonsterBuilderData.problems(draft)
	if not problems.is_empty():
		_set_status(problems[0])
		return
	var replacing: bool = MonsterReviewPage.write_line(draft) == MonsterReviewPage.WRITE_REPLACE % draft.source_name
	var written_name: String = draft.monster_name.strip_edges()
	var problem: String = MonsterRowWriter.save(MonsterBuilderData.monsters_path, draft.cells(), draft.source_name)
	if problem != "":
		_set_status(problem)
		return
	MonsterSheet.reset()
	clear_draft()
	show_page(0, false)
	_set_status((STATUS_REPLACED if replacing else STATUS_WROTE) % written_name)

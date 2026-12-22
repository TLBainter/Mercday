@tool
class_name ContractBuilder extends BuilderShell

#The Contract Builder: six pages over one ContractDraft. Confirm writes the row (ContractRowWriter), rebuilds
#the contract resources (ContractRebuild), clears the draft and shows page 1.

const DRAFT_PATH: String = ContractDraft.FILE_PATH
const PAGE_KEYS: Array[StringName] = [&"overview", &"location", &"target", &"completion",
	&"description", &"review"]
const STATUS_CLEARED: String = "Cleared"
const STATUS_WROTE: String = "Wrote %s"
const STATUS_REPLACED: String = "Replaced %s"
const STATUS_REBUILD_SKIPPED: String = "rebuild skipped"
const STATUS_CHECKS_REPLACED: String = "; replaced %d check(s)"
const STATUS_CHECKS_RENAMED: String = ", renamed %d"

#Tests turn this off so Confirm skips the child Godot that rebuilds the contract resources.
var rebuild_on_confirm: bool = true
var draft: ContractDraft = ContractDraft.new()


func _page_keys() -> Array[StringName]:
	return PAGE_KEYS


func _make_pages() -> Array[BuilderPage]:
	var made: Array[BuilderPage] = [OverviewPage.new(), LocationPage.new(), TargetPage.new(),
		CompletionPage.new(), DescriptionPage.new(), ReviewPage.new()]
	return made


func current_draft() -> BuilderDraft:
	return draft


func _tool_title() -> String:
	return "Contract Builder"


func _commit() -> void:
	var written: Dictionary = ContractRowWriter.write(draft)
	if not bool(written["ok"]):
		_set_status(String(written["error"]))
		return
	var done: String = STATUS_WROTE % String(written["name"])
	if bool(written["replaced"]):
		done = STATUS_REPLACED % draft.source_name
	if int(written["checks_replaced"]) > 0:
		done += STATUS_CHECKS_REPLACED % int(written["checks_replaced"])
	if int(written["checks_renamed"]) > 0:
		done += STATUS_CHECKS_RENAMED % int(written["checks_renamed"])
	var rebuild: String = STATUS_REBUILD_SKIPPED
	if rebuild_on_confirm:
		rebuild = ContractRebuild.summary_text(ContractRebuild.run())
	clear_draft()
	show_page(0, false)
	_set_status("%s; %s" % [done, rebuild])

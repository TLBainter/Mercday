@tool
class_name BuilderShell extends Control

#A paged builder: the pages walked with Previous, Next and the tabs, one draft, and an autosave of that draft.
#A tab jumps back any time and forward only through complete pages. Confirm on the last page calls _commit.
#Subclasses give _page_keys, _make_pages, current_draft and _commit; the scene carries the Margin/Column layout.

const STATUS_SAVED: String = "Draft saved"
const STATUS_RESTORED: String = "Draft restored"
const BUTTON_SCENE: PackedScene = preload("res://Scenes/Tools/Shared/ToolBevelButton.tscn")
const BUTTON_SIZE: Vector2 = Vector2(120, 36)

#The plugin sets this before the scene enters the tree. Inside the editor an unhosted copy is the scene
#open for editing, so it builds no pages and leaves the draft file alone.
var hosted: bool = false
var pages: Array[BuilderPage] = []
var index: int = 0

var _previous: BevelButton = null
var _next: BevelButton = null
var _confirm: BevelButton = null
var _probing: bool = false

@onready var _page_count: Label = get_node("Margin/Column/TitleRow/PageCount") as Label
@onready var _tabs: TabStrip = get_node("Margin/Column/Tabs") as TabStrip
@onready var _host: Container = get_node("Margin/Column/PageHost") as Container
@onready var _bar: HBoxContainer = get_node("Margin/Column/BottomBar") as HBoxContainer
@onready var _status: Label = get_node("Margin/Column/BottomBar/Status") as Label


func _ready() -> void:
	if Engine.is_editor_hint() and not hosted:
		return
	_build_buttons()
	_build_pages()
	_tabs.tab_changed.connect(_on_tab_changed)
	restore_draft()
	show_page(current_draft().page, false)


#The tab keys, one per page in page order; each matches a tab in the scene's TabStrip.
func _page_keys() -> Array[StringName]:
	return []


func _make_pages() -> Array[BuilderPage]:
	return []


func current_draft() -> BuilderDraft:
	return null


#Writes the finished draft. The draft is saved first and stays on disk until this clears it.
func _commit() -> void:
	pass


#The name the warnings carry.
func _tool_title() -> String:
	return "Builder"


#The buttons are made here because the scene editor runs a tool button's code: a save from it would
#write the runtime overrides and palette colours of the buttons into the builder scene.
func _build_buttons() -> void:
	_previous = _make_button("Previous", &"neutral", 0)
	_next = _make_button("Next", &"blue", 2)
	_confirm = _make_button("Confirm", &"go", 3)
	_previous.pressed.connect(go_previous)
	_next.pressed.connect(go_next)
	_confirm.pressed.connect(confirm)


func _make_button(label: String, look: StringName, at: int) -> BevelButton:
	var button: BevelButton = BUTTON_SCENE.instantiate() as BevelButton
	button.name = label
	button.text = label
	button.kind = look
	button.min_size = BUTTON_SIZE
	_bar.add_child(button)
	_bar.move_child(button, at)
	return button


func _build_pages() -> void:
	var keys: Array[StringName] = _page_keys()
	var made: Array[BuilderPage] = _make_pages()
	for i: int in range(made.size()):
		var page: BuilderPage = made[i]
		page.name = String(keys[i]).capitalize()
		page.visible = false
		page.changed.connect(_on_page_changed)
		_host.add_child(page)
		pages.append(page)


func show_page(i: int, autosave: bool = true) -> void:
	if pages.is_empty():
		return
	var keys: Array[StringName] = _page_keys()
	index = clampi(i, 0, pages.size() - 1)
	current_draft().page = index
	for p: int in range(pages.size()):
		pages[p].visible = p == index
	pages[index].load_draft(current_draft())
	_tabs.set_active(keys[index])
	var last: int = furthest()
	for p: int in range(keys.size()):
		_tabs.set_locked(keys[p], p > last)
	_page_count.text = "Page %d of %d" % [index + 1, pages.size()]
	_refresh_nav()
	if autosave:
		save_draft()


func go_next() -> void:
	if pages.is_empty() or index >= pages.size() - 1 or not pages[index].is_complete():
		return
	pages[index].store_draft(current_draft())
	show_page(index + 1)


func go_previous() -> void:
	if pages.is_empty() or index <= 0:
		return
	pages[index].store_draft(current_draft())
	show_page(index - 1)


func jump_to(i: int) -> void:
	if pages.is_empty() or i == index or i < 0 or i >= pages.size():
		return
	if i > index and i > furthest():
		return
	pages[index].store_draft(current_draft())
	show_page(i)


#Hidden pages are loaded from the draft so their is_complete reads the current state.
func furthest() -> int:
	pages[index].store_draft(current_draft())
	_probing = true
	var last: int = pages.size() - 1
	for p: int in range(index, pages.size() - 1):
		if p != index:
			pages[p].load_draft(current_draft())
		if not pages[p].is_complete():
			last = p
			break
	_probing = false
	return last


#Saved before the commit, so a refused or failed write leaves the draft on disk and in the pages.
func confirm() -> void:
	if pages.is_empty() or index != pages.size() - 1 or not pages[index].is_complete():
		return
	pages[index].store_draft(current_draft())
	save_draft()
	_commit()


func clear_draft() -> void:
	var draft: BuilderDraft = current_draft()
	draft.clear()
	var err: Error = draft.erase_file()
	if err != OK:
		push_warning("%s: cannot delete %s (%s)" % [_tool_title(), draft.file_path(), error_string(err)])
	for page: BuilderPage in pages:
		page.load_draft(draft)


func save_draft() -> bool:
	var draft: BuilderDraft = current_draft()
	draft.page = index
	var err: Error = draft.save_file()
	if err != OK:
		push_warning("%s: cannot write %s (%s)" % [_tool_title(), draft.file_path(), error_string(err)])
		return false
	_set_status(STATUS_SAVED)
	return true


func restore_draft() -> bool:
	var draft: BuilderDraft = current_draft()
	var err: Error = draft.load_file()
	if err == ERR_FILE_NOT_FOUND:
		return false
	if err != OK:
		push_warning("%s: %s holds no draft" % [_tool_title(), draft.file_path()])
		return false
	for page: BuilderPage in pages:
		page.load_draft(draft)
	_set_status(STATUS_RESTORED)
	return true


func _on_tab_changed(key: StringName) -> void:
	jump_to(_page_keys().find(key))


func _on_page_changed() -> void:
	if pages.is_empty() or _probing:
		return
	pages[index].store_draft(current_draft())
	_refresh_nav()
	save_draft()


func _refresh_nav() -> void:
	var last: bool = index == pages.size() - 1
	var complete: bool = pages[index].is_complete()
	_previous.visible = index > 0
	_next.visible = not last
	_next.disabled = not complete
	_confirm.visible = last
	_confirm.disabled = not complete


func _set_status(text: String) -> void:
	if _status != null:
		_status.text = text

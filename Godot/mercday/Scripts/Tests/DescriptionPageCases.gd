class_name DescriptionPageCases

#BuilderPageTests page 5, DescriptionPage: the entries, the tags, load, completeness and round trip.

const DESCRIPTION_WIDGETS: Array[String] = ["scroll", "entries_box", "add_button"]
const TAG_TEXTS: String = "%target%,%location%,%requestor%,%guildname%"


static func run(res: Dictionary, host: Control) -> void:
	var description: DescriptionPage = DescriptionPage.new()
	await BuilderPageTests._mount(host, description)
	if _case_description_builds(res, description):
		_case_description_add_remove(res, description)
		await _case_description_tag_insert(res, description)
		_case_description_store_collapse(res, description)
		_case_description_load(res, description)
		_case_description_complete(res, description)
		_case_description_round_trip(res, description)
		await _case_description_notify(res, description)
	description.queue_free()


static func _case_description_builds(res: Dictionary, page: DescriptionPage) -> bool:
	var missing: Array[String] = BuilderPageTests._missing_widgets(page, DESCRIPTION_WIDGETS)
	if page.tag_buttons.size() != ContractDraft.NAME_TAGS.size():
		missing.append("tag_buttons")
	page.load_draft(ContractDraft.new())
	if page.entry_edits.size() != 1 or page.remove_buttons.size() != 1:
		missing.append("one entry row")
	TestFixtures.check(res, "description_builds_widgets", missing.is_empty(),
		TestFixtures.detail(missing, DESCRIPTION_WIDGETS.size() + 2, "widgets missing"))
	if not missing.is_empty():
		return false
	var edit: TextEdit = page.entry_edits[0]
	var bad: Array[String] = []
	BuilderPageTests._expect(bad, "text", edit.text, "")
	BuilderPageTests._expect(bad, "tags", ",".join(BuilderPageTests._texts(page.tag_buttons)), TAG_TEXTS)
	BuilderPageTests._expect(bad, "remove disabled", page.remove_buttons[0].disabled, true)
	BuilderPageTests._expect(bad, "active", page.active_index, 0)
	BuilderPageTests._expect(bad, "complete", page.is_complete(), false)
	BuilderPageTests._expect(bad, "font", edit.get_theme_font(&"font") == page.get_theme_font(&"font", &"LineEdit"), true)
	BuilderPageTests._expect(bad, "normal", edit.get_theme_stylebox(&"normal") == page.get_theme_stylebox(&"normal",
		&"LineEdit"),
		true)
	BuilderPageTests._verdict(res, "description_builds", bad)
	return true


static func _case_description_add_remove(res: Dictionary, page: DescriptionPage) -> void:
	page.load_draft(ContractDraft.new())
	page.add_button.pressed.emit()
	var added: String = "%d entries, Remove disabled %s" % [page.entry_edits.size(), _disabled(page.remove_buttons)]
	if page.entry_edits.size() != 2:
		TestFixtures.check(res, "description_add_remove", false, added)
		return
	page.entry_edits[0].text = "A"
	page.entry_edits[1].text = "B"
	page.remove_buttons[0].pressed.emit()
	var left: String = "%d entries, texts %s, Remove disabled %s" % [page.entry_edits.size(),
		"|".join(_edit_texts(page)), _disabled(page.remove_buttons)]
	TestFixtures.check(res, "description_add_remove", added == "2 entries, Remove disabled false,false"
		and left == "1 entries, texts B, Remove disabled true", "%s; then %s" % [added, left])


#Add would make its new entry active, so the second entry comes from _add_entry and focus stays on entry 0.
static func _case_description_tag_insert(res: Dictionary, page: DescriptionPage) -> void:
	page.load_draft(ContractDraft.new())
	var first: TextEdit = page.entry_edits[0]
	first.text = "Find  here"
	first.set_caret_line(0)
	first.set_caret_column(5)
	first.grab_focus()
	await TestFixtures.frames(page, 1)
	var bad: Array[String] = []
	BuilderPageTests._expect(bad, "focus", "%s %d" % [first.has_focus(), page.active_index], "true 0")
	page.tag_buttons[0].pressed.emit()
	BuilderPageTests._expect(bad, "first press", first.text, "Find %target% here")
	page._add_entry("")
	page.tag_buttons[1].pressed.emit()
	var second: String = page.entry_edits[1].text if page.entry_edits.size() == 2 else "<missing>"
	BuilderPageTests._expect(bad, "second press", "%s|%s" % [first.text.contains("%location%"), second], "true|")
	var draft: ContractDraft = ContractDraft.new()
	draft.descriptions = ["One", "Two"]
	page.load_draft(draft)
	BuilderPageTests._expect(bad, "loaded carets", "%d %d" % [page.entry_edits[0].get_caret_column(),
		page.entry_edits[1].get_caret_column()], "3 3")
	page.tag_buttons[2].pressed.emit()
	BuilderPageTests._expect(bad, "after load", "|".join(_edit_texts(page)), "One|Two%requestor%")
	BuilderPageTests._verdict(res, "description_tag_insert", bad)


static func _case_description_store_collapse(res: Dictionary, page: DescriptionPage) -> void:
	var draft: ContractDraft = ContractDraft.new()
	draft.descriptions = ["x", "y", "z"]
	page.load_draft(draft)
	page.entry_edits[0].text = "  First\nline\ttab  "
	page.entry_edits[1].text = "   "
	page.entry_edits[2].text = "Second"
	var out: ContractDraft = ContractDraft.new()
	page.store_draft(out)
	var bad: Array[String] = []
	BuilderPageTests._expect(bad, "stored", "|".join(out.descriptions), "First line tab|Second")
	BuilderPageTests._expect(bad, "widget text", page.entry_edits[0].text, "  First\nline\ttab  ")
	BuilderPageTests._expect(bad, "collapse", DescriptionPage.collapse("a\r\nb"), "a b")
	BuilderPageTests._verdict(res, "description_store_collapse", bad)


static func _case_description_load(res: Dictionary, page: DescriptionPage) -> void:
	var draft: ContractDraft = ContractDraft.new()
	draft.descriptions = ["A", "B"]
	page.load_draft(draft)
	var two: String = "%d %s %s active %d" % [page.entry_edits.size(), "|".join(_edit_texts(page)),
		"|".join(page.entry_texts), page.active_index]
	page.load_draft(ContractDraft.new())
	var one: String = "%d '%s'" % [page.entry_edits.size(), "|".join(_edit_texts(page))]
	TestFixtures.check(res, "description_load", two == "2 A|B A|B active 1" and one == "1 ''",
		"%s; new draft %s" % [two, one])


static func _case_description_complete(res: Dictionary, page: DescriptionPage) -> void:
	page.load_draft(ContractDraft.new())
	var got: Array[String] = ["new %s" % page.is_complete()]
	page.entry_edits[0].text = "x"
	got.append("x %s" % page.is_complete())
	page.entry_edits[0].text = "  \n "
	got.append("blank %s" % page.is_complete())
	var shown: String = ", ".join(got)
	TestFixtures.check(res, "description_complete", shown == "new false, x true, blank false", shown)


static func _case_description_round_trip(res: Dictionary, page: DescriptionPage) -> void:
	var draft: ContractDraft = ContractDraft.new()
	draft.descriptions = ["Rescue %target% from %location%", "Ask %requestor%"]
	var before: Dictionary = draft.to_dict()
	page.load_draft(draft)
	page.store_draft(draft)
	var changed: Array[String] = BuilderPageTests._diff(before, draft.to_dict(), before.keys())
	TestFixtures.check(res, "description_round_trip", changed.is_empty(),
		TestFixtures.detail(changed, before.size(), "keys changed"))


#The frames before counting let the deferred text_changed calls of the earlier cases run out.
static func _case_description_notify(res: Dictionary, page: DescriptionPage) -> void:
	await TestFixtures.frames(page)
	var hits := TestFixtures.count_signal(page.changed)
	var marks: Array[int] = []
	page.load_draft(ContractDraft.new())
	await TestFixtures.frames(page)
	marks.append(hits.count)
	BuilderPageTests._type_text(page.entry_edits[0], "Typed")
	await TestFixtures.frames(page, 1)
	marks.append(hits.count)
	page.add_button.pressed.emit()
	marks.append(hits.count)
	page.remove_buttons[1].pressed.emit()
	marks.append(hits.count)
	page.tag_buttons[0].pressed.emit()
	await TestFixtures.frames(page, 1)
	marks.append(hits.count)
	page.store_draft(ContractDraft.new())
	marks.append(hits.count)
	hits.stop()
	var steps: String = BuilderPageTests._steps(marks)
	TestFixtures.check(res, "description_notify", steps == "0 1 1 1 1 0",
		"per step (load and two frames, typing, Add, Remove, tag press, store): %s" % steps)


static func _disabled(buttons: Array[BevelButton]) -> String:
	var out: Array[String] = []
	for button: BevelButton in buttons:
		out.append(str(button.disabled))
	return ",".join(out)


static func _edit_texts(page: DescriptionPage) -> Array[String]:
	var out: Array[String] = []
	for edit: TextEdit in page.entry_edits:
		out.append(edit.text)
	return out

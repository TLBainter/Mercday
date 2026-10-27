class_name MailFixtures

#Fixture rows, booted mailboxes, the mail viewer and the reader probes the mail suites share.

const VAC_START: int = 50
const VAC_DAYS: int = 3


static func fresh() -> void:
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	GameState.start_new_game()
	SubscriptionManager.max_out()


static func cells(id: String, sender: String, extra: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {"Id": id, "Folder": "Inbox", "Sender": sender, "Subject": "S " + id, "Body": "B " + id}
	out.merge(extra, true)
	return out


static func fixture() -> Array[Dictionary]:
	var vac: Dictionary = {"Folder": "Requests", "Option 1": "Approve", "Next 1": "R1A", "Fx 1": "vac:approve",
		"Option 2": "Deny", "Next 2": "", "Fx 2": "vac:deny;opinion:0:-1", "Option 3": "Later", "Fx 3": "vac:shift:10"}
	var rows: Array[Dictionary] = [cells("R1", "merc0", vac), cells("R1M", "merc0", vac), cells("R1X", "merc0"),
		cells("R1C", "merc0"), cells("R1A", "merc0", {"Folder": "Requests", "Delay Min": "0|2|0", "Option 1": "Ok"}),
		cells("I1", "mercday", {"Start Day": "0", "Start Time": "09:00", "Read": "TRUE", "Bill Id": "sub",
			"Option 1": "Ok"}),
		cells("I2", "org3", {"Start Day": "1", "Start Time": "08:20", "Option 1": "Ok", "Fx 1": "rel:org3:1"}),
		cells("M5", "merc5", {"Folder": "Requests"}),
		cells("B1", "landlord", {"Folder": "Bills", "Bill Id": "rent", "Amount": "400", "Due": "14",
			"Option 1": "Pay Now", "Fx 1": "pay;money:-5"}),
		cells("F1", "landlord", {"Start Day": "0", "Start Time": "08:30", "Option 1": "Exact", "Next 1": "FX",
			"Option 2": "Range", "Next 2": "FR"}),
		cells("FX", "landlord", {"Delay Min": "0|1|30", "Delay Max": "0|1|30", "Option 1": "Again", "Next 1": "FR"}),
		cells("FR", "landlord", {"Delay Min": "0|1|0", "Delay Max": "1|0|0"})]
	return rows


static func with_rows(extra_rows: Array[Dictionary], drop: String = "") -> PackedStringArray:
	var rows: Array[Dictionary] = []
	for row: Dictionary in fixture():
		if String(row["Id"]) != drop:
			rows.append(row)
	rows.append_array(extra_rows)
	return MailCatalog.parse_rows(rows)


#The newest delivered mail of a row, live or archived; null when none has arrived.
static func find(def_id: StringName) -> MailInstance:
	for folder: StringName in MailCatalog.FOLDERS:
		for archived: bool in [false, true]:
			for mail: MailInstance in MailCenter.mail_in(folder, archived):
				if mail.def_id == def_id:
					return mail
	return null


#A fixture catalog plus extra rows, and a fresh mailbox over it.
static func boot_with(extra: Array[Dictionary]) -> void:
	fresh()
	var warnings: PackedStringArray = with_rows(extra)
	if not warnings.is_empty():
		push_error("MailFixtures fixture warnings: %s" % [warnings])
	MailCenter.reset()


#boot_with with the start-row queue emptied, so only the mail a case delivers arrives.
static func boot_quiet(extra: Array[Dictionary]) -> void:
	boot_with(extra)
	MailCenter._due.clear()


#The authored rows plus the sample rows, with the start-row queue emptied, so only the mail a case delivers arrives.
static func boot_real() -> void:
	fresh()
	sample_catalog()
	MailCenter.reset()
	MailCenter._due.clear()


#The live catalog becomes the authored rows plus the sample rows, with no new campaign.
static func sample_catalog() -> void:
	var rows: Array[Dictionary] = TsvReader.load_header_rows(MailCatalog.MAIL_TSV)
	rows.append_array(samples())
	var warnings: PackedStringArray = MailCatalog.parse_rows(rows)
	if not warnings.is_empty():
		push_error("MailFixtures sample warnings: %s" % [warnings])


#Sample mail rows the live Mail.tsv does not hold.
static func samples() -> Array[Dictionary]:
	var bill: Dictionary = {"Folder": "Bills", "Bill Id": "rent_m8", "Amount": "400", "Due": "14",
		"Option 1": "Pay Now", "Next 1": "B1A", "Fx 1": "pay"}
	var remind: Dictionary = bill.duplicate()
	remind.merge({"Subject": "Reminder: rent due {date}", "Body": "{amount} notes are due on {date}.",
		"Delay Min": "2|0|0"}, true)
	bill.merge({"Subject": "Guild Hall rent, Month 8", "Body": "Rent for Month 8 is {amount} notes, due {date}.",
		"Option 2": "Remind Me Later", "Next 2": "B1R"}, true)
	return [cells("I1", "mercday", {"Subject": "Your Mercday Pro plan renews soon",
			"Body": "Your plan renews on {sub_due} for {sub_amount} notes.", "Read": "TRUE",
			"Bill Id": "mercday_renew", "Option 1": "Ok"}),
		cells("B1", "landlord", bill), cells("B1R", "landlord", remind),
		cells("B1A", "landlord", {"Folder": "Bills", "Body": "Received {amount} notes. Thank you.",
			"Delay Min": "0|1|0", "Bill Id": "rent_m8", "Option 1": "Ok"}),
		cells("N3", "herald", {"Folder": "News", "Read": "TRUE", "Option 1": "Ok"})]


static func one(id: String, fx: String, sender: String = "landlord") -> Dictionary:
	return cells(id, sender, {"Option 1": "Take It", "Fx 1": fx})


#A HUD over the booted campaign, showing the mail viewer.
static func open_view(host: Node) -> GameHUD:
	var hud: GameHUD = GuiHudTests.spawn_hud(host)
	await host.get_tree().process_frame
	hud.open_viewer(&"mail")
	await host.get_tree().process_frame
	return hud


static func close_view(host: Node, hud: GameHUD) -> void:
	hud.popup().close()
	hud.queue_free()
	await host.get_tree().process_frame


static func press(host: Node, button: BaseButton) -> void:
	button.pressed.emit()
	await host.get_tree().process_frame


#The first visible label or button whose one-line text is wider than its box; "" when none is.
static func clipped(root: Control, node: Node) -> String:
	for kid: Node in node.get_children():
		var part: Control = kid as Control
		if part == null or not part.is_visible_in_tree():
			continue
		var text: String = ""
		if part is Label and (part as Label).autowrap_mode == TextServer.AUTOWRAP_OFF:
			text = (part as Label).text
		elif part is Button:
			text = (part as Button).text
		if text != "" and not text.contains("\n"):
			var font: Font = part.get_theme_font(&"font")
			var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				part.get_theme_font_size(&"font_size")).x
			if width > part.size.x + 1.0:
				return "%s '%s' %.0f > %.0f" % [str(root.get_path_to(part)), text, width, part.size.x]
		var deeper: String = clipped(root, part)
		if deeper != "":
			return deeper
	return ""


static func blocks_of(reader: MailReader) -> Array[MailBlock]:
	var out: Array[MailBlock] = []
	for kid: Node in reader.thread_box.get_children():
		if kid is MailBlock:
			out.append(kid as MailBlock)
	return out


#A PENDING request of the first merc on the book, VAC_START days out.
static func request() -> VacationRequest:
	var req: VacationRequest = vac_row(GameState.mercs[0].merc_uid, GameState.day() + VAC_START,
		VAC_DAYS, VacationRequest.State.PENDING)
	BenefitsManager.book.rows.append(req)
	return req


static func vac_row(uid: int, start: int, days: int, state: int) -> VacationRequest:
	var req := VacationRequest.new()
	req.merc_uid = uid
	req.start_day = start
	req.days = days
	req.state = state
	return req

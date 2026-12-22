class_name InboxParts

#The inbox section: the mailbox and the notification list.


static func register() -> void:
	SaveParts.register(&"inbox", InboxParts.write, InboxParts.read, &"inbox")


static func write(ctx: SaveContext) -> Dictionary:
	return {
		"MailCenter": SaveWalk.pack_fields(MailCenter, ctx),
		"NotificationCenter": SaveWalk.pack_fields(NotificationCenter, ctx),
	}


static func read(data: Dictionary, ctx: SaveContext) -> void:
	if data.has("MailCenter"):
		MailCenter.load_state(data["MailCenter"] as Dictionary, ctx)
	if data.has("NotificationCenter"):
		SaveWalk.restore_fields(NotificationCenter, data["NotificationCenter"] as Dictionary, ctx)
		NotificationCenter.changed.emit()

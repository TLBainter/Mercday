class_name LegalConfirmDialog extends ModalDialog

#A Legal modal that borrows the viewer's one confirm. Each subclass answers the confirm's
#confirmed and cancelled presses in its own _on_confirmed and _on_cancelled.

var confirm: ConfirmDialog = null


#The viewer lends its one confirm so a dialog never owns a second copy.
func set_confirm(dialog: ConfirmDialog) -> void:
	confirm = dialog
	if confirm == null:
		return
	if not confirm.shown.is_connected(_on_confirm_shown):
		confirm.shown.connect(_on_confirm_shown)
	if not confirm.dialog_hidden.is_connected(_on_confirm_hidden):
		confirm.dialog_hidden.connect(_on_confirm_hidden)
	if not confirm.confirmed.is_connected(_on_confirmed):
		confirm.confirmed.connect(_on_confirmed)
	if not confirm.cancelled.is_connected(_on_cancelled):
		confirm.cancelled.connect(_on_cancelled)


func _on_confirmed() -> void:
	pass


func _on_cancelled() -> void:
	pass


#The X hides while a confirm sits over this dialog.
func _on_confirm_shown() -> void:
	close_button.visible = false


func _on_confirm_hidden() -> void:
	close_button.visible = true

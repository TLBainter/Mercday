class_name MenuGrid extends GridContainer

#3x3 grid of GridMenuButton tiles; GameHUD wires labels, icons, scenes and hover text at runtime.


func button(index: int) -> GridMenuButton:
	if index < 0 or index >= get_child_count():
		return null
	return get_child(index) as GridMenuButton


#Dims every tile whose key is not in ids; an empty list lights them all.
func set_lit(ids: Array[StringName]) -> void:
	for child: Node in get_children():
		var btn: GridMenuButton = child as GridMenuButton
		if btn != null:
			btn.dimmed = not ids.is_empty() and not ids.has(btn.key)

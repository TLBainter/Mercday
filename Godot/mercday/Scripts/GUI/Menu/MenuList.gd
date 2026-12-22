class_name MenuList
extends VBoxContainer

#A column of MenuRow children keyed by node name; reveal() slides them up one after another.

signal picked(key: StringName)

const RISE_PX: float = 24.0
const RISE_S: float = 0.35
const RISE_STAGGER_S: float = 0.07


func _ready() -> void:
	for row: MenuRow in rows():
		row.pressed.connect(picked.emit.bind(StringName(row.name)))


func rows() -> Array[MenuRow]:
	var out: Array[MenuRow] = []
	for child: Node in get_children():
		if child is MenuRow:
			out.append(child as MenuRow)
	return out


func row(key: StringName) -> MenuRow:
	return get_node_or_null(NodePath(String(key))) as MenuRow


func reveal() -> void:
	show()
	var i: int = 0
	for item: MenuRow in rows():
		item.rise = RISE_PX
		item.modulate.a = 0.0
		var tween: Tween = item.create_tween().set_parallel()
		tween.tween_property(item, ^"rise", 0.0, RISE_S).set_delay(RISE_STAGGER_S * i).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(item, ^"modulate:a", 1.0, RISE_S).set_delay(RISE_STAGGER_S * i)
		i += 1

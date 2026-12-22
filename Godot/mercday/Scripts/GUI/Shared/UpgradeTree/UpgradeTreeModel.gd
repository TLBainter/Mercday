class_name UpgradeTreeModel
extends RefCounted

#The live data an upgrade tree draws: the fixed def plus the state its owner pushes. Every part of the tree
#reads here and redraws on changed; the owner calls commit() once a batch of pushes is done.

signal changed
#The def was replaced; the canvas rebuilds its children.
signal rebuilt

var def: UpgradeTreeDef = UpgradeTreeDef.new()
#False dims every block and stops every click.
var open: bool = true
#True while the page sits under its overlay.
var locked: bool = false
var title: String = ""
var note: String = ""
var note_color: Color = GuiColors.SKY
#The colour of the lines into the category boxes; an unfinished box rings in it.
var lit: Color = GuiColors.ORANGE
var link_shown: bool = false
var meter_text: String = ""
var meter_color: Color = GuiColors.GREEN
#The clock every part of the tree glows to; null holds every glow steady.
var pulse: GlowClock
var _nodes: Dictionary = {}
var _cats: Dictionary = {}
var _gate_have: Dictionary = {}
var _empty_node: TreeNodeState = TreeNodeState.new()
var _empty_cat: TreeCategoryState = TreeCategoryState.new()


#Lays the def out and takes it.
func set_def(value: UpgradeTreeDef) -> void:
	value.layout()
	def = value
	rebuilt.emit()


func node(id: String) -> TreeNodeState:
	return _nodes.get(id, _empty_node) as TreeNodeState


func set_node(id: String, state: TreeNodeState) -> void:
	_nodes[id] = state


func cat(id: String) -> TreeCategoryState:
	return _cats.get(id, _empty_cat) as TreeCategoryState


func set_cat(id: String, state: TreeCategoryState) -> void:
	_cats[id] = state


func gate_have(id: String) -> int:
	return int(_gate_have.get(id, 0))


func set_gate_have(id: String, have: int) -> void:
	_gate_have[id] = have


func commit() -> void:
	changed.emit()

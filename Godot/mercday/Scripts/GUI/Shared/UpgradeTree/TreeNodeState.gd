class_name TreeNodeState
extends RefCounted

#What one block shows right now. The owner fills it and pushes it into the tree model; nothing here reads back.

var level: int = 0
var max_level: int = 1
#True while the block's requirement is unmet: it dims and takes no click.
var gated: bool = false
var icon_color: Color = GuiColors.MUTED
#A small icon in the top right corner; "" for none.
var corner_icon: String = ""
#The amount printed under the block with the cost glyph and the cost suffix.
var cost: int = 0
#Plain caption under the block in place of the cost run; "" keeps the cost.
var caption: String = ""
#A short count drawn in place of the level tube; "" keeps the tube.
var badge_text: String = ""
#How far the running job has come, 0 to 1; below 0 for none.
var progress: float = -1.0
#Hover card line for the owned level, and whether it carries the cost glyph and suffix.
var tip_stat: String = ""
var tip_stat_cost: bool = false
#Hover card line for the next level's price, and whether it carries the cost glyph and suffix.
var tip_next_cost: String = ""
var tip_next_glyph: bool = false
#The requirement line of the hover card and of the gate card.
var requirement_text: String = ""
#A hover card line shown on an open block; "" for none.
var tip_note: String = ""
#The level line of the dialog.
var level_line: String = ""
#Dialog cost lines: {key, text, prefix, suffix, size, color}; hidden while plain_lines has any.
var cost_lines: Array[Dictionary] = []
#Plain dialog lines in place of the cost lines and the meter.
var plain_lines: PackedStringArray = PackedStringArray()
#The red dialog line naming what holds the level in place; "" for none.
var in_use_text: String = ""
#A confirm asked before a raise: {title, body, rows, labels}; {} raises at once.
var confirm: Dictionary = {}
var can_raise: bool = true

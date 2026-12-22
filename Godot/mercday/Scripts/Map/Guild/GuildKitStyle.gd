class_name GuildKitStyle
extends Resource

#Look of one architecture stage for GuildKitCommon. pal holds the wall, trim, roof, floor, glass and accent colours
#plus "bh" (course height); tower_pal the same keys for the wizard tower, whose trim colours its cap ring and star.
#arch maps a room kind to its shape: wall height "h", gable "axis" and step "rise", "tall" [from level, height], and
#the flags porch, cupola, chim (w, e or c), door, barn, banners, sign, steam and plain. features holds the room
#features every kind takes unless its arch entry sets the same key: "roof" ("gable" or "hip"), and the flags
#battlements, turrets and buttresses. front_inset maps a kind to its south wall inset; heights maps a special piece
#to the height its scaffold wraps. rune and rune_night colour the tower slits, runes and orb by day and by night.

@export var pal: Dictionary = {}
@export var tower_pal: Dictionary = {}
@export var arch: Dictionary = {}
@export var features: Dictionary = {}
@export var front_inset: Dictionary = {}
@export var heights: Dictionary = {}
@export var statue_metal: Color = Color.BLACK
@export var rune: Color = Color("#3a8fe0")
@export var rune_night: Color = Color("#6fd0ff")

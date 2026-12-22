class_name GuildKitAverage
extends GuildKitStyle

#Average stage look: a grey stone keep with buttresses, battlements and corner turrets, a blue and silver tower, a steel statue.


func _init() -> void:
	pal = {"wall": Color("#a8a397"), "wall2": Color("#949086"), "trim": Color("#6a665e"), "cap": Color("#6a665e"),
		"roof": Color("#4a5361"), "roof2": Color("#566273"), "floor": Color("#8f8a80"), "found": Color("#77736a"),
		"acc": Color("#5a3a26"), "chim": Color("#8a867c"), "glass": Color("#1c2030"), "bh": 1.8}
	tower_pal = {"wall": Color("#8e93a8"), "wall2": Color("#7d8299"), "trim": Color("#c9ced8"), "cap": Color("#c9ced8"),
		"roof": Color("#34508a"), "roof2": Color("#3f60a3"), "chim": Color("#8a867c"), "glass": Color("#1c2030"),
		"acc": Color("#5a3a26"), "bh": 1.8}
	arch = {
		"main": {"h": 10.5, "axis": "x", "rise": 1.2, "porch": true, "chim": "w", "door": true, "banners": true, "turrets": true},
		"tavern": {"h": 7.5, "tall": [4, 11.2], "axis": "z", "rise": 1.3, "sign": true, "chim": "e", "door": true,
			"turrets": true},
		"stables": {"h": 6.5, "axis": "x", "rise": 1.5, "barn": true, "battlements": false},
		"library": {"h": 8.0, "rise": 1.4, "chim": "w", "door": true},
		"gym": {"h": 7.0, "rise": 1.4, "door": true},
		"rec": {"h": 5.8, "rise": 1.4, "chim": "e", "door": true},
		"sauna": {"h": 5.8, "rise": 1.4, "chim": "c", "steam": true, "door": true},
		"barracks": {"h": 7.5, "rise": 0.9, "door": true},
		"stage": {"h": 7.0, "axis": "z", "rise": 0.9, "door": true},
		"skydocks": {"h": 7.0, "rise": 0.9, "door": true},
		"bed": {"h": 5.2, "rise": 1.2},
		"hall": {"h": 4.6, "rise": 0.5, "plain": true},
		"house": {"h": 5.8, "rise": 1.3},
	}
	features = {"battlements": true, "buttresses": true}
	front_inset = {"main": 4.4, "tavern": 3.0}
	heights = {"station": 8.0, "skydocks": 25.0, "teleport": 27.0}
	statue_metal = GuildKitCommon.STEEL
	rune = Color("#3a8fe0")
	rune_night = Color("#6fd0ff")

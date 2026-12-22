class_name GuildKitPoor
extends GuildKitStyle

#Poor stage look: plank and timber rooms under stepped gable roofs, a violet and gold wizard tower and a bronze statue.


func _init() -> void:
	pal = {"wall": Color("#8a5a32"), "wall2": Color("#7a4e2b"), "trim": Color("#4a2c16"), "cap": Color("#4a2c16"),
		"roof": Color("#5e3a22"), "roof2": Color("#704629"), "floor": Color("#a8784a"), "found": Color("#6b6258"),
		"acc": Color("#3f6a4a"), "chim": Color("#8a8378"), "glass": Color("#262a36"), "bh": 1.2}
	tower_pal = {"wall": Color("#4b3c8e"), "wall2": Color("#5d4cab"), "trim": Color("#d9a93a"), "cap": Color("#d9a93a"),
		"roof": Color("#4b3c8e"), "roof2": Color("#5d4cab"), "chim": Color("#8a8378"), "glass": Color("#262a36"),
		"acc": Color("#3f6a4a"), "bh": 1.6}
	arch = {
		"main": {"h": 8.5, "axis": "x", "rise": 1.7, "porch": true, "cupola": true, "chim": "w", "door": true, "banners": true},
		"tavern": {"h": 7.0, "tall": [4, 11.2], "axis": "z", "sign": true, "chim": "e", "door": true},
		"stables": {"h": 6.5, "axis": "x", "rise": 2.0, "barn": true},
		"library": {"h": 7.0, "door": true},
		"gym": {"h": 7.0, "door": true},
		"rec": {"h": 5.8, "chim": "e", "door": true},
		"sauna": {"h": 5.8, "chim": "c", "steam": true, "door": true},
		"barracks": {"h": 7.0, "rise": 1.2, "door": true},
		"stage": {"h": 7.0, "axis": "z", "door": true},
		"skydocks": {"h": 7.0, "door": true},
		"bed": {"h": 5.2, "rise": 1.3},
		"hall": {"h": 4.6, "rise": 0.8, "plain": true},
		"house": {"h": 5.8},
	}
	front_inset = {"main": 4.4, "tavern": 3.0}
	heights = {"station": 8.0, "skydocks": 25.0, "teleport": 27.0}
	statue_metal = GuildKitCommon.BRONZE
	rune = Color("#7a5ad8")
	rune_night = Color("#b89aff")

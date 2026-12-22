class_name GuildKitModern
extends GuildKitStyle

#Modern stage look: pale concrete rooms with dark glass under shallow hip roofs, a steel and cyan tower, a steel statue.


func _init() -> void:
	pal = {"wall": Color("#c9ccd0"), "wall2": Color("#b4b8bd"), "trim": Color("#4a5058"), "cap": Color("#3a3f46"),
		"roof": Color("#5a6068"), "roof2": Color("#6b727b"), "floor": Color("#b8bcc2"), "found": Color("#7c8188"),
		"acc": Color("#3a8fb0"), "chim": Color("#8a9097"), "glass": Color("#1f3a4c"), "bh": 1.6}
	tower_pal = {"wall": Color("#aeb4bc"), "wall2": Color("#c4cad2"), "trim": Color("#3a8fb0"), "cap": Color("#3a8fb0"),
		"roof": Color("#4a5058"), "roof2": Color("#5a6068"), "chim": Color("#8a9097"), "glass": Color("#1f3a4c"),
		"acc": Color("#3a8fb0"), "bh": 2.0}
	arch = {
		"main": {"h": 9.0, "axis": "x", "rise": 0.8, "porch": true, "chim": "w", "door": true, "banners": true, "battlements": true},
		"tavern": {"h": 7.5, "tall": [4, 11.5], "axis": "z", "rise": 0.6, "sign": true, "chim": "e", "door": true},
		"stables": {"h": 6.8, "axis": "x", "rise": 0.8, "barn": true},
		"library": {"h": 7.5, "rise": 0.6, "door": true},
		"gym": {"h": 7.5, "rise": 0.6, "door": true},
		"rec": {"h": 6.2, "rise": 0.6, "chim": "e", "door": true},
		"sauna": {"h": 6.2, "rise": 0.6, "chim": "c", "steam": true, "door": true},
		"barracks": {"h": 7.5, "rise": 0.6, "door": true},
		"stage": {"h": 7.5, "axis": "z", "rise": 0.6, "door": true},
		"skydocks": {"h": 7.5, "rise": 0.6, "door": true},
		"bed": {"h": 5.6, "rise": 0.5},
		"hall": {"h": 4.6, "rise": 0.4, "plain": true},
		"house": {"h": 6.2, "rise": 0.5},
	}
	features = {"roof": "hip"}
	front_inset = {"main": 4.4, "tavern": 3.0}
	heights = {"station": 8.5, "skydocks": 25.0, "teleport": 27.0}
	statue_metal = GuildKitCommon.STEEL
	rune = Color("#2aa8c0")
	rune_night = Color("#7ff0ff")

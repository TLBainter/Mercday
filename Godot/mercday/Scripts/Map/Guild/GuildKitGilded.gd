class_name GuildKitGilded
extends GuildKitStyle

#Gilded stage look: buttressed white marble with gold trim under steep blue-slate roofs, a gold and violet tower, a gold statue.


func _init() -> void:
	pal = {"wall": Color("#e8e2d4"), "wall2": Color("#d6cfbd"), "trim": Color("#d9a93a"), "cap": Color("#d9a93a"),
		"roof": Color("#2f3f7a"), "roof2": Color("#3b4d91"), "floor": Color("#cfc6b0"), "found": Color("#a79f8c"),
		"acc": Color("#7a2f3f"), "chim": Color("#bdb6a4"), "glass": Color("#2a3150"), "bh": 1.4}
	tower_pal = {"wall": Color("#efe9dc"), "wall2": Color("#ddd5c3"), "trim": Color("#d9a93a"), "cap": Color("#d9a93a"),
		"roof": Color("#5d3f9e"), "roof2": Color("#7050b8"), "chim": Color("#bdb6a4"), "glass": Color("#2a3150"),
		"acc": Color("#7a2f3f"), "bh": 1.8}
	arch = {
		"main": {"h": 9.5, "axis": "x", "rise": 2.2, "porch": true, "cupola": true, "chim": "w", "door": true, "banners": true,
			"roof": "hip", "turrets": true},
		"tavern": {"h": 7.5, "tall": [4, 12.0], "axis": "z", "rise": 1.6, "sign": true, "chim": "e", "door": true},
		"stables": {"h": 7.0, "axis": "x", "rise": 2.2, "barn": true},
		"library": {"h": 7.8, "rise": 1.6, "door": true, "roof": "hip"},
		"gym": {"h": 7.8, "rise": 1.6, "door": true},
		"rec": {"h": 6.4, "rise": 1.4, "chim": "e", "door": true},
		"sauna": {"h": 6.4, "rise": 1.4, "chim": "c", "steam": true, "door": true},
		"barracks": {"h": 7.8, "rise": 1.4, "door": true},
		"stage": {"h": 7.8, "axis": "z", "rise": 1.8, "door": true, "turrets": true},
		"skydocks": {"h": 7.8, "rise": 1.4, "door": true},
		"bed": {"h": 5.8, "rise": 1.4},
		"hall": {"h": 4.8, "rise": 1.0, "plain": true},
		"house": {"h": 6.4, "rise": 1.4},
	}
	features = {"buttresses": true}
	front_inset = {"main": 4.4, "tavern": 3.0}
	heights = {"station": 9.0, "skydocks": 25.0, "teleport": 27.0}
	statue_metal = GuildKitCommon.GOLD
	rune = Color("#c9a0ff")
	rune_night = Color("#e8d0ff")

class_name CharacterSceneTests

#The character scene and portrait, the gear icon recolor and the NPC preview atlas.
#Run with the character-scene-tests harness flag.

const CHARACTER_SCENE: String = "res://Scenes/characterScene.tscn"
const PORTRAIT_SCENE: String = "res://Scenes/GUI/Shared/MercPortrait.tscn"
const PREVIEW_DIR: String = "user://character_tests"
const GEAR_ROLLS: int = 5
const PREVIEW_COUNT: int = 12
const PORTRAIT_SEED: int = 4321
const VIEW_SEED: int = 8765
#Sheet frames after set_motion(0, 2), set_motion(7, 1) and idle().
const WANT_FRAMES: Array[int] = [2, 13, 0]


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	CharacterParts.reset()
	await _case_sprite(res, host)
	await _case_portrait(res, host)
	_case_gear(res)
	_case_preview(res)
	return TestFixtures.summarize(res, "CHARACTER SCENE")


static func _find_sprite(root: Node) -> CharacterSprite:
	if root is CharacterSprite:
		return root as CharacterSprite
	for child: Node in root.get_children():
		var found: CharacterSprite = _find_sprite(child)
		if found != null:
			return found
	return null


static func _case_sprite(res: Dictionary, host: Node) -> void:
	TestFixtures.check(res, "motion 0 frame 2 is frame index 2 and motion 7 frame 1 is 1 * 9 + 4",
		CharacterSprite.frame_index(0, 2) == 2 and CharacterSprite.frame_index(7, 1) == 13,
		"%d %d" % [CharacterSprite.frame_index(0, 2), CharacterSprite.frame_index(7, 1)])
	var scene: PackedScene = load(CHARACTER_SCENE) as PackedScene
	var sprite: CharacterSprite = scene.instantiate() as CharacterSprite if scene != null else null
	TestFixtures.check(res, "characterScene.tscn roots a CharacterSprite", sprite != null, CHARACTER_SCENE)
	if sprite == null:
		return
	host.add_child(sprite)
	await TestFixtures.frames(host, 1)
	var sheet: Sprite2D = sprite.get_node_or_null("Sheet") as Sprite2D
	var frames: Array[int] = []
	if sheet != null:
		sprite.set_motion(0, 2)
		frames.append(sheet.frame)
		sprite.set_motion(7, 1)
		frames.append(sheet.frame)
		sprite.idle()
		frames.append(sheet.frame)
	TestFixtures.check(res, "the Sheet sprite is a 9x6 grid that set_motion and idle drive",
		sheet != null and sheet.hframes == 9 and sheet.vframes == 6 and frames == WANT_FRAMES,
		"frames %s" % [frames])
	var app: CharacterAppearance = CharacterAppearance.roll(3)
	sprite.set_appearance(app)
	TestFixtures.check(res, "set_appearance shows the baked texture",
		sheet != null and sheet.texture != null and sheet.texture == CharacterBaker.texture(app), "seed 3")
	var prop: CharacterAppearance = CharacterAppearance.roll(4)
	sprite.appearance = prop
	TestFixtures.check(res, "setting the appearance property shows its baked texture",
		sheet != null and sprite.appearance == prop and sheet.texture == CharacterBaker.texture(prop), "seed 4")
	sprite.appearance = null
	TestFixtures.check(res, "clearing the appearance property clears the texture",
		sheet != null and sheet.texture == null, "%s" % [sheet.texture if sheet != null else null])
	var fresh_x: float = sprite.scale.x
	sprite.face_right = false
	TestFixtures.check(res, "a fresh sprite faces right by a root flip and face_right off unflips it",
		fresh_x == -1.0 and sprite.scale.x == 1.0 and sheet != null and not sheet.flip_h,
		"fresh %f off %f" % [fresh_x, sprite.scale.x])
	sprite.queue_free()
	await TestFixtures.frames(host, 1)


static func _case_portrait(res: Dictionary, host: Node) -> void:
	var scene: PackedScene = load(PORTRAIT_SCENE) as PackedScene
	var face: MercPortrait = scene.instantiate() as MercPortrait if scene != null else null
	if face == null:
		TestFixtures.check(res, "the merc portrait scene loads", false, PORTRAIT_SCENE)
		return
	host.add_child(face)
	await TestFixtures.frames(host, 1)
	var view := MercView.new()
	view.uid = 91
	view.name = "Builder Probe"
	view.appearance_seed = PORTRAIT_SEED
	face.set_merc(view)
	var sprite: CharacterSprite = _find_sprite(face)
	var app: CharacterAppearance = sprite.appearance if sprite != null else null
	var sheet: Sprite2D = sprite.get_node_or_null("Sheet") as Sprite2D if sprite != null else null
	TestFixtures.check(res, "the portrait shows the baked texture of the merc appearance seed",
		app != null and app.rng_seed == PORTRAIT_SEED and sheet != null and sheet.texture == CharacterBaker.texture(app, true),
		"sprite %s seed %d" % [sprite != null, app.rng_seed if app != null else -1])
	var held := MercView.new()
	held.uid = 92
	held.name = "Resource Probe"
	held.appearance_seed = PORTRAIT_SEED
	held.appearance = CharacterAppearance.roll(VIEW_SEED, true)
	face.set_merc(held)
	TestFixtures.check(res, "the portrait shows the view's own appearance resource over its seed",
		sprite != null and sprite.appearance == held.appearance and sheet != null
		and sheet.texture == CharacterBaker.texture(held.appearance, true),
		"seed %d" % [sprite.appearance.rng_seed if sprite != null and sprite.appearance != null else -1])
	TestFixtures.check(res, "the portrait's character faces right",
		sprite != null and sprite.scale.x == -1.0, "scale.x %f" % [sprite.scale.x if sprite != null else 0.0])
	face.queue_free()
	await TestFixtures.frames(host, 1)


static func _case_gear(res: Dictionary) -> void:
	var atlases: Array[Dictionary] = GearIconBaker.atlases()
	TestFixtures.check(res, "the gear atlas index lists atlases", not atlases.is_empty(), "%d atlases" % atlases.size())
	var bad: Array[String] = []
	var off_palette: Array[String] = []
	var common_rows: int = CharacterParts.palette_rows(GearIconBaker.PALETTE_GROUP)
	for i: int in range(GEAR_ROLLS):
		var rng := RandomNumberGenerator.new()
		rng.seed = i + 1
		var icon: Dictionary = GearIconBaker.random_icon(rng)
		var colors: Dictionary = icon.get("colors", {})
		if colors.is_empty():
			off_palette.append("%d no colors" % (i + 1))
		for key_name: Variant in colors:
			var pick: Dictionary = colors[key_name] if colors[key_name] is Dictionary else {}
			var row: int = int(pick.get("row", -1))
			if not GearIconBaker.MASK_KEYS.has(key_name) or String(pick.get("group", "")) != GearIconBaker.PALETTE_GROUP \
					or row < 0 or row >= common_rows:
				off_palette.append("%d %s %s" % [i + 1, key_name, pick])
		var img: Image = icon.get("image") as Image
		if img == null:
			bad.append("%d no image" % (i + 1))
			continue
		var rect: Rect2i = icon.get("rect", Rect2i())
		var plain: Image = GearIconBaker.icon(String(icon.get("atlas", "")), rect, {})
		if plain == null or plain.get_size() != img.get_size() or img.get_size() != rect.size:
			bad.append("%d size %s" % [i + 1, img.get_size()])
			continue
		var base: Image = CharacterFixtures.rgba8(plain)
		var changed: int = TestFixtures.count_pixels(CharacterFixtures.rgba8(img),
			func(x: int, y: int, px: Color) -> bool: return CharacterFixtures.rgba(px) != CharacterFixtures.rgba(base.get_pixel(x, y)))
		if changed == 0:
			bad.append("%d %s unchanged" % [i + 1, icon.get("atlas")])
	TestFixtures.check(res, "random_icon recolors masked pixels of a rect-sized icon", bad.is_empty(),
		TestFixtures.detail(bad, GEAR_ROLLS, "icons"))
	TestFixtures.check(res, "random_icon colors are common palette rows in range for mask keys",
		off_palette.is_empty() and common_rows > 0,
		"%d rows; %s" % [common_rows, TestFixtures.detail(off_palette, GEAR_ROLLS, "icons")])


static func _case_preview(res: Dictionary) -> void:
	var made: Dictionary = NpcPreview.write(PREVIEW_COUNT, PREVIEW_DIR)
	var img: Image = Image.load_from_file(ProjectSettings.globalize_path(String(made.get("path", ""))))
	var cell: Vector2i = CharacterBaker.FRAME_SIZE * NpcPreview.SCALE
	var rows: int = ceili(PREVIEW_COUNT / float(NpcPreview.COLUMNS))
	var want := Vector2i(NpcPreview.COLUMNS * cell.x + (NpcPreview.COLUMNS + 1) * NpcPreview.GAP,
		rows * cell.y + (rows + 1) * NpcPreview.GAP)
	TestFixtures.check(res, "the NPC preview writes a 10 column atlas of 2x cells",
		bool(made.get("ok", false)) and img != null and img.get_size() == want,
		"%s want %s %s" % [img.get_size() if img != null else Vector2i(-1, -1), want, made.get("errors")])
	var listing: Variant = JSON.parse_string(FileAccess.get_file_as_string(String(made.get("json", ""))))
	TestFixtures.check(res, "the preview json lists every seed",
		listing is Dictionary and (listing as Dictionary).size() == PREVIEW_COUNT and (listing as Dictionary).has("1"),
		"%d entries" % ((listing as Dictionary).size() if listing is Dictionary else -1))

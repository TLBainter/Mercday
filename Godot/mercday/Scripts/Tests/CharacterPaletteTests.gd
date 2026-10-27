class_name CharacterPaletteTests

#Character palettes: custom color rows, palette ramps, eye white rows and the gradient recolor.
#Run with the character-palette-tests harness flag.

#Recolor probe: a base color, its 0.299/0.587/0.114 luminance in 0..255, and a mask key.
const PROBE_RGBA: Vector4i = Vector4i(220, 200, 180, 180)
const PROBE_LUM: int = 204
const PROBE_KEY: Vector3i = Vector3i(10, 20, 30)
const LUM_SLACK: int = 2


static func run(_host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	CharacterParts.reset()
	_case_custom_colors(res)
	_case_palette_ramp(res)
	_case_eye_white_palette(res)
	_case_recolor(res)
	return TestFixtures.summarize(res, "CHARACTER PALETTE")


static func _flat(line: Image, color: Color) -> bool:
	return line != null and line.get_size() == Vector2i(256, 1) \
		and CharacterFixtures.rgba(line.get_pixel(0, 0)) == CharacterFixtures.rgba(color) \
		and CharacterFixtures.rgba(line.get_pixel(255, 0)) == CharacterFixtures.rgba(color)


#Restores the custom colors file exactly as found.
static func _case_eye_white_palette(res: Dictionary) -> void:
	var group: String = CharacterParts.EYE_WHITE_GROUP
	var built_in: int = CharacterParts.EYE_WHITE_COLORS.size()
	var found: PackedColorArray = CharacterParts.custom_colors(group)
	var rows: int = CharacterParts.palette_rows(group)
	var flat_ok: bool = true
	for row: int in range(built_in):
		flat_ok = flat_ok and _flat(CharacterParts.palette_row(group, row), CharacterParts.EYE_WHITE_COLORS[row])
	TestFixtures.check(res, "eye whites hold 10 flat built-in rows",
		built_in == 10 and CharacterParts.base_rows(group) == built_in and rows == built_in + found.size() and flat_ok,
		"base %d rows %d custom %d flat %s" % [CharacterParts.base_rows(group), rows, found.size(), flat_ok])
	var color := Color8(40, 200, 120)
	var tried: Dictionary = _try_custom_color(group, color)
	var custom_ok: bool = _flat(tried.row as Image, color)
	TestFixtures.check(res, "an eye white custom color adds one flat row and removing it restores the count",
		tried.err == OK and tried.added == rows + 1 and custom_ok and tried.restored == rows,
		"err %d rows %d added %d restored %d flat %s" % [tried.err, rows, tried.added, tried.restored, custom_ok])


static func _near(a: Color, b: Color) -> bool:
	return absi(a.r8 - b.r8) <= 2 and absi(a.g8 - b.g8) <= 2 and absi(a.b8 - b.b8) <= 2


static func _case_palette_ramp(res: Dictionary) -> void:
	var color := Color8(200, 80, 40)
	var bad: Array[String] = []
	for rising: bool in [true, false]:
		var template: Image = Image.create_empty(256, 1, false, Image.FORMAT_RGBA8)
		for x: int in range(256):
			var v: float = (x if rising else 255 - x) / 255.0
			template.set_pixel(x, 0, Color.from_hsv(0.6, 0.4 + 0.4 * v, v))
		var ramp: Image = PaletteRamp.generate(template, color)
		if ramp == null or ramp.get_size() != Vector2i(256, 1):
			bad.append("rising %s size" % rising)
			continue
		if not _near(PaletteRamp.mid_color(ramp), color):
			bad.append("rising %s mid %s" % [rising, PaletteRamp.mid_color(ramp)])
		if (ramp.get_pixel(0, 0).v < ramp.get_pixel(255, 0).v) != rising:
			bad.append("rising %s direction" % rising)
	TestFixtures.check(res, "PaletteRamp.generate gives a 256x1 ramp through the color that follows the template",
		bad.is_empty(), "%s" % [bad])
	var skin: Image = CharacterParts.palette_row("skin", 0)
	var dark: Image = PaletteRamp.generate(skin, Color("#410441"))
	var light: Image = PaletteRamp.generate(skin, Color("#f9d0ca"))
	var lift: float = dark.get_pixel(0, 0).v - dark.get_pixel(128, 0).v
	TestFixtures.check(res, "a dark skin ramp lifts its light end at least 0.15 above its middle and a light one keeps its color",
		skin != null and lift >= 0.15 and light.get_pixel(128, 0) == Color("#f9d0ca"),
		"lift %.3f light mid %s" % [lift, light.get_pixel(128, 0).to_html(false)])


#Adds one custom color to the group, reads the new row, then restores the custom colors file exactly as found.
static func _try_custom_color(group: String, color: Color) -> Dictionary:
	var path: String = CharacterParts.CUSTOM_COLORS_FILE
	var had: bool = FileAccess.file_exists(path)
	var text: String = FileAccess.get_file_as_string(path) if had else ""
	var found: PackedColorArray = CharacterParts.custom_colors(group)
	var rows: int = CharacterParts.palette_rows(group)
	var grown: PackedColorArray = found.duplicate()
	grown.append(color)
	var out: Dictionary = {"err": CharacterParts.set_custom_colors(group, grown)}
	out.added = CharacterParts.palette_rows(group)
	out.row = CharacterParts.palette_row(group, rows)
	CharacterParts.set_custom_colors(group, found)
	out.restored = CharacterParts.palette_rows(group)
	if had:
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(text)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	CharacterParts.reset()
	return out


static func _case_custom_colors(res: Dictionary) -> void:
	var group: String = "eyes"
	var rows: int = CharacterParts.palette_rows(group)
	var color := Color8(30, 160, 90)
	var tried: Dictionary = _try_custom_color(group, color)
	var ramp: Image = tried.row as Image
	var ramp_ok: bool = ramp != null and ramp.get_size() == Vector2i(256, 1) and _near(PaletteRamp.mid_color(ramp), color)
	TestFixtures.check(res, "a custom color adds a ramped palette row and removing it restores the count",
		tried.err == OK and tried.added == rows + 1 and ramp_ok and tried.restored == rows
		and CharacterParts.palette_rows(group) == rows,
		"err %d rows %d added %d restored %d ramp %s" % [tried.err, rows, tried.added, tried.restored, ramp_ok])


#A 256x1 gray ramp, rising from black when rising, else falling from white.
static func _ramp(rising: bool) -> Image:
	var img: Image = Image.create_empty(256, 1, false, Image.FORMAT_RGBA8)
	for x: int in range(256):
		var v: int = x if rising else 255 - x
		img.set_pixel(x, 0, Color8(v, v, v, 255))
	return img


#Pixels: 0 masked probe, 1 white mask, 2 transparent base under a key, 3 transparent mask.
static func _recolor_probe(rising: bool) -> Array[Vector4i]:
	var base: Image = Image.create_empty(4, 1, false, Image.FORMAT_RGBA8)
	var mask: Image = Image.create_empty(4, 1, false, Image.FORMAT_RGBA8)
	var probe := Color8(PROBE_RGBA.x, PROBE_RGBA.y, PROBE_RGBA.z, PROBE_RGBA.w)
	var opaque := Color8(PROBE_RGBA.x, PROBE_RGBA.y, PROBE_RGBA.z, 255)
	var key := Color8(PROBE_KEY.x, PROBE_KEY.y, PROBE_KEY.z, 255)
	base.set_pixel(0, 0, probe)
	base.set_pixel(1, 0, opaque)
	base.set_pixel(2, 0, Color(0, 0, 0, 0))
	base.set_pixel(3, 0, opaque)
	mask.set_pixel(0, 0, key)
	mask.set_pixel(1, 0, Color.WHITE)
	mask.set_pixel(2, 0, key)
	mask.set_pixel(3, 0, Color(0, 0, 0, 0))
	var rows: Dictionary = {CharacterAppearance.region_key([PROBE_KEY.x, PROBE_KEY.y, PROBE_KEY.z]): _ramp(rising)}
	var out: Image = CharacterBaker.recolor(base, mask, Rect2i(0, 0, 4, 1), rows)
	var got: Array[Vector4i] = []
	if out == null or out.get_size() != Vector2i(4, 1):
		return got
	for x: int in range(4):
		got.append(CharacterFixtures.rgba(out.get_pixel(x, 0)))
	return got


static func _near_lum(px: Vector4i) -> bool:
	return absi(px.x - PROBE_LUM) <= LUM_SLACK and absi(px.y - PROBE_LUM) <= LUM_SLACK \
		and absi(px.z - PROBE_LUM) <= LUM_SLACK


static func _case_recolor(res: Dictionary) -> void:
	var rising: Array[Vector4i] = _recolor_probe(true)
	var opaque := Vector4i(PROBE_RGBA.x, PROBE_RGBA.y, PROBE_RGBA.z, 255)
	TestFixtures.check(res, "recolor leaves white-masked, transparent and unmasked pixels alone",
		rising.size() == 4 and rising[1] == opaque and rising[2].w == 0 and rising[3] == opaque, "%s" % [rising])
	TestFixtures.check(res, "recolor maps a masked pixel by luminance and keeps its alpha",
		rising.size() == 4 and _near_lum(rising[0]) and rising[0].w == PROBE_RGBA.w,
		"%s want gray %d alpha %d" % [rising[0] if rising.size() == 4 else Vector4i(), PROBE_LUM, PROBE_RGBA.w])
	var falling: Array[Vector4i] = _recolor_probe(false)
	TestFixtures.check(res, "a row lighter at x 0 is read from the light end so light stays light",
		falling.size() == 4 and _near_lum(falling[0]) and falling[0].w == PROBE_RGBA.w,
		"%s want gray %d" % [falling[0] if falling.size() == 4 else Vector4i(), PROBE_LUM])

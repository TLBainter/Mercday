class_name FrameAnalogyRunner
extends RefCounted

#Harness runs for FrameAnalogy: --frame-analogy=<png>[,<body id>] derives a sheet next to the drawn PNG;
#--frame-template=<dir> writes the frame 0 drawing templates of the five reference bodies.

const DEFAULT_BODY: String = "MZ_M_SV_body_p01"
const BODIES: Array[String] = ["MZ_M_SV_body_p01", "MZ_K_SV_body_p01", "TRI_M_SV_body_p01", "TRI_K_SV_body_p01",
	"HC9_U_SV_body_p01"]
const FRAME: Vector2i = CharacterPartsBuilder.FRAME
const ZOOM: int = 8
const BAND_ZOOM: int = 4
const GRID_COLOR: Color = Color8(255, 0, 255, 96)


#Derives the sheet for the spec's drawn PNG and writes _sheet, _confidence and _review PNGs beside it.
static func run_derive(spec: String) -> bool:
	var parts: PackedStringArray = spec.split(",", false)
	var path: String = _resolve(parts[0].strip_edges()) if parts.size() > 0 else ""
	var body: String = parts[1].strip_edges() if parts.size() > 1 else DEFAULT_BODY
	var drawn: Image = CharacterParts.load_png(path) if path != "" else null
	if drawn == null:
		print("FRAME ANALOGY: cannot load %s" % path)
		return false
	if drawn.get_size() != FRAME and drawn.get_size() != CharacterPartsBuilder.CELL:
		print("FRAME ANALOGY: %s is %s, want 64x64 or 576x384" % [path, drawn.get_size()])
		return false
	var pair: Array[Image] = CharacterParts.load_pair(body)
	if pair.is_empty():
		print("FRAME ANALOGY: unknown body %s" % body)
		return false
	var result: Dictionary = FrameAnalogy.derive(pair[0], drawn)
	var stem: String = path.get_basename()
	var sheet: Image = result["sheet"]
	var outputs: Dictionary = {"_sheet.png": sheet, "_confidence.png": result["confidence"],
		"_review.png": FrameAnalogy.review_strip(sheet)}
	for suffix: String in outputs:
		var out_path: String = stem + suffix
		if (outputs[suffix] as Image).save_png(out_path) != OK:
			print("FRAME ANALOGY: cannot write %s" % out_path)
			return false
		print("FRAME ANALOGY wrote %s" % out_path)
	print("FRAME ANALOGY mean_error=%.1f low=%d seconds=%.1f" % [float(result["mean_error"]), int(result["low"]),
		float(result["seconds"])])
	return true


#Writes frame 0 at 1x and 8x, the 8x with a pixel grid, and band 0 at 4x for each reference body.
static func run_template(out_dir: String) -> bool:
	var dir: String = _resolve(out_dir)
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		print("FRAME TEMPLATE: cannot make %s" % dir)
		return false
	for body: String in BODIES:
		var pair: Array[Image] = CharacterParts.load_pair(body)
		if pair.is_empty():
			print("FRAME TEMPLATE: unknown body %s" % body)
			return false
		var frame0: Image = pair[0].get_region(Rect2i(Vector2i.ZERO, FRAME))
		var big: Image = frame0.duplicate() as Image
		big.resize(FRAME.x * ZOOM, FRAME.y * ZOOM, Image.INTERPOLATE_NEAREST)
		var band: Image = pair[0].get_region(Rect2i(0, 0, FRAME.x * CharacterPartsBuilder.GRID.x, FRAME.y))
		band.resize(band.get_width() * BAND_ZOOM, band.get_height() * BAND_ZOOM, Image.INTERPOLATE_NEAREST)
		var files: Dictionary = {"_frame0.png": frame0, "_frame0_x8.png": big, "_frame0_x8_grid.png": _grid(big),
			"_band0_x4.png": band}
		for suffix: String in files:
			var out_path: String = dir.path_join(body + suffix)
			if (files[suffix] as Image).save_png(out_path) != OK:
				print("FRAME TEMPLATE: cannot write %s" % out_path)
				return false
			print("FRAME TEMPLATE %s" % out_path)
	return true


#A copy of img with GRID_COLOR blended over every ZOOM-th row and column.
static func _grid(img: Image) -> Image:
	var out: Image = img.duplicate() as Image
	for y: int in range(out.get_height()):
		for x: int in range(out.get_width()):
			if x % ZOOM == 0 or y % ZOOM == 0:
				out.set_pixel(x, y, out.get_pixel(x, y).blend(GRID_COLOR))
	return out


#An absolute OS path for res://, user:// or absolute input; a relative path is taken from the project folder.
static func _resolve(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	if path.is_absolute_path():
		return path
	return ProjectSettings.globalize_path("res://" + path)

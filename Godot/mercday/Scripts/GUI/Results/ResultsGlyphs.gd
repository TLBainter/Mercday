class_name ResultsGlyphs

#The textures and the portrait filter of the results panel. The fate overlays are atlas cuts baked
#at OVERLAY_SCALE. Only the portrait materials are cached here; Icons caches the art.

const OVERLAY_SCALE: int = 3

const FILTER_SHADER: Shader = preload("res://Scenes/GUI/Shared/Desaturate.gdshader")
#Fate to its overlay art and whether the cut is trimmed. At the x3 the portrait box carries, the 11 x 13
#skull is 33 x 39, the 14 x 14 bandit 42 x 42 and the 12 x 16 missing 36 x 48; bars is the full cell,
#48 x 48, which covers the whole portrait.
const FATE_GLYPHS: Dictionary = {
	ResultMemberData.Fate.DEAD: ["skull", true],
	ResultMemberData.Fate.DEFECTED: ["bandit", true],
	ResultMemberData.Fate.DEPARTED: ["missing", true],
	ResultMemberData.Fate.CAPTURED: ["bars", false],
}

static var _cache: Dictionary = {}


static func overlay_for(fate: int, scale: int = OVERLAY_SCALE) -> Texture2D:
	if not FATE_GLYPHS.has(fate):
		return null
	var glyph: Array = FATE_GLYPHS[fate]
	return Icons.baked(String(glyph[0]), scale, Icons.MODE_PLAIN, bool(glyph[1]))


#One material per rounded gray and brightness pair, so a whole roster shares a few of them.
static func portrait_material(gray: float, brightness: float) -> ShaderMaterial:
	var g: float = clampf(gray, 0.0, 1.0)
	var b: float = clampf(brightness, 0.0, 2.0)
	var key: String = "mat:%.2f:%.2f" % [g, b]
	if not _cache.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = FILTER_SHADER
		mat.set_shader_parameter("amount", g)
		mat.set_shader_parameter("bright", b)
		_cache[key] = mat
	return _cache[key] as ShaderMaterial

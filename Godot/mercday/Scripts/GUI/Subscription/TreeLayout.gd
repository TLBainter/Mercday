class_name TreeLayout
extends RefCounted

#Geometry, pan and colours of the Customize skill tree: every block and category box sits on the grid
#here. Coordinates are content space: the host adds OY once when it places the canvas.

const GX: float = 135.0
const GY: float = 76.0
const ROW0: float = 500.0
const BASE_X: float = 1900.0
const OY: float = 780.0
const WORLD: Vector2 = Vector2(5200.0, 2900.0)
const BLOCK: float = 92.0
const BASE_BLOCK: float = 100.0
const CAT_BOX: Vector2 = Vector2(140.0, 44.0)
const GATE_BOX: Vector2 = Vector2(52.0, 26.0)
const LINE_WIDTH: float = 4.0
const LABEL_DROP: float = 56.0
const NODE_STUB: float = 10.0
const CAT_STUB: float = 8.0
const CAT_TOTAL_DROP: float = 76.0
const PAN_MARGIN: float = 500.0
const DRAG_SLOP: float = 4.0

const BASE_LINE: Color = GuiColors.ORANGE
const BASE_LINE_OFF: Color = GuiColors.BLUE
const MUTED_ICON: Color = GuiColors.MUTED

const BASE_NAME: String = "Base Plan"
const BASE_DESC: String = "The root of your Enterprise customizations. Every branch starts here."
const BASE_KIND: String = "Enterprise"
const OWNED_SUFFIX: String = " upgrades owned"

#UpgradeDefs keeps the metrics upgrades under their own key; the tree hangs them under Insights.
const CAT_ALIAS: Dictionary = {"metricsCat": "insights"}

#Grid cell of every block.
const PLACE: Dictionary = {
	"base": Vector2(0.0, 0.0),
	"seats": Vector2(-5.5, -5.5),
	"contracts": Vector2(-3.5, -5.5),
	"promotions": Vector2(-8.0, 0.0),
	"promomethods": Vector2(-9.0, -4.0),
	"longpromos": Vector2(-7.0, -4.0),
	"marketing": Vector2(-9.0, 4.0),
	"guildpromo": Vector2(-11.0, 0.0),
	"pip": Vector2(0.0, -5.5),
	"combatpip": Vector2(-1.0, -9.5),
	"skillpip": Vector2(1.0, -9.5),
	"magicpip": Vector2(0.0, -13.5),
	"personality": Vector2(4.0, -6.0),
	"readiness": Vector2(4.0, -4.0),
	"brawn": Vector2(4.0, -2.0),
	"aptitude": Vector2(4.0, 0.0),
	"skilltest": Vector2(6.0, -2.0),
	"education": Vector2(8.5, 1.0),
	"bazaar": Vector2(-4.5, 5.5),
	"betteritems": Vector2(-5.5, 10.0),
	"fasteritems": Vector2(-3.5, 10.0),
	"opspermit": Vector2(-1.0, 5.5),
	"teleport": Vector2(-2.0, 10.0),
	"representation": Vector2(0.0, 10.0),
	"whoknows": Vector2(0.25, 6.5),
	"oddjobs": Vector2(1.75, 6.5),
	"discrim": Vector2(3.25, 6.5),
	"counsel": Vector2(1.75, 10.0 + 138.0 / 76.0),
	"criminal": Vector2(5.25, 10.0),
	"background": Vector2(6.5, 3.5),
	"contractmetrics": Vector2(10.0, 2.5),
	"mercmetrics": Vector2(10.0, 4.5),
	"survey": Vector2(12.0, 4.5),
	"customer": Vector2(14.0, 2.5),
	"peer": Vector2(14.0, 6.5),
	"fastmetrics": Vector2(16.0, 4.5),
}

#Category boxes. via = how Base reaches the box,
#side = where its upgrades hang.
const CATS: Array[Dictionary] = [
	{"id": "limits", "name": "Limits", "at": Vector2(-4.5, -2.5), "via": "leftHigh",
		"side": "upFork", "kids": ["seats", "contracts"],
		"desc": "Upgrades that raise your guild's caps."},
	{"id": "promoCat", "name": "Promotions", "at": Vector2(-4.5, 0.0), "via": "left",
		"side": "left", "kids": ["promotions"],
		"desc": "Advertise jobs and promote your guild."},
	{"id": "coaching", "name": "Coaching", "at": Vector2(0.0, -2.5), "via": "top",
		"side": "up", "kids": ["pip"],
		"desc": "Coach your mercs as they level up."},
	{"id": "testing", "name": "Testing", "at": Vector2(2.0, 0.0), "via": "trunk",
		"side": "right", "kids": ["personality", "readiness", "brawn", "aptitude"],
		"desc": "Tests that reveal your mercs' core stats."},
	{"id": "bazaarCat", "name": "Bazaar", "at": Vector2(-4.5, 2.5), "via": "leftLow",
		"side": "down", "kids": ["bazaar"],
		"desc": "Buy gear for your mercs from the Bazaar."},
	{"id": "legalCat", "name": "Legal", "at": Vector2(-1.0, 3.5), "via": "bl",
		"side": "down", "kids": ["opspermit"],
		"desc": "Permits, representation, and counsel for your guild."},
	{"id": "lessLegal", "name": "Less Legal", "at": Vector2(1.75, 3.5), "via": "bl",
		"side": "fork", "kids": ["whoknows", "oddjobs", "discrim"],
		"desc": "Upgrades of questionable legality."},
	{"id": "insights", "name": "Insights", "at": Vector2(4.25, 3.5), "via": "br",
		"side": "right", "kids": ["background"],
		"desc": "Upgrades that reveal hidden information about your mercs."},
]


static func grid_to_px(col: float, row: float) -> Vector2:
	return Vector2(BASE_X + col * GX, ROW0 + row * GY)


static func block_ids() -> Array[String]:
	var out: Array[String] = []
	for key: Variant in PLACE:
		out.append(String(key))
	return out


static func upgrade_ids() -> Array[String]:
	var out: Array[String] = []
	for id: String in UpgradeDefs.ORDER:
		if PLACE.has(id):
			out.append(id)
	return out


static func block_size(id: String) -> float:
	return BASE_BLOCK if id == "base" else BLOCK


static func block_center(id: String) -> Vector2:
	var cell: Vector2 = PLACE.get(id, Vector2.ZERO) as Vector2
	return grid_to_px(cell.x, cell.y)


static func block_rect(id: String) -> Rect2:
	var side: float = block_size(id)
	return Rect2(block_center(id) - Vector2(side, side) / 2.0, Vector2(side, side))


static func cat_ids() -> Array[String]:
	var out: Array[String] = []
	for c: Dictionary in CATS:
		out.append(String(c["id"]))
	return out


static func cat_def(cat: String) -> Dictionary:
	for c: Dictionary in CATS:
		if String(c["id"]) == cat:
			return c
	return {}


static func cat_center(cat: String) -> Vector2:
	var def: Dictionary = cat_def(cat)
	if def.is_empty():
		return Vector2.ZERO
	var cell: Vector2 = def["at"] as Vector2
	return grid_to_px(cell.x, cell.y)


static func cat_rect(cat: String) -> Rect2:
	return Rect2(cat_center(cat) - CAT_BOX / 2.0, CAT_BOX)


#The kind a block tooltip prints: the name of the category box it belongs to.
static func cat_label(cat: String) -> String:
	var def: Dictionary = cat_def(cat)
	if not def.is_empty():
		return String(def["name"])
	var alias: String = String(CAT_ALIAS.get(cat, ""))
	if alias != "":
		return cat_label(alias)
	return cat


#Edges of one block or category box: l/r/t/b, tb = under its label, stub = the leg off its bottom.
static func geo(key: String) -> Dictionary:
	if PLACE.has(key):
		var c: Vector2 = block_center(key)
		var half: float = block_size(key) / 2.0
		return {"cx": c.x, "cy": c.y, "l": c.x - half, "r": c.x + half, "t": c.y - half,
			"b": c.y + half, "tb": c.y + half + LABEL_DROP, "stub": NODE_STUB}
	if cat_def(key).is_empty():
		return {}
	var p: Vector2 = cat_center(key)
	return {"cx": p.x, "cy": p.y, "l": p.x - CAT_BOX.x / 2.0, "r": p.x + CAT_BOX.x / 2.0,
		"t": p.y - CAT_BOX.y / 2.0, "b": p.y + CAT_BOX.y / 2.0, "tb": p.y + CAT_TOTAL_DROP,
		"stub": CAT_STUB}


#The icon colour of one block: the Base plan tracks the whole tree, an upgrade its own tier.
static func block_color(id: String, tiers: Dictionary) -> Color:
	if id == "base":
		return GuiColors.cat_color(TreeProgress.base_progress(tiers))
	var tier: int = int(tiers.get(id, 0))
	if tier <= 0:
		return MUTED_ICON
	return GuiColors.tier_color(tier - 1, UpgradeDefs.tier_count(id))


#The colour of a line out of Base: lit under Enterprise, off otherwise.
static func base_line_color(enterprise: bool) -> Color:
	return BASE_LINE if enterprise else BASE_LINE_OFF


#The colour of a finished category and of the lines to it.
static func done_color() -> Color:
	return GuiColors.cat_color(1.0)


#The colour a line takes leaving an element: a category its icon colour, passing the incoming
#colour through while it has no progress; an upgrade its own progress colour.
static func out_color(key: String, tiers: Dictionary, enterprise: bool = true) -> Color:
	if not cat_def(key).is_empty():
		var counts: Vector2i = TreeProgress.category_counts(key, tiers)
		if counts.x > 0:
			return GuiColors.cat_color(TreeProgress.category_progress(key, tiers))
		return base_line_color(enterprise)
	var tier: int = int(tiers.get(key, 0))
	if tier > 0:
		return GuiColors.tier_color(tier - 1, UpgradeDefs.tier_count(key))
	return GuiColors.gate_color(0.0)


#The first view: the true bounding box of Base and every category box, centred in the frame.
static func home_pan(view: Vector2) -> Vector2:
	var base: Dictionary = geo("base")
	var l: float = float(base["l"])
	var r: float = float(base["r"])
	var t: float = float(base["t"])
	var tb: float = float(base["tb"])
	for c: Dictionary in CATS:
		var cg: Dictionary = geo(String(c["id"]))
		l = minf(l, float(cg["l"]))
		r = maxf(r, float(cg["r"]))
		t = minf(t, float(cg["t"]))
		tb = maxf(tb, float(cg["tb"]))
	return Vector2(view.x / 2.0 - (l + r) / 2.0, view.y / 2.0 - (t + tb) / 2.0 - OY)


#The pan that puts one block in the middle of the frame; never clamped, so an edge block lands in
#the same spot as the rest.
static func focus_pan(id: String, view: Vector2) -> Vector2:
	var c: Vector2 = block_center(id)
	return Vector2(view.x / 2.0 - c.x, view.y / 2.0 - c.y - OY)


static func clamp_pan(pan: Vector2, view: Vector2) -> Vector2:
	return Vector2(clampf(pan.x, view.x - WORLD.x - PAN_MARGIN, PAN_MARGIN),
		clampf(pan.y, view.y - WORLD.y - PAN_MARGIN, PAN_MARGIN))

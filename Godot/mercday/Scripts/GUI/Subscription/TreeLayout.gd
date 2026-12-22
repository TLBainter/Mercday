class_name TreeLayout
extends RefCounted

#Grid cells, sizes and colours of the Customize skill tree: every block and category box takes its cell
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
#Gap between a bus bar and the boxes under it.
const BAR_LIFT: float = 40.0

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


static func metrics() -> TreeMetrics:
	var m: TreeMetrics = TreeMetrics.new()
	m.cat_box = CAT_BOX
	m.gate_box = GATE_BOX
	m.line_width = LINE_WIDTH
	m.label_drop = LABEL_DROP
	m.node_stub = NODE_STUB
	m.cat_stub = CAT_STUB
	m.cat_total_drop = CAT_TOTAL_DROP
	m.pan_margin = PAN_MARGIN
	m.drag_slop = DRAG_SLOP
	m.gate_reach = 2.0 * GX
	m.bus_gap = BAR_LIFT
	return m


static func block_size(id: String) -> float:
	return BASE_BLOCK if id == "base" else BLOCK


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


#The kind a block tooltip prints: the name of the category box it belongs to.
static func cat_label(cat: String) -> String:
	var def: Dictionary = cat_def(cat)
	if not def.is_empty():
		return String(def["name"])
	var alias: String = String(CAT_ALIAS.get(cat, ""))
	if alias != "":
		return cat_label(alias)
	return cat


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

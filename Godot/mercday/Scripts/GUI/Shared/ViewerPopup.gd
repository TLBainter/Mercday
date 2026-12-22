class_name ViewerPopup extends SubWindow

#Modal host for one viewer scene over another: a SubWindow with its own frame and backdrop looks, no
#scanline and a clipped holder. The static helpers open the popup targets and skip silently
#when the target is missing.

const SCENE_PATH: String = "res://Scenes/GUI/Shared/ViewerPopup.tscn"
const FINANCE_PATH: String = "res://Scenes/GUI/Finance/FinanceViewer.tscn"
const MERC_PATH: String = "res://Scenes/GUI/Mercs/MercViewer.tscn"

const CONTRACT_WIDTH: float = 940.0
const FINANCE_WIDTH: float = 1280.0

const CONTRACT: Dictionary = {"width": CONTRACT_WIDTH}
#A settled contract shows little, so its popup takes the height of what it shows.
const COMPLETED: Dictionary = {"width": CONTRACT_WIDTH, "fit": true}
const INVEST: Dictionary = {"width": FINANCE_WIDTH}
const HIRING: Dictionary = {"width": FINANCE_WIDTH}
const MERC: Dictionary = {"width": 988.0}


#Instantiates ViewerPopup.tscn on host, sized to preset, and opens path behind an existence
#check; null when the scene is missing so a caller can fall back to the existing placeholder.
#A preset with "fit" set fits the popup height to the content.
static func show_scene(host: Node, path: String, preset: Dictionary,
		setup: Callable = Callable()) -> ViewerPopup:
	if not ResourceLoader.exists(path):
		return null
	var popup_scene: PackedScene = load(SCENE_PATH)
	var popup: ViewerPopup = popup_scene.instantiate()
	popup.content_width = float(preset.get("width", 1280.0))
	popup.free_on_close = true
	host.add_child(popup)
	popup.open(load(path), setup)
	if bool(preset.get("fit", false)):
		popup.fit_to_content()
	return popup


static func show_contract(host: Node, entry_id: int) -> ViewerPopup:
	var setup := func(node: Node) -> void: (node as ContractViewer).hide_list = true
	var settled: bool = GameState.result_of(entry_id) != null and not GameState.is_unclaimed(entry_id)
	return _open_and_call(host, "res://Scenes/GUI/Contracts/ContractViewer.tscn",
		COMPLETED if settled else CONTRACT, setup, &"select_entry", entry_id)


static func show_applicant(host: Node, applicant: ApplicantData) -> ViewerPopup:
	var setup := func(node: Node) -> void: (node as MercViewer).hide_roster = true
	return _open_and_call(host, MERC_PATH, MERC, setup, &"show_applicant", applicant)


#One roster merc with the roster column hidden; null when uid names no merc.
static func show_merc(host: Node, uid: int) -> ViewerPopup:
	if BenefitsManager.view_of(uid) == null:
		return null
	var setup := func(node: Node) -> void: (node as MercViewer).hide_roster = true
	return _open_and_call(host, MERC_PATH, MERC, setup, &"show_merc", uid)


static func show_invest(host: Node, company_id: int) -> ViewerPopup:
	var setup := func(node: Node) -> void: (node as FinanceViewer).invest_only = true
	return _open_and_call(host, FINANCE_PATH, INVEST, setup, &"open_stock", company_id)


#The View Applicants window: the Finance window on its Hiring page alone, held to one campaign.
#A fit_contract makes the page rate every applicant against that contract alone.
static func show_hiring(host: Node, campaign_id: int, fit_contract: ContractData = null) -> ViewerPopup:
	var setup := func(node: Node) -> void:
		var finance: FinanceViewer = node as FinanceViewer
		finance.hiring_only = true
		finance.fixed_campaign = campaign_id
		finance.fit_contract = fit_contract
	return show_scene(host, FINANCE_PATH, HIRING, setup)


#Opens path through show_scene, then hands arg to method on the viewer it opened.
static func _open_and_call(host: Node, path: String, preset: Dictionary, setup: Callable, method: StringName,
		arg: Variant) -> ViewerPopup:
	var popup: ViewerPopup = show_scene(host, path, preset, setup)
	if popup != null and popup.current() != null:
		popup.current().call(method, arg)
	return popup

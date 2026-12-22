@tool
class_name PoolPartPage extends PoolPage

#One roll unit's part families as a grid of PartCells with gender, pack and slot filters, All / None over the
#filtered cells, a None cell and the unit fill odds. The body page writes body_weights and has no odds or None;
#every other page writes part_weights[slot] by family. The hair pages share the hair link's odds and None.

const BODY_SLOT: String = CharacterParts.BODY_SLOT
const ALL: String = "All"
const GENDERS: Array[String] = ["All", "F", "M", "K", "U"]
const GENDER_JOIN: String = "/"
#Thumbnail member order.
const THUMB_ORDER: Array[String] = ["M", "F", "K", "U"]
const GRID_SEPARATION: int = 8
const ODDS_STEP: float = 0.05
const CLOAK_SLOT: String = "cloak1"
const PARTNER_SLOT: String = CharacterParts.CLOAK_FRONT_SLOT
const CLOAK_LONG: String = "_SV_Cloak1"
const CLOAK_SHORT: String = "_Cloak"
const ODDS_TIP: String = "Checked parts fill the slot; None sets the empty chance"
const LINK_NOTE: String = "Fill odds and None are on Hair Front"
const NONE_TIP: String = "Ticked: the empty roll with this weight. Unticked: bodies a ticked part fits always get a part."
const SORT_TEXT: String = "Sort by selected"
const BODY_GENDERS: Array[String] = ["F", "M", "K"]
const COVERAGE_WARN: Color = Color(1.0, 0.75, 0.4)
const COVERED_TEXT: String = "Ticked parts cover F, M and K bodies"
const BEARD_SLOT: String = "beard"
const BEARD_GENDERS: Array[String] = ["M"]
const BEARD_FEMALE_TIP: String = "Female bodies may roll a beard from the male beard parts. Default off."
const BEARD_KID_TIP: String = "Kid bodies may roll a beard from the male beard parts. Default off."
const AGE_ITEMS: Array[String] = ["Any", "Kid only", "Adult only"]
#AppearanceProfile.AGE_* in AGE_ITEMS order.
const AGE_VALUES: Array[String] = [AppearanceProfile.AGE_ANY, AppearanceProfile.AGE_KID, AppearanceProfile.AGE_ADULT]
const AGE_TIP: String = "Kid only always rolls the K body; Adult only never does.\n" \
	+ "The Ancestries.tsv Size 0-1 rule still forces kids."

#The tab unit: "body", a slot, a "|" group, or one slot of the hair link.
var unit: String = ""
var slots: Array[String] = []
#The roll unit whose odds and None this page shares; "" for body.
var odds_unit: String = ""

var _cells: Array[PartCell] = []
var _none: PartCell = null
var _gender: OptionButton = null
var _pack: OptionButton = null
var _slot: OptionButton = null
var _odds_check: CheckBox = null
var _odds: SpinBox = null
var _grid: HFlowContainer = null
var _coverage: Label = null
var _beard_female: CheckBox = null
var _beard_kid: CheckBox = null
var _age: OptionButton = null


func _init(page_unit: String = "") -> void:
	unit = page_unit
	if CharacterOdds.is_group(unit) or CharacterOdds.is_link(unit):
		slots = CharacterOdds.unit_slots(unit)
	else:
		slots = [unit]
	odds_unit = "" if unit == BODY_SLOT else CharacterOdds.unit_of(slots[0])


#Part cells shown by the filters; the None cell is never counted.
func visible_cells() -> Array[PartCell]:
	var out: Array[PartCell] = []
	for cell: PartCell in _cells:
		if cell.visible:
			out.append(cell)
	return out


func none_cell() -> PartCell:
	return _none


func set_gender_filter(gender: String) -> void:
	ensure_built()
	_gender.select(maxi(0, GENDERS.find(gender)))
	_filter()


func tick_filtered(on: bool) -> void:
	for cell: PartCell in visible_cells():
		cell.set_state(on, cell.weight())
		_store(cell)
	_update_controls()
	_rebalance(null)
	edited.emit()


#The page that owns the unit's odds and None: every page but body and the second slot of the hair link.
func carries_odds() -> bool:
	return not odds_unit.is_empty() and slots[0] == CharacterOdds.unit_slots(odds_unit)[0]


func _build() -> void:
	size_flags_vertical = SIZE_EXPAND_FILL
	var bar := HFlowContainer.new()
	add_child(bar)
	bar.add_child(label("Gender"))
	_gender = OptionButton.new()
	for g: String in GENDERS:
		_gender.add_item(g)
	_gender.item_selected.connect(_filter.unbind(1))
	bar.add_child(_gender)
	bar.add_child(label("Pack"))
	_pack = OptionButton.new()
	_pack.item_selected.connect(_filter.unbind(1))
	bar.add_child(_pack)
	if slots.size() > 1:
		bar.add_child(label("Slot"))
		_slot = OptionButton.new()
		_slot.add_item(ALL)
		for s: String in slots:
			_slot.add_item(s)
		_slot.item_selected.connect(_filter.unbind(1))
		bar.add_child(_slot)
	bar.add_child(button("None", tick_filtered.bind(false)))
	bar.add_child(button("All", tick_filtered.bind(true)))
	bar.add_child(button(SORT_TEXT, sort_by_selected))
	if unit == BODY_SLOT:
		bar.add_child(VSeparator.new())
		bar.add_child(label("Age"))
		_age = OptionButton.new()
		for item: String in AGE_ITEMS:
			_age.add_item(item)
		_age.tooltip_text = AGE_TIP
		_age.item_selected.connect(_on_age_selected)
		bar.add_child(_age)
	if carries_odds():
		bar.add_child(VSeparator.new())
		_odds_check = CheckBox.new()
		_odds_check.text = "Override odds"
		_odds_check.toggled.connect(_on_odds_toggled)
		bar.add_child(_odds_check)
		bar.add_child(label("Fill odds"))
		_odds = weight_box(1.0, ODDS_STEP)
		_odds.value_changed.connect(_on_odds_changed)
		bar.add_child(_odds)
	elif not odds_unit.is_empty():
		bar.add_child(VSeparator.new())
		bar.add_child(label(LINK_NOTE))
	if unit == BEARD_SLOT:
		_beard_female = CheckBox.new()
		_beard_female.text = "Allow Female"
		_beard_female.tooltip_text = BEARD_FEMALE_TIP
		_beard_female.toggled.connect(_on_beard_female_toggled)
		bar.add_child(_beard_female)
		_beard_kid = CheckBox.new()
		_beard_kid.text = "Allow Kid"
		_beard_kid.tooltip_text = BEARD_KID_TIP
		_beard_kid.toggled.connect(_on_beard_kid_toggled)
		bar.add_child(_beard_kid)
	if unit != BODY_SLOT:
		_coverage = Label.new()
		_coverage.autowrap_mode = TextServer.AUTOWRAP_OFF
		_coverage.clip_text = true
		add_child(_coverage)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(scroll)
	_grid = HFlowContainer.new()
	_grid.size_flags_horizontal = SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", GRID_SEPARATION)
	_grid.add_theme_constant_override("v_separation", GRID_SEPARATION)
	scroll.add_child(_grid)
	if carries_odds():
		_none = PartCell.new()
		_none.setup_none(slots[0])
		_none.tooltip_text = NONE_TIP
		_none.changed.connect(_on_cell)
		_grid.add_child(_none)
	var packs: Array[String] = []
	for s: String in slots:
		for entry: Dictionary in CharacterParts.families(s):
			var cell: PartCell = _family_cell(s, entry)
			cell.changed.connect(_on_cell)
			_grid.add_child(cell)
			_cells.append(cell)
			if not packs.has(cell.pack):
				packs.append(cell.pack)
	packs.sort()
	_pack.add_item(ALL)
	for pack: String in packs:
		_pack.add_item(pack)
	visibility_changed.connect(_update_controls)


func _family_cell(s: String, entry: Dictionary) -> PartCell:
	var fam: String = String(entry["family"])
	var genders: Array[String] = entry["genders"]
	var ids: Array[String] = entry["ids"]
	var thumb_gender: String = genders[0]
	for g: String in THUMB_ORDER:
		if g in genders:
			thumb_gender = g
			break
	var thumb_id: String = ids[genders.find(thumb_gender)]
	var extra: Array[String] = []
	if s == CLOAK_SLOT:
		var partner: String = CharacterParts.family_member(PARTNER_SLOT, CharacterParts.cloak_partner(fam),
			thumb_gender)
		if not partner.is_empty():
			extra.append(partner)
	var joined: String = GENDER_JOIN.join(genders)
	var caption: String = _caption(fam)
	if s == CLOAK_SLOT:
		caption = caption.replace(CLOAK_LONG, CLOAK_SHORT)
	var origin: String = ""
	for id: String in ids:
		var built_part: String = CharacterParts.built_slot(id)
		if built_part != s:
			origin = "Built in " + built_part
			break
	var cell := PartCell.new()
	cell.setup(fam, s, joined, String(entry.get("pack", "")), caption, PartCell.thumbnail(thumb_id, extra), origin)
	cell.tooltip_text = "\n".join(ids)
	return cell


#The family with its gender token removed: MZ_X_SV_Ears_p02 becomes MZ_SV_Ears_p02.
static func _caption(fam: String) -> String:
	var tokens: PackedStringArray = fam.split("_")
	if tokens.size() < 3:
		return fam
	tokens.remove_at(1)
	return "_".join(tokens)


func _load() -> void:
	var all_cells: Array[PartCell] = _cells.duplicate()
	if _none != null:
		all_cells.append(_none)
	for cell: PartCell in all_cells:
		var w: float = float(_weights(cell.slot).get(cell.part_id, 0.0))
		cell.set_state(w > 0.0, w if w > 0.0 else PartCell.DEFAULT_WEIGHT)
	if _odds != null:
		var has: bool = profile != null and profile.slot_odds.has(odds_unit)
		_odds_check.set_pressed_no_signal(has)
		_odds.set_value_no_signal(float(profile.slot_odds[odds_unit]) if has else _default_odds())
	if _beard_female != null:
		_beard_female.set_pressed_no_signal(profile != null and profile.beard_female)
	if _beard_kid != null:
		_beard_kid.set_pressed_no_signal(profile != null and profile.beard_kid)
	if _age != null:
		_age.select(maxi(0, AGE_VALUES.find(profile.body_age if profile != null else "")))
	_update_controls()
	sort_by_selected()


func _default_odds() -> float:
	return float(CharacterOdds.UNIT_ODDS.get(odds_unit, 0.0))


func _weights(s: String) -> Dictionary:
	if profile == null:
		return {}
	if s == BODY_SLOT:
		return profile.body_weights
	return profile.part_weights.get(s, {}) as Dictionary


func _write(s: String, key: String, on: bool, w: float) -> void:
	var weights: Dictionary = _weights(s)
	if on:
		weights[key] = w
	else:
		weights.erase(key)
	if s == BODY_SLOT:
		return
	if weights.is_empty():
		profile.part_weights.erase(s)
	else:
		profile.part_weights[s] = weights


#A cloak family also writes its cloak2 partner family with the same weight.
func _store(cell: PartCell) -> void:
	if profile == null:
		return
	_write(cell.slot, cell.part_id, cell.is_ticked(), cell.weight())
	if cell.slot == CLOAK_SLOT and not cell.is_none():
		var partner: String = CharacterParts.cloak_partner(cell.part_id)
		if not partner.is_empty():
			_write(PARTNER_SLOT, partner, cell.is_ticked(), cell.weight())


#True while any slot of the odds unit has a key with weight above zero, None included.
func _sets_unit() -> bool:
	if profile == null or odds_unit.is_empty():
		return false
	for s: String in CharacterOdds.unit_slots(odds_unit):
		if AppearanceProfile.has_weight(_weights(s)):
			return true
	return false


func _update_controls() -> void:
	if not built:
		return
	var sets_unit: bool = _sets_unit()
	if _odds != null:
		_odds_check.disabled = sets_unit
		_odds.editable = not sets_unit and _odds_check.button_pressed
		_odds_check.tooltip_text = ODDS_TIP if sets_unit else ""
		_odds.tooltip_text = ODDS_TIP if sets_unit else ""
	_update_coverage()


#Moves the ticked cells to the front after None, each group in build order; a tick never re-sorts.
func sort_by_selected() -> void:
	if _grid == null:
		return
	var at: int = 0
	if _none != null:
		_grid.move_child(_none, at)
		at += 1
	for ticked: bool in [true, false]:
		for cell: PartCell in _cells:
			if cell.is_ticked() == ticked:
				_grid.move_child(cell, at)
				at += 1


func cell_order() -> Array[PartCell]:
	var out: Array[PartCell] = []
	if _grid == null:
		return out
	for child: Node in _grid.get_children():
		if child is PartCell:
			out.append(child as PartCell)
	return out


#Names the body genders no ticked family fits; "" while no part but None is ticked.
func coverage_text() -> String:
	var ticked: Array[PartCell] = []
	for cell: PartCell in _cells:
		if cell.is_ticked():
			ticked.append(cell)
	if ticked.is_empty() or unit == BODY_SLOT:
		return ""
	var genders: Array[String] = _coverage_genders()
	var missing: Array[String] = []
	for g: String in genders:
		var fits: bool = false
		for cell: PartCell in ticked:
			if not CharacterParts.family_member(cell.slot, cell.part_id, g).is_empty():
				fits = true
				break
		if not fits:
			missing.append(g)
	if missing.is_empty():
		return covered_text()
	return "No ticked part fits %s bodies; they roll empty" % ", ".join(missing)


#Beards are checked on M only; F bodies roll the M parts and K bodies the K twins when their Allow box is on.
func _coverage_genders() -> Array[String]:
	return BEARD_GENDERS if unit == BEARD_SLOT else BODY_GENDERS


func covered_text() -> String:
	var genders: Array[String] = _coverage_genders()
	if genders == BODY_GENDERS:
		return COVERED_TEXT
	return "Ticked parts cover %s bodies" % ", ".join(genders)


func _update_coverage() -> void:
	if _coverage == null:
		return
	var text: String = coverage_text()
	_coverage.text = text
	_coverage.visible = not text.is_empty()
	_coverage.modulate = Color.WHITE if text == covered_text() else COVERAGE_WARN


func _on_cell(cell: PartCell) -> void:
	_store(cell)
	_update_controls()
	_rebalance(cell)
	edited.emit()


#Holds the ticked weights of this page, None included, to a total of ShareBalance.TOTAL; the moved cell keeps its
#weight unless it was just unticked or is null.
func _rebalance(moved_cell: PartCell) -> void:
	var ticked: Array[PartCell] = []
	if _none != null and _none.is_ticked():
		ticked.append(_none)
	for cell: PartCell in _cells:
		if cell.is_ticked():
			ticked.append(cell)
	var values: Array[int] = []
	for cell: PartCell in ticked:
		values.append(int(round(cell.weight())))
	var balanced: Array[int] = ShareBalance.rebalance(values, ticked.find(moved_cell))
	for i: int in range(ticked.size()):
		if balanced[i] != values[i]:
			ticked[i].set_state(true, float(balanced[i]))
			_store(ticked[i])


func _filter() -> void:
	var gender: String = _gender.get_item_text(_gender.selected)
	var pack: String = _pack.get_item_text(_pack.selected) if _pack.selected >= 0 else ALL
	var slot_pick: String = _slot.get_item_text(_slot.selected) if _slot != null and _slot.selected >= 0 else ALL
	for cell: PartCell in _cells:
		cell.visible = (gender == ALL or gender in cell.gender.split(GENDER_JOIN)) \
			and (pack == ALL or cell.pack == pack) and (slot_pick == ALL or cell.slot == slot_pick)


func _on_odds_toggled(on: bool) -> void:
	_odds.editable = on
	if profile == null:
		return
	if on:
		profile.slot_odds[odds_unit] = _odds.value
	else:
		profile.slot_odds.erase(odds_unit)
		_odds.set_value_no_signal(_default_odds())
	edited.emit()


func _on_beard_female_toggled(on: bool) -> void:
	if profile == null:
		return
	profile.beard_female = on
	edited.emit()


func _on_beard_kid_toggled(on: bool) -> void:
	if profile == null:
		return
	profile.beard_kid = on
	edited.emit()


func _on_age_selected(index: int) -> void:
	if profile == null:
		return
	profile.body_age = AGE_VALUES[index]
	edited.emit()


func _on_odds_changed(value: float) -> void:
	if profile == null or not _odds_check.button_pressed:
		return
	profile.slot_odds[odds_unit] = value
	edited.emit()

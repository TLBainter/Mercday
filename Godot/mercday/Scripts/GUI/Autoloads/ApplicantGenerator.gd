class_name ApplicantGenerator
extends RefCounted

#Rolls the applicant cards PromotionsManager posts: the merc behind each, its card fields and its fit on the open board.

var _rng: RandomNumberGenerator
#The merc behind each open applicant, by applicant id; the manager's own dictionary.
var _mercs: Dictionary
#True while the manager's draws are seeded by a pin: every stat draw of a merc then comes from _rng.
var pinned: bool = false


func _init(rng: RandomNumberGenerator, mercs: Dictionary, pin: bool = false) -> void:
	_rng = rng
	_mercs = mercs
	pinned = pin


#Rolls the merc behind an applicant; the name, level, tradition, ancestry, stats and asking rate read off it. The ask
#is stamped on the merc against the roster of this moment and stays frozen from then on.
func give_merc(applicant: ApplicantData, level: int) -> void:
	applicant.level = level
	var merc: MercenaryData = _generate_merc(level, applicant.tradition)
	applicant.ancestry = _ancestry_of(merc, applicant.id)
	if merc == null:
		return
	_mercs[applicant.id] = merc
	applicant.name = merc.merc_name
	applicant.level = ExperienceSystem.current_level(merc)
	if merc.tradition != null:
		applicant.tradition = merc.tradition.tradition_name
	for key: String in ApplicantData.STAT_KEYS:
		applicant.stats[key] = roundi(float(merc.stats.get(key, 0.0)))
	merc.salary_ask = SalarySystem.asking_salary(merc, GameState.mercs)
	applicant.ask = merc.salary_ask


#The dominant ancestry name of a rolled merc; with none rolled, a real name picked by id so no draw is spent.
static func _ancestry_of(merc: MercenaryData, id: int) -> String:
	if merc != null and merc.ancestry != null:
		return merc.ancestry.ancestry_name
	var known: Array[String] = TraitFilterDefs.ancestry_names()
	return known[id % known.size()] if not known.is_empty() else ""


func _generate_merc(level: int, tradition: String) -> MercenaryData:
	var held_level: int = MercGenerator.forced_level
	var held_tradition: String = MercGenerator.forced_tradition
	MercGenerator.forced_level = maxi(1, level)
	MercGenerator.forced_tradition = tradition
	Rng.push(_rng if pinned else null)
	var merc: MercenaryData = MercGenerator.generate(GameState.mercs.size())
	Rng.pop()
	MercGenerator.forced_level = held_level
	MercGenerator.forced_tradition = held_tradition
	return merc


static func matches(applicant: ApplicantData, filters: Dictionary, defs: Array[Dictionary],
		ent: Dictionary) -> bool:
	for def: Dictionary in defs:
		if TraitFilterDefs.locked(def, ent):
			continue
		var want: Variant = filter_value(filters, StringName(def["key"]))
		if not TraitFilterDefs.active(def, want):
			continue
		var have: Variant = _value_of(applicant, String(def["field"]))
		var kind: String = String(def["kind"])
		if kind == TraitFilterDefs.KIND_SLIDER2 or kind == TraitFilterDefs.KIND_RANGE:
			var pair: Array = want
			if float(have) < float(pair[0]) or float(have) > float(pair[1]):
				return false
		elif kind == TraitFilterDefs.KIND_MIN:
			if float(have) < float(want):
				return false
		elif not _any_match(have, want):
			return false
	return true


#A chip row passes when the applicant carries any one of the picked values.
static func _any_match(have: Variant, want: Variant) -> bool:
	var picks: Array = want if want is Array else [want]
	var mine: Array = have if have is Array else [have]
	for pick: Variant in picks:
		if mine.has(pick):
			return true
	return false


#A filter set written with plain string keys reads the same as one written with StringNames.
static func filter_value(filters: Dictionary, key: StringName) -> Variant:
	if filters.has(key):
		return filters[key]
	var text: String = String(key)
	return filters[text] if filters.has(text) else null


static func _value_of(applicant: ApplicantData, field: String) -> Variant:
	if field == "":
		return null
	if field.begins_with(TraitFilterDefs.STAT_PREFIX):
		return applicant.stat(field.substr(TraitFilterDefs.STAT_PREFIX.length()))
	return applicant.get(field)


#Guild Opinion for the pool: the roster's opinions of the guild beside the clients' satisfaction, 0..1.
static func hire_opinion() -> float:
	var opinions: Array[int] = []
	for merc: MercenaryData in GameState.mercs:
		if merc != null and int(GameState.merc_status(merc)["status"]) != GuiTypes.MercStatus.DEAD:
			opinions.append(merc.guild_opinion)
	var satisfactions: Array[int] = []
	for id: int in IssuerOpinion.ids():
		satisfactions.append(IssuerOpinion.satisfaction(id))
	return HirePool.overall_opinion(opinions, satisfactions)


#The level centre of the live roster, weighted as the contract round weighs it.
static func hire_level_centre() -> float:
	var living: Array[MercenaryData] = []
	var available: Array[MercenaryData] = []
	var resting: Array[MercenaryData] = []
	for merc: MercenaryData in GameState.mercs:
		if merc == null:
			continue
		var status: int = int(GameState.merc_status(merc)["status"])
		if status != GuiTypes.MercStatus.DEAD:
			living.append(merc)
		if status == GuiTypes.MercStatus.AVAILABLE:
			available.append(merc)
		elif status == GuiTypes.MercStatus.RESTING:
			resting.append(merc)
	return GenLevel.centre(living, available, resting)


#The available roster's odds on every open contract, built once per pool pass for HirePool.fit_against.
static func fit_standing() -> Array[Dictionary]:
	return HirePool.standing(_fit_targets(), _fit_available())


#Every open contract on the board: a new merc is scored against each.
static func _fit_targets() -> Array[ContractData]:
	var open: Array[ContractData] = []
	if GameState.board != null:
		for entry: BoardEntry in GameState.board.available():
			if entry != null and entry.contract != null:
				open.append(entry.contract)
	return open


#The fit standing of one contract alone, for a page that rates applicants against it; empty for no contract.
static func standing_for(contract: ContractData) -> Array[Dictionary]:
	if contract == null:
		return []
	var free: Array[MercenaryData] = _fit_available()
	return HirePool.standing([contract], free, HirePool.standing_seed(contract, free))


#The roster mercs free to take a contract now: status Available and on no running contract.
static func _fit_available() -> Array[MercenaryData]:
	var busy: Array[int] = GameState.busy_uids()
	var out: Array[MercenaryData] = []
	for view: MercView in GameState.roster:
		if view.merc != null and view.status == GuiTypes.MercStatus.AVAILABLE and not busy.has(view.uid):
			out.append(view.merc)
	return out


#Draws draws candidates under one id and keeps the best fit; the first candidate wins a tie.
func draw_card(id: int, draws: int, filters: Dictionary, applied: Array[String],
		standing: Array[Dictionary]) -> ApplicantData:
	var level: int = HirePool.level_for(hire_level_centre(), _rng)
	var best: ApplicantData = null
	var best_merc: MercenaryData = null
	for _i: int in maxi(1, draws):
		var card: ApplicantData = _candidate(id, level, filters, applied, standing)
		if best == null or card.fit > best.fit:
			best = card
			best_merc = _mercs.get(card.id, null) as MercenaryData
	if best_merc != null:
		_mercs[id] = best_merc
	else:
		_mercs.erase(id)
	return best


#One candidate card: tradition forced from an applied filter, the merc re-drawn up to FILTER_TRIES times until the
#applied filters pass, the merc-read fields from the merc and the placeholder fields as _rng picks.
func _candidate(id: int, level: int, filters: Dictionary, applied: Array[String],
		standing: Array[Dictionary]) -> ApplicantData:
	var bound: Dictionary = {}
	for key: String in applied:
		var want: Variant = filter_value(filters, StringName(key))
		if want != null:
			bound[StringName(key)] = want
	var defs: Array[Dictionary] = TraitFilterDefs.merc_defs(false)
	var ent: Dictionary = SubscriptionManager.entitlements()
	var card: ApplicantData = null
	for _try: int in HirePool.FILTER_TRIES:
		card = ApplicantData.new()
		card.id = id
		card.tradition = _pick_tradition(bound.get(&"tradition", null))
		give_merc(card, level)
		if bound.is_empty() or matches(card, bound, defs, ent):
			break
	var merc: MercenaryData = _mercs.get(card.id, null) as MercenaryData
	if merc != null:
		card.rarity = ApplicantData.RARITIES[clampi(SalarySystem.rarity_score(merc), 0, ApplicantData.RARITIES.size() - 1)]
		card.uniq = float(SalarySystem.need_score(merc, GameState.mercs))
		card.fit = HirePool.fit_against(merc, standing)
	card.bloodline = _pick_name("Bloodline", TraitFilterDefs.BLOODLINE_COUNT)
	card.heritage = _pick_name("Heritage", TraitFilterDefs.HERITAGE_COUNT)
	card.criminality = _pick_name("Criminality", TraitFilterDefs.CRIMINALITY_COUNT)
	card.age = _rng.randi_range(int(TraitFilterDefs.AGE_MIN), int(TraitFilterDefs.AGE_MAX))
	card.tools = _one(_pick_name("Tool", TraitFilterDefs.TOOL_COUNT))
	card.knowledges = _one(_pick_name("Knowledge", TraitFilterDefs.KNOWLEDGE_COUNT))
	return card


#A tradition from the applied filter's allowed set, else from every tradition.
func _pick_tradition(allowed: Variant) -> String:
	var pool: Array[String] = []
	if allowed is Array:
		for entry: Variant in allowed:
			pool.append(String(entry))
	elif allowed != null and String(allowed) != "":
		pool.append(String(allowed))
	if pool.is_empty():
		pool = TraitFilterDefs.traditions()
	return pool[_rng.randi_range(0, pool.size() - 1)]


func _pick_name(prefix: String, count: int) -> String:
	return TraitFilterDefs.name_at(prefix, _rng.randi_range(0, maxi(1, count) - 1))


#One option as the single entry list a trait field holds.
static func _one(value: String) -> Array[String]:
	var out: Array[String] = [value]
	return out

class_name HirePool
#The weekly hire pool and job posting numbers: pool size, card levels, fit against the available roster, the pro-rated
#first pay. The roster side of fit is a standing built once per pool pass; each candidate extends its models.

const OPINION_W_MERC: float = 0.5
const OPINION_W_CLIENT: float = 0.5
const POOL_MIN: int = 1
const POOL_OPEN_SEAT_FACTOR: int = 2
const POOL_SEAT_CAP_DIVISOR: int = 2
const POOL_START: int = 3
const LEVEL_LO: float = 0.25
const LEVEL_PEAK: float = 0.70
const LEVEL_HI: float = 1.15
const QUALITY_DRAWS_MIN: int = 1
const QUALITY_DRAWS_MAX: int = 3
const REFRESH_WEEKDAY: int = 1
const FILTER_TRIES: int = 4
const NEUTRAL_OPINION: float = 0.5
const SATISFACTION_MAX: float = 100.0
const FIT_BELOW: float = 0.0
const FIT_EQUAL: float = 3.0
const FIT_ABOVE: float = 5.0


#Merc opinions run SalarySystem.OPINION_MIN..OPINION_MAX, client satisfactions 0..100; an empty side cedes its weight.
static func overall_opinion(merc_opinions: Array[int], satisfactions: Array[int]) -> float:
	var span: float = float(SalarySystem.OPINION_MAX - SalarySystem.OPINION_MIN)
	var merc_side: float = -1.0
	if not merc_opinions.is_empty():
		var sum: float = 0.0
		for o: int in merc_opinions:
			sum += clampf(float(o - SalarySystem.OPINION_MIN) / span, 0.0, 1.0)
		merc_side = sum / merc_opinions.size()
	var client_side: float = -1.0
	if not satisfactions.is_empty():
		var total: float = 0.0
		for s: int in satisfactions:
			total += clampf(float(s) / SATISFACTION_MAX, 0.0, 1.0)
		client_side = total / satisfactions.size()
	if merc_side < 0.0 and client_side < 0.0:
		return NEUTRAL_OPINION
	if merc_side < 0.0:
		return client_side
	if client_side < 0.0:
		return merc_side
	return (merc_side * OPINION_W_MERC + client_side * OPINION_W_CLIENT) / (OPINION_W_MERC + OPINION_W_CLIENT)


static func pool_cap(open_seats: int, seat_cap: int) -> int:
	return maxi(POOL_MIN, POOL_OPEN_SEAT_FACTOR * open_seats + int(seat_cap / float(POOL_SEAT_CAP_DIVISOR)))


static func pool_size(opinion: float, cap: int) -> int:
	var top: int = maxi(POOL_MIN, cap)
	return clampi(roundi(lerpf(float(POOL_MIN), float(top), clampf(opinion, 0.0, 1.0))), POOL_MIN, top)


static func quality_draws(opinion: float) -> int:
	var t: float = clampf(opinion, 0.0, 1.0)
	return clampi(roundi(lerpf(float(QUALITY_DRAWS_MIN), float(QUALITY_DRAWS_MAX), t)), QUALITY_DRAWS_MIN,
		QUALITY_DRAWS_MAX)


static func level_for(centre: float, rng: RandomNumberGenerator) -> int:
	var c: float = maxf(centre, 0.0)
	var level: float = GenLevel.triangular(c * LEVEL_LO, c * LEVEL_PEAK, c * LEVEL_HI, rng)
	return clampi(roundi(level), 1, GenConstants.LEVEL_CAP)


#Per open contract the merc's solo odds against each available merc's: below 0, equal 3, above 5, meaned over
#the available mercs (the applicant's own odds stars with none); fit is the half-star mean over the contracts, 0 with none.
static func fit(merc: MercenaryData, contracts: Array[ContractData], available: Array[MercenaryData] = []) -> float:
	if contracts.is_empty() or merc == null:
		return 0.0
	var others: Array[MercenaryData] = []
	for m: MercenaryData in available:
		if m != null and m.merc_uid != merc.merc_uid:
			others.append(m)
	return fit_against(merc, standing(contracts, others))


#One row per open contract: the model prepared on the available mercs and each one's solo odds in it.
#Built once per pool pass; every candidate is then priced against it by fit_against.
static func standing(contracts: Array[ContractData], available: Array[MercenaryData]) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for c: ContractData in contracts:
		var model: OddsModel = OddsEstimator.prepare(c, available)
		var others: Array[int] = []
		var solo: Array[int] = [0]
		for m: MercenaryData in available:
			if m != null and not m.is_dead:
				solo[0] = m.merc_uid
				others.append(OddsEstimator.odds(model, solo))
		rows.append({"contract": c, "model": model, "others": others})
	return rows


static func fit_against(merc: MercenaryData, rows: Array[Dictionary]) -> float:
	if rows.is_empty() or merc == null:
		return 0.0
	var solo: Array[int] = [merc.merc_uid]
	var sum: float = 0.0
	for row: Dictionary in rows:
		var others: Array[int] = row["others"]
		var own: int = OddsEstimator.odds(_model_for(merc, row), solo)
		if others.is_empty():
			sum += MatchScore.odds_stars(own / 100.0)
			continue
		var total: float = 0.0
		for theirs: int in others:
			total += FIT_ABOVE if own > theirs else (FIT_EQUAL if own == theirs else FIT_BELOW)
		sum += total / others.size()
	return GuiTypes.snap_half(sum / rows.size())


#The row's model with merc added; a model prepared on no live merc rolled no events, so merc is priced as a
#one-merc team the way Dispatch prices it on a roster of one, prepared once per row and applicant.
static func _model_for(merc: MercenaryData, row: Dictionary) -> OddsModel:
	var model: OddsModel = row["model"] as OddsModel
	if model != null and not model.events.is_empty():
		OddsEstimator.extend(model, merc)
		return model
	var solo: Dictionary = row.get_or_add("solo", {})
	if not solo.has(merc.merc_uid):
		solo[merc.merc_uid] = solo_model(row["contract"] as ContractData, merc)
	return solo[merc.merc_uid] as OddsModel


#OddsEstimator.prepare for merc alone, its field rolled from a seed of the (merc, contract) pair: the global
#stream is untouched and Hire and Dispatch roll the same field for the pair.
static func solo_model(contract: ContractData, merc: MercenaryData) -> OddsModel:
	var model := OddsModel.new()
	model.rng = RandomNumberGenerator.new()
	model.rng.seed = pair_seed(contract, merc)
	model.contract = contract
	if contract == null or merc == null:
		return model
	var team: Array[MercenaryData] = [merc]
	Rng.push(model.rng)
	OddsEstimator._fill(model, contract, team)
	Rng.pop()
	return model


static func pair_seed(contract: ContractData, merc: MercenaryData) -> int:
	var uid: int = merc.merc_uid if merc != null else 0
	var cid: int = contract.get_instance_id() if contract != null else 0
	return hash([uid, cid])


static func is_refresh_day(date: Dictionary) -> bool:
	return int(date.get("weekday", -1)) == REFRESH_WEEKDAY


static func hire_charge(salary: int, days_to_payday: int, month_days: int) -> int:
	if days_to_payday <= 0 or salary <= 0:
		return 0
	if month_days <= 0:
		return salary
	return mini(salary, ceili(float(salary) * days_to_payday / month_days))


static func job_quality(opinion: float, match_pct: float) -> float:
	return GenQuality.promo_lift(opinion, match_pct)

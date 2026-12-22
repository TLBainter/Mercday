class_name DispatchGate extends RefCounted

#Per-merc refusals at dispatch: a merc whose dispatch:min_odds rule sits above the team odds in whole percent refuses
#the send. Local postings (the Help rows among them) and sends made while onboarding runs are exempt.

const REASON_FORMAT: String = "%s refuses: odds under %d%%"


#Each refusing merc of team as {uid, reason}, read at the odds the run carries; empty when the send may go.
static func refusals(entry: BoardEntry, run: ActiveRun, team: Array) -> Array[Dictionary]:
	var contract: ContractData = entry.contract if entry != null else null
	return for_odds(contract, run.odds if run != null else 0, team)


#Each refusing merc of team at odds for a send on contract, as {uid, reason}.
static func for_odds(contract: ContractData, odds: int, team: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if exempt(contract):
		return out
	for merc: Variant in team:
		if not (merc is MercenaryData):
			continue
		var rule: int = (merc as MercenaryData).dispatch_min_odds
		if rule > 0 and odds < rule:
			out.append({"uid": (merc as MercenaryData).merc_uid, "reason": reason(merc as MercenaryData)})
	return out


static func exempt(contract: ContractData) -> bool:
	return (contract != null and contract.local) or Onboarding.active()


static func reason(merc: MercenaryData) -> String:
	return REASON_FORMAT % [merc.merc_name, merc.dispatch_min_odds]

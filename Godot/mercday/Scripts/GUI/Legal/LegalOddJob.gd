class_name LegalOddJob

#The Odd Job window's config for one fine or one captured merc: the title, the facts, the odds,
#the wording and the crew pool. The viewer opens the window with it and files the sent job.

const ODDS_LABEL: String = "Success Odds"
const PICK_DESC: String = "Sorted by best fit for this Odd Job."
const TIP_KIND: String = "Odd Job"
const FINE_TIP: String = "Send a crew to argue this fine down."
const CAPTURE_TIP: String = "Send a crew to break this merc out."
const FINE_OUTCOME: String = "Win and the fine is halved. Lose and it grows by a quarter."
const CAPTURE_OUTCOME: String = "Win and the merc walks free. Lose and the bail rises by half."
const RENEGOTIATE_SEND: String = "Renegotiate"
const BREAKOUT_SEND: String = "Break Out"
const RENEGOTIATE_TITLE: String = "Renegotiate Fine"
const BREAKOUT_TITLE: String = "Break Out"
const BOOST_TEXT: String = "Advisory Counsel: +%d%% per merc"
const ODD_BENEFIT: String = "odd"


static func config(kind: StringName, id: int) -> Dictionary:
	var fine_case: bool = kind == LegalManager.TARGET_FINE
	var verb: StringName = verb_of(kind)
	return {
		"title": _title(kind, id),
		"facts": _facts(kind, id),
		"odds": func(team: Array) -> int: return LegalManager.odd_job_odds(team.size(), verb),
		"odds_label": ODDS_LABEL,
		"send_label": RENEGOTIATE_SEND if fine_case else BREAKOUT_SEND,
		"money": GameState.bank_notes,
		"boost_text": _boost_text(fine_case),
		"outcome_text": FINE_OUTCOME if fine_case else CAPTURE_OUTCOME,
		"max_mercs": LegalManager.odd_job_slots(),
		"candidates": CrewCandidates.from_roster(LegalStyle.fit_of, GameState.busy_uids()),
		"default_pay": BenefitsManager.benefit(ODD_BENEFIT),
		"tip_kind": TIP_KIND,
		"tip_text": FINE_TIP if fine_case else CAPTURE_TIP,
		"pick_desc": PICK_DESC,
	}


static func verb_of(kind: StringName) -> StringName:
	if kind == LegalManager.TARGET_FINE:
		return LegalManager.JOB_RENEGOTIATE
	return LegalManager.JOB_BREAKOUT


static func _title(kind: StringName, id: int) -> String:
	if kind == LegalManager.TARGET_FINE:
		return RENEGOTIATE_TITLE
	var c: CaptureData = LegalManager.capture(id)
	if c == null:
		return BREAKOUT_TITLE
	return BREAKOUT_TITLE + LegalManager.LABEL_JOIN + LegalStyle.merc_name(c.merc_uid)


static func _facts(kind: StringName, id: int) -> Array:
	var out: Array = []
	var today: int = GameState.day()
	var span: String = GuiDates.days_text(LegalManager.JOB_DAYS)
	if kind == LegalManager.TARGET_FINE:
		var f: FineData = LegalManager.fine(id)
		if f == null:
			return out
		out.append({"label": "Location", "value": LegalStyle.location_name(f.location_id)})
		out.append({"label": "Crime", "value": f.crime})
		var due: int = LegalManager.fine_due(f)
		out.append({"label": "Total Due", "value": TransactionData.grouped(due),
			"color": GuiColors.CREAM if GameState.can_afford(due) else GuiColors.RED})
		out.append({"label": "Duration", "value": span})
		return out
	var c: CaptureData = LegalManager.capture(id)
	if c == null:
		return out
	out.append({"label": "Held At", "value": LegalStyle.location_name(c.location_id)})
	out.append({"label": "Crime", "value": c.crime})
	out.append({"label": "Time Remaining", "value": GuiDates.days_text(c.remaining(today)),
		"color": GuiColors.AMBER})
	out.append({"label": "Duration", "value": span})
	return out


#Counsel only helps the talking job, so the boost line stays off a break out.
static func _boost_text(fine_case: bool) -> String:
	if not fine_case:
		return ""
	var pct: int = LegalManager.counsel_pct()
	return BOOST_TEXT % pct if pct > 0 else ""

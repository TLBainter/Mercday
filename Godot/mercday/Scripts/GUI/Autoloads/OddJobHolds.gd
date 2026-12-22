class_name OddJobHolds
extends RefCounted

#The Odd Job away rows PromotionsManager writes for its campaign crews and counter-offer teams.

#The flag only guards re-entry.
const SAVE_SKIP: Array[StringName] = [&"_restoring"]

#True while this helper writes away rows itself: set_away and clear_away both emit roster_changed, which calls the
#manager again. A crew coming home must not be sent straight back out by the restore that signal runs.
var _restoring: bool = false
#The away rows this helper put in GameState, by merc uid. clear_away_rows() clears these and no other.
var _away_uids: Dictionary = {}


#The crew of a Word of Mouth campaign is out spreading the word until the campaign ends.
func crew_away(campaign: CampaignData) -> void:
	if campaign == null or campaign.crew.is_empty():
		return
	if not CampaignTypeDefs.is_crew_paid(campaign.type_key):
		return
	send_away(campaign.crew, _until_day(campaign))


#The last day a crew-paid campaign holds its crew, or -1 when an Infinite one holds it for good.
static func _until_day(campaign: CampaignData) -> int:
	return -1 if campaign.infinite else campaign.end_day()


#Marks a crew away on the Odd Job status until a day; a day under zero has no end. A uid the
#roster does not hold is left alone, so no phantom row reaches the registry.
func send_away(team: Array[int], until_day: int) -> void:
	for uid: int in team:
		if GameState.merc_by_uid(uid) == null:
			continue
		if not _free_for_hold(uid):
			continue
		_hold_away(uid, until_day)


func _hold_away(uid: int, until_day: int) -> void:
	var until: int = -1
	if until_day >= 0:
		until = until_day * CampaignClock.MINUTES_PER_DAY
	if GameState.set_away(uid, GuiTypes.MercStatus.ODD_JOB, until):
		_away_uids[uid] = true


#A hold another manager wrote is never overwritten: only a merc the guild still has, or one of
#this helper's own Odd Job rows, takes a new end day.
func _free_for_hold(uid: int) -> bool:
	var status: int = GameState.away_status(uid)
	if status == -1:
		return true
	return _away_uids.has(uid) and status == GuiTypes.MercStatus.ODD_JOB


#True when one uid of a crew the roster knows cannot be sent anywhere right now.
static func holds_busy_merc(team: Array[int]) -> bool:
	if team.is_empty():
		return false
	var busy: Array[int] = GameState.busy_uids()
	for uid: int in team:
		if GameState.merc_by_uid(uid) == null:
			continue
		if busy.has(uid):
			return true
	return false


#Brings back only the mercs this helper sent away.
func bring_home(team: Array[int]) -> void:
	var was_writing: bool = _restoring
	_restoring = true
	for uid: int in team:
		if not _away_uids.has(uid):
			continue
		if GameState.away_status(uid) != GuiTypes.MercStatus.ODD_JOB:
			continue
		_away_uids.erase(uid)
		GameState.clear_away(uid)
	_restoring = was_writing


func clear_away_rows() -> void:
	for uid: int in _away_uids.keys():
		if GameState.away_status(int(uid)) == GuiTypes.MercStatus.ODD_JOB:
			GameState.clear_away(int(uid))
	_away_uids.clear()


#Puts back the Odd Job rows this helper owns. The away registry is emptied by a new game, so the
#cards would name crew mercs the roster shows as free.
func restore(campaigns: Array[CampaignData], applicants: Array[ApplicantData], today: int) -> void:
	if _restoring:
		return
	_restoring = true
	for uid: int in _away_uids.keys():
		if GameState.away_status(int(uid)) != GuiTypes.MercStatus.ODD_JOB:
			_away_uids.erase(uid)
	for campaign: CampaignData in campaigns:
		if campaign.crew.is_empty() or not CampaignTypeDefs.is_crew_paid(campaign.type_key):
			continue
		if campaign.is_concluded(today):
			continue
		var until_day: int = _until_day(campaign)
		for uid: int in campaign.crew:
			_restore_one(uid, until_day)
	for applicant: ApplicantData in applicants:
		if applicant.status != ApplicantData.STATUS_COUNTERED:
			continue
		for uid: int in applicant.counter_team:
			_restore_one(uid, applicant.counter_day + PromotionsManager.COUNTER_DAYS)
	_restoring = false


#One hold, written only for a merc the roster holds and the guild is not already missing.
func _restore_one(uid: int, until_day: int) -> void:
	if GameState.merc_by_uid(uid) == null:
		return
	if GameState.away_status(uid) != -1:
		return
	_hold_away(uid, until_day)

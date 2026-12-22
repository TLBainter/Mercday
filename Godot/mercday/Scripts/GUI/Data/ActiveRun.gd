class_name ActiveRun extends Resource

#What the Dispatch Window agreed to: the crew, the travel choice, the money and the odds shown.
#GameState keeps one per active board entry.

const SAVE_SKIP: Array[StringName] = []

@export var hours: float = 0.0
@export var reward: int = 0
@export var travel_cost: int = 0
@export var odds: int = 0
@export var team: Array[TeamMember] = []
@export var travel_mode: String = ""
@export var return_mode: String = "foot"
@export var dispatched_minute: int = -1
@export var entry_id: int = -1
#The minute the team leaves: the dispatch minute by day, the next 6:00 for a night dispatch.
@export var depart_minute: int = -1
#True while the run holds one of the guild's airships.
@export var airship_out: bool = false
#Where that airship is (AirshipTimeline.State), the image px it sets down at, the minute that state began and the
#minute a run with no return flight lets it go (-1 while it waits for the run to settle). A save without them loads
#with no airship.
@export var air_state: int = AirshipTimeline.State.HOME
@export var air_dock: Vector2 = Vector2(-1, -1)
@export var air_since: int = -1
@export var air_free_minute: int = -1
#Exact minutes of the leg out, the work and the leg home, set when the party departs; 0 legs mean not yet known.
@export var out_minutes: int = 0
@export var work_minutes: int = 0
@export var back_minutes: int = 0
#True when the party walks as exempt from climbing (PartyPace.exempt), fixed at activation for both legs.
@export var foot_exempt: bool = false
#Legs of the trip out and of the trip home (RouteMeasure leg dictionaries); empty for a trip without legs.
@export var out_legs: Array[Dictionary] = []
@export var back_legs: Array[Dictionary] = []
#The Dispatch window's prepared odds model, kept so departure can re-price the same field.
var model: OddsModel = null


func uids() -> Array[int]:
	var out: Array[int] = []
	for member: TeamMember in team:
		if member != null:
			out.append(member.merc_uid)
	return out


#The minute the run pays out: its departure (else its dispatch, else now) plus its exact legs and work once they
#are known, else plus its hours.
func return_minute() -> int:
	var start: int = depart_minute if depart_minute >= 0 else dispatched_minute
	if start < 0:
		start = CampaignClock.now()
	if out_minutes > 0 or back_minutes > 0:
		return start + out_minutes + work_minutes + back_minutes
	return start + int(hours * 60.0)


func leader_uid() -> int:
	for member: TeamMember in team:
		if member != null and member.role == ContractResultData.ROLE_LEADER:
			return member.merc_uid
	return 0

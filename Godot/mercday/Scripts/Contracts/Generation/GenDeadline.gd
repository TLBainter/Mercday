class_name GenDeadline
#Deadline of a posting: expected travel plus completion, slack by quality and issuer face, and the urgency tier.


#One-way travel by the mode plus the work once there.
static func expected_minutes(mode_key: String, km: int, completion_minutes: int) -> int:
	return Reachability.base_minutes(mode_key, km) + completion_minutes


#Local rows take LOCAL_SLACK_LO_H to LOCAL_SLACK_HI_H hours by quality in place of a share of expected.
static func slack_minutes(expected: int, q: float, face: int, local: bool = false) -> int:
	var hour: int = CampaignClock.MINUTES_PER_HOUR
	var base: int = roundi(float(expected) * lerpf(GenConstants.SLACK_LO, GenConstants.SLACK_HI, q))
	if local:
		base = roundi(lerpf(float(GenConstants.LOCAL_SLACK_LO_H), float(GenConstants.LOCAL_SLACK_HI_H), q) * hour)
	var floor_h: int = GenConstants.LOCAL_DEADLINE_MIN_H if local else GenConstants.DEADLINE_MIN_H
	return maxi(base + GenConstants.SLACK_OPINION_H * hour * maxi(0, face), floor_h * hour)


#A team leaving as late as now plus the slack still makes it: travel walks the field clock as Reachability does.
static func deadline(now: int, mode_key: String, km: int, completion_minutes: int, slack: int) -> int:
	return deadline_from(now, Reachability.base_minutes(mode_key, km), completion_minutes, slack)


static func deadline_from(now: int, travel_minutes: int, completion_minutes: int, slack: int) -> int:
	var depart: int = Reachability.departure_minute(now + slack)
	return Reachability.arrival_minute(depart, travel_minutes) + completion_minutes


#2 under URGENT_H hours of slack, 1 under SOON_H, else 0.
static func urgency(slack: int) -> int:
	if slack < GenConstants.URGENT_H * CampaignClock.MINUTES_PER_HOUR:
		return 2
	if slack < GenConstants.SOON_H * CampaignClock.MINUTES_PER_HOUR:
		return 1
	return 0

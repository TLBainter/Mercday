class_name Reachability

#Whether a posting can still be reached before its deadline by each travel mode, and which modes a venture may use.

const CARAVAN_MIN_KM: int = 15
const HORSE_MIN_KM: int = 22
const TRAIN_MIN_KM: int = 60
const AIRSHIP_MIN_KM: int = 125
const TELEPORT_MIN_KM: int = 125
const DEFAULT_COMPLETION_MINUTES: int = 480
const WARNING_MINUTES: int = 1440
const FOOT: String = "foot"
const TELEPORT: String = "teleport"
#mode_minutes key of the foot leg home, measured from the site back to the hall; equals back_key(FOOT).
const FOOT_BACK: String = "foot_back"
#mode_minutes keys of the foot legs out and home measured with the gates open at posting time, and those gate bits.
const FOOT_GATED: String = "foot_gated"
const FOOT_BACK_GATED: String = "foot_back_gated"
const GATE_BITS: String = "gate_bits"
#Every travel mode key, in GuiTypes.TRAVEL_MODES order.
const MODES: Array[String] = ["foot", "caravan", "horse", "train", "airship", "teleport"]


#One leg in minutes, as dispatch prices it; an unknown mode takes the flat default.
static func base_minutes(mode_key: String, km: int) -> int:
	var mode: Dictionary = GuiTypes.travel_mode(mode_key)
	if mode.is_empty():
		return CampaignClock.TRAVEL_MINUTES
	var per_day: float = float(mode["km_per_day"])
	if per_day <= 0.0:
		return 0
	return int(ceil(float(km) / per_day * float(CampaignClock.MINUTES_PER_DAY)))


#One-way minutes of this entry by the mode: its route minutes when it has them (-1 not offered), else the km fallback.
#exempt reprices a foot route (exempt_foot_minutes) or a chained trip (exempt_trip_minutes) for a party exempt from
#climbing.
static func entry_minutes(entry: BoardEntry, mode_key: String, exempt: bool = false) -> int:
	if entry == null:
		return base_minutes(mode_key, 0)
	var key: String = foot_key(entry, false) if mode_key == FOOT else mode_key
	if entry.mode_minutes.has(key):
		var stored: int = int(entry.mode_minutes[key])
		if exempt and stored >= 0:
			return _exempt_minutes(entry, mode_key, false, stored)
		return stored
	return base_minutes(mode_key, entry.distance_km)


#The foot leg out (or home when back) for a party exempt from climbing: the memoized normal route between the foot trip
#start and the posting point with its legs repriced for the class, never above the stored normal minutes; the stored minutes
#when the entry has no point or the route fails. The route is measured under the gate bits of the key foot_key reads:
#the stamped bits for the gated key, every gate closed for the other.
static func exempt_foot_minutes(entry: BoardEntry, back: bool, stored: int) -> int:
	if entry == null or entry.resolved_location == null:
		return stored
	var site: Vector2 = entry.resolved_location.img_px
	var home: Vector2 = LocationPoint.trip_start(site, FOOT)
	var gated: bool = foot_key(entry, back) != (FOOT_BACK if back else FOOT)
	var gates: int = int(entry.mode_minutes[GATE_BITS]) if gated else 0
	var res: Dictionary = RouteMeasure.measure(site, home, FOOT, false, gates) if back \
		else RouteMeasure.measure(home, site, FOOT, false, gates)
	if not bool(res.get("ok", false)):
		return stored
	return mini(stored, RouteMeasure.exempt_minutes(res))


#The chained trip of mode_key out (or home when back) for a party exempt from climbing: the out or back total of the
#memoized exempt trip (GenPosting.chain_trip), never above the stored normal minutes; the stored minutes when the entry
#has no point or the trip is not ok.
static func exempt_trip_minutes(entry: BoardEntry, mode_key: String, back: bool, stored: int) -> int:
	if entry == null or entry.resolved_location == null:
		return stored
	var trip: Dictionary = GenPosting.chain_trip(entry, mode_key, true)
	if trip.is_empty() or not bool((trip["out"] as Dictionary).get("ok", false)):
		return stored
	var side: Dictionary = trip["back" if back else "out"]
	if not bool(side.get("ok", false)):
		return stored
	return mini(stored, int(side.get("minutes", stored)))


#The exempt minutes of one side: foot by exempt_foot_minutes, a chained mode by exempt_trip_minutes, else stored.
static func _exempt_minutes(entry: BoardEntry, mode_key: String, back: bool, stored: int) -> int:
	if mode_key == FOOT:
		return exempt_foot_minutes(entry, back, stored)
	if TripPlanner.has_mode(mode_key):
		return exempt_trip_minutes(entry, mode_key, back, stored)
	return stored


#The stored foot route minutes out, or -1 when the entry holds no foot route or the route failed.
static func foot_route_minutes(entry: BoardEntry) -> int:
	if entry == null or not entry.mode_minutes.has(FOOT):
		return -1
	return int(entry.mode_minutes[foot_key(entry, false)])


#mode_minutes key a foot read of entry takes, out or home when back: the gated key when the entry stamped gate bits
#equal to MapWallGates.bits() and holds that key, else the key measured with every gate closed.
static func foot_key(entry: BoardEntry, back: bool) -> String:
	var key: String = FOOT_BACK if back else FOOT
	if entry == null or not entry.mode_minutes.has(GATE_BITS):
		return key
	if int(entry.mode_minutes[GATE_BITS]) != MapWallGates.bits():
		return key
	var gated: String = FOOT_BACK_GATED if back else FOOT_GATED
	return gated if entry.mode_minutes.has(gated) else key


#The stored foot route minutes home, or -1 when the entry holds no foot route or the route failed.
static func foot_route_back_minutes(entry: BoardEntry) -> int:
	if foot_route_minutes(entry) < 0:
		return -1
	return entry_back_minutes(entry, FOOT)


#mode_minutes key of the leg home of mode_key.
static func back_key(mode_key: String) -> String:
	return mode_key + "_back"


#Minutes of the leg home by the mode: the stored back leg when the entry holds one, else the one-way minutes. Foot and
#chained modes are repriced for an exempt party.
static func entry_back_minutes(entry: BoardEntry, mode_key: String, exempt: bool = false) -> int:
	var key: String = foot_key(entry, true) if mode_key == FOOT else back_key(mode_key)
	if entry != null and entry.mode_minutes.has(key):
		var stored: int = int(entry.mode_minutes[key])
		if exempt and stored >= 0:
			return _exempt_minutes(entry, mode_key, true, stored)
		return stored
	return entry_minutes(entry, mode_key, exempt)


#A night order waits for the 6:00 wake, as the dispatch queue does.
static func departure_minute(now: int) -> int:
	if ContractScheduler.is_night_minute(now):
		return ContractScheduler.next_wake_minute(now)
	return now


#Walks the field clock like ContractScheduler: travel halts at 22:00 and resumes when the camp breaks.
static func arrival_minute(depart: int, minutes: int) -> int:
	var t: int = depart
	var left: int = maxi(0, minutes)
	while left > 0:
		if ContractScheduler.is_night_minute(t):
			t = _camp_wake(t)
		var leg: int = mini(left, ContractScheduler.next_hour_after(t, ContractScheduler.NIGHT_START_HOUR) - t)
		t += leg
		left -= leg
	return t


static func completion_minutes(entry: BoardEntry) -> int:
	if entry == null or entry.completion_hours <= 0:
		return DEFAULT_COMPLETION_MINUTES
	return entry.completion_hours * CampaignClock.MINUTES_PER_HOUR


static func distance_ok(mode_key: String, km: int) -> bool:
	if mode_key == FOOT:
		return true
	var gate: int = _gate_km(mode_key)
	return gate >= 0 and km > gate


#The venture modes in table order: far enough, a failed route never, teleport only with the permit, only foot in the red.
static func offered_modes(entry: BoardEntry, bank: int, tele_permit: bool) -> Array[String]:
	var out: Array[String] = []
	if entry == null:
		return out
	if bank < 0:
		if entry_minutes(entry, FOOT) >= 0:
			out.append(FOOT)
		return out
	for key: String in MODES:
		if key == TELEPORT and not tele_permit:
			continue
		if distance_ok(key, entry.distance_km) and entry_minutes(entry, key) >= 0:
			out.append(key)
	return out


#The guild always walks: foot passes at any bank; a paid mode needs the fare in hand.
static func fare_ok(mode_key: String, cost: int, bank: int) -> bool:
	return mode_key == FOOT or cost <= bank


#One leg's fare; route_minutes, when 0 or more, is the foot route time the foot fare bills.
static func outbound_cost(mode_key: String, km: int, team_size: int, route_minutes: int = -1) -> int:
	return DispatchLogic.travel_cost(GuiTypes.travel_mode(mode_key), team_size, 0, km,
		route_minutes if mode_key == FOOT else -1)


static func can_reach(entry: BoardEntry, mode_key: String, now: int) -> bool:
	if entry == null:
		return false
	var minutes: int = entry_minutes(entry, mode_key)
	if minutes < 0:
		return false
	if entry.deadline_minute <= 0:
		return true
	var arrive: int = arrival_minute(departure_minute(now), minutes)
	return arrive + completion_minutes(entry) <= entry.deadline_minute


#The last minute this mode can still leave in time; -1 when the posting is unbounded or already out of reach.
static func last_reach_minute(entry: BoardEntry, mode_key: String, now: int) -> int:
	if entry == null or entry.deadline_minute <= 0:
		return -1
	if not can_reach(entry, mode_key, now):
		return -1
	var lo: int = now
	var hi: int = maxi(now, entry.deadline_minute)
	while lo < hi:
		var mid: int = lo + ((hi - lo + 1) >> 1)
		if can_reach(entry, mode_key, mid):
			lo = mid
		else:
			hi = mid - 1
	return lo


#One past the latest minute any of these modes can leave and still meet the deadline: the auto-reject minute.
#now when none of them can; -1 when the posting is unbounded.
static func auto_reject_minute(entry: BoardEntry, modes: Array[String], now: int) -> int:
	if entry == null or entry.deadline_minute <= 0:
		return -1
	var last: int = -1
	for key: String in modes:
		last = maxi(last, last_reach_minute(entry, key, now))
	return now if last < 0 else last + 1


static func modes_in_time(entry: BoardEntry, now: int, bank: int, tele_permit: bool) -> Array[String]:
	var out: Array[String] = []
	for key: String in offered_modes(entry, bank, tele_permit):
		if can_reach(entry, key, now):
			out.append(key)
	return out


#The fastest in-time mode the bank can pay one way; "" when none.
static func best_mode(entry: BoardEntry, now: int, bank: int, tele_permit: bool, team_size: int) -> String:
	var best: String = ""
	var best_speed: float = -1.0
	if entry == null:
		return best
	for key: String in modes_in_time(entry, now, bank, tele_permit):
		if not fare_ok(key, outbound_cost(key, entry.distance_km, team_size, foot_route_minutes(entry)), bank):
			continue
		var speed: float = _speed(key)
		if speed > best_speed:
			best = key
			best_speed = speed
	return best


#The minute the posting goes out of reach for the best mode; -1 when unbounded.
static func expiry_minute(entry: BoardEntry, now: int, bank: int, tele_permit: bool, team_size: int) -> int:
	if entry == null or entry.deadline_minute <= 0:
		return -1
	var best: String = best_mode(entry, now, bank, tele_permit, team_size)
	if best == "":
		return now
	return last_reach_minute(entry, best, now) + 1


static func warning_minute(expiry: int) -> int:
	return expiry - WARNING_MINUTES


#Mirrors ContractScheduler._suspend: a short night wakes at 6:00, a long one also waits out the respite.
static func _camp_wake(t: int) -> int:
	var wake6: int = ContractScheduler.next_wake_minute(t)
	if wake6 - t < ContractScheduler.SHORT_NIGHT_MINUTES:
		return wake6
	return maxi(wake6, t + RestSystem.RESPITE_MINUTES)


static func _gate_km(mode_key: String) -> int:
	match mode_key:
		"caravan":
			return CARAVAN_MIN_KM
		"horse":
			return HORSE_MIN_KM
		"train":
			return TRAIN_MIN_KM
		"airship":
			return AIRSHIP_MIN_KM
		"teleport":
			return TELEPORT_MIN_KM
	return -1


static func _speed(mode_key: String) -> float:
	if mode_key == TELEPORT:
		return INF
	return float(GuiTypes.travel_mode(mode_key).get("km_per_day", 0))

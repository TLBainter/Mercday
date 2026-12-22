class_name GuildHallSetup
extends RefCounted

#Founds the guild hall for a new game: onboarding leaves it unplaced for the player to pick a build site, the default
#game places it at once at the seeded site nearest the anchor in the anchor nation.

const MODE_PLACEMENT: StringName = &"placement"
const MODE_DEFAULT: StringName = &"default"
const PART_MAIN: StringName = GuildBuild.PART_MAIN
const PART_STABLES: StringName = GuildBuild.PART_STABLES
const PART_STATION: StringName = GuildBuild.PART_STATION
const PART_SKYDOCKS: StringName = GuildBuild.PART_SKYDOCKS
#Parts standing complete at founding, by part and level; every other part stands at level 0. Founding skips a part
#the hall nation bans.
const LOADOUT_DEFAULT: Dictionary = {PART_STABLES: 1, PART_STATION: 1, PART_SKYDOCKS: 1}
const LOADOUT_ONBOARDING: Dictionary = {}

#Unplaces the hall and starts the onboarding steps over, keeping the launch flag; an unplaced hall keeps its caches.
static func reset() -> void:
	if GuildHallState.is_placed() or not GuildHallState.link().is_empty():
		GuildHallState.clear()
	GuildBuild.reset()
	Onboarding.set_enabled(Onboarding.enabled())


#Called once after a new game starts with the HUD root as host (null in tests); returns which branch ran. With
#found_now false or while onboarding runs the hall is left for a build site pick.
static func begin(host: Node, found_now: bool = true) -> StringName:
	var seed_value: int = GuildHallState.hall_seed()
	GuildHallState.clear()
	GuildHallState.set_hall_seed(seed_value)
	GuildBuild.reset()
	attach(host)
	if not found_now or Onboarding.enabled() or Onboarding.active():
		return MODE_PLACEMENT
	found(default_site(), LOADOUT_DEFAULT)
	return MODE_DEFAULT


#Hooks construction to the clock and the hall layers to the MapView under host, keeping the hall as it stands.
static func attach(host: Node) -> void:
	GuildConstruction.attach(GameState.clock)
	var view: MapView = _find_view(host)
	if view != null:
		GuildRailLayer.attach(view)
		GuildBridgeLayer.attach_routes(view)
		GuildHallMarker.attach(view)
		GuildHall.attach(view)


#Places the hall on site with the loadout complete, reserves its rail corridor, lays the branch when the Train
#Station stands in a nation with track and the hall path when the Stables stand; false when already placed.
static func found(site: Dictionary, loadout: Dictionary = LOADOUT_ONBOARDING) -> bool:
	if not GuildHallState.place(site):
		return false
	GuildBuild.reset()
	GuildBuild.apply_loadout(_allowed(loadout))
	GuildRailLink.reserve()
	if rail_ready():
		GuildRailLink.build()
	if part_level(PART_STABLES) >= 1:
		on_stables_completed(part_level(PART_STABLES))
	return true


#Founds the hall on build site id, pays the Main Hall price and starts its build job; flag hall_minutes 0 stands the
#Main Hall at once. False for an unknown id, a failed check, a placed hall, a refused job or a bank below the price.
static func pick_site(id: String, loadout: Variant = null) -> bool:
	var site: Dictionary = GuildSites.site(id)
	if site.is_empty() or GuildHallState.is_placed() or not bool(GuildSiteCheck.check(site["origin"])["ok"]):
		return false
	var job: Dictionary = GuildBuild.can_upgrade(PART_MAIN)
	var price: int = int(job["cost"])
	if not bool(job["ok"]) or not GameState.can_afford(price):
		return false
	if not found(site, LOADOUT_ONBOARDING if loadout == null else loadout as Dictionary):
		return false
	if price > 0:
		var main: GuildPartData = GuildBuild.part(PART_MAIN)
		GameState.spend(price, GameState.REASON_GUILD, main.part_name if main != null else "")
	if int(Onboarding.flag(&"hall_minutes", -1)) == 0:
		GuildBuild.apply_loadout({PART_MAIN: 1})
	elif not GuildBuild.start_upgrade(PART_MAIN):
		push_warning("GuildHallSetup: the Main Hall build job did not start")
	return true


#Construction calls this when the Train Station reaches level; lays the branch and returns whether it stands.
static func on_station_completed(level: int = 1) -> bool:
	if not GuildHallState.is_placed() or level < 1:
		return false
	GuildBuild.raise_level(PART_STATION, level)
	if GuildRailLink.is_built():
		return true
	if GuildHallState.link().is_empty():
		GuildRailLink.reserve()
		if GuildPaths.is_built():
			GuildPaths.build()
	return rail_ready() and GuildRailLink.build()


#Construction calls this when the Stables reach level; horses need a road, so the hall path is laid from here.
static func on_stables_completed(level: int = 1) -> void:
	if not GuildHallState.is_placed() or level < 1:
		return
	GuildBuild.raise_level(PART_STABLES, level)
	lay_road_path()


#Lays the walking paths from the hall to the nearest roads and trails (GuildPaths); true when one stands.
static func lay_road_path() -> bool:
	return GuildPaths.is_built() or GuildPaths.build()


#Level of a hall part; 0 for a part not built or a base part not upgraded.
static func part_level(part: StringName) -> int:
	return GuildBuild.level(part)


#True when the placed hall has a Train Station and its nation has track to branch from.
static func rail_ready() -> bool:
	return GuildHallState.is_placed() and part_level(PART_STATION) >= 1 \
		and GuildRailLink.eligible(GuildHallState.nation_id())


#The default game site: the seeded pick in the anchor nation nearest the anchor settlement. The hall takes the name of
#the nearest settlement with a Locations row.
static func default_site() -> Dictionary:
	return GuildAutoPlace.pick(GuildHallState.nation_id(), GuildHallState.hall_seed())


static func _allowed(loadout: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for id: Variant in loadout:
		if not GuildBuild.is_banned(StringName(id)):
			out[id] = loadout[id]
	return out


static func _find_view(host: Node) -> MapView:
	if host == null:
		return null
	for child: Node in host.get_children():
		if child is MapView:
			return child as MapView
	return null

class_name GuildPlacementTool
extends RefCounted

#The tool that founds the guild hall on a build site: choose(id) plans the site of a pressed flag, flies the camera to
#it and shows the Main Hall box of the GuildHallMarker there, and build() founds the hall there. The clock stays held
#while the tool runs; Esc drops the planned site and Enter or Space builds.

signal info_changed(state: int, info: Dictionary)
signal founded
signal rejected

const STATE_HOVERING: int = 0
const STATE_PENDING: int = 1
const STATE_DONE: int = 2
const REASON_PRICE: String = "Not enough notes for the Main Hall"
const REASON_PLACED: String = "The guild hall already stands"
const FOCUS_ZOOM: float = 2.2
const FOCUS_OFFSET: Vector2 = Vector2(0.0, -34.0)

var _view: MapView = null
var _state: int = STATE_DONE
var _info: Dictionary = {"none": true}
var _site: Dictionary = {}
var _holding: bool = false


func state() -> int:
	return _state


func info() -> Dictionary:
	return _info


func is_active() -> bool:
	return _state != STATE_DONE


#Starts with no site planned and holds the clock.
func begin(view: MapView) -> void:
	_view = view
	_state = STATE_HOVERING
	_info = {"none": true}
	if not _holding:
		_holding = true
		GameState.hold_time(self)
	info_changed.emit(_state, _info)


#{none: false, valid: true, site_id, name, area, nation, origin} for the build site id; {none: true} for an unknown id.
static func site_info(id: String) -> Dictionary:
	var site: Dictionary = GuildSites.site(id)
	if site.is_empty():
		return {"none": true}
	return {"none": false, "valid": true, "site_id": id, "name": site["name"], "area": site["area"],
		"nation": site["nation"], "origin": site["origin"]}


#Plans the build site id; a second choice replaces the first. False for an unknown id or a finished tool.
func choose(id: String) -> bool:
	if _state == STATE_DONE:
		return false
	var site: Dictionary = GuildSites.site(id)
	if site.is_empty():
		rejected.emit()
		return false
	_site = site
	_state = STATE_PENDING
	_info = site_info(id)
	_focus_site()
	_show_box()
	info_changed.emit(_state, _info)
	return true


#Drops the planned site.
func move() -> void:
	if _state != STATE_PENDING:
		return
	_state = STATE_HOVERING
	_info = {"none": true}
	_drop_box()
	info_changed.emit(_state, _info)


#Esc drops a planned site; Enter and Space build it. True when the key was used, so Enter and Space pass through
#while no site is planned.
func key(keycode: Key) -> bool:
	if not is_active():
		return false
	if keycode == KEY_ESCAPE:
		move()
		return true
	if keycode == KEY_ENTER or keycode == KEY_KP_ENTER or keycode == KEY_SPACE:
		return build()
	return false


#Founds the hall on the planned site; false when no site is planned, the hall is placed or the price cannot be paid.
func build() -> bool:
	if _state != STATE_PENDING:
		return false
	if not GuildHallSetup.pick_site(String(_site["id"])):
		_info = _info.duplicate()
		_info["valid"] = false
		_info["reason"] = _refusal()
		rejected.emit()
		info_changed.emit(_state, _info)
		return false
	Onboarding.finish(Onboarding.STEP_PLACE_HALL)
	end()
	founded.emit()
	return true


#Drops the planned site and releases the clock.
func end() -> void:
	_state = STATE_DONE
	_info = {"none": true}
	_drop_box()
	if _holding:
		_holding = false
		GameState.release_time(self)


#Why pick_site refused the planned site: the site check, a placed hall, the Main Hall job or the price.
func _refusal() -> String:
	var check: Dictionary = GuildSiteCheck.check(_site["origin"])
	if not bool(check["ok"]):
		return String(check["reason"])
	if GuildHallState.is_placed():
		return REASON_PLACED
	var job: Dictionary = GuildBuild.can_upgrade(GuildBuild.PART_MAIN)
	if not bool(job["ok"]):
		return String(job["why"])
	return REASON_PRICE


func _site_centre() -> Vector2:
	return GuildHallMarker.centre_of(_site["origin"])


#The camera glides to the planned site and settles on the focus zoom.
func _focus_site() -> void:
	var camera: MapCamera = _view.camera() if _view != null else null
	if camera == null:
		return
	camera.fly_to(_site_centre() + FOCUS_OFFSET)
	var goal: float = minf(FOCUS_ZOOM, MapConst.ZOOM_MAX)
	var steps: int = roundi((goal - camera.zoom_target()) / MapConst.ZOOM_STEP)
	for _i: int in absi(steps):
		camera.zoom_step(signi(steps))


#The Main Hall box of the map marker stands on the planned site.
func _show_box() -> void:
	var camera: MapCamera = _view.camera() if _view != null else null
	var marker: GuildHallMarker = GuildHallMarker.attach(_view)
	if camera == null or marker == null:
		return
	marker.preview(_site_centre(), camera.ground_y(_site_centre()))


func _drop_box() -> void:
	var marker: GuildHallMarker = GuildHallMarker.attach(_view)
	if marker != null:
		marker.end_preview()

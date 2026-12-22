class_name MapCoords extends PanelContainer

#The bottom-left readout: place, latitude and longitude, and the km from the guild home, for the point under the cursor or
#else the camera centre. The ground pick runs once per frame and only after the pointer or the camera moved.

const NO_PLACE: String = "Unclaimed Land"

var _regions: MapRegion = null
var _regions_tried: bool = false

@onready var _place: Label = $Row/Place
@onready var _latlon: Label = $Row/LatLon
@onready var _km: Label = $Row/Km

var _view: MapView = null
var _camera: MapCamera = null
var _dirty: bool = false
var _inside: bool = false
var _home: Vector2 = Vector2(-1.0, -1.0)
var _home_rev: int = -1


func _ready() -> void:
	set_process(false)


func setup(view: MapView) -> void:
	_view = view
	_camera = view.camera()
	view.gui_input.connect(_on_view_input)
	view.mouse_entered.connect(_set_inside.bind(true))
	view.mouse_exited.connect(_set_inside.bind(false))
	_camera.moved.connect(_mark)
	_mark()


func text() -> String:
	return _place.text + _latlon.text + _km.text


func update_for(img: Vector2) -> void:
	if _home_rev != GuildHallState.revision():
		_home = LocationPoint.home().img_px
		_home_rev = GuildHallState.revision()
	var ll: Vector2 = MapSpace.map_to_latlon(MapSpace.img_to_map(img))
	var km: int = roundi(MapConst.km(img.distance_to(_home)))
	_place.text = place_of(img) + ", "
	_latlon.text = "%s %s, " % [_axis(ll.x, "N", "S"), _axis(ll.y, "E", "W")]
	_km.text = TransactionData.grouped(km) + "km"


#"Nation (Region)", the region alone, the nation alone, the nearest water name, else Unclaimed Land.
func place_of(img: Vector2) -> String:
	if not _regions_tried:
		_regions_tried = true
		_regions = MapRegion.load_default()
	var nation: int = MapData.nation_at_img(img)
	var nation_name: String = MapNations.short_name_of(nation) if nation > 0 else ""
	var rid: int = _regions.id_at(img) if _regions != null else -1
	var region_name: String = _regions.name_of(rid) if rid >= 0 else ""
	if nation_name != "" and region_name != "":
		return "%s (%s)" % [nation_name, region_name]
	if nation_name != "" or region_name != "":
		return nation_name if nation_name != "" else region_name
	if _regions != null and MapData.level_at_img(img) <= MapConst.LEVEL_WATER:
		var water: String = _regions.water_name(img)
		if water != "":
			return water
	return NO_PLACE


static func _axis(value: float, plus: String, minus: String) -> String:
	var minutes: int = roundi(absf(value) * 60.0)
	return "%d%s%02d'%s" % [floori(float(minutes) / 60.0), char(176), minutes % 60, plus if value >= 0.0 else minus]


func _process(_delta: float) -> void:
	set_process(false)
	if not _dirty:
		return
	_dirty = false
	var img: Vector2 = _camera.target()
	if _inside and not _view.is_locked():
		var hit: Vector2 = _view.picker().band_to_img(_view.get_local_mouse_position())
		if hit.x >= 0.0:
			img = hit
	update_for(img)


func _mark() -> void:
	_dirty = true
	set_process(true)


func _on_view_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mark()


func _set_inside(inside: bool) -> void:
	_inside = inside
	_mark()

class_name MapViewFactory extends RefCounted

#Builds the world map view for the map shot tools and the map tests.

const SCENE_PATH: String = "res://Scenes/Map/MapView.tscn"


#A MapView added under host with the campaign clock at least at the calendar start; null when the scene fails to load.
static func make_view(host: Node) -> MapView:
	CampaignClock.minutes = maxi(CampaignClock.minutes, TrynnCalendar.START_MINUTE)
	var scene: PackedScene = load(SCENE_PATH) as PackedScene
	var view: MapView = scene.instantiate() as MapView if scene != null else null
	if view != null:
		host.add_child(view)
	return view

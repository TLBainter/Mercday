class_name GuildHallCaches
extends RefCounted

#Drops every cache that holds the hall point or a distance measured from it, and matches the network hall station.


static func reset_all() -> void:
	LocationPoint.reset()
	GenLocation.reset_cache()
	RouteMeasure.reset()
	MapPartyLinks.reset()
	var net: RouteNetwork = MapData.routes()
	if net != null:
		net.clear_cache()
		GuildRailLink.sync(net)

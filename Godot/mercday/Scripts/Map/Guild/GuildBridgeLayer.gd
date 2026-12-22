class_name GuildBridgeLayer
extends GuildRailLayer

#Draws the footbridges of the built hall paths with the route prop look; rebuilt after every hall change.

const BRIDGE_DIR: String = "/routes/"
const BRIDGE_NODE: String = "GuildBridgeLayer"


#Adds a layer beside the routes MapLayer of view, once; returns the layer, or null when view has no routes layer.
static func attach_routes(view: MapView) -> GuildBridgeLayer:
	return attach_beside(view, GuildBridgeLayer.new()) as GuildBridgeLayer


func prop_dir() -> String:
	return BRIDGE_DIR


func node_name() -> String:
	return BRIDGE_NODE


func meshes() -> Array[ArrayMesh]:
	return GuildFootbridge.chunk_meshes(GuildFootbridge.records(GuildPaths.laid()))

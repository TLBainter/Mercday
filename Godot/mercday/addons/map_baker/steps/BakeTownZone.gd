@tool
class_name BakeTownZone extends MapBakeStep

#Town zone gap grid to Baked/town_zone.res: the MapTownZone build over the baked occupancy, settle_owner, fort_occ and
#settlements files, written as its L8 gap image with the cap and counts as metadata.

const STAGE := 9
const OUT_KEY: String = MapTownZone.BAKED_KEY


func _init() -> void:
	inputs = PackedStringArray([String(MapTownZone.OCC_FILE), String(MapTownZone.OWNER_FILE),
		String(MapTownZone.FORT_FILE), "settlements", "res://Scripts/Map/Data/MapTownZone.gd"])
	outputs = PackedStringArray([OUT_KEY])


func run(ctx: MapBakeContext) -> bool:
	MapData.reset()
	var z: MapTownZone = MapTownZone.build_from_map()
	if z.width <= 0 or z.element_count == 0:
		return ctx.fail("BakeTownZone: occupancy, settle_owner or fort_occ missing, or no city element block")
	var img: Image = z.to_image()
	ctx.log("town zone: %d element blocks, %d fort ground, %dx%d in %d ms" % [z.element_count, z.fort_count, z.width,
		z.height, z.load_ms + z.pass_ms])
	ctx.put_value(OUT_KEY, img)
	var err: Error = ResourceSaver.save(img, ctx.path_of(OUT_KEY), ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		return ctx.fail("BakeTownZone: cannot save %s (error %d)" % [ctx.path_of(OUT_KEY), err])
	MapTownZone.reset()
	return not ctx.failed

class_name ResolvedLocation extends RefCounted
#One concrete map point a contract location resolved to; img_px is the only stored space (image px).

const SAVE_SKIP: Array[StringName] = []

var kind: StringName = &""         #home settlement station poi dungeon region sea
var name: String = ""              #resolved Locations.tsv row; becomes ContractData.location_a
var loc_name: String = ""          #name asked for (country name when via_country)
var via_country: bool = false
var img_px: Vector2 = Vector2.ZERO #IMAGE px, the only stored space
var settlement_index: int = -1     #settlements.json index, -1 for wild points
var region_index: int = -1         #0-based regions.json index, -1 none
var nation: int = 0                #MapData.nation_at_img
var tier: int = 0                  #wild mask ladder step, 0 direct
var local: bool = false


func copy() -> ResolvedLocation:
	var out: ResolvedLocation = ResolvedLocation.new()
	out.kind = kind
	out.name = name
	out.loc_name = loc_name
	out.via_country = via_country
	out.img_px = img_px
	out.settlement_index = settlement_index
	out.region_index = region_index
	out.nation = nation
	out.tier = tier
	out.local = local
	return out

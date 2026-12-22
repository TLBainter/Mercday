class_name GenerationContext

var team_size_a: int = 4
var team_size_b: int = 4
#Contract Difficulty the map is sized from; 0 leaves the generator to roll its own.
var difficulty: float = 0.0
#Dungeon cell blocks the map must hold; a Rescue asks for 1 so the captive always has a cell.
var min_cell_blocks: int = 0
#Street side the building faces; "" leaves the generator to roll its own.
var building_front: String = ""
#Interior floor height in cells; 0 leaves the generator to roll its own.
var floor_height: int = 0
#City block size tier: Small, Medium, Large or Massive; "" leaves the generator to roll its own.
var city_tier: String = ""
#Widest footprint in paces among team B; cavern routes and spawn chambers are carved to hold it.
var max_footprint_b: int = 1
#Largest Size among team B monsters; 0 when team B holds no monster. A cavern lair grows from it.
var max_size_b: int = 0


#Widest footprint_paces() of the combatants given; 1 for an empty team.
static func footprint_of(team: Array) -> int:
	var widest: int = 1
	for b: Variant in team:
		if b is Battler:
			widest = maxi(widest, (b as Battler).footprint_paces())
	return widest


#Largest Size stat among the Monsters given; 0 when none is a Monster.
static func monster_size_of(team: Array) -> int:
	var largest: int = 0
	for b: Variant in team:
		if b is Monster:
			largest = maxi(largest, int((b as Monster).stats.get("size", 0)))
	return largest

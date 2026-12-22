class_name BalanceCrew

#A crew of 3 to 5 mercs at one level with a caster count, everything else rolled by MercGenerator.
#A caster is what LevelUpSystem.is_caster calls one: a casting tradition or a held Spellcast circumstance.
#Each slot forces a tradition of its side drawn at random; a roll that lands on the wrong side is rerolled. A slot
#that never lands on its side leaves the crew empty, so the caller skips that battle.

const MAX_TRIES: int = 12
const DEFAULT_SIZE: int = 4
const SIZES: Array[int] = [3, 4, 5]
const SIZE_WEIGHTS: Array[int] = [25, 50, 25]


static func magic_traditions() -> Array[String]:
	var out: Array[String] = []
	for trad: String in DataManager.traditions.keys():
		if LevelUpSystem.CASTING_TRADITIONS.has(trad):
			out.append(trad)
	out.sort()
	return out


static func mundane_traditions() -> Array[String]:
	var out: Array[String] = []
	for trad: String in DataManager.traditions.keys():
		if not LevelUpSystem.CASTING_TRADITIONS.has(trad):
			out.append(trad)
	out.sort()
	return out


#Casters for a crew size: half of an even size; an odd size rounds down or up on an even coin.
static func caster_count(size: int) -> int:
	return size / 2 + (size % 2 if randi() % 2 == 0 else 0)


#One of sizes drawn by SIZE_WEIGHTS; a single size takes no draw. -1 when sizes is empty.
static func draw_size(sizes: Array[int]) -> int:
	if sizes.size() <= 1:
		return sizes[0] if not sizes.is_empty() else -1
	var total: int = 0
	for size: int in sizes:
		total += SIZE_WEIGHTS[SIZES.find(size)]
	var roll: int = randi() % total
	for size: int in sizes:
		roll -= SIZE_WEIGHTS[SIZES.find(size)]
		if roll < 0:
			return size
	return sizes[-1]


#casters -1 takes half the size.
static func build(level: int, size: int = DEFAULT_SIZE, casters: int = -1) -> Array[MercenaryData]:
	var crew: Array[MercenaryData] = []
	var magic: int = size / 2 if casters < 0 else casters
	var saved_level: int = MercGenerator.forced_level
	var saved_tradition: String = MercGenerator.forced_tradition
	MercGenerator.forced_level = level
	var sides: Array[bool] = []
	for i: int in range(size):
		sides.append(i < magic)
	sides.shuffle()
	for i: int in range(sides.size()):
		var merc: MercenaryData = _merc(i, sides[i])
		if merc == null:
			crew.clear()
			break
		crew.append(merc)
	MercGenerator.forced_level = saved_level
	MercGenerator.forced_tradition = saved_tradition
	return crew


#A merc of the slot's side, or null when every reroll lands on the other side.
static func _merc(index: int, magic: bool) -> MercenaryData:
	var pool: Array[String] = magic_traditions() if magic else mundane_traditions()
	for _attempt: int in range(MAX_TRIES):
		MercGenerator.forced_tradition = pool[randi() % pool.size()] if not pool.is_empty() else ""
		var merc: MercenaryData = MercGenerator.generate(index)
		if LevelUpSystem.is_caster(merc) == magic:
			return merc
	return null


static func magic_count(crew: Array[MercenaryData]) -> int:
	var n: int = 0
	for merc: MercenaryData in crew:
		if LevelUpSystem.is_caster(merc):
			n += 1
	return n

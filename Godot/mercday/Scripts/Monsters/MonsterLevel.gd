class_name MonsterLevel

#Monster levels from the party a monster group faces and the contract difficulty in stars.

#Levels per merc between the 3 star and 5 star anchors.
const MID_GAP := 3.9


#A group's score is its combined level plus its member count. At 1 star the monsters score max(1, merc count +
#party combined level / 8); at 5 stars 6 x merc count + 3/8 of the party combined level; at 3 stars the 5 star
#score less MID_GAP per merc. 2 and 4 stars interpolate linearly on each side; results round. An unrolled difficulty
#(0 or below) reads as 2 stars.
static func group_score(party_level_total: int, merc_count: int, difficulty: float) -> int:
	var stars: float = stars_of(difficulty)
	var low: float = maxf(1.0, merc_count + party_level_total / 8.0)
	var high: float = 6.0 * merc_count + 3.0 * party_level_total / 8.0
	var mid: float = maxf(low, high - MID_GAP * merc_count)
	var score: float = lerpf(low, mid, (stars - 1.0) / 2.0) if stars <= 3.0 else lerpf(mid, high, (stars - 3.0) / 2.0)
	return roundi(score)


#Difficulty stars clamped to 1..5; an unrolled difficulty (0 or below) reads as 2 stars.
static func stars_of(difficulty: float) -> float:
	return 2.0 if difficulty <= 0.0 else clampf(difficulty, 1.0, 5.0)


#Levels of group_size monsters that together reach score: the score less the count is split evenly and the
#first members take one level each of the remainder. Every level is at least floor_level.
static func member_levels(score: int, group_size: int, floor_level: int = 1) -> Array[int]:
	var members: int = maxi(1, group_size)
	var spread: int = maxi(0, score - members)
	var base: int = floori(spread / float(members))
	var levels: Array[int] = []
	for i: int in range(members):
		levels.append(maxi(floor_level, base + (1 if i < spread % members else 0)))
	return levels


#[combined level, member count] of the party's members.
static func party_totals(party: Array) -> Array[int]:
	var total: int = 0
	var count: int = 0
	for member: Battler in party:
		if member == null:
			continue
		total += int(member.stats.get("level", 0))
		count += 1
	return [total, count]


#The highest member level of a group of group_size facing party, before any kind's clamps; the pick tests kinds here.
static func group_top_level(party: Array, difficulty: float, group_size: int = 1) -> int:
	var totals: Array[int] = party_totals(party)
	return member_levels(group_score(totals[0], totals[1], difficulty), group_size, 0).max()


#Levels of group_size monsters of the kind facing party, each clamped to the kind's Level Min and Max.
static func levels_for(def: MonsterDef, party: Array, difficulty: float, group_size: int = 1) -> Array[int]:
	var totals: Array[int] = party_totals(party)
	var floor_level: int = 0 if def.level_min == 0 else 1
	var levels: Array[int] = member_levels(group_score(totals[0], totals[1], difficulty), group_size, floor_level)
	for i: int in range(levels.size()):
		levels[i] = def.clamp_level(levels[i])
	return levels

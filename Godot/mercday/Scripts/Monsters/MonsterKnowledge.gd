class_name MonsterKnowledge

#The knowledges that match each creature type; a type absent here, such as Hominid, matches none.
#A roller who owns a matching knowledge adds ROLL_BONUS percentage points to every roll made against a monster.

const ROLL_BONUS: float = 25.0
#The highest Contracts.tsv Knowledge column percent, given to the knowledges a monster target calls for.
const TARGET_BOOST_PCT: float = 15.0

const BY_TYPE: Dictionary = {
	"Assembly": ["Assembly"],
	"Beast": ["Zoology"],
	"Daemon": ["Daemon"],
	"Elemental": ["Elemental"],
	"Ethereal": ["Ethereal"],
	"Fey": ["Fey"],
	"Immortal": ["Immortal"],
	"Mire": ["Mire"],
	"Myth": ["Mythozoology"],
	"Plant": ["Plant", "Botany"],
	"Undead": ["Undead"],
}


static func for_type(type_name: String) -> Array[String]:
	var out: Array[String] = []
	for key: String in BY_TYPE:
		if key.to_lower() == type_name.strip_edges().to_lower():
			out.assign(BY_TYPE[key])
	return out


#Every knowledge matching any of the def's creature types, without repeats, in type order.
static func for_def(def: MonsterDef) -> Array[String]:
	return for_types(def.creature_types)


static func for_types(types: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for type_name: String in types:
		for knowledge: String in for_type(type_name):
			if not out.has(knowledge):
				out.append(knowledge)
	return out


#The roller's owned knowledge that matches the target monster's types; "" for no match or a target that is no monster.
static func matched(roller: Battler, target: Battler) -> String:
	if roller == null or not (target is Monster) or roller == target or roller.knowledges.is_empty():
		return ""
	var wanted: Array[String] = for_types(target.creature_types)
	for owned: UtilityTraitData in roller.knowledges:
		if owned != null and wanted.has(owned.utility_name):
			return owned.utility_name
	return ""


#Threshold points the roller adds to a roll against the target: ROLL_BONUS on a match, else 0.
static func roll_bonus(roller: Battler, target: Battler) -> float:
	return ROLL_BONUS if matched(roller, target) != "" else 0.0


#The check def with the knowledge bonus folded into its flat threshold bonus; the def itself when nothing matches.
static func with_bonus(def: Dictionary, roller: Battler, target: Battler) -> Dictionary:
	var bonus: float = roll_bonus(roller, target)
	if bonus <= 0.0:
		return def
	var out: Dictionary = def.duplicate()
	out["flat_threshold_bonus"] = float(out.get("flat_threshold_bonus", 0.0)) + bonus
	return out


#Knowledges a contract with a monster target recommends at TARGET_BOOST_PCT: the named kind's types when the kind
#is of the cell's type (or the type is all), else the cell's type. A knowledge DataManager does not hold drops out.
static func target_boosts(target_cell: String) -> Dictionary:
	var out: Dictionary = {}
	var spec: Dictionary = ContractTarget.parse(target_cell)
	if str(spec.get("source", "")) != ContractTarget.SOURCE_MONSTER:
		return out
	var type_name: String = str(spec.get("type", ""))
	var names: Array[String] = for_type(type_name)
	var named: MonsterDef = MonsterSheet.def_named(str(spec.get("pick", "")))
	if named != null and (type_name.to_lower() == ContractTarget.PICK_ALL or named.has_type(type_name)):
		names = for_def(named)
	for knowledge: String in names:
		if DataManager.knowledges.has(knowledge):
			out[knowledge] = TARGET_BOOST_PCT
	return out


#Folds target_boosts into the contract's knowledge boosts; a sheet entry with a higher percent keeps it.
static func add_target_boosts(contract: ContractData) -> void:
	if contract == null:
		return
	var boosts: Dictionary = target_boosts(contract.target)
	for knowledge: String in boosts:
		if float(contract.knowledge_boosts.get(knowledge, 0.0)) < float(boosts[knowledge]):
			contract.knowledge_boosts[knowledge] = boosts[knowledge]

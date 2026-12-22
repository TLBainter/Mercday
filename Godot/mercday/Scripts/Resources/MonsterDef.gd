class_name MonsterDef extends RefCounted
#One monster kind: its name, creature types, level clamps, stat weights and the action sets it fights with.

#Core stat keys in the order of the CGN, DEX, VGR and WIL sheet columns.
const WEIGHT_KEYS: Array[String] = ["cognition", "dexterity", "vigor", "wile"]
const MOVEMENT_KEYS: Array[String] = ["walk", "swim", "fly", "climb", "burrow"]
#Sleep cell values; nocturnal kinds sleep by day, diurnal kinds by night.
const SLEEP_VALUES: Array[String] = ["nocturnal", "diurnal", "none"]
#Passive effect verb each resistance list writes.
const RESIST_VERBS: Dictionary = {"immunities": "immune", "susceptibilities": "susceptible", "protections": "protected"}

#Kind id; an Actions.tsv Sets cell naming it adds those rows to the kind's set.
var kind: String = ""
var display_name: String = ""
var creature_types: Array[String] = []
#Set ids that replace the kind id in the lookup; the standard monster set always joins.
var set_ids: Array[String] = []
#Actions.tsv row keys the kind carries beside its sets.
var action_keys: Array[String] = []
#-1 turns a clamp off.
var level_min: int = -1
var level_max: int = -1
var luck_roll: float = 5.0
#Core stat key -> share weight 0-4.
var stat_weights: Dictionary = {"cognition": 0, "dexterity": 0, "vigor": 0, "wile": 0}
var size: int = 1
#Movement key -> true when the kind moves that way.
var movement: Dictionary = {"walk": true, "swim": false, "fly": false, "climb": false, "burrow": false}
#One of SLEEP_VALUES.
var sleep: String = "none"
#ConstCircumstances display names the kind holds, such as "Notice (Cognition)".
var circumstances: Array[String] = []
#"damage:" or "state:" followed by the table name of a damage type or category, or state.
var immunities: Array[String] = []
var susceptibilities: Array[String] = []
var protections: Array[String] = []
#{"key", "store", "amount"} per stat token; store is flat or max as TraitDSL.route_stat_key gives it.
var bonuses: Array[Dictionary] = []
var trait_names: Array[String] = []
var description: String = ""
#Form cell: form_kind is "alt", "of" or ""; form_start is the alt start percent, -1 when the cell names none.
var form_kind: String = ""
var form_partner: String = ""
var form_start: int = -1
var form_harmless: bool = false
#Whole dice added to or taken from the level dice count, -2 to 2.
var level_dice_shift: int = 0
#Breath series entries as the cell writes them: bare damage type names or full dmg:<calc>:<Type> tokens.
var elemental_series: Array[String] = []
var esoteric_series: Array[String] = []
#States.tsv names the kind carries from spawn.
var spawn_states: Array[String] = []
#Weapons.tsv weapon type names the kind's gear is drawn from; empty holds no gear.
var weapon_pool: Array[String] = []
var art: String = ""
#Environments or Terrain Odds names; empty is any terrain.
var habitat: Array[String] = []
var pack_min: int = 1
var pack_max: int = 1


#The standard monster set first, then the def's own set ids, or its kind id when it names none.
func action_set_ids() -> Array[String]:
	var out: Array[String] = [ActionSheet.MONSTER_SET]
	var own: Array[String] = set_ids.duplicate()
	if own.is_empty() and kind.strip_edges() != "":
		own.append(kind)
	for set_id: String in own:
		if not out.has(ActionTokens.norm(set_id)):
			out.append(ActionTokens.norm(set_id))
	return out


func action_set() -> MercActionSet:
	return ActionSheet.set_for(action_set_ids(), action_keys)


#The level clamped to the def's minimum and maximum.
func clamp_level(level: int) -> int:
	if level_min >= 0:
		level = maxi(level, level_min)
	if level_max >= 0:
		level = mini(level, level_max)
	return level


#True when level sits inside the def's clamps.
func covers_level(level: int) -> bool:
	return (level_min < 0 or level >= level_min) and (level_max < 0 or level <= level_max)


func has_type(type_name: String) -> bool:
	for own: String in creature_types:
		if own.to_lower() == type_name.strip_edges().to_lower():
			return true
	return false


#The resistance lists as passive effect tokens DefenseSystem and StateEffects read: a damage category becomes one token
#per damage type in it, a damage type its lowercase name, a state name its state token.
func passive_tokens() -> Array[String]:
	var out: Array[String] = []
	for list_name: String in RESIST_VERBS:
		var verb: String = String(RESIST_VERBS[list_name])
		for entry: String in get(list_name):
			for target: String in _token_targets(entry.get_slice(":", 0), entry.get_slice(":", 1)):
				var token: String = verb + ":" + target
				if not out.has(token):
					out.append(token)
	return out


static func _token_targets(kind: String, named: String) -> Array[String]:
	var out: Array[String] = []
	if kind == "state":
		out.append(StateTokens.normalize_token(named))
	elif kind == "damage" and not ConstDamageTypes.DAMAGE_TYPES.has(named):
		for damage_name: String in ConstDamageTypes.DAMAGE_TYPES:
			if String(ConstDamageTypes.DAMAGE_TYPES[damage_name]["category"]) == named:
				out.append(damage_name.to_lower())
	else:
		out.append(named.to_lower())
	return out

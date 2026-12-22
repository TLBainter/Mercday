class_name Monster extends Battler
#A creature combatant: its level is stats["level"]; it has no experience, campaign identity, knowledges or tools.

#AP per turn fixed when a battle starts: the opposing combatants then plus one; -1 before any battle.
var battle_ap: int = -1
#The MonsterDef kind the monster was built from, with its sheet description and trait names; both are read
#into the contract log and add no effects.
var kind: String = ""
var description: String = ""
var trait_names: Array[String] = []
#One of MonsterDef.SLEEP_VALUES.
var sleep: String = "none"
#Contract difficulty in stars the monster was built for; 0 or below reads as 2 stars.
var difficulty: float = 0.0
#Whole dice the sheet row adds to or takes from the level dice count.
var level_dice_shift: int = 0
#Gear rolled from the row's weapon pool; null when a slot drew nothing.
var gear_armor: ArmorData = null
var gear_melee: WeaponData = null
var gear_ranged: WeaponData = null
#Name of the primary sheet row; kind names the current form row and equals it in the primary form.
var true_kind: String = ""
#True while a harmless form is unrecognized by a standing opponent.
var disguised: bool = false
#Battler -> true for each opponent that knows what the form is.
var recognized_by: Dictionary = {}
#Round the current form began, 0 when generated in it, -1 in the primary form; sets the notice roll Flawed dice.
var shift_round: int = -1
#Breath series entries copied from the sheet row: bare damage type names or full dmg:<calc>:<Type> tokens.
var elemental_series: Array[String] = []
var esoteric_series: Array[String] = []
#States.tsv names the creature starts every battle in, such as Rooted or Hidden.
var spawn_states: Array[String] = []


func _init() -> void:
	action_set = ActionSheet.default_set()


#The action set of the monster's sheet row, or the default set when the kind has no row.
#A restored disguise counts as recognized by every opponent, since the recognizing references are not saved.
func _after_restore() -> void:
	var def: MonsterDef = MonsterSheet.def_named(kind)
	action_set = def.action_set() if def != null else ActionSheet.default_set()
	disguised = false
	recognized_by.clear()


func max_ap(fallback: int = 5) -> int:
	if battle_ap >= 0:
		return battle_ap
	return super(fallback)


func footprint_paces() -> int:
	return MonsterFootprint.paces(int(stats.get("size", 0)))


#Sets battle_ap from the opposing combatants still standing at battle start and puts the spawn states back,
#since the battle start clears every state that does not outlive an encounter.
func set_battle_ap(opponents: Array) -> void:
	reapply_spawn_states()
	var standing: int = 0
	for b: Battler in opponents:
		if b != null and not b.is_dead:
			standing += 1
	battle_ap = standing + 1


#elemental and esoteric expand to one packet per series entry: a bare name copies the row packet with that type.
func damage_word_packets(word: String, row_packet: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var series: Array[String] = []
	if word == "elemental":
		series = elemental_series
	elif word == "esoteric":
		series = esoteric_series
	for entry: String in series:
		if entry.contains(":"):
			for packet: Dictionary in ActionTokens.parse_damage(entry)["packets"]:
				out.append(packet)
		else:
			var packet: Dictionary = row_packet.duplicate(true)
			packet["type"] = entry.strip_edges()
			out.append(packet)
	return out


#Applies the def's starting states, such as Rooted or Hidden; returns the states the creature holds after it.
static func apply_spawn_states(m: Monster, def: MonsterDef) -> Array[String]:
	var out: Array[String] = []
	if m == null or def == null:
		return out
	m.spawn_states = def.spawn_states.duplicate()
	return m.reapply_spawn_states()


#Applies each spawn state the monster does not hold yet; returns the spawn states it holds after it.
func reapply_spawn_states() -> Array[String]:
	var out: Array[String] = []
	for state_name: String in spawn_states:
		if not ConstStates.DATA.has(state_name):
			continue
		if not ConstStates.has_state(self, state_name):
			StateCascade.apply_state(self, state_name, null, "", "engine:spawn")
		if ConstStates.has_state(self, state_name):
			out.append(state_name)
	return out


#Action rows of the def whose EP or MP cost no monster of the def at this level could ever pay.
static func unaffordable(def: MonsterDef, level: int) -> Array[String]:
	var ceiling: Vector2i = pool_ceiling(def, level)
	return over_pool(def.action_set().actions, ceiling.x, ceiling.y)


#Names of the rows whose EP cost exceeds max_ep or whose MP cost exceeds max_mp.
static func over_pool(actions: Array[ActionData], max_ep: int, max_mp: int) -> Array[String]:
	var out: Array[String] = []
	for a: ActionData in actions:
		if a != null and (a.ep_cost > max_ep or a.mp_cost > max_mp) and not out.has(a.action_name):
			out.append(a.action_name)
	return out


#Highest maximum EP (x) and MP (y) the def can roll at the level: 1 + Vigor and 1 + the better of Cognition and
#Wile, with every leftover stat point given to the stat when it ties for the highest weight, plus pool bonuses.
static func pool_ceiling(def: MonsterDef, level: int) -> Vector2i:
	var lvl: int = def.clamp_level(level)
	var points: int = MonsterStats.points_for(lvl)
	var zero_share: int = floori(points / float(MonsterStats.ZERO_WEIGHT_STEP))
	var weight_total: int = 0
	var best: int = -1
	for key: String in MonsterDef.WEIGHT_KEYS:
		var w: int = maxi(0, int(def.stat_weights.get(key, 0)))
		weight_total += w
		best = maxi(best, w)
	var left: int = points
	var share: Dictionary = {}
	for key: String in MonsterDef.WEIGHT_KEYS:
		if int(def.stat_weights.get(key, 0)) <= 0:
			share[key] = zero_share
			left -= zero_share
	var shared: int = left
	for key: String in MonsterDef.WEIGHT_KEYS:
		var w: int = maxi(0, int(def.stat_weights.get(key, 0)))
		if w > 0 and weight_total > 0:
			share[key] = floori(shared * w / float(weight_total))
			left -= int(share[key])
	var core: Dictionary = {}
	var pool_bonus: Dictionary = {"ep": 0, "mp": 0}
	for key: String in MonsterDef.WEIGHT_KEYS:
		var w: int = maxi(0, int(def.stat_weights.get(key, 0)))
		core[key] = int(share.get(key, 0)) + (left if w == best else 0)
	for bonus: Dictionary in def.bonuses:
		var key: String = String(bonus.get("key", ""))
		if String(bonus.get("store", "")) != "flat":
			continue
		if core.has(key):
			core[key] = int(core[key]) + int(bonus.get("amount", 0))
		elif key == "maximum_endurance_points" or key == "max_ep":
			pool_bonus["ep"] = int(pool_bonus["ep"]) + int(bonus.get("amount", 0))
		elif key == "maximum_magic_points" or key == "max_mp":
			pool_bonus["mp"] = int(pool_bonus["mp"]) + int(bonus.get("amount", 0))
	var max_ep: int = 1 + maxi(0, int(core["vigor"])) + int(pool_bonus["ep"])
	var max_mp: int = 1 + maxi(0, maxi(int(core["cognition"]), int(core["wile"]))) + int(pool_bonus["mp"])
	return Vector2i(max_ep, max_mp)

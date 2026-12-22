class_name Battler extends Resource
#State every combatant carries, including the campaign fields battle code reads on anyone (states, use counts,
#pool penalties); merc-only campaign data such as identity, xp and bonds lives on MercenaryData.

#Battle-only references a battle or a turn resets, and the action set _after_restore rebuilds from the sheet.
const SAVE_SKIP: Array[StringName] = [
	&"deferred_effects", &"last_known_enemy_positions", &"known_immunities", &"turn_attacks", &"action_set",
]
#Dictionary keys left out of the save: battle targets and plans that point at combatants outside the roster.
const SAVE_SKIP_KEYS: Dictionary = {&"active_states": ["last_target", RangedPlanStore.KEY]}

var merc_name: String
var creature_types: Array[String]
var circumstance_flags: Dictionary
var circumstance_additional_bonus: Dictionary
var knowledges: Array[UtilityTraitData]
var tools: Array[UtilityTraitData]
var perks: Array[TraitData]
var drawbacks: Array[TraitData]
var descriptors: Array[TraitData]
var stats: Dictionary
var stat_bonuses: Dictionary
#stat var name -> flat amount added to the formula value before the multiplier
var stat_flat_bonuses: Dictionary
#stat var name -> summed fractional multiplier; two +5% boosts store 0.10
var stat_multipliers: Dictionary

#Last calculate_all output; refresh merges against it so direct merc.stats writes survive.
var stats_baseline: Dictionary
var max_stats: Dictionary
var luck_roll: float
var blocked_circumstances: Array[String]
var passive_effects: Array[String]
#Aura entries {"state": String, "paces": int, "gate": String} granted to allies in range.
var auras: Array[Dictionary] = []
var min_stats: Dictionary
var equipped_weapon: WeaponData
#Second drawn weapon held in the free hand; never the weapon used to attack.
var offhand_weapon: WeaponData = null
var equipped_armor: ArmorData
var weapon_perks: Array[TraitData] = []
var armor_perks: Array[TraitData] = []
var current_hp: int = 0
#Set once a combatant dies; HP stays at 0 and never goes negative.
var is_dead: bool = false
var current_ep: int = 0
var current_mp: int = 0
var current_ap: int = 0
var current_rep: int = 0
var excess_ap: int = 0
var excess_hp: int = 0
var excess_ep: int = 0
var excess_mp: int = 0
var campaign_states: Dictionary = {}  #state_name -> expiry campaign minute, -1 when the state has no timer
var active_states: Dictionary = {}  #state_name -> int or {count, source}
var state_severity: Dictionary = {}  #state_name -> severity above 1 an effect row inflicted it at
var death_test_hp_loss: int = 0  #accumulated max HP loss from failed death tests this combat
var rot_hp_loss: int = 0  #accumulated max HP loss from Rot damage; recovered at end of battle
var crawling: bool = false           #moving prone through a cell too low for the combatant's Size
var suffocate_rounds: int = 0        #rounds held with Suffocating or Drowning; the breath countdown
var breath_clear_rounds: int = 0     #rounds since the last breathless round; clears the loss at Vigor
var suffocation_hp_loss: int = 0     #accumulated max HP loss from the breath countdown
var ammo_inventory: Dictionary = {}  #ammo_name -> int (rounds remaining)
var ammo_loaded: int = 0
var ammo_loaded_type: String = ""
var max_ammo: int = -1               #cap on the rounds carried into a battle; -1 = uncapped
var weapon_misfired: bool = false
var aim_active: bool = false  #cleared at start of each turn
var weapon_drawn: bool = false  #true = weapon in hand; toggled by _randomize_starting_draw and Draw action
var inventory: Array = []  #Array of {"type": String, "data": Resource}, e.g. {"type": "weapon", "data": WeaponData}
var deferred_effects: Array = []  #Array of {target: Battler, damage: int, type: String, timing: String}
var action_set: MercActionSet
var last_known_enemy_positions: Dictionary = {}  #Battler -> Vector3i
var known_immunities: Dictionary = {}  #Battler -> Array[String] immune/protected/susceptible tokens seen
var last_seen_position: Vector3i = Vector3i(-1, -1, -1)  #last node of current_target before they went into full cover
var combat_idle_rounds: int = 0
var ap_debt: int = 0
#Per-battle flags BattleState.create resets: left the field alive, flight state, Withdraw immunity.
var off_field: bool = false
var flee_intent: bool = false
var flee_abandons: bool = false
var flee_escape_paces: int = 0
var advantage_immune: bool = false
#Armor Bonus lost to Armor Break; a furlough repairs the armor and clears it.
var armor_break: int = 0
#Maximum HP a perk removed until the next furlough restores it.
var max_hp_penalty: int = 0
#Maximum EP and MP removed the same way; Push Onward and Realign move them, a furlough restores them.
var max_ep_penalty: int = 0
var max_mp_penalty: int = 0
#Furlough training: "knowledge:<name>", "tool:<name>" or "circumstance:<display>" -> 1 die or 7.0 percent.
var trained_bonus: Dictionary = {}
#The same keys -> the number of real checks that used them; never reset.
var use_counts: Dictionary = {}
#Action name -> true once a once-per-Respite action is used; a completed Respite or Furlough clears it.
var respite_uses: Dictionary = {}
#Attacks made this turn: target -> count, the running total, and weapon type key -> count.
var turn_attacks: Dictionary = {}
var turn_attack_total: int = 0
var turn_weapon_attacks: Dictionary = {}
#ReP a perk granted for the rest of the turn; cleared when the turn ends.
var temp_rep: int = 0


#Rebuilds the default action set after a save restore.
func _after_restore() -> void:
	action_set = ActionSheet.default_set()


#Damage packets a damage word such as elemental or esoteric expands to for this combatant; empty when it has none.
func damage_word_packets(_word: String, _row_packet: Dictionary) -> Array[Dictionary]:
	return []


#Identity that campaign systems track across contracts; 0 = none.
func campaign_uid() -> int:
	return 0


#Size stat used for body height, cover and line of sight; never below 1. The grid footprint is footprint_paces().
func unit_size() -> int:
	return maxi(1, int(stats.get("size", 1)))


#Diameter in grid cells of the circle the body covers on the battle grid.
func footprint_paces() -> int:
	return 1


#AP a turn starts with before debt; fallback stands in when the stats carry no action_points.
func max_ap(fallback: int = 5) -> int:
	return int(stats.get("action_points", fallback))


#Current hp over max hp, with max hp floored at 1.
func hp_ratio() -> float:
	return float(current_hp) / maxf(1.0, float(stats.get("maximum_hit_points", 1)))


#Whether the combatant moves as a flyer this turn.
func is_flying() -> bool:
	return int(stats.get("fly", 0)) > 0 and not StateEffects.is_blocked(self, "ability:fly")


#Fall risk this mover accepts: hp share plus the better of parkour and tolerance, clamped.
func fall_tolerance() -> float:
	var hp_share := clampf(float(current_hp) / float(maxi(1, int(stats.get("maximum_hit_points", 1)))), 0.1, 1.0)
	var break_fall := maxf(
		clampf(float(stats.get("parkour", 0.0)) / 100.0, 0.0, 1.0),
		clampf(float(stats.get("tolerance", 0.0)) / 100.0, 0.0, 1.0))
	return clampf(hp_share + break_fall, 0.2, 2.0)


const POOL_KEYS: Array[String] = ["hp", "ep", "mp"]
const POOL_MAX_STATS: Array[String] = ["maximum_hit_points", "maximum_endurance_points", "maximum_magic_points"]


#The current pools in POOL_KEYS order.
func pools() -> Array:
	return [current_hp, current_ep, current_mp]


#Weapons carried in the inventory, in inventory order; entries with no data are skipped.
func inventory_weapons() -> Array[WeaponData]:
	var out: Array[WeaponData] = []
	for entry: Dictionary in inventory:
		if entry.get("type") == "weapon":
			var w := entry.get("data") as WeaponData
			if w != null:
				out.append(w)
	return out


#True when the combatant still carries rounds of any ammo type outside the loaded weapon.
static func has_reserve_ammo(battler: Battler) -> bool:
	for v in battler.ammo_inventory.values():
		if int(v) > 0:
			return true
	return false


#True when the combatant carries rounds of the type the weapon is loaded with.
static func has_loaded_type_reserve(battler: Battler) -> bool:
	return battler.ammo_loaded_type != "" and int(battler.ammo_inventory.get(battler.ammo_loaded_type, 0)) > 0

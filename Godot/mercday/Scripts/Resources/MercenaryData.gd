class_name MercenaryData extends Battler

var tradition: TraditionData
var ancestry: AncestryData
var bloodline: AncestryData
var is_hybrid: bool = false
var recessive_ancestry: AncestryData
var recessive_bloodline: AncestryData
var heritage: HeritageData
var starting_location: LocationData
var lifepaths: Array[LifepathData]
var odds_bonuses: Dictionary
var cost_modifiers: Dictionary
var dispatch_min_odds: int = 0  #lowest team odds in whole percent the merc is sent out at; 0 = no rule
var items: Array  #ItemData entries; the array itself stays untyped for the Godot import order
var acquired_critical_successes: Array[String] = []
var rest_lockout_until: int = 0      #campaign minute; deployable when CampaignClock.now() >= this
var rest_lockout_start: int = -1     #campaign minute the running lockout began; -1 none
var rest_lockout_kind: String = ""   #respite, furlough or vacation while a lockout runs
var furlough_pressure: float = 0.0   #effective days since the last completed Furlough
var deficit_pressure: float = 0.0    #effective days spent at a pool deficit
var fail_stress: float = 0.0         #survived failed contracts, decaying
var idle_since_minute: int = -1      #minute the idle window began; -1 working, -2 idle but its Furlough is spent
var last_furlough_minute: int = -1   #minute the last Furlough completed; -1 none
var on_contract: bool = false
var beau_together: bool = false
var beau_apart_minutes: int = 0
var beau_last_tick_minute: int = -1
var beau_last_seen_minute: int = -1
var beau_hp_ticks: int = 0
var group_perk_cells_applied: Dictionary = {}  #trait_name -> true; group perks whose cell already ran
var pending_crit_rewards: Array = []  #critical success entries rolled during an encounter, applied after it
var merc_uid: int = 0  #campaign identity; 0 = none
var xp: int = 0  #lifetime experience; level is floor(xp / 100)
var age: int = 0
var age_category: String = ""  #Young, Adult or Elder once generated; empty until then
var appearance_seed: int = 0  #CharacterAppearance.roll seed stamped at generation; 0 = none
var appearance: CharacterAppearance = null  #rolled from appearance_seed at generation; null = none
var lifepath_pool: Array[String] = []  #event names this merc has qualified for
var lifepath_roll_step: int = 0         #levels gained since the last lifepath event
var beau_uid: int = 0                   #merc this one is In Love with; 0 = none
var buddy_uid: int = 0                  #merc this one is Buddy with; 0 = none
#Event name -> {"flat": {}, "mult": {}}; the stat change that event added, so it can be undone.
var lifepath_stat_deltas: Dictionary = {}
#Level-up picks: marks are "<tier>|<option>|<ordinal>"; level_ups_resolved is the last level whose picks ran.
var level_up_marks: Dictionary = {}
var level_up_log: Array[Dictionary] = []
#Gain records the GUI reads; one per level gained and one per lifepath event taken without a level.
var gain_records: Array[Dictionary] = []
var level_ups_resolved: int = -1
#Guild employment: the hire order, the minute of the hire, the flat wage and the guild's standing.
var hire_index: int = -1     #order of hire from 0; -1 never hired
var hired_minute: int = -1   #CampaignClock minute of the hire; -1 never hired
var missing_since: int = -1  #CampaignClock minute the merc abandoned a contract and went missing; -1 not missing
var monthly_salary: int = 0
var salary_ask: int = 0      #solo asking salary stamped at generation
var guild_opinion: int = 0   #-5..5
var backpay: int = 0         #salary withheld while captive
var bonus_owed: int = 0      #contract bonus share withheld while away
#One entry per accrual of backpay or bonus_owed: {"source": String, "kind": String, "amount": int}.
var owed_items: Array[Dictionary] = []
var action_uses: Dictionary = {}  #action name -> times used in battle, read by the Merc Viewer
var banked_experience_points: int = 0
var skill_points: int = 0
var tradition_skill_points: int = 0
var class_skill_trees: int = 0
var gear_use_counts: Dictionary = {}
#Gear perk grants parked until gear exists; entries are {"dsl": String, "source": String}.
var deferred_gear_grants: Array[Dictionary] = []
#Set once generation has equipped gear; later grants with no matching gear are skipped, never parked.
var gear_grants_resolved: bool = false


#Campaign identity is the merc uid.
func campaign_uid() -> int:
	return merc_uid


#Salary and bonus withheld while the merc was away; ReturnPay settles it when the merc comes back.
func back_owed() -> int:
	return backpay + bonus_owed

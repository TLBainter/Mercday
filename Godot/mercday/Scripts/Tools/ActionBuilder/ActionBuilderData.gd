class_name ActionBuilderData

#The Actions.tsv rows the action builder lists as its shared library; tests point actions_path at a scratch copy.

#Snapshot keys of ActionDispatcher.build_decision_snapshot a Require cell can test, each with its help line.
const REQUIRE_KEYS: Dictionary = {
	"weapon_drawn": "The actor has a weapon equipped and drawn.",
	"weapon_is_ranged": "The drawn weapon is a ranged weapon.",
	"has_ammo": "The actor has a round loaded.",
	"has_valid_target": "The actor has at least one valid attack target.",
	"ranged_enemy_present": "An enemy carries a ranged weapon.",
	"enemy_adjacent": "A living enemy stands within 1 pace.",
	"movement_blocked": "The actor cannot move this turn.",
	"hp_below_half": "The actor is at or below half of maximum hit points.",
	"airborne": "The actor is flying.",
	"has_form_alt": "The actor has an alternate form.",
	"seeking_mode": "The actor is searching for an enemy it cannot see.",
	"holds_grapple": "A living enemy is Grappled with the actor as its source.",
}
#Roll formula words offered before the stat keys.
const FORMULA_WORDS: Array[String] = ["melee_accuracy", "ranged_accuracy", "defend"]
#One help line per facet class the Decide entry offers.
const FACET_HELP: Dictionary = {
	"ActionRangeFacet": "Scores 1 when the row's pick has a creature inside its reach or range.",
	"AdvantageThreatFacet": "Scores 1 when leaving this cell would draw an Advantage Attack and the merc can move.",
	"AimActiveFacet": "Scores 1 when the merc's aim is currently active.",
	"AimPayoffFacet": "Scores 1 when Aim plus the follow-up attack is affordable and aiming turns a miss into a pass.",
	"AllyThreatFacet": "Scores 1 when any ally is at or below one third of its hit points.",
	"AmmoStatusFacet": "Scores 1 when the drawn ranged weapon has a round loaded; melee and unarmed score 1.",
	"AnyStateFacet": "Scores 1 when the merc holds any state named in the states export.",
	"AreaPayoffFacet": "Scores the best area's enemies minus allies hit, as a share of living enemies.",
	"AvoidanceFacet": "Scores the share of one unseen enemy's swing the merc avoids by defence and dodge.",
	"CanSeeTargetFacet": "Scores 1 when the target is out of sight now but a cell within pace can see it.",
	"CanStartClimbFacet": "Scores 1 when the merc is sized, not climbing, and a climb target is available.",
	"CombatIdleFacet": "Scores 1 until the merc has idled for 3 combat rounds, then 0.",
	"CombatReadinessFacet": "Scores depletion from low hit points, no ammo and low endurance; invert scores readiness.",
	"CoverNearbyFacet": "Scores the cover search result for cover reachable near the merc.",
	"CoverOnPathFacet": "Scores 1 unless cover toward the nearest ranged enemy needs a detour over 25%.",
	"CtxFlagFacet": "Scores 1 when the ctx entry named by key is truthy or a non-empty array.",
	"DrawnWeaponUselessFacet": "Scores 1 when the drawn ranged weapon is useless and no ranged plan holds this round.",
	"EffectiveHitChanceFacet": "Scores the share of the attack pool left after Threatened costs one die; 1 if unthreatened.",
	"EnemyApproachingFacet": "Scores 1 when the merc is Threatened or an enemy within 2 turns is closing in.",
	"EnemyDistanceFacet": "Scores 1 when the nearest enemy is adjacent; close_is_high false reverses it.",
	"EpRatioFacet": "Scores 1 when current endurance is at least half of maximum.",
	"FirearmReliabilityFacet": "Scores the chance a firearm's dice reach its misfire count; 1 for non-firearms.",
	"FocusFireFacet": "Scores 1 divided by the number of enemies.",
	"HasClimbStatFacet": "Scores 1 when the merc's climb stat is above 0.",
	"HoldUrgencyFacet": "Scores higher the longer an unseen enemy stays unseen, scaled by predicted arrival time.",
	"HpRatioFacet": "Scores the merc's current hit points as a share of maximum.",
	"InteractTargetFacet": "Scores 1 when Interact is affordable and a shut door or gate is ready to interact with.",
	"KillLikelihoodFacet": "Scores the estimated chance the merc kills the mover in the ctx.",
	"LastSeenAvailableFacet": "Scores 1 when the last target is still a living enemy in the enemy list.",
	"LastTargetFacet": "Scores 1 when the merc's last attacked creature is the mover in the ctx.",
	"MeleePreferredFacet": "Scores 1 when the merc's best melee damage rate beats its best ranged rate.",
	"MeleeReachFacet": "Scores 1 for ranged weapons, or when the target is within the melee weapon's reach.",
	"NoClearShotFacet": "Scores 1 when the drawn weapon has no good attack on a valid target and the mover must act.",
	"NotAtOptimalRangeFacet": "Scores higher the closer the nearest enemy is inside the ranged weapon's intended range.",
	"NotMisfiredFacet": "Scores 1 unless the weapon has misfired.",
	"ObstacleBlockingFacet": "Scores 1 when movement is blocked and a breakable obstacle lies adjacent toward the enemy.",
	"OpenExitsFacet": "Scores the share of 4 cells directly away from the nearest enemy that are in bounds.",
	"PoorShotQualityFacet": "Scores 1 when the merc holds a ranged weapon and ranged accuracy is under 30.",
	"RangedEnemyFacet": "Scores 1 when at least one enemy carries a ranged weapon.",
	"RangedRetreatViabilityFacet": "Scores how well a ranged or thrown weapon works after a retreat, from range and health.",
	"RangedThreatFacet": "Scores threat from ranged enemies by closeness and recent targeting; invert flips it.",
	"ScreenEdgeFacet": "Scores above 0.5 when the merc outlasts the weakest ranged ally against the unseen enemy.",
	"SelfDurabilityFacet": "Scores how many of three rounds the merc survives the unseen enemy's attacks.",
	"ShooterRiskFacet": "Scores the worst ranged ally's loss from two rounds of unseen enemy damage.",
	"ShoveFeasibilityFacet": "Scores 1 when a current target exists and is not 3 or more sizes larger.",
	"ShoveOutcomeFacet": "Scores a shove's gain from drop, slam, cover break, flank relief and Deposed setup.",
	"SightGainFacet": "Scores the extra shots the best watch cell sees compared with walking to the known cell.",
	"StateReliefFacet": "Scores 0.5 plus the relief's advantage over its best alternative; action_key picks the relief.",
	"TargetLacksStateFacet": "Scores the share of picked targets holding none of the states in the states export.",
	"ThreatLevelFacet": "Scores two rounds of the unseen enemy's damage against the party's current hit points.",
	"UnseenThreatFacet": "Scores 1 when an aware, closing enemy is known to the party and nobody sees it.",
	"WasInMeleeRangeFacet": "Scores 1 when the merc's previous cell was within its weapon's melee range.",
	"WeaponDrawnFacet": "Scores 1 when the merc has a weapon equipped and drawn.",
	"WeaponFitnessFacet": "Scores a poor weapon-to-stat fit, lowered by wear; invert scores a good fit instead.",
	"WeaponThrowableFacet": "Scores 1 when the drawn melee weapon or object should be thrown at the current target.",
	"WeaponTypeFacet": "Scores 1 when the drawn weapon is ranged (require_ranged) or non-ranged; require_drawn gates it.",
}

static var actions_path: String = ActionSheet.PATH


static func reset_paths() -> void:
	actions_path = ActionSheet.PATH


#Every row with a non-blank Action cell, column name to cell text, in file order.
static func library_rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row: Dictionary in TsvReader.load_header_rows(actions_path):
		if String(row.get("Action", "")).strip_edges() != "":
			out.append(row)
	return out


static func action_names() -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in library_rows():
		out.append(String(row["Action"]).strip_edges())
	return out


#True for a row that rolls natural or runs as Kind multi: the rows only creatures carry.
static func is_creature_row(row: Dictionary) -> bool:
	if String(ActionTokens.parse_kind(String(row.get("Kind", "")))["value"]) == "multi":
		return true
	return String(ActionTokens.parse_roll(String(row.get("Roll", "")))["mode"]) == "natural"


#The library names of the creature rows, in file order.
static func creature_action_names() -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in library_rows():
		if is_creature_row(row):
			out.append(String(row["Action"]).strip_edges())
	return out


#The library row named action_name, compared as ActionSheet keys rows; {} when there is none.
static func library_row(action_name: String) -> Dictionary:
	var wanted: String = ActionTokens.norm(action_name)
	for row: Dictionary in library_rows():
		if ActionTokens.norm(String(row["Action"])) == wanted:
			return row
	return {}


#The formula words, then every stat key of the stats sheet, without repeats.
static func formula_options() -> Array[String]:
	var out: Array[String] = []
	out.assign(FORMULA_WORDS)
	for stat_def: Dictionary in DataManager.stat_definitions:
		var key: String = str(stat_def.get("var_name", ""))
		if key != "" and not out.has(key):
			out.append(key)
	return out


#Short facet class names (no Facet suffix), sorted, as a Decide token writes them.
static func facet_classes() -> Array[String]:
	var out: Array[String] = []
	for cls: String in FACET_HELP:
		out.append(FacetFactory.short_name(cls))
	out.sort()
	return out


#The help line for a facet class written either way (CtxFlag or CtxFlagFacet); "" for an unknown class.
static func facet_help(facet_class: String) -> String:
	var found: Dictionary = FacetFactory.lookup(facet_class)
	if found.is_empty():
		return ""
	return String(FACET_HELP.get(String(found["class"]), ""))


#Appends key:yes|no to a Require cell, dropping any earlier token that names the same key.
static func require_with(cell: String, key: String, value: bool) -> String:
	var tokens: Array[String] = []
	for token: String in ActionTokens.split_cell(cell):
		if ActionTokens.norm(token).get_slice(":", 0) != ActionTokens.norm(key):
			tokens.append(token.strip_edges())
	tokens.append("%s:%s" % [key, "yes" if value else "no"])
	return "|".join(tokens)

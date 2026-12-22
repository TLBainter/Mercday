class_name CalledShotSystem

#Called Shot options: value = successes removed; state options carry rounds (0 = no timer).
const OPTIONS: Dictionary = {
	"calf": {"label": "Calf", "value": 1, "state": "Hobbled", "rounds": 1},
	"ear": {"label": "Ear", "value": 1, "state": "Deafened", "rounds": 1},
	"eye": {"label": "Eye", "value": 2, "state": "Blinded", "rounds": 1},
	"face": {"label": "Face", "value": 4, "lifepath": "Scarred"},
	"heel": {"label": "Heel", "value": 3, "state": "Deposed", "rounds": 0},
	"mouth": {"label": "Mouth", "value": 2, "state": "Mute", "rounds": 1},
	"throat": {"label": "Throat", "value": 5, "state": "Vulnerable", "rounds": 1},
	"vital_organ": {"label": "Vital Organ", "value": 3, "state": "Shocked", "rounds": 1},
	"wing": {"label": "Wing", "value": 2, "state": "Grounded", "rounds": 1, "flyer_only": true},
	"wound": {"label": "Wound", "value": 4, "crit": true},
	"wrist": {"label": "Wrist", "value": 2, "drop": true},
}

const ORIGIN := "engine:called_shot"
const SHOCKED := "Shocked"
#active_states key: the round in which the target's turn end closes its called shot Shocked grace.
const SHOCK_GRACE := "called_shock_grace_round"
#The target resists a called shot Shocked with this trial; each level it holds over the caller adds one die, to the cap.
const SHOCK_RESIST := "Resist:Vigor:2"
const SHOCK_LEVEL_GAP_MAX := 10
const DROP_VALUE := 2.0
const WOUND_VALUE := 1.0

#Face is never chosen by the AI; it buys a lifepath event and nothing the battle can use.
const AI_OPTIONS: Array[String] = ["calf", "ear", "eye", "heel", "mouth", "throat",
	"vital_organ", "wing", "wound", "wrist"]

static var force_every := false
static var force_option := ""
static var calls_made := 0
static var calls_landed := 0


static func value(key: String) -> int:
	var opt: Dictionary = OPTIONS.get(key, {})
	return int(opt.get("value", 0))


static func label(key: String) -> String:
	var opt: Dictionary = OPTIONS.get(key, {})
	return str(opt.get("label", ""))


#Whether this option can do anything to this target right now.
static func is_valid(merc: Battler, target: Battler, key: String, state: BattleState) -> bool:
	if not OPTIONS.has(key):
		return false
	if target == null or target.is_dead or target.off_field:
		return false
	var opt: Dictionary = OPTIONS[key]
	var state_name := str(opt.get("state", ""))
	if state_name != "" and not state_open(merc, target, state_name, str(opt.get("label", "")), state):
		return false
	if bool(opt.get("flyer_only", false)) and not target.is_flying():
		return false
	if bool(opt.get("drop", false)):
		return target.weapon_drawn and target.equipped_weapon != null and not target.equipped_weapon.is_virtual
	if str(opt.get("lifepath", "")) != "":
		return target is MercenaryData \
			and not LifepathProgression.has_event(target as MercenaryData, str(opt["lifepath"]))
	return true


#Whether a called shot state can still take hold as far as the caller knows: not held, not in the shock grace, not known immune.
static func state_open(merc: Battler, target: Battler, state_name: String, alt: String, state: BattleState) -> bool:
	if ConstStates.has_state(target, state_name):
		return false
	if state_name == SHOCKED and in_shock_grace(merc, target, state):
		return false
	return state == null or not CombatApplicator.known_immune(merc, target, state_name, alt)


static func call_line(merc: Battler, key: String, state: BattleState) -> String:
	return call_line_text(merc, label(key), value(key), state)


static func call_line_text(merc: Battler, text: String, v: int, state: BattleState) -> String:
	return "  %s calls the shot: %s (%d)!" % [BattleState.colored_name(merc, state), text, v]


#A critical always lands; otherwise the target must mark HP past the defence, not the min 1 floor alone,
#and one core success must be left over after the called shot cost.
static func landed(atk: Dictionary, hp_before: int, target: Battler) -> bool:
	if bool(atk.get("critical", false)):
		return true
	if atk.has("core_successes") and int(atk["core_successes"]) < 1:
		return false
	if bool(atk.get("min_1_only", false)):
		return false
	return hp_before - ExcessPool.hp_total(target) >= 1


static func after_hit(merc: Battler, target: Battler, key: String, atk: Dictionary,
		hp_before: int, state: BattleState, enhancements: int = 0) -> Array[String]:
	var lines: Array[String] = []
	if not OPTIONS.has(key) or target == null:
		return lines
	if not landed(atk, hp_before, target):
		var no_core := atk.has("core_successes") and int(atk["core_successes"]) < 1
		if no_core and EncounterLogger.is_active():
			EncounterLogger.log_verbose("CALLED SHOT CORE: %s vs %s no core success left, no effect" % [
				merc.merc_name if merc != null else "?", target.merc_name])
		elif bool(atk.get("min_1_only", false)) and EncounterLogger.is_active():
			EncounterLogger.log_verbose("CALLED SHOT FLOOR: %s vs %s min 1 mark only, no effect" % [
				merc.merc_name if merc != null else "?", target.merc_name])
		lines.append("  The called shot to the %s has no effect." % label(key).to_lower())
		return lines
	calls_landed += 1
	if target.is_dead or target.off_field:
		return lines
	lines.append_array(apply_effect(merc, target, key, atk, state, enhancements))
	return lines


static func apply_effect(merc: Battler, target: Battler, key: String, atk: Dictionary,
		state: BattleState, enhancements: int = 0) -> Array[String]:
	var lines: Array[String] = []
	var opt: Dictionary = OPTIONS.get(key, {})
	if opt.is_empty():
		return lines
	var state_name := str(opt.get("state", ""))
	if state_name != "":
		if state_name == SHOCKED and not StateEffects.is_immune(target, SHOCKED) \
				and _resists_shock(merc, target, state, lines):
			_mark_shock_grace(merc, target, state)
			return lines
		var applied := _apply_state(merc, target, state_name, int(opt.get("rounds", 0)), state, lines)
		if applied and state_name == SHOCKED:
			_mark_shock_grace(merc, target, state)
		if applied and bool(opt.get("flyer_only", false)) and state != null:
			var h := state.get_height(target)
			if h > 0:
				state.set_height(target, 0)
				lines.append_array(FallResolver.resolve_fall(target, h, state))
		return lines
	if bool(opt.get("crit", false)):
		lines.append("  %s strikes a grievous wound!" % BattleState.colored_name(merc, state))
		if not bool(atk.get("critical", false)):
			lines.append_array(WeaponReactiveSystem.fire_trigger(merc, "on_crit", target, atk, state,
				enhancements))
		return lines
	if bool(opt.get("drop", false)):
		if target.weapon_drawn and target.equipped_weapon != null and not target.equipped_weapon.is_virtual:
			lines.append_array(WeaponActionExecutor.execute_drop(target, state, "called shot"))
		else:
			lines.append("  %s has nothing to drop." % BattleState.colored_name(target, state))
		return lines
	var event_name := str(opt.get("lifepath", ""))
	if event_name != "" and target is MercenaryData:
		lines.append("  %s is scarred!" % BattleState.colored_name(target, state))
		lines.append_array(LifepathProgression.force(target as MercenaryData, event_name))
	return lines


static func _apply_state(merc: Battler, target: Battler, state_name: String, rounds: int,
		state: BattleState, lines: Array[String]) -> bool:
	return apply_state_without_roll(merc, target, state_name, rounds, ORIGIN, state, lines)


#A weapon rider state with no roll; false leaves the target untouched when it already holds the state,
#is in the shock grace or is immune. A landed Shocked opens the same grace a Vital Organ shock does.
static func apply_rider_state(merc: Battler, target: Battler, state_name: String, rounds: int, origin: String,
		state: BattleState, lines: Array[String]) -> bool:
	if ConstStates.has_state(target, state_name):
		return false
	if state_name == SHOCKED and in_shock_grace(merc, target, state):
		return false
	if not apply_state_without_roll(merc, target, state_name, rounds, origin, state, lines):
		return false
	if state_name == SHOCKED:
		_mark_shock_grace(merc, target, state)
	return true


#Applies one state outside the resist cascade; returns false when the target shrugged it off.
static func apply_state_without_roll(merc: Battler, target: Battler, state_name: String, rounds: int,
		origin: String, state: BattleState, lines: Array[String]) -> bool:
	if not StateCascade.apply_state(target, state_name, merc, "", origin):
		lines.append("  %s is immune to %s!" % [BattleState.colored_name(target, state), state_name])
		if state != null:
			state.learn_state_immunity(merc, target, state_name)
		return false
	if rounds > 0 and state != null:
		state.set_state_timer(target, state_name, StateInfliction.expiry_round(state, rounds), "")
	var text := StateInfliction.narrate(target, state_name, merc, state, "afflict_text")
	if text != "":
		lines.append("  " + text)
	if merc.campaign_uid() > 0:
		LifepathTally.record_inflicted(merc as MercenaryData, state_name)
	TraitRuntime.on_state_gained(target, state_name, state, lines)
	return true


#The target's Resist against the called shot Shocked; true when it passes and the shock does not take.
static func _resists_shock(merc: Battler, target: Battler, state: BattleState, lines: Array[String]) -> bool:
	var spec := StateInfliction.parse_resist(SHOCK_RESIST)
	var gap := shock_level_gap(merc, target)
	var result := StateInfliction.resist_check(target, spec, SHOCKED, 0, gap, null, merc)
	var passed := bool(result["passed"])
	lines.append("  %s %s %s! [Resist %s: %d]" % [BattleState.colored_name(target, state),
		"resists" if passed else "fails to resist", SHOCKED, str(spec["stat"]).capitalize(), int(result["successes"])])
	if EncounterLogger.is_active():
		EncounterLogger.log_verbose("INFLICT: %s %s Resist(%s) %d/%d gap=%d -> %s source=%s" % [
			target.merc_name, SHOCKED, str(spec["stat"]), int(result["successes"]), int(spec["trial"]), gap,
			"RESISTED" if passed else "AFFLICTED", merc.merc_name if merc != null else "none"])
	return passed


#Levels the target holds over the caller, 0 to SHOCK_LEVEL_GAP_MAX.
static func shock_level_gap(merc: Battler, target: Battler) -> int:
	if merc == null or target == null:
		return 0
	var gap := int(target.stats.get("level", 0)) - int(merc.stats.get("level", 0))
	return clampi(gap, 0, SHOCK_LEVEL_GAP_MAX)


#Chance the target resists a called shot Shocked, on the same roll _resists_shock makes.
static func shock_resist_chance(merc: Battler, target: Battler) -> float:
	if target == null:
		return 0.0
	return StateInfliction.resist_chance(target, StateInfliction.parse_resist(SHOCK_RESIST), SHOCKED, 0,
		shock_level_gap(merc, target), null, merc)


#The called shot Shocked ends at the target's next turn end; the grace runs to the turn end after that.
static func _mark_shock_grace(merc: Battler, target: Battler, state: BattleState) -> void:
	if state == null:
		return
	var now := maxi(1, state.round_number)
	var shock_ends := now if _acts_after(target, merc, state) else now + 1
	target.active_states[SHOCK_GRACE] = shock_ends + 1


#True while the target may not be Shocked by a called shot: before its turn end in the grace round.
static func in_shock_grace(merc: Battler, target: Battler, state: BattleState) -> bool:
	var grace := int(target.active_states.get(SHOCK_GRACE, 0))
	if grace <= 0 or state == null:
		return false
	var now := maxi(1, state.round_number)
	if now != grace:
		return now < grace
	return not _acts_after(merc, target, state)


#True when a takes its turn after b in the round; false when either is outside the turn order.
static func _acts_after(a: Battler, b: Battler, state: BattleState) -> bool:
	var ia := state.turn_queue.find(a)
	var ib := state.turn_queue.find(b)
	return ia >= 0 and ib >= 0 and ia > ib


#The needs_head stat; true when the stat is absent.
static func needs_head(merc: Battler) -> bool:
	if merc == null:
		return false
	return bool(merc.stats.get("needs_head", true))


#True when the merc stands behind the target: its facing is where it last struck, else where it last moved.
static func faces_away(target: Battler, merc: Battler, state: BattleState) -> bool:
	if target == null or merc == null or state == null or state.battlefield == null:
		return false
	var facing := Vector2i.ZERO
	var focus: Battler = state.last_attacked.get(target) as Battler
	if focus != null and focus != merc and BattleState._is_alive(focus) and not focus.off_field:
		facing = state.get_position(focus) - state.get_position(target)
	elif (state.escalation.get(target, {}) as Dictionary).has("last_move_from"):
		var from3: Vector3i = state.escalation[target]["last_move_from"]
		facing = state.get_position(target) - Vector2i(from3.x, from3.y)
	else:
		return false
	if facing == Vector2i.ZERO:
		return false
	var to_merc := state.get_position(merc) - state.get_position(target)
	return to_merc.x * facing.x + to_merc.y * facing.y < 0


#The perk rows that make a called shot of their own (Atlas Vertebra, Skull Splitter).
static func perk_ready(merc: Battler, target: Battler, info: Dictionary,
		state: BattleState) -> bool:
	if merc == null or target == null or state == null or state.battlefield == null:
		return false
	if not BattleState._is_alive(target) or target.off_field:
		return false
	if not PerkValuation.sees_target(merc, target, state):
		return false
	if state.distance_to(merc, target) > 1:
		return false
	var parts: PackedStringArray = info.get("parts", PackedStringArray())
	var flags := perk_flags(info)
	if flags.has("two_handed") and not WeaponArmorPerkLibrary.is_wielding_two_handed(merc):
		return false
	if flags.has("neck_facing_away") and not faces_away(target, merc, state):
		return false
	return parts.size() > int(info.get("effect_start", 2)) + 1


static func perk_called_shot(merc: Battler, perk: TraitData, target: Battler,
		info: Dictionary, state: BattleState, enhancements: int) -> Array[String]:
	var lines: Array[String] = []
	var parts: PackedStringArray = info.get("parts", PackedStringArray())
	var start := int(info.get("effect_start", 2))
	if parts.size() <= start + 1:
		return lines
	var v := int(parts[start + 1])
	var flags := perk_flags(info)
	lines.append("  %s %s" % [BattleState.colored_name(merc, state), PerkActionExecutor._perk_announce(perk)])
	lines.append(call_line_text(merc, _perk_label(perk), v, state))
	calls_made += 1
	var hp_before := ExcessPool.hp_total(target)
	target.active_states.erase("pain_fired")
	var res := PerkActionExecutor._perk_attack(merc, target, state, enhancements, 0, 0, 0, "",
		_perk_label(perk), v, "CalledShot")
	lines.append_array(res["lines"] as Array[String])
	if not landed(res["atk"] as Dictionary, hp_before, target):
		lines.append("  The called shot to the %s has no effect." % _perk_label(perk).to_lower())
		return lines
	calls_landed += 1
	if flags.has("damage") and flags.has("pain_limit"):
		var pain := int(target.stats.get("pain_limit", 0))
		var dealt := hp_before - ExcessPool.hp_total(target)
		if pain > dealt and BattleState._is_alive(target):
			lines.append_array(CombatApplicator.deal_direct(merc, target, pain - dealt,
				PerkActionExecutor._perk_damage_type(merc), state, "Atlas Vertebra"))
	if flags.has("debilitated_on_1hp") and BattleState._is_alive(target) and ExcessPool.hp_total(target) <= 1:
		_apply_state(merc, target, "Debilitated", 0, state, lines)
	if flags.has("instant_kill_on_pain") and BattleState._is_alive(target) \
			and bool(target.active_states.get("pain_fired", false)):
		if needs_head(target):
			lines.append_array(CombatApplicator.slay(merc, target, state, "  %s splits the skull of %s!"))
		else:
			lines.append("  %s survives without a head!" % BattleState.colored_name(target, state))
	return lines


#The trait name in parentheses ("Atlas Vertebra"), else the trailing trait name.
static func _perk_label(perk: TraitData) -> String:
	if perk == null:
		return ""
	var name := WeaponArmorPerkLibrary.perk_display_name(perk)
	var open := name.find("(")
	var close := name.rfind(")")
	if open >= 0 and close > open + 1:
		return name.substr(open + 1, close - open - 1)
	return name


static func perk_flags(info: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var parts: PackedStringArray = info.get("parts", PackedStringArray())
	var start := int(info.get("effect_start", 2)) + 2
	for i: int in range(start, parts.size()):
		out.append(parts[i])
	return out

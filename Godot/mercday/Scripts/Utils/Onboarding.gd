class_name Onboarding
extends RefCounted

#Guided first-run state: the launch flag and the ordered steps a new guild walks through.

const FLAG: String = "--onboarding"
const STEP_PLACE_HALL: StringName = &"place_hall"
const STEPS: Array[StringName] = [STEP_PLACE_HALL]
const LENDER_ROW: Dictionary = {
	"name": "Smit, Inc.", "rel": 0, "base": 0.1, "cap": 500, "away_hours": 40, "term_months": 12,
}

static var changed_hooks: Array[Callable] = []

static var _enabled: int = -1
static var _next: int = 0
static var _active: bool = false
static var _walkthrough: bool = false
static var _flags: Dictionary = {}


#True when the launch carried the onboarding flag; read once, then held until set_enabled changes it.
static func enabled() -> bool:
	if _enabled < 0:
		_enabled = 1 if OS.get_cmdline_user_args().has(FLAG) else 0
	return _enabled == 1


#Turns onboarding on or off and starts the steps over.
static func set_enabled(value: bool) -> void:
	_enabled = 1 if value else 0
	_next = 0


#The step the player is on; empty when onboarding is off or every step is finished.
static func step() -> StringName:
	if not enabled() or _next >= STEPS.size():
		return &""
	return STEPS[_next]


#Marks the current step done when it is the named one; false for any other step.
static func finish(name: StringName) -> bool:
	if step() != name:
		return false
	_next += 1
	return true


#True once every step is finished; false when onboarding is off.
static func complete() -> bool:
	return enabled() and _next >= STEPS.size()


#Starts the new-game script with every window flag at its walkthrough value.
static func begin(walkthrough: bool) -> void:
	_active = true
	_walkthrough = walkthrough
	_flags = default_flags()
	_call_hooks()


static func default_flags() -> Dictionary:
	return {
		&"hide_chrome": true,
		&"hide_labels": false,
		&"map_locked": true,
		&"map_live": false,
		&"lit_tile": &"",
		&"lenders": [LENDER_ROW.duplicate(true)],
		&"loan_amount": 500,
		&"instant_loan": true,
		&"fixed_salary": true,
		&"roster": [],
		&"solo_contracts": true,
		&"foot_only": true,
		&"hall_minutes": 1440,
		&"sure_first": true,
		&"sure_contract": &"",
	}


static func active() -> bool:
	return _active


static func walkthrough() -> bool:
	return _walkthrough


#The named flag while the script runs; the fallback when it is not running or the flag is unset.
static func flag(name: StringName, fallback: Variant = null) -> Variant:
	if not _active:
		return fallback
	return _flags.get(name, fallback)


#Writing the value a flag already holds calls no hook, so a hook may set flags without looping; no write while the
#script is not running.
static func set_flag(name: StringName, value: Variant) -> void:
	if not _active:
		return
	if _flags.has(name) and typeof(_flags[name]) == typeof(value) and _flags[name] == value:
		return
	_flags[name] = value
	_call_hooks()


#Clears every flag and leaves the script.
static func end() -> void:
	_active = false
	_walkthrough = false
	_flags = {}
	_call_hooks()


static func to_dict() -> Dictionary:
	return {"active": _active, "walkthrough": _walkthrough, "flags": _flags.duplicate(true)}


static func from_dict(d: Dictionary) -> void:
	_active = bool(d.get("active", false))
	_walkthrough = bool(d.get("walkthrough", false))
	_flags = {}
	var flags: Variant = d.get("flags", {})
	if flags is Dictionary:
		for key: Variant in flags:
			_flags[StringName(str(key))] = flags[key]
	_call_hooks()


static func _call_hooks() -> void:
	for hook: Callable in changed_hooks.duplicate():
		if hook.is_valid():
			hook.call()

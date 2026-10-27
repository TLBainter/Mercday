class_name ConstDamageTypes

const STANDARD  = "Standard"
const ELEMENTAL = "Elemental"
const ESOTERIC  = "Esoteric"

const DAMAGE_TYPES: Dictionary = {
	"Impale":   {"category": STANDARD, "block_min_1": true},
	"Lacerate": {"category": STANDARD, "dodge_min_1": true},
	"Strike":   {"category": STANDARD, "defend_halved": true},
	"Acid":     {"category": ELEMENTAL, "defend_blocked": true},
	"Electric": {"category": ELEMENTAL},
	"Fire":     {"category": ELEMENTAL, "fire_first_point": true},
	"Frost":    {"category": ELEMENTAL},
	"Toxic":    {"category": ELEMENTAL},
	"Holy":     {"category": ESOTERIC, "dodge_blocked": true},
	"Rot":      {"category": ESOTERIC},
	"Sonic":    {"category": ESOTERIC, "is_direct": true},
	"Will":     {"category": ESOTERIC, "is_direct": true, "will_hp_floor": true},
	"Fall":     {"category": STANDARD, "is_direct": true},
}


static func get_type(name: String) -> Dictionary:
	return DAMAGE_TYPES.get(name, {})


static func all_type_names() -> Array:
	return DAMAGE_TYPES.keys()

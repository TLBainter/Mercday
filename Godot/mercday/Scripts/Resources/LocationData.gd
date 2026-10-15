class_name LocationData extends Resource

#Location Type values that count as a settlement wherever the code tests for one.
const SETTLEMENT_TYPES: Array[String] = ["Settlement", "Uppercity", "Undercity"]

var location_name: String
var prefix: String
var parent: LocationData
var location_type: String
var environment: String
var demonym: String
var avg_temperature: float
var knowledge_buffs: Dictionary
var tool_buffs: Dictionary
var circumstance_buffs: Dictionary
var ancestry_buffs: Dictionary
var bloodline_buffs: Dictionary
var heritage_buffs: Dictionary
var ancestry_debuffs: Dictionary
#The Country names this location lies in; a Country holds itself.
var nations: Array[String] = []


#The base family of a special Environment name (Hill gives Plain); any other name gives itself.
const BASE_ENVIRONMENTS: Dictionary = {
	"Hill": "Plain", "Valley": "Plain", "Cliff": "Mountain", "Wasteland": "Desert", "Chaos Ruin": "Desert",
	"Waterlogged Chaos Ruin": "Marsh", "Haunted Forest": "Forest", "Snowy Forest": "Forest", "Rain Forest": "Forest",
	"Open Water": "Water",
}


const EXTRA_FAMILIES: Dictionary = {"Snowy Forest": "Snowy"}


static func base_environment(env: String) -> String:
	var e: String = env.strip_edges()
	return str(BASE_ENVIRONMENTS.get(e, e))


#Every family a requirement cell may name an Environment by: its base family plus any extra (Snowy Forest also counts as Snowy).
static func families(env: String) -> Array[String]:
	var out: Array[String] = [base_environment(env)]
	var extra: String = str(EXTRA_FAMILIES.get(env.strip_edges(), ""))
	if extra != "":
		out.append(extra)
	return out


static func is_settlement_type(t: String) -> bool:
	return SETTLEMENT_TYPES.has(t)


#Countries, Settlements and Areas host contracts; Domains and the Dungeon and Cavern Areas (map rule only) do not.
static func type_hosts(type_name: String, env: String) -> bool:
	if type_name == "Country" or is_settlement_type(type_name):
		return true
	if type_name == "Area":
		var e: String = env.strip_edges()
		return e != "Dungeon" and e != "Cavern"
	return false


func hosts_contracts() -> bool:
	return type_hosts(location_type, environment)

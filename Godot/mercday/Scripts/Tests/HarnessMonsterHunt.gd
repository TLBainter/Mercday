class_name HarnessMonsterHunt

#"--force-monster-hunt[=<Type>]": the sample monster sheet loads and every test contract runs Slay the Monster as its
#primary against a monster target of that creature type, Beast when none is given.

const FLAG: String = "--force-monster-hunt"
const SAMPLE_SHEET: String = "res://Scripts/Tests/Fixtures/MonsterSample.tsv"
const DEFAULT_TYPE: String = "Beast"


static func enabled() -> bool:
	for arg: String in OS.get_cmdline_user_args():
		if HarnessFlags.flag_name(arg) == FLAG:
			return true
	return false


static func target_type() -> String:
	var spec: String = HarnessFlags.auto_spec(FLAG).strip_edges()
	return spec if spec != "" else DEFAULT_TYPE


static func load_sample_sheet() -> bool:
	return MonsterSheet.load_sheet(SAMPLE_SHEET)


#Points the contract at the monster target and the monster event; the knowledge boosts follow the target.
static func aim(contract: ContractData) -> void:
	if contract == null:
		return
	contract.target = "%s:%s:%s" % [ContractTarget.SOURCE_MONSTER, target_type(), ContractTarget.PICK_ALL]
	if not contract.primary_event_pool.has(EnemyTeamBuilder.MONSTER_EVENT):
		contract.primary_event_pool.append(EnemyTeamBuilder.MONSTER_EVENT)
	contract.assigned_primary_event = EnemyTeamBuilder.MONSTER_EVENT
	MonsterKnowledge.add_target_boosts(contract)

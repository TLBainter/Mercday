class_name CombatIdleFacet extends DecisionFacet

const IDLE_THRESHOLD := 3

func evaluate(merc: MercenaryData, _ctx: Dictionary) -> float:
	return 0.0 if merc.combat_idle_rounds >= IDLE_THRESHOLD else 1.0

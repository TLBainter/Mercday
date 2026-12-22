class_name DamageSpec

#Evaluates ActionTokens.parse_expr terms for effect rows: damage packets, severity and inflict flaws.
#Dice count one per die that meets the roll threshold, stats add their value, "a/b" of two stats is the higher one
#and any other divisor rounds down.


#Sum of the terms for src; roll holds "successes", "threshold" and "weapon" (the weapon dice and flat bonus).
static func evaluate(terms: Array, src: Battler, roll: Dictionary = {}) -> int:
	var total: int = 0
	for term: Dictionary in terms:
		total += int(term["sign"]) * term_value(term, src, roll)
	return total


static func term_value(term: Dictionary, src: Battler, roll: Dictionary) -> int:
	var head: Dictionary = term["atom"]
	var div: Dictionary = term["div"]
	if div.is_empty():
		return atom_value(head, src, roll)
	if String(head.get("kind", "")) == "stat" and String(div.get("kind", "")) == "stat":
		return maxi(atom_value(head, src, roll), atom_value(div, src, roll))
	var by: int = atom_value(div, src, roll)
	if by == 0:
		return 0
	return floori(float(atom_value(head, src, roll)) / float(by))


static func atom_value(atom: Dictionary, src: Battler, roll: Dictionary) -> int:
	match String(atom.get("kind", "")):
		"int":
			return int(atom["value"])
		"success":
			return int(roll.get("successes", 0))
		"weapon":
			return int(roll.get("weapon", 0))
		"dice":
			var threshold: float = float(roll.get("threshold", 100.0))
			var hits: int = 0
			for _d: int in range(int(atom["count"])):
				if AttackSystem.die_hits(int(atom["sides"]), threshold):
					hits += 1
			return hits
		"max":
			return maxi(atom_value(atom["a"], src, roll), atom_value(atom["b"], src, roll))
		"min":
			return mini(atom_value(atom["a"], src, roll), atom_value(atom["b"], src, roll))
		"stat":
			return stat_value(src, String(atom["stat"]))
	return 0


static func stat_value(src: Battler, stat: String) -> int:
	if src == null:
		return 0
	if stat == "size":
		return src.unit_size()
	return int(src.stats.get(stat, 0))


#Severity of an inflicted state from its sev terms on the source; 1 when the row names none.
static func severity(terms: Array, src: Battler) -> int:
	if terms.is_empty():
		return 1
	return maxi(1, evaluate(terms, src, {"threshold": 100.0}))

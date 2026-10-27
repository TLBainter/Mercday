class_name BuilderTimelineTests

#TimelineGrammar, the timeline rules of ContractRowWriter and ContractDataValidator, the pending timeline
#check rows ContractRowWriter appends and ContractDraft.timeline_checks.
#Run: godot --headless --path . -- --builder-timeline-tests

const TIMELINE_KEYS: Array[String] = ["ok", "check", "timeline_checks", "error"]
#A branching timeline example in canonical form.
const TL_BRANCHING: String = ("a=event:Fight Bandits time=120 ; b1=event:Chase if a.failure cfg=chase=vehicle,chasing=mercs ; "
	+ "b2=check:Interrogate if a.success role=Leader ; c=check:Deliver fail")
const TL_TREE: String = ("a=check:Scout ; a1=event:Ambush if a.success fail ; a2=check:Detour if a.failure ; "
	+ "b=check:Deliver ; c=check:Pay fail")
const TL_NESTED: String = "a=event:A ; b=event:B if a.success ; c=event:C if b.success ; d=event:D fail"
const TL_LATE: String = "a=event:A ; b=event:B ; c=event:C if a.success ; d=event:D fail"


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var sums: Dictionary = SheetFixtures.sheet_sums()
	_case_timeline_parse(res)
	_case_timeline_errors(res)
	_case_timeline_mishap(res)
	_case_timeline_names(res)
	_case_timeline_walk(res)
	_case_timeline_ids(res)
	_case_timeline_tree(res)
	_case_timeline_layout(res)
	BuilderFixtures._scratch_case(res, "writer_timeline_rules", _case_writer_timeline_rules)
	BuilderFixtures._scratch_case(res, "writer_timeline_pending", _case_writer_timeline_pending)
	BuilderFixtures._scratch_case(res, "writer_timeline_sheet", _case_writer_timeline_sheet)
	_case_validator_timeline(res)
	_case_draft_timeline_checks(res)
	BuilderFixtures._scratch_case(res, "draft_from_row_timeline", _case_draft_from_row_timeline)
	SheetFixtures.tsv_guard(res, sums)
	SheetFixtures.fixture_check(res, "fixture_untouched")
	return TestFixtures.summarize(res, "BUILDER TIMELINE")


#Each entry [name, [[cell, wanted TimelineGrammar.error], ...]] is one check that passes when every cell gives its text.
static func _tl_table(res: Dictionary, table: Array) -> void:
	for entry: Array in table:
		var off: Array[String] = []
		for pair: Array in (entry[1] as Array):
			var got: String = TimelineGrammar.error(String(pair[0]))
			if got != String(pair[1]):
				off.append("[%s]: %s" % [String(pair[0]), got])
		TestFixtures.check(res, String(entry[0]), off.is_empty(),
			TestFixtures.detail(off, (entry[1] as Array).size(), "cells misjudged"))


#Every field of every step, typed included, for field-by-field compares.
static func _tl_fields(steps: Array) -> String:
	var parts: PackedStringArray = []
	for item: Variant in steps:
		var s: TimelineGrammar.Step = item
		parts.append("%s|%s|%s|%s|%s|%s|%s|%s|%d|%d|%d|%s|%s|%s" % [s.id, s.kind, s.name, s.if_id, s.if_outcome, str(s.fail),
			s.role, s.reward, s.time, s.unsavory, s.chance, s.cons, s.cfg, str(s.typed)])
	return " / ".join(parts)


static func _tl_format(cell: String) -> String:
	return TimelineGrammar.format(TimelineGrammar.parse(cell))


#The parse of single cells and the branching example, canonical format, round trips, and cons and cfg normalizing.
static func _case_timeline_parse(res: Dictionary) -> void:
	var one: Array = TimelineGrammar.parse("a=event:Fight Bandits")
	TestFixtures.check(res, "tl_parse_single", _tl_fields(one) == "a|event|Fight Bandits|||false|||0|0|0|||false"
		and TimelineGrammar.syntax_error("a=event:Fight Bandits") == "", _tl_fields(one))
	var example_steps: Array = TimelineGrammar.parse(TL_BRANCHING)
	var shaped: bool = example_steps.size() == 4
	if shaped:
		var a: TimelineGrammar.Step = example_steps[0]
		var b1: TimelineGrammar.Step = example_steps[1]
		var b2: TimelineGrammar.Step = example_steps[2]
		var c: TimelineGrammar.Step = example_steps[3]
		shaped = a.id == "a" and a.name == "Fight Bandits" and a.time == 120 and b1.id == "b1" and b1.if_id == "a" \
			and b1.if_outcome == "failure" and b1.cfg == "chase=vehicle; chasing=mercs" and b2.kind == "check" \
			and b2.role == "Leader" and b2.if_outcome == "success" and c.kind == "check" and c.name == "Deliver" \
			and c.fail and not c.typed
	var literal: String = ("a=event:Fight Bandits; b1=event:Chase if a.failure; b2=check:Interrogate if a.success role=Leader; "
		+ "c=check:Deliver fail")
	var literal_ids: Array[String] = []
	for item: Variant in TimelineGrammar.parse(literal):
		var step: TimelineGrammar.Step = item
		if not step.typed:
			literal_ids.append(step.id)
	shaped = shaped and TimelineGrammar.error(literal) == "" and literal_ids == ["a", "b1", "b2", "c"]
	TestFixtures.check(res, "tl_parse_example_branching", shaped and TimelineGrammar.error(TL_BRANCHING) == "", _tl_fields(example_steps))
	var shuffled: String = "a=event:Chase cfg=chase=vehicle time=30 ; b=check:Deliver role=Leader fail"
	var ordered: String = _tl_format(shuffled)
	TestFixtures.check(res, "tl_parse_any_token_order", TimelineGrammar.error(shuffled) == ""
		and ordered == "a=event:Chase time=30 cfg=chase=vehicle,chasing=mercs ; b=check:Deliver fail role=Leader", ordered)
	TestFixtures.check(res, "tl_format_canonical", _tl_format(TL_BRANCHING) == TL_BRANCHING, _tl_format(TL_BRANCHING))
	var messy: String = ("a=event:Fight Bandits  time=120;b1=event:Chase   if a.failure cfg=chasing=target ;  "
		+ "c=check:Deliver fail")
	var tidy: String = _tl_format(messy)
	TestFixtures.check(res, "tl_round_trip_idempotent", _tl_format(tidy) == tidy and tidy == "a=event:Fight Bandits "
		+ "time=120 ; b1=event:Chase if a.failure cfg=chase=foot,chasing=target ; c=check:Deliver fail", tidy)
	TestFixtures.check(res, "tl_round_trip_fields", _tl_fields(TimelineGrammar.parse(messy))
		== _tl_fields(TimelineGrammar.parse(tidy)) and _tl_fields(example_steps) == _tl_fields(TimelineGrammar.parse(_tl_format(TL_BRANCHING))),
		_tl_fields(TimelineGrammar.parse(tidy)))
	var reordered: String = "a=event:A cons=guild, hp -2 ; b=event:B fail"
	var cons_out: String = _tl_format(reordered)
	var cons_steps: Array = TimelineGrammar.parse(reordered)
	TestFixtures.check(res, "tl_round_trip_cons_reorder", cons_out == "a=event:A cons=hp -2, guild -1 ; b=event:B fail"
		and _tl_format(cons_out) == cons_out and (cons_steps[0] as TimelineGrammar.Step).cons == "hp -2, guild -1", cons_out)
	var partial: String = "a=event:Chase cfg=chasing=target ; b=event:B fail"
	var partial_out: String = _tl_format(partial)
	var partial_steps: Array = TimelineGrammar.parse(partial)
	TestFixtures.check(res, "tl_round_trip_cfg_partial", partial_out == "a=event:Chase cfg=chase=foot,chasing=target ; "
		+ "b=event:B fail" and _tl_format(partial_out) == partial_out
		and (partial_steps[0] as TimelineGrammar.Step).cfg == "chase=foot; chasing=target", partial_out)
	var blank: String = "a=event: ; b=event: fail"
	var blank_steps: Array = TimelineGrammar.parse(blank)
	TestFixtures.check(res, "tl_parse_empty_name_round_trip", TimelineGrammar.syntax_error(blank) == ""
		and blank_steps.size() == 2 and (blank_steps[1] as TimelineGrammar.Step).name == ""
		and (blank_steps[1] as TimelineGrammar.Step).fail and _tl_format(blank) == blank
		and TimelineGrammar.rule_error(blank_steps) == "Step a: pick an event or a check", _tl_format(blank))
	var multi: String = "a=event:A cons=retry -1, hp -2, ep, mp -9, guild -3 ; b=event:B fail"
	var multi_steps: Array = TimelineGrammar.parse(multi)
	var multi_cons: String = (multi_steps[0] as TimelineGrammar.Step).cons if multi_steps.size() == 2 else ""
	TestFixtures.check(res, "tl_cons_multi_kind", TimelineGrammar.error(multi) == ""
		and multi_cons == "retry -1, hp -2, ep -1, mp -9, guild -3", multi_cons)
	var defaults: Array[String] = [_tl_format("a=event:Chase cfg=chase=foot,chasing=mercs ; b=event:B fail"),
		_tl_format("a=event:Chase cfg=chase=foot ; b=event:B fail")]
	TestFixtures.check(res, "tl_cfg_default_omitted", defaults[0] == "a=event:Chase ; b=event:B fail"
		and defaults[1] == defaults[0], " | ".join(defaults))
	var rewarded: String = "a=check:Scout reward=forward ; b=check:Deliver fail"
	var reward_steps: Array = TimelineGrammar.parse(rewarded)
	TestFixtures.check(res, "tl_reward_round_trip", TimelineGrammar.error(rewarded) == "" and _tl_format(rewarded) == rewarded
		and reward_steps.size() == 2 and (reward_steps[0] as TimelineGrammar.Step).reward == "forward"
		and (reward_steps[1] as TimelineGrammar.Step).reward == "", _tl_fields(reward_steps))
	var reward_order: String = _tl_format("a=check:Scout reward=next role=Leader ; b=check:Deliver fail")
	TestFixtures.check(res, "tl_reward_token_order", reward_order
		== "a=check:Scout role=Leader reward=next ; b=check:Deliver fail", reward_order)
	var shady: String = "a=check:Climb unsavory=40"
	var shady_steps: Array = TimelineGrammar.parse(shady + " ; b=check:Deliver fail")
	TestFixtures.check(res, "tl_parse_unsavory", shady_steps.size() == 2
		and (shady_steps[0] as TimelineGrammar.Step).unsavory == 40
		and (shady_steps[0] as TimelineGrammar.Step).name == "Climb" and (shady_steps[1] as TimelineGrammar.Step).unsavory == 0,
		_tl_fields(shady_steps))
	var shady_cell: String = shady + " ; b=check:Deliver fail unsavory=100"
	TestFixtures.check(res, "tl_unsavory_round_trip", TimelineGrammar.error(shady_cell) == ""
		and _tl_format(shady_cell) == shady_cell
		and _tl_fields(TimelineGrammar.parse(_tl_format(shady_cell))) == _tl_fields(TimelineGrammar.parse(shady_cell)),
		_tl_format(shady_cell))
	var shady_order: String = _tl_format("a=check:Scout unsavory=30 reward=next role=Leader ; b=check:Deliver fail")
	TestFixtures.check(res, "tl_unsavory_token_order", shady_order
		== "a=check:Scout role=Leader reward=next unsavory=30 ; b=check:Deliver fail", shady_order)
	var flaws: Dictionary = CheckSheet.parse_consequence("flaws 2, hp -1")
	var flaws_cell: String = CheckSheet.format_consequence(flaws)
	TestFixtures.check(res, "cons_flaws_round_trip", int(flaws.get("flaws", 0)) == 2 and int(flaws.get("hp", 0)) == -1
		and flaws_cell == "hp -1, flaws 2" and CheckSheet.format_consequence(CheckSheet.parse_consequence(flaws_cell))
		== flaws_cell and CheckSheet.CONSEQUENCE_KINDS.has("flaws"), flaws_cell)
	var scoped_cell: String = "hp -2 all, ep -1"
	var scoped: Dictionary = CheckSheet.parse_consequence(scoped_cell)
	var scopes: Dictionary = CheckSheet.parse_consequence_scopes(scoped_cell)
	var scoped_back: String = CheckSheet.format_consequence(scoped, scopes)
	TestFixtures.check(res, "cons_scope_round_trip", int(scoped.get("hp", 0)) == -2 and int(scoped.get("ep", 0)) == -1
		and scopes == {"hp": "all"} and scoped_back == scoped_cell
		and CheckSheet.parse_consequence_scopes("hp -2 roller").is_empty(), "%s; %s; %s" % [str(scoped), str(scopes),
		scoped_back])
	var guild_all: String = "a=event:Ambush cons=guild -1 all ; b=check:Deliver fail"
	var hp_all: String = "a=event:Ambush cons=hp -2 all ; b=check:Deliver fail"
	TestFixtures.check(res, "tl_cons_scope_tokens", TimelineGrammar.error(guild_all)
		== "Step a: bad consequence token guild -1 all" and TimelineGrammar.error(hp_all) == ""
		and _tl_format(hp_all) == hp_all, "%s | %s" % [TimelineGrammar.error(guild_all), _tl_format(hp_all)])


#Every syntax and rule text of TimelineGrammar.error, one check per name.
static func _case_timeline_errors(res: Dictionary) -> void:
	var tail: String = " ; b=event:B fail"
	var bad_id: String = "Step %d: bad id %s (1 to 12 letters, digits or _, starting with a letter)"
	var shape: String = "Step 1: expected <id>=<kind>:<name>, got %s"
	var time_text: String = "Step a: time must be whole minutes from 1 to 1438560, got %s"
	var if_text: String = "Step b: if must be <id>.success or <id>.failure, got %s"
	var unsavory_text: String = "Step a: unsavory must be a whole percent from 1 to 100, got %s"
	var chance_text: String = "Step a: chance must be 1 to 100, got %s"
	var table: Array = [
		["tl_err_empty", [["", "Timeline is empty"], ["   ", "Timeline is empty"]]],
		["tl_err_empty_step", [["a=event:A ; ; b=event:B fail", "Step 2 is empty"], ["a=event:A ;", "Step 2 is empty"]]],
		["tl_err_shape", [["a event:A" + tail, shape % "a event:A"], ["a=eventA" + tail, shape % "a=eventA"]]],
		["tl_err_spaces_in_head", [["a =event:A" + tail, shape % "a =event:A"],
			["a=event :A" + tail, shape % "a=event :A"]]],
		["tl_err_bad_id", [["1a=event:A" + tail, bad_id % [1, "1a"]], ["a=event:A ; b-c=event:B fail", bad_id % [2, "b-c"]]]],
		["tl_err_reserved_id", [["if=event:A" + tail, "Step 1: id if is a reserved word"],
			["a=event:A ; cfg=event:B fail", "Step 2: id cfg is a reserved word"]]],
		["tl_err_dup_id", [["a=event:A ; a=event:B fail", "Step id a is used twice"]]],
		["tl_err_kind", [["a=quest:A" + tail, "Step a: kind must be check, event or mishap, got quest"]]],
		["tl_err_kind_case", [["a=Event:A" + tail, "Step a: kind must be check, event or mishap, got Event"]]],
		["tl_err_unknown_token", [["a=event:A fail extra" + tail, "Step a: unknown token extra"]]],
		["tl_err_repeat_token", [["a=event:A time=5 time=6" + tail, "Step a: repeated token time"],
			["a=event:A ; b=event:B fail fail", "Step b: repeated token fail"]]],
		["tl_err_role_form", [["a=event:A role=Lead_er" + tail, "Step a: role must be one word of letters, got Lead_er"],
			["a=event:A role=Lead er" + tail, "Step a: unknown token er"]]],
		["tl_err_if_form", [["a=event:A ; b=event:B if a.maybe ; c=event:C fail", if_text % "a.maybe"],
			["a=event:A ; b=event:B if ; c=event:C fail", if_text % "nothing"]]],
		["tl_err_if_forward", [["a=event:A if b.success ; b=event:B fail",
			"Step a: if names b, which is not an earlier step"]]],
		["tl_err_if_self", [["a=event:A ; b=event:B if b.success ; c=event:C fail",
			"Step b: if names b, which is not an earlier step"]]],
		["tl_err_time_zero", [["a=event:A time=0" + tail, time_text % "0"], ["a=event:A time=012" + tail, time_text % "012"]]],
		["tl_err_time_text", [["a=event:A time=abc" + tail, time_text % "abc"], ["a=event:A time=-5" + tail, time_text % "-5"],
			["a=event:A time=+5" + tail, time_text % "+5"], ["a=event:A time=1.5" + tail, time_text % "1.5"]]],
		["tl_err_time_max", [["a=event:A time=1438561" + tail, time_text % "1438561"], ["a=event:A time=1438560" + tail, ""]]],
		["tl_err_unsavory_zero", [["a=check:Scout unsavory=0" + tail, unsavory_text % "0"],
			["a=check:Scout unsavory=012" + tail, unsavory_text % "012"]]],
		["tl_err_unsavory_max", [["a=check:Scout unsavory=101" + tail, unsavory_text % "101"],
			["a=check:Scout unsavory=100" + tail, ""]]],
		["tl_err_unsavory_text", [["a=check:Scout unsavory=abc" + tail, unsavory_text % "abc"],
			["a=check:Scout unsavory=-5" + tail, unsavory_text % "-5"], ["a=check:Scout unsavory=" + tail, unsavory_text % ""]]],
		["tl_err_unsavory_event", [["a=event:A unsavory=10" + tail,
			"Step a: an event step takes no unsavory (checks carry it)"]]],
		["tl_err_chance_range", [["a=mishap:Tavern Brawl chance=0" + tail, chance_text % "0"],
			["a=mishap:Tavern Brawl chance=101" + tail, chance_text % "101"],
			["a=mishap:Tavern Brawl chance=abc" + tail, chance_text % "abc"],
			["a=mishap:Tavern Brawl chance=100" + tail, ""], ["a=mishap:Tavern Brawl chance=1" + tail, ""]]],
		["tl_err_chance_repeat", [["a=mishap:Tavern Brawl chance=5 chance=6" + tail, "Step a: repeated token chance"]]],
		["tl_err_chance_needed", [["a=mishap:Tavern Brawl" + tail, "Step a: a mishap step needs chance=1 to 100"]]],
		["tl_err_chance_kind", [["a=check:Scout chance=5" + tail, "Step a: only a mishap step carries chance"],
			["a=event:A chance=5" + tail, "Step a: only a mishap step carries chance"]]],
		["tl_err_mishap_event_rules", [["a=mishap:Tavern Brawl chance=5 reward=next" + tail,
			"Step a: an event step cannot carry a reward"],
			["a=mishap:Tavern Brawl chance=5 unsavory=10" + tail, "Step a: an event step takes no unsavory (checks carry it)"],
			["a=mishap:Tavern Brawl chance=5 time=30 cons=hp -1" + tail, ""]]],
		["tl_err_reserved_id_mishap", [["mishap=event:A" + tail, "Step 1: id mishap is a reserved word"],
			["chance=event:A" + tail, "Step 1: id chance is a reserved word"]]],
		["tl_err_unsavory_repeat", [["a=check:Scout unsavory=5 unsavory=6" + tail, "Step a: repeated token unsavory"]]],
		["tl_err_reserved_id_unsavory", [["unsavory=event:A" + tail, "Step 1: id unsavory is a reserved word"]]],
		["tl_err_cons_token", [["a=event:A cons=hp -10" + tail, "Step a: bad consequence token hp -10"],
			["a=event:A cons=xp -1" + tail, "Step a: bad consequence token xp -1"],
			["a=event:A cons=hp 0" + tail, "Step a: bad consequence token hp 0"]]],
		["tl_err_cons_repeat_kind", [["a=event:A cons=hp -1, hp -2" + tail, "Step a: repeated consequence kind hp"]]],
		["tl_err_check_time", [["a=check:Scout time=30" + tail,
			"Step a: a check step takes no time (the check row carries it)"],
			["a=check:Scout cons=hp -1" + tail, "Step a: a check step takes no cons (the check row carries it)"]]],
		["tl_err_check_cfg", [["a=check:Scout cfg=bandits=2" + tail, "Step a: a check step takes no cfg"],
			["a=check:Chase cfg=chase=foot" + tail, "Step a: a check step takes no cfg"]]],
		["tl_cfg_validate", [["a=event:Chase cfg=chase=horse" + tail, "Step a: Event Config: chase must be foot or vehicle"],
			["a=event:Battle cfg=bandits=2" + tail, "Step a: Event Config: Battle takes no Event Config"],
			["a=event:Fight Bandits cfg=bandits=2" + tail, ""]]],
		["tl_err_cfg_shape", [["a=event:Chase cfg=chase" + tail, "Step a: bad cfg chase"],
			["a=event:Chase cfg=chase=" + tail, "Step a: bad cfg chase="],
			["a=event:Chase cfg=chase=foot,chase=vehicle" + tail, "Step a: bad cfg chase=foot,chase=vehicle"]]],
		["tl_err_min_steps", [["a=event:A fail", "Timeline needs at least 2 steps, has 1"]]],
		["tl_err_last_if", [["a=event:A ; b=event:B if a.success fail", "The last step b must not wait on another step"]]],
		["tl_err_last_fail", [["a=event:A ; b=event:B", "The last step b must carry fail"]]],
		["tl_err_dead_branch", [["a=event:A fail ; b=event:B if a.failure ; c=event:C fail",
			"Step b waits on a.failure, but a fails the contract"],
			["a=event:A fail ; b=event:B if a.success ; c=event:C fail", ""]]],
		["tl_rule_name_empty", [["a=event:" + tail, "Step a: pick an event or a check"],
			["a=event:A ; b=check: fail", "Step b: pick an event or a check"],
			["a=event:x=y" + tail, "Step a: name x=y cannot be a step (holds =)"]]],
		["tl_err_id_too_long", [["abcdefghijklm=event:A" + tail, bad_id % [1, "abcdefghijklm"]]]],
		["tl_err_reserved_id_kinds_outcomes", [["event=event:A" + tail, "Step 1: id event is a reserved word"],
			["check=event:A" + tail, "Step 1: id check is a reserved word"],
			["success=event:A" + tail, "Step 1: id success is a reserved word"],
			["failure=event:A" + tail, "Step 1: id failure is a reserved word"]]],
		["tl_id_case_sensitive_unique", [["A=event:X ; a=event:Y fail", ""]]],
		["tl_err_reward_scope", [["a=check:Scout reward=sideways" + tail, "Step a: reward must be next or forward, got sideways"],
			["a=check:Scout reward=" + tail, "Step a: reward must be next or forward, got "]]],
		["tl_err_reward_event", [["a=event:A reward=next" + tail, "Step a: an event step cannot carry a reward"]]],
		["tl_err_reward_last", [["a=check:Scout ; b=check:Deliver fail reward=forward",
			"Step b: the final step has no later step to reward"]]],
		["tl_err_reserved_id_reward", [["reward=event:A" + tail, "Step 1: id reward is a reserved word"],
			["next=event:A" + tail, "Step 1: id next is a reserved word"],
			["forward=event:A" + tail, "Step 1: id forward is a reserved word"]]],
	]
	_tl_table(res, table)
	var steps: PackedStringArray = []
	for i: int in range(1, 13):
		steps.append("s%d=event:E%d" % [i, i])
	steps.append("z=event:Z fail")
	var thirteen: String = TimelineGrammar.SEP.join(steps)
	steps.remove_at(0)
	var twelve: String = TimelineGrammar.SEP.join(steps)
	TestFixtures.check(res, "tl_err_max_steps", TimelineGrammar.error(thirteen) == "Timeline holds 13 steps; the most is 12"
		and TimelineGrammar.error(twelve) == "", "%s | %s" % [TimelineGrammar.error(thirteen), TimelineGrammar.error(twelve)])


#The mishap kind: parse, canonical token order, round trip and the chance carried only by a mishap step.
static func _case_timeline_mishap(res: Dictionary) -> void:
	var cell: String = "a=check:Scout ; brawl=mishap:Tavern Brawl chance=25 if a.success ; b=check:Deliver fail"
	var steps: Array = TimelineGrammar.parse(cell)
	var mishap: TimelineGrammar.Step = steps[1] if steps.size() == 3 else null
	TestFixtures.check(res, "tl_mishap_parse", mishap != null and mishap.kind == "mishap" and mishap.name == "Tavern Brawl"
		and mishap.chance == 25 and mishap.if_id == "a" and mishap.typed and TimelineGrammar.error(cell) == "",
		_tl_fields(steps))
	var canonical: String = "a=check:Scout ; brawl=mishap:Tavern Brawl if a.success chance=25 ; b=check:Deliver fail"
	var written: String = TimelineGrammar.format(steps)
	TestFixtures.check(res, "tl_mishap_format", written == canonical, written)
	TestFixtures.check(res, "tl_mishap_round_trip", _tl_fields(TimelineGrammar.parse(written)) == _tl_fields(steps)
		and _tl_format(written) == written, _tl_format(written))
	var ordered: String = _tl_format("a=mishap:Ambush cons=hp -1 time=30 chance=40 role=Leader ; b=check:Deliver fail")
	TestFixtures.check(res, "tl_mishap_token_order", ordered == "a=mishap:Ambush role=Leader chance=40 time=30 cons=hp -1 ; "
		+ "b=check:Deliver fail", ordered)
	var plain: Array = TimelineGrammar.parse("a=event:A ; b=check:Deliver fail")
	TestFixtures.check(res, "tl_mishap_chance_only_on_mishap", (plain[0] as TimelineGrammar.Step).chance == 0
		and TimelineGrammar.format(plain) == "a=event:A ; b=check:Deliver fail", _tl_fields(plain))
	TestFixtures.check(res, "tl_mishap_kinds", TimelineGrammar.KINDS == ["check", "event", "mishap"]
		and TimelineGrammar.CHANCE_MAX == 100, str(TimelineGrammar.KINDS))


#name_reason and the names the tokenizer ends or keeps.
static func _case_timeline_names(res: Dictionary) -> void:
	var reasons: Array[String] = [TimelineGrammar.name_reason("A;B"), TimelineGrammar.name_reason("A=B"),
		TimelineGrammar.name_reason("Go if ready"), TimelineGrammar.name_reason("Do or fail"),
		TimelineGrammar.name_reason("Plain")]
	TestFixtures.check(res, "tl_name_reason_four", " | ".join(reasons) == "holds ; | holds = | holds the word if | "
		+ "holds the word fail | ", " | ".join(reasons))
	var ends: String = TimelineGrammar.error("a=event:Stop if ; b=event:X fail")
	TestFixtures.check(res, "tl_name_ends_with_if", TimelineGrammar.name_reason("Stop if") == "holds the word if"
		and ends == "Step a: if must be <id>.success or <id>.failure, got nothing", ends)
	var safe: String = TimelineGrammar.error("a=event:Failsafe ; b=event:Fail fail")
	TestFixtures.check(res, "tl_name_failsafe_ok", safe == "" and TimelineGrammar.name_reason("Failsafe") == ""
		and TimelineGrammar.name_reason("fails") == "", safe)
	var named: Array = TimelineGrammar.parse("a=check:Unsavory Deal ; b=check:Deliver fail")
	TestFixtures.check(res, "tl_name_unsavory_word_ok", named.size() == 2
		and (named[0] as TimelineGrammar.Step).name == "Unsavory Deal"
		and (named[0] as TimelineGrammar.Step).unsavory == 0 and TimelineGrammar.name_reason("Unsavory Deal") == "",
		_tl_fields(named))
	var cased: String = TimelineGrammar.error("a=event:Stop If ; b=event:X fail")
	TestFixtures.check(res, "tl_name_case_if_ok", cased == "" and TimelineGrammar.name_reason("Stop If") == "", cased)


#renumber over branch runs and the walk of runs().
static func _case_timeline_walk(res: Dictionary) -> void:
	var branches: Array = TimelineGrammar.parse("a=event:A ; q=event:B if a.success ; r=event:C if a.failure ; s=event:D fail")
	TimelineGrammar.renumber(branches)
	var renumbered: String = TimelineGrammar.format(branches)
	TestFixtures.check(res, "tl_renumber_branches",
		renumbered == "a=event:A ; b1=event:B if a.success ; b2=event:C if a.failure ; c=event:D fail", renumbered)
	var plain: Array = TimelineGrammar.parse("a=event:A ; b=event:B ; c=event:C fail")
	var plain_runs: Array[bool] = [TimelineGrammar.runs(plain, 0, {}), TimelineGrammar.runs(plain, 1, {"a": "success"}),
		TimelineGrammar.runs(plain, 1, {"a": "failure"}), TimelineGrammar.runs(plain, 2, {"a": "failure", "b": "failure"})]
	TestFixtures.check(res, "tl_runs_default_path", not plain_runs.has(false), str(plain_runs))
	var branch: Array = TimelineGrammar.parse("a=event:A ; b=event:B ; c=event:C if a.failure ; d=event:D fail")
	var failed: Dictionary = {"a": "failure", "b": "success"}
	var passed: Dictionary = {"a": "success", "b": "success"}
	var branch_runs: Array[bool] = [TimelineGrammar.runs(branch, 1, {"a": "failure"}), TimelineGrammar.runs(branch, 2, failed),
		TimelineGrammar.runs(branch, 3, {"a": "failure", "b": "success", "c": "success"}),
		not TimelineGrammar.runs(branch, 2, passed), TimelineGrammar.runs(branch, 3, passed)]
	TestFixtures.check(res, "tl_runs_branch_failure", not branch_runs.has(false), str(branch_runs))
	var flagged: Array = TimelineGrammar.parse("a=event:A fail ; b=event:B ; c=event:C fail")
	var flagged_runs: Array[bool] = [not TimelineGrammar.runs(flagged, 1, {"a": "failure"}),
		not TimelineGrammar.runs(flagged, 2, {"a": "failure"}), TimelineGrammar.runs(flagged, 1, {"a": "success"})]
	TestFixtures.check(res, "tl_runs_flagged_failure_ends", not flagged_runs.has(false), str(flagged_runs))


#Typed and auto ids: the typed flag on parse, renumber skips, set_id rewrites, refusals and clearing.
static func _case_timeline_ids(res: Dictionary) -> void:
	var typed: Array = TimelineGrammar.parse("Fight=event:A ; Chase_2=event:B ; abcdefghijkl=event:C fail")
	var all_typed: bool = typed.size() == 3
	for item: Variant in typed:
		all_typed = all_typed and (item as TimelineGrammar.Step).typed
	for item: Variant in TimelineGrammar.parse(TL_BRANCHING):
		all_typed = all_typed and not (item as TimelineGrammar.Step).typed
	TestFixtures.check(res, "tl_parse_typed_ids", all_typed
		and TimelineGrammar.error("Fight=event:A ; Chase_2=event:B ; abcdefghijkl=event:C fail") == "", _tl_fields(typed))
	var flags: Array[bool] = []
	for item: Variant in TimelineGrammar.parse("fight=event:A ; b2=event:B ; z=event:C fail"):
		flags.append((item as TimelineGrammar.Step).typed)
	TestFixtures.check(res, "tl_parse_typed_flag", str(flags) == str([true, false, false]), str(flags))
	var intro: Array = TimelineGrammar.parse("a=event:A ; Intro=event:B ; x=event:C ; y=event:D if x.success ; "
		+ "z=event:E if x.failure ; w=event:F fail")
	TimelineGrammar.renumber(intro)
	var zero: Array = TimelineGrammar.parse("a0=event:A ; x=event:B ; y=event:C fail")
	TimelineGrammar.renumber(zero)
	var skipped: Array[String] = [TimelineGrammar.format(intro), TimelineGrammar.format(zero)]
	TestFixtures.check(res, "tl_renumber_skips_typed", " | ".join(skipped) == "a=event:A ; Intro=event:B ; b=event:C ; "
		+ "c1=event:D if b.success ; c2=event:E if b.failure ; d=event:F fail | a0=event:A ; b=event:B ; c=event:C fail",
		" | ".join(skipped))
	var base: String = "a=event:A ; b1=event:B if a.success ; b2=event:C if a.failure ; c=event:D fail"
	var steps: Array = TimelineGrammar.parse(base)
	var set_reason: String = TimelineGrammar.set_id(steps, 0, "Intro")
	var named: String = TimelineGrammar.format(steps)
	TestFixtures.check(res, "tl_set_id_rewrites_refs", set_reason == "" and (steps[0] as TimelineGrammar.Step).typed
		and named == "Intro=event:A ; a1=event:B if Intro.success ; a2=event:C if Intro.failure ; b=event:D fail",
		"%s; %s" % [set_reason, named])
	var cleared: String = TimelineGrammar.set_id(steps, 0, "")
	TestFixtures.check(res, "tl_set_id_clear_returns_auto", cleared == "" and TimelineGrammar.format(steps) == base
		and not (steps[0] as TimelineGrammar.Step).typed, TimelineGrammar.format(steps))
	var held: Array = TimelineGrammar.parse("a=event:A ; Intro=event:B ; c=event:D fail")
	var before: String = TimelineGrammar.format(held)
	var refusals: Array = [["reserved", "fail", "fail is a reserved word"], ["used", "Intro", "Intro is used by step 2"],
		["form", "a-b", "use 1 to 12 letters, digits or _, starting with a letter"],
		["auto", "z", "z is an automatic id; leave the field blank for automatic numbering"]]
	for item: Array in refusals:
		var refused: String = TimelineGrammar.set_id(held, 0, String(item[1]))
		TestFixtures.check(res, "tl_set_id_refused_" + String(item[0]), refused == String(item[2])
			and TimelineGrammar.format(held) == before and not (held[0] as TimelineGrammar.Step).typed, refused)


static func _tl_ids(steps: Array) -> String:
	var ids: PackedStringArray = []
	for item: Variant in steps:
		ids.append((item as TimelineGrammar.Step).id)
	return " ".join(ids)


#Tree helpers: children, descendants, subtree end, siblings, tree order and subtree moves.
static func _case_timeline_tree(res: Dictionary) -> void:
	var five: Array = TimelineGrammar.parse(TL_TREE)
	var shape: Array = [TimelineTree.children_of(five, 0), TimelineTree.descendants(five, 0),
		TimelineTree.subtree_end(five, 0), TimelineTree.subtree_end(five, 3), TimelineTree.siblings(five, 0),
		TimelineTree.siblings(five, 1), TimelineTree.tree_order(five)]
	TestFixtures.check(res, "tl_tree_shape", str(shape) == str([[1, 2], [1, 2], 2, 3, [0, 3, 4], [1], [0, 1, 2, 3, 4]]),
		str(shape))
	var moved: Array = TimelineGrammar.parse(TL_TREE)
	var up_ok: bool = TimelineTree.move_subtree(moved, 3, true)
	TestFixtures.check(res, "tl_move_subtree_up", up_ok and _tl_ids(moved) == "b a a1 a2 c", _tl_ids(moved))
	var held: Array = TimelineGrammar.parse(TL_TREE)
	var refusals: Array[bool] = [TimelineTree.move_subtree(held, 1, true), TimelineTree.move_subtree(held, 4, true),
		TimelineTree.move_subtree(held, 3, false)]
	TestFixtures.check(res, "tl_move_subtree_refused", not refusals.has(true) and _tl_ids(held) == "a a1 a2 b c",
		"%s %s" % [str(refusals), _tl_ids(held)])
	var down: Array = TimelineGrammar.parse("a=event:A ; b=event:B ; b1=event:C if b.success ; c=event:D ; d=event:E fail")
	var down_ok: bool = TimelineTree.move_subtree(down, 1, false)
	TestFixtures.check(res, "tl_move_subtree_down", down_ok and _tl_ids(down) == "a c b b1 d", _tl_ids(down))
	var untidy: Array = TimelineGrammar.parse("a=event:A ; b=event:B ; c=event:C if a.success ; d=event:D ; e=event:E fail")
	var untidy_ok: bool = TimelineTree.move_subtree(untidy, 0, false)
	TestFixtures.check(res, "tl_move_subtree_down_untidy", untidy_ok and _tl_ids(untidy) == "b a c d e",
		_tl_ids(untidy))
	var nested: Array = TimelineGrammar.parse(TL_NESTED)
	var deep: Array = [TimelineTree.subtree_end(nested, 0), TimelineTree.descendants(nested, 0),
		TimelineTree.tree_order(nested)]
	TestFixtures.check(res, "tl_tree_nested", str(deep) == str([2, [1, 2], [0, 1, 2, 3]]), str(deep))
	var late: Array = TimelineGrammar.parse(TL_LATE)
	TestFixtures.check(res, "tl_tree_order_out_of_list", str(TimelineTree.tree_order(late)) == str([0, 2, 1, 3]),
		str(TimelineTree.tree_order(late)))
	var block: Array = TimelineGrammar.parse(TL_TREE)
	var spots: Array[int] = [TimelineTree.move_block(block, 0, 4)]
	var after_first: String = _tl_ids(block)
	block = TimelineGrammar.parse(TL_TREE)
	spots.append(TimelineTree.move_block(block, 3, 0))
	var after_second: String = _tl_ids(block)
	block = TimelineGrammar.parse(TL_TREE)
	spots.append(TimelineTree.move_block(block, 0, 2))
	var after_refused: String = _tl_ids(block)
	spots.append(TimelineTree.move_block(block, 1, 5))
	var after_moved: String = _tl_ids(block)
	spots.append(TimelineTree.move_block(block, 1, 1))
	var shown: String = "%s | %s | %s | %s | %s | %s" % [str(spots), after_first, after_second, after_refused, after_moved,
		_tl_ids(block)]
	TestFixtures.check(res, "tl_move_block", shown == "[1, 0, -1, 4, 1] | b a a1 a2 c | b a a1 a2 c | a a1 a2 b c | "
		+ "a a2 b c a1 | a a2 b c a1", shown)


#TimelineLayout: depth, parent, outcome, badge, final, orphans, cycles and the depth cap.
static func _case_timeline_layout(res: Dictionary) -> void:
	var nested: Array = TimelineGrammar.parse(TL_NESTED)
	var records: Array[Dictionary] = TimelineLayout.build(nested)
	var c: Dictionary = TimelineLayout.record_of(records, 2)
	var last: Dictionary = TimelineLayout.record_of(records, 3)
	TestFixtures.check(res, "tl_layout_nested_record", int(c["depth"]) == 2 and int(c["parent"]) == 1
		and String(c["outcome"]) == "success" and int(c["badge"]) == 3 and bool(last["final"])
		and not bool(c["final"]) and str(TimelineLayout.order(nested)) == str(TimelineTree.tree_order(nested)), str(c))
	var orphan: Array = TimelineGrammar.parse("a=event:A ; b=event:B if zz.success ; c=event:C fail")
	var b: Dictionary = TimelineLayout.record_of(TimelineLayout.build(orphan), 1)
	TestFixtures.check(res, "tl_layout_orphan", bool(b["orphan"]) and int(b["depth"]) == 0 and int(b["parent"]) == -1
		and str(TimelineLayout.order(orphan)) == str([0, 1, 2]), str(b))
	var cycle: Array = TimelineGrammar.parse("a=event:A ; b=event:B if c.success ; c=event:C if b.success ; d=event:D fail")
	var flags: Array[bool] = []
	for record: Dictionary in TimelineLayout.build(cycle):
		flags.append(bool(record["orphan"]))
	TestFixtures.check(res, "tl_layout_cycle_orphans", str(flags) == str([false, true, true, false])
		and str(TimelineLayout.order(cycle)) == str([0, 1, 2, 3]), str(flags))
	var chain: Array = TimelineGrammar.parse("a=event:A ; b=event:B if a.success ; c=event:C if b.success ; "
		+ "d=event:D if c.success ; e=event:E if d.success ; f=event:F if e.success ; g=event:G fail")
	var f: Dictionary = TimelineLayout.record_of(TimelineLayout.build(chain), 5)
	TestFixtures.check(res, "tl_layout_depth_cap", int(f["raw_depth"]) == 5 and int(f["depth"]) == TimelineLayout.DEPTH_CAP,
		str(f))
	var badges: Array[int] = []
	for record: Dictionary in TimelineLayout.build(TimelineGrammar.parse(TL_LATE)):
		badges.append(int(record["badge"]))
	TestFixtures.check(res, "tl_layout_badges_out_of_list", str(badges) == str([1, 3, 2, 4]), str(badges))
	var five: Dictionary = TimelineLayout.record_of(TimelineLayout.build(TimelineGrammar.parse(TL_TREE)), 0)
	TestFixtures.check(res, "tl_layout_slots", str(five["ok_children"]) == str([1]) and str(five["fail_children"]) == str([2])
		and bool(TimelineLayout.record_of(TimelineLayout.build(TimelineGrammar.parse(TL_TREE)), 2)["rejoin"]), str(five))


#check() under Style timeline: each rule with its text, unknown names passing, then a clean draft written.
static func _case_writer_timeline_rules(res: Dictionary) -> void:
	var draft: ContractDraft = BuilderFixtures._timeline_draft("Lamp Path")
	draft.completion = ""
	var reason: String = ContractRowCheck.check(draft)
	TestFixtures.check(res, "writer_timeline_blank", reason == ContractRowCheck.TIMELINE_COMPLETION_EMPTY
		and reason == "Completion is empty: Style timeline needs at least 2 steps", reason)
	var grammar: Array = [["a=event:Fight Bandits", "Completion: Timeline needs at least 2 steps, has 1"],
		["if=event:A ; b=event:B fail", "Completion: Step 1: id if is a reserved word"],
		["a=event:A ; a=event:B fail", "Completion: Step id a is used twice"]]
	var off: Array[String] = []
	for item: Array in grammar:
		draft.completion = String(item[0])
		reason = ContractRowCheck.check(draft)
		if reason != String(item[1]):
			off.append("[%s]: %s" % [String(item[0]), reason])
	TestFixtures.check(res, "writer_timeline_grammar", off.is_empty(), TestFixtures.detail(off, grammar.size(), "misjudged"))
	draft.completion = "a=event: ; b=check:" + BuilderFixtures.CHECK_NAME + " fail"
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "writer_timeline_name_empty", reason == "Completion: Step a: pick an event or a check", reason)
	draft.completion = "a=event:No Such Event ; b=check:No Such Check fail"
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "writer_timeline_unknown_names_pass", reason == "", reason)
	draft.completion = "a=check:" + BuilderFixtures.CHECK_NAME + " ; b=mishap:Tavern Brawl chance=25 if a.success ; c=check:" + BuilderFixtures.CHECK_NAME \
		+ " fail"
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "writer_timeline_mishap_ok", reason == "", reason)
	var roles: Array = [["Driver", [], "Completion: step a role Driver is not a role of this contract"],
		["Driver", ["Driver"], ""], ["Leader", [], ""], ["Support", [], ""],
		["Chef", ["Chef"], "Completion: step a role Chef is not a role of this contract"]]
	off.clear()
	for item: Array in roles:
		draft = BuilderFixtures._timeline_draft("Lamp Path")
		draft.completion = "a=event:Fight Bandits role=%s ; b=check:%s fail" % [String(item[0]), BuilderFixtures.CHECK_NAME]
		var named: Array[String] = []
		named.assign(item[1])
		draft.roles = named
		reason = ContractRowCheck.check(draft)
		if reason != String(item[2]):
			off.append("%s with %s: %s" % [String(item[0]), str(item[1]), reason])
	TestFixtures.check(res, "writer_timeline_role_off_contract", off.is_empty(),
		TestFixtures.detail(off, roles.size(), "roles misjudged"))
	draft = BuilderFixtures._timeline_draft("Lamp Path")
	draft.time = 30
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "writer_timeline_row_time", reason == ContractRowCheck.TIMELINE_TIME
		and reason == "Time is set but Style is timeline", reason)
	draft = BuilderFixtures._timeline_draft("Lamp Path")
	draft.consequence = "hp -2"
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "writer_timeline_row_consequence", reason == ContractRowCheck.TIMELINE_CONSEQUENCE
		and reason == "Consequence is set but Style is timeline", reason)
	draft = BuilderFixtures._timeline_draft("Lamp Path")
	var checks: PackedByteArray = BuilderFixtures._bytes_of(ContractBuilderData.checks_path)
	var written: Dictionary = ContractRowWriter.write(draft)
	var row: Dictionary = ContractBuilderData.contract_row("Lamp Path")
	TestFixtures.check(res, "writer_timeline_ok", bool(written["ok"]) and not bool(written["check"])
		and int(written["timeline_checks"]) == 0 and String(row.get("Completion", "")) == draft.completion
		and String(row.get("Style", "")) == "timeline" and BuilderFixtures._bytes_of(ContractBuilderData.checks_path) == checks,
		BuilderFixtures._dict_text(written, TIMELINE_KEYS))


#The pending timeline rows: those the steps name are appended once each in step order; two rows of one name refused.
static func _case_writer_timeline_pending(res: Dictionary) -> void:
	var names: Array[String] = ContractBuilderData.check_names()
	var draft: ContractDraft = BuilderFixtures._timeline_draft("Lamp Path")
	draft.completion = "a=check:Trial of Nerve ; b=event:Fight Bandits ; c=check:Trial of Grit fail"
	draft.timeline_checks = [BuilderFixtures._timeline_row("Trial of Grit"), BuilderFixtures._timeline_row("Trial of Nerve")]
	var written: Dictionary = ContractRowWriter.write(draft)
	var want: Array[String] = names.duplicate()
	want.append("Trial of Nerve")
	want.append("Trial of Grit")
	var now: Array[String] = ContractBuilderData.check_names()
	TestFixtures.check(res, "writer_timeline_pending_written", bool(written["ok"]) and not bool(written["check"])
		and int(written["timeline_checks"]) == 2 and now == want, "%s; %s" % [BuilderFixtures._dict_text(written, TIMELINE_KEYS), ", ".join(now)])
	draft = BuilderFixtures._timeline_draft("Lamp Lane")
	draft.timeline_checks = [BuilderFixtures._timeline_row("Trial of Luck"), BuilderFixtures._timeline_row(BuilderFixtures.CHECK_NAME)]
	written = ContractRowWriter.write(draft)
	want.append(BuilderFixtures.CHECK_NAME)
	now = ContractBuilderData.check_names()
	TestFixtures.check(res, "writer_timeline_pending_unused_skipped", bool(written["ok"])
		and int(written["timeline_checks"]) == 1 and now == want, "%s; %s" % [BuilderFixtures._dict_text(written, TIMELINE_KEYS), ", ".join(now)])
	draft = BuilderFixtures._timeline_draft("Lamp Road")
	draft.completion = "a=check:Trial of Pace ; b=check:Trial of Pace fail"
	draft.timeline_checks = [BuilderFixtures._timeline_row("Trial of Pace")]
	written = ContractRowWriter.write(draft)
	want.append("Trial of Pace")
	now = ContractBuilderData.check_names()
	TestFixtures.check(res, "writer_timeline_pending_shared_once", bool(written["ok"])
		and int(written["timeline_checks"]) == 1 and now == want, "%s; %s" % [BuilderFixtures._dict_text(written, TIMELINE_KEYS), ", ".join(now)])
	draft = BuilderFixtures._timeline_draft("Lamp Way")
	draft.completion = "a=check:Trial of Calm ; b=check:trial of calm fail"
	draft.timeline_checks = [BuilderFixtures._timeline_row("Trial of Calm"), BuilderFixtures._timeline_row("trial of calm")]
	var checks: PackedByteArray = BuilderFixtures._bytes_of(ContractBuilderData.checks_path)
	var reason: String = ContractRowCheck.check(draft)
	written = ContractRowWriter.write(draft)
	TestFixtures.check(res, "writer_timeline_pending_dup", reason == "Check trial of calm is built twice"
		and not bool(written["ok"]) and String(written["error"]) == reason
		and BuilderFixtures._bytes_of(ContractBuilderData.checks_path) == checks and ContractBuilderData.contract_row("Lamp Way").is_empty(),
		"%s; %s" % [reason, BuilderFixtures._dict_text(written, TIMELINE_KEYS)])


#A pending row whose name Checks.tsv holds is refused; a bad Checks.tsv header refuses only a draft with a pending row.
static func _case_writer_timeline_sheet(res: Dictionary) -> void:
	var path: String = ContractBuilderData.checks_path
	var header: String = BuilderFixtures._joined(CheckSheet.HEADER)
	var stored: bool = BuilderFixtures._store_text(path, header + "\n" + BuilderFixtures._joined(BuilderFixtures.CHECK_CELLS))
	var draft: ContractDraft = BuilderFixtures._timeline_draft("Lamp Trail")
	draft.completion = "a=event:Fight Bandits ; b=check:trial of wit fail"
	draft.timeline_checks = [BuilderFixtures._timeline_row("trial of wit")]
	var reason: String = ContractRowCheck.check(draft)
	TestFixtures.check(res, "writer_timeline_pending_sheet_clash", stored
		and reason == "Check trial of wit already exists in Checks.tsv", reason)
	var bad: PackedByteArray = (header + "\tNotes").to_utf8_buffer()
	var guarded: bool = SheetFixtures.store_bytes(path, bad)
	draft = BuilderFixtures._timeline_draft("Lamp Trail")
	draft.completion = "a=event:Fight Bandits ; b=check:Trial of Luck fail"
	draft.timeline_checks = [BuilderFixtures._timeline_row("Trial of Luck")]
	var pending: String = ContractRowCheck.check(draft)
	var written: Dictionary = ContractRowWriter.write(draft)
	var unused: ContractDraft = BuilderFixtures._timeline_draft("Lamp Trail")
	unused.timeline_checks = [BuilderFixtures._timeline_row("Trial of Luck")]
	var plain: String = ContractRowCheck.check(unused)
	TestFixtures.check(res, "writer_timeline_header_guard", guarded and pending.begins_with("cannot write Checks.tsv: ")
		and not bool(written["ok"]) and BuilderFixtures._bytes_of(path) == bad and plain == ""
		and ContractBuilderData.contract_row("Lamp Trail").is_empty(), "%s; unused row: %s" % [pending, plain])


#One Completion warning "timeline: <reason>" under Style timeline; other styles keep the completion_ok warning.
static func _case_validator_timeline(res: Dictionary) -> void:
	var short: Array[String] = BuilderFixtures._warnings_of({"Style": "timeline", "Completion": "a=event:A", "_row": 96})
	TestFixtures.check(res, "validator_timeline_warning",
		BuilderFixtures._has_warning(short, "Completion", "timeline: Timeline needs at least 2 steps, has 1"), "; ".join(short))
	var shaped: Array[String] = BuilderFixtures._warnings_of({"Style": "timeline", "Completion": "a=event", "_row": 96})
	TestFixtures.check(res, "validator_timeline_single_warning", BuilderFixtures._column_count(shaped, "Completion") == 1
		and BuilderFixtures._has_warning(shaped, "Completion", "timeline: Step 1: expected <id>=<kind>:<name>, got a=event"),
		"; ".join(shaped))
	var chef: Array[String] = BuilderFixtures._warnings_of({"Style": "timeline", "Completion": "a=event:A role=Chef ; b=event:B fail",
		"_row": 96})
	TestFixtures.check(res, "validator_timeline_role_unknown",
		BuilderFixtures._has_warning(chef, "Completion", "timeline: step a role Chef is not a contract role")
		and BuilderFixtures._column_count(chef, "Completion") == 1, "; ".join(chef))
	var unlisted: Array[String] = BuilderFixtures._warnings_of({"Style": "timeline",
		"Completion": "a=event:A role=Driver ; b=event:B fail", "_row": 96})
	TestFixtures.check(res, "validator_timeline_role_not_listed",
		BuilderFixtures._has_warning(unlisted, "Completion", "timeline: step a role Driver is not a contract role")
		and BuilderFixtures._column_count(unlisted, "Completion") == 1, "; ".join(unlisted))
	var listed: Array[String] = BuilderFixtures._warnings_of({"Style": "timeline",
		"Completion": "a=event:A role=Driver ; b=event:B fail", "Roles": "Driver", "_row": 96})
	TestFixtures.check(res, "validator_timeline_role_listed", BuilderFixtures._column_count(listed, "Completion") == 0,
		"; ".join(listed))
	var clean: Array[String] = BuilderFixtures._warnings_of({"Style": "timeline", "Completion": TL_BRANCHING, "_row": 96})
	TestFixtures.check(res, "validator_timeline_ok", BuilderFixtures._column_count(clean, "Completion") == 0, "; ".join(clean))
	var as_event: Array[String] = BuilderFixtures._warnings_of({"Style": "event", "Completion": "a=event:A", "_row": 96})
	var as_check: Array[String] = BuilderFixtures._warnings_of({"Style": "check", "Completion": "a=event", "_row": 96})
	TestFixtures.check(res, "validator_timeline_other_style_silent", BuilderFixtures._column_count(as_event, "Completion") == 0
		and BuilderFixtures._column_count(as_check, "Completion") == 1 and BuilderFixtures._has_warning(as_check, "Completion", "got a=event")
		and not BuilderFixtures._has_warning(as_check, "Completion", "timeline: "), "%s | %s" % ["; ".join(as_event), "; ".join(as_check)])


#timeline_checks survives to_dict, from_dict and JSON; the dict holds its own rows; bad entries are dropped.
static func _case_draft_timeline_checks(res: Dictionary) -> void:
	var draft: ContractDraft = BuilderFixtures._timeline_draft("Lamp Path")
	draft.timeline_checks = [BuilderFixtures._timeline_row("Trial of Nerve"), BuilderFixtures._timeline_row("Trial of Grit")]
	var copy: ContractDraft = BuilderFixtures._draft_rows_round_trip(res, draft, "timeline_checks", "Trial of Nerve")
	var mixed: Dictionary = draft.to_dict()
	mixed["timeline_checks"] = [BuilderFixtures._timeline_row("Trial of Pace"), ["a", "b"], "junk",
		[BuilderFixtures.CHECK_NAME, "", "", "", "", "", "", "", "", "", 4]]
	copy.from_dict(mixed)
	var kept: int = copy.timeline_checks.size()
	mixed["timeline_checks"] = "junk"
	copy.from_dict(mixed)
	TestFixtures.check(res, "draft_timeline_checks_round_trip_drops", kept == 1 and copy.timeline_checks.is_empty(),
		"%d kept from four entries, %d from a String" % [kept, copy.timeline_checks.size()])


static func _case_draft_from_row_timeline(res: Dictionary) -> void:
	var draft: ContractDraft = BuilderFixtures._timeline_draft("Lamp Path")
	draft.timeline_checks = [BuilderFixtures._timeline_row("Trial of Nerve")]
	draft.timeline_mishaps = [BuilderFixtures._mishap_cells()]
	draft.from_row({"Contract Name": "Lamp Path", "Style": "timeline", "Completion": "a=event:A ; b=event:B fail"})
	TestFixtures.check(res, "draft_from_row_clears_timeline_checks", draft.timeline_checks.is_empty()
		and draft.style == "timeline", str(draft.timeline_checks))
	TestFixtures.check(res, "draft_from_row_clears_timeline_mishaps", draft.timeline_mishaps.is_empty(),
		str(draft.timeline_mishaps))

extends RefCounted

#The new-game onboarding script from the launch menu to the summon step.


const CASES: GDScript = preload("res://Scripts/Tests/OnboardingFlowCases.gd")


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var listed: bool = false
	for row: Array in HarnessEntry._suite_flags(null):
		listed = listed or str(row[0]) == "--onboarding-flow-tests"
	TestFixtures.check(res, "--onboarding-flow-tests is a harness suite flag", listed, "")
	await CASES.run(res, host, HarnessHook.auto_spec("--shots-dir"))
	Onboarding.end()
	return TestFixtures.summarize(res, "ONBOARDING FLOW")

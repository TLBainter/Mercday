class_name MonsterTests

#Runs every monster suite in one process and prints one line per suite. Run: godot --headless --path . -- --monster-tests


static func run() -> bool:
	var suites: Array = [
		["monster-core", MonsterCoreTests.run],
		["monster-sheet", MonsterSheetTests.run],
		["monster-gen", MonsterGenTests.run],
		["footprint", FootprintTests.run],
		["monster-battle", MonsterBattleTests.run],
		["monster-builder", MonsterBuilderTests.run],
		["monster-integration", MonsterIntegrationTests.run],
		["monster-cross", MonsterCrossTests.run],
	]
	var failed: Array[String] = []
	for entry: Array in suites:
		var passed: bool = bool(await (entry[1] as Callable).call())
		print("MONSTER SUITE %s: %s" % [entry[0], "PASS" if passed else "FAIL"])
		if not passed:
			failed.append(str(entry[0]))
	print("MONSTER TESTS: %d/%d suites passed%s" % [suites.size() - failed.size(), suites.size(),
		"" if failed.is_empty() else " (failed: %s)" % ", ".join(failed)])
	return failed.is_empty()

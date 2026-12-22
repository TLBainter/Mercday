class_name EventTests

#The onboarding event sheet, its text markup and data cells, the event resources, the click target lookup and the
#dialogue runner.
#Run with the event-tests flag.


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	await EventBookCases.run(res, host)
	await EventRunnerCases.run(res, host)
	return TestFixtures.summarize(res, "EVENT")

class_name GuildZoomTests

#Guild hall close zoom on its own camera and hall: cap, cap ease, roof fade, front walls and the piece pick.


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	GuildZoomCases.unit(res, host)
	return TestFixtures.summarize(res, "GUILD ZOOM")

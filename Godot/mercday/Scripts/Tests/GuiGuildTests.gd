class_name GuiGuildTests

#Guild hall screens on the real HUD host: placement, management panel, tooltips, gates, zoom and popups.


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	TestFixtures.check(res, "the suite runs on a live host with onboarding off by default",
		host != null and host.is_inside_tree() and not Onboarding.enabled(), "")
	await GuildPlacementCases.run(res, host)
	await GuildPanelCases.run(res, host)
	await GuildGateCases.run(res, host)
	await GuildZoomCases.run(res, host)
	await GuildPopupCases.run(res, host)
	await GuiGuildCases.run(res, host)
	return TestFixtures.summarize(res, "GUI GUILD")

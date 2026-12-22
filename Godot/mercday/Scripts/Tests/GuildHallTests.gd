class_name GuildHallTests

#Guild hall rules without a scene: onboarding holder, state, sites, terrain, rail link, paths, build and construction.


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	GuildOnboardingCases.run(res)
	GuildStateCases.run(res)
	GuildHomeConsumerCases.run(res)
	GuildSiteCases.run(res)
	GuildTerrainPatchCases.run(res)
	GuildRailLinkCases.run(res)
	GuildPathCases.run(res)
	GuildLiftCases.run(res)
	GuildBuildCases.run(res)
	GuildConstructionCases.run(res)
	GuildCompoundCases.run(res)
	GuildResidentCases.cases(res)
	return TestFixtures.summarize(res, "GUILD HALL")

class_name GuildHallMeshTests

#Guild hall meshes without a scene: pieces, containment, roofs, glow, scaffolds and the marker hand-off.


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	GuildHallMeshCases.run(res)
	return TestFixtures.summarize(res, "GUILD HALL MESH")

class_name StateParts

#Section campaign: every GameState variable outside its SAVE_SKIP.


static func register() -> void:
	SaveParts.register(&"campaign", write, read, &"guild")


static func write(ctx: SaveContext) -> Dictionary:
	return SaveWalk.pack_fields(GameState, ctx)


static func read(data: Dictionary, ctx: SaveContext) -> void:
	SaveWalk.restore_fields(GameState, data, ctx)

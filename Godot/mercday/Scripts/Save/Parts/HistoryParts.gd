class_name HistoryParts

#Section results (file history): the settled contract results and the records of every merc the guild let go.


static func register() -> void:
	SaveParts.register(&"results", _write_results, _read_results, &"history")


static func _write_results(ctx: SaveContext) -> Dictionary:
	return {
		"results": SaveWalk.pack(GameState.results, ctx),
		"removed": SaveWalk.pack(GameState.removed, ctx),
	}


static func _read_results(data: Dictionary, ctx: SaveContext) -> void:
	var results: Variant = SaveWalk.restore(data.get("results", {}), ctx)
	GameState.results = results if results is Dictionary else {}
	var removed: Variant = SaveWalk.restore(data.get("removed", []), ctx)
	if not (removed is Array):
		ctx.problems.append("removed merc list is not a list")
		return
	var records: Array[RemovedMercRecord] = []
	for record: Variant in removed:
		if record is RemovedMercRecord:
			records.append(record)
		else:
			ctx.problems.append("removed merc entry is not a record")
	GameState.removed.assign(records)

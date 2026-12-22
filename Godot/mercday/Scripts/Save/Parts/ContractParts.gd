class_name ContractParts

#Section board (file contracts): the contract board with its entries, schedulers and runs, the active runs and the
#campaign statics of the contract systems. One section, so an object the board and an active run share stays one.

static func register() -> void:
	SaveParts.register(&"board", _write_board, _read_board, &"contracts")


#Contract classes whose static variables are campaign state.
static func statics() -> Array[Script]:
	return [MishapTally, BetrayalSystem, EventTrigger, RescueContractBuilder, ContractLibrary]


static func _write_board(ctx: SaveContext) -> Dictionary:
	var packed: Dictionary = {}
	for script: Script in statics():
		packed[script.get_global_name()] = SaveWalk.pack_statics(script, ctx)
	return {
		"board": SaveWalk.pack(GameState.board, ctx),
		"active": SaveWalk.pack(GameState.active_contracts, ctx),
		"statics": packed,
	}


static func _read_board(data: Dictionary, ctx: SaveContext) -> void:
	GameState.board = SaveWalk.restore(data.get("board"), ctx) as ContractBoard
	if GameState.board == null:
		ctx.problems.append("contract board is missing")
	var active: Variant = SaveWalk.restore(data.get("active", {}), ctx)
	GameState.active_contracts = active if active is Dictionary else {}
	var saved: Dictionary = data.get("statics", {})
	for script: Script in statics():
		SaveWalk.restore_statics(script, saved.get(script.get_global_name(), {}), ctx)
	rebind_runs()


#A restored run has no log sink; each live run gets the sink of its board entry again.
static func rebind_runs() -> void:
	if GameState.board == null:
		return
	for entry: BoardEntry in GameState.board.entries:
		if entry.scheduler != null and entry.scheduler.run != null:
			entry.scheduler.run.narrate_to(GameState.line_sink(entry))

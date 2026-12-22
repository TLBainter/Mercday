class_name FinanceParts

#The finance section: the loan books, the ledger, the stock market and the benefits.


static func register() -> void:
	SaveParts.register(&"finance", FinanceParts.write, FinanceParts.read, &"finance")


static func write(ctx: SaveContext) -> Dictionary:
	return {
		"FinanceManager": SaveWalk.pack_fields(FinanceManager, ctx),
		"FinanceLedger": SaveWalk.pack_fields(FinanceLedger, ctx),
		"StockMarket": SaveWalk.pack_fields(StockMarket, ctx),
		"BenefitsManager": SaveWalk.pack_fields(BenefitsManager, ctx),
	}


static func read(data: Dictionary, ctx: SaveContext) -> void:
	if data.has("FinanceManager"):
		SaveWalk.restore_fields(FinanceManager, data["FinanceManager"] as Dictionary, ctx)
		FinanceManager.offers_changed.emit()
		FinanceManager.loans_changed.emit()
		FinanceManager.requests_changed.emit()
	if data.has("FinanceLedger"):
		SaveWalk.restore_fields(FinanceLedger, data["FinanceLedger"] as Dictionary, ctx)
		FinanceLedger.changed.emit()
	if data.has("StockMarket"):
		SaveWalk.restore_fields(StockMarket, data["StockMarket"] as Dictionary, ctx)
		StockMarket.changed.emit()
	if data.has("BenefitsManager"):
		BenefitsManager.load_state(data["BenefitsManager"] as Dictionary, ctx)

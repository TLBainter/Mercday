class_name ServiceParts

#The services section: the plan, the promotions, the legal ledger, the bazaar and the assistant hints.


static func register() -> void:
	SaveParts.register(&"services", ServiceParts.write, ServiceParts.read, &"mercday")


static func write(ctx: SaveContext) -> Dictionary:
	return {
		"SubscriptionManager": SaveWalk.pack_fields(SubscriptionManager, ctx),
		"PromotionsManager": SaveWalk.pack_fields(PromotionsManager, ctx),
		"LegalManager": SaveWalk.pack_fields(LegalManager, ctx),
		"BazaarManager": SaveWalk.pack_fields(BazaarManager, ctx),
		"Mercdave": SaveWalk.pack_fields(Mercdave, ctx),
	}


static func read(data: Dictionary, ctx: SaveContext) -> void:
	if data.has("SubscriptionManager"):
		SaveWalk.restore_fields(SubscriptionManager, data["SubscriptionManager"] as Dictionary, ctx)
		SubscriptionManager.changed.emit()
	if data.has("PromotionsManager"):
		PromotionsManager.load_state(data["PromotionsManager"] as Dictionary, ctx)
	if data.has("LegalManager"):
		SaveWalk.restore_fields(LegalManager, data["LegalManager"] as Dictionary, ctx)
		LegalManager.permits_changed.emit()
		LegalManager.fines_changed.emit()
		LegalManager.captures_changed.emit()
		LegalManager.odd_jobs_changed.emit()
	if data.has("BazaarManager"):
		SaveWalk.restore_fields(BazaarManager, data["BazaarManager"] as Dictionary, ctx)
		BazaarManager.cart_changed.emit()
	if data.has("Mercdave"):
		Mercdave.load_state(data["Mercdave"] as Dictionary, ctx)

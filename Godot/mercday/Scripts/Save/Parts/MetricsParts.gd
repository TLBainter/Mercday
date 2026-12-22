class_name MetricsParts

#The metrics section: the recorded days of the metrics viewer.


static func register() -> void:
	SaveParts.register(&"metrics", MetricsParts.write, MetricsParts.read, &"history")


static func write(ctx: SaveContext) -> Dictionary:
	return {"MetricsHistory": SaveWalk.pack_fields(MetricsHistory, ctx)}


static func read(data: Dictionary, ctx: SaveContext) -> void:
	if data.has("MetricsHistory"):
		MetricsHistory.load_state(data["MetricsHistory"] as Dictionary, ctx)

extends SceneTree

#Dumps every kit model, tree variant and raw ruin in the models.json shape to user://kit_oracle_dump.json.
#Run: godot --headless --path . --script res://Scripts/Tools/DumpKitOracle.gd

const OUT_PATH: String = "user://kit_oracle_dump.json"


func _init() -> void:
	var models: Dictionary = {}
	var variants: Dictionary = {}
	var raw: Dictionary = {}
	for id: String in PixelKitBuilder.ids():
		for v: int in range(-1, PixelKitBuilder.variant_count(StringName(id))):
			var m: PixelModel = PixelKitBuilder.build(StringName(id), &"buern", 0.4, v)
			if m == null:
				continue
			var row: Dictionary = {"W": m.W, "D": m.D, "parts": _dicts(m.parts), "rCalls": PixelKitBuilder.last_r_calls}
			if v < 0:
				models[id] = row
			else:
				if not variants.has(id):
					variants[id] = {}
				variants[id][str(v)] = row
	for id: String in PixelKitBuilder.ruin_ids():
		raw[id] = _dicts(PixelKitRuins.build_raw(StringName(id)).parts)
	var f: FileAccess = FileAccess.open(OUT_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"models": models, "variants": variants, "ruins_raw": raw}, "", false, true))
	f.close()
	print("DumpKitOracle: %d models, %d variant ids, %d raw ruins to %s" % [models.size(), variants.size(), raw.size(),
		ProjectSettings.globalize_path(OUT_PATH)])
	quit()


func _dicts(parts: Array[PixelPart]) -> Array:
	return parts.map(func(p: PixelPart) -> Dictionary: return p.to_dict())

extends SceneTree

#Runs the BakeSettlementLayout site loop up to the last wanted site and dumps per-site buildings for JS parity diffs.
#Run: godot --headless --path . --script res://Scripts/Tools/DumpSettlement.gd -- <id,id,...|all> <out.json>

const BOX_PX := 260


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("DumpSettlement: need <ids> <out.json>")
		quit(1)
		return
	var want: PackedStringArray = args[0].split(",")
	var ctx: MapBakeContext = MapBakeContext.new()
	var src: Array[Dictionary] = []
	for key: String in [BakeSettlementLayout.SR_KEY, BakeSettlementLayout.SS_KEY, BakeSettlementLayout.LP_KEY,
			BakeSettlementLayout.ME_KEY]:
		src.append(ctx.get_value(key))
	if not BakeFortresses.new().run(ctx):
		push_error("DumpSettlement: BakeFortresses failed")
	var grid: SettlementGrid = SettlementGrid.from_ctx(ctx, true)
	var labels: Array = src[2].get("points", [])
	var sites: Array[Dictionary] = SettlementSites.build(src[1], src[3], labels, src[0], ctx.get_image("src/map-nations.png"))
	var keep_out: PackedByteArray = BakeSettlementLayout._keep_out(ctx.get_value("fort_layout"))
	var gen: SettlementGenerator = SettlementGenerator.new(grid, src[0], src[1])
	var rr: Variant = ctx.get_value(BakeSettlementLayout.RR_KEY)
	for st: Variant in (rr as Dictionary).get("stations", []) if rr is Dictionary else []:
		gen.stations.append({"name": String(st["name"]), "x": int(st["x"]), "z": int(st["y"])})
	var last: int = sites.size() - 1
	if args[0] != "all":
		last = -1
		for i: int in sites.size():
			if String(sites[i]["id"]) in want:
				last = i
	var first_owner: Dictionary = {}
	var rows: Array = []
	var t0: int = Time.get_ticks_msec()
	for i: int in last + 1:
		var s: Dictionary = sites[i]
		var own: int = mini(255, i + 1)
		if s["sub"] and first_owner.has(s["name"]):
			own = first_owner[s["name"]]
		elif not first_owner.has(s["name"]):
			first_owner[s["name"]] = own
		s["nbrs_last"] = SettlementSites.neighbours(sites, labels, i, 1e9, true)
		var before: Dictionary = grid.snapshot()
		var rec: Dictionary = gen.generate(s, SettlementSites.neighbours(sites, labels, i, 1e9, false))
		grid.claim_diff(before, Rect2i(int(s["x"]) - BOX_PX, int(s["z"]) - BOX_PX, BOX_PX * 2, BOX_PX * 2), own, keep_out)
		var blds: Array = []
		var gens: Dictionary = {}
		for b: Dictionary in rec["buildings"]:
			blds.append([b["kit"], b["x"], b["z"], b["w"], b["d"], b["gen"], b["dir"]])
			gens[b["gen"]] = int(gens.get(b["gen"], 0)) + 1
		var row: Dictionary = {"id": s["id"], "attempt": rec.get("attempt", 0), "n": blds.size(),
			"streets": (rec["streets"] as Array).size(), "gens": gens}
		if args[0] == "all" or String(s["id"]) in want:
			row["blds"] = blds
		rows.append(row)
	var f: FileAccess = FileAccess.open(args[1], FileAccess.WRITE)
	f.store_string(JSON.stringify({"sites": rows, "ms": Time.get_ticks_msec() - t0}))
	f.close()
	print("DumpSettlement: %d sites, %d ms" % [rows.size(), Time.get_ticks_msec() - t0])
	quit(0)

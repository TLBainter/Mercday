class_name GuildLiftCases

#The hall rises with the hover lift group of its site: the group id from the site and its save round trip, the
#marker box, rail branch, terrain patch and blend ring offsets against the group lift at several lift states, and the
#hall station node, which like baked route nodes stores no lift.

const LIFT_STATES: Array[float] = [0.0, 0.5, 1.0]
#Levels the fixture reserve one terrace over its ground, so the patch rebuilds the chunks under it.
const RAISE: int = 2


static func run(res: Dictionary) -> void:
	GuildHallState.clear()
	GuildRailLink.reset()
	MapTerrainPatch.clear()
	if MapData.routes() == null or MapData.block_level() == null:
		TestFixtures.check(res, "the lift cases have a baked network and levels to work on", false, "no bake")
		return
	var nation: int = GuildSites.nation_id("Kathaya")
	var site: Dictionary = GuildRailLinkCases._find_site(nation, GuildRailLinkCases.FIXTURES["Kathaya"])
	site["hi"] = int(site["lo"]) + RAISE
	var holder: Node3D = Node3D.new()
	var layer: GuildRailLayer = GuildRailLayer.new()
	var marker: GuildHallMarker = GuildHallMarker.new()
	holder.add_child(layer)
	holder.add_child(marker)
	layer._ready()
	marker._ready()
	GuildHallSetup.found(site, GuildHallSetup.LOADOUT_DEFAULT)
	MapTerrainPatch.apply_state()
	MapTerrainPatch.wait()
	var group: int = GuildHallState.group_id()
	var centre: Vector2 = Vector2(GuildHallState.origin() + GuildSites.RESERVE_CENTRE)
	TestFixtures.check(res, "founding stores the lift group of the reserve centre, a group that lifts",
		group != 0 and group == GuildHallState.group_at(centre) and marker.lift_group() == group,
		"group %d at centre %d marker %d" % [group, GuildHallState.group_at(centre), marker.lift_group()])
	TestFixtures.check(res, "the rail branch has track and the terrain patch rebuilt chunks to tag",
		GuildRailLink.is_built() and not layer.lift_groups().is_empty() and not _patched_chunks().is_empty(),
		"layer %d patched %s changed %d" % [layer.get_child_count(), _patched_chunks(), MapTerrainPatch.changed_count()])
	_case_lifted(res, marker, layer, group)
	_case_unlifted(res, marker, layer, group)
	_case_station_node(res, group)
	_case_round_trip(res, group)
	MapGroupState.set_channel(MapGroupState.Kind.NATION, group, MapGroupState.CH_LIFT, 0.0)
	layer._exit_tree()
	marker._exit_tree()
	holder.free()
	GuildHallSetup.reset()
	GuildRailLink.sync(MapData.routes())
	MapTerrainPatch.clear()
	MapTestFixtures.shader_calls(res, "the marker shader lifts by its group and lights like props",
		GuildHallMarker.SHADER.resource_path, ["prop_lift(", "day_night_at(", "prop_flat_delta("])


static func _case_lifted(res: Dictionary, marker: GuildHallMarker, layer: GuildRailLayer, group: int) -> void:
	var bad: PackedStringArray = PackedStringArray()
	for v: float in LIFT_STATES:
		MapGroupState.set_channel(MapGroupState.Kind.NATION, group, MapGroupState.CH_LIFT, v)
		var want: float = MapGroupState.get_channel(MapGroupState.Kind.NATION, group, MapGroupState.CH_LIFT) * MapConst.LIFT
		var off: Vector4 = Vector4(marker.lift_px(), _rail_px(layer), _patch_px(), _ring_px())
		if not off.is_equal_approx(Vector4(want, want, want, want)) or (v > 0.0 and want <= 0.0):
			bad.append("v %.1f want %.2f got %s" % [v, want, off])
	TestFixtures.check(res, "marker, rail branch, terrain patch and blend ring rise by the group lift at lift 0, half and full",
		bad.is_empty(), "; ".join(bad))


#Another group lifted and the hall group lowered: every hall part stays at 0.
static func _case_unlifted(res: Dictionary, marker: GuildHallMarker, layer: GuildRailLayer, group: int) -> void:
	var other: int = group % MapNations.COUNT + 1
	MapGroupState.set_channel(MapGroupState.Kind.NATION, group, MapGroupState.CH_LIFT, 0.0)
	MapGroupState.set_channel(MapGroupState.Kind.NATION, other, MapGroupState.CH_LIFT, 1.0)
	var off: Vector4 = Vector4(marker.lift_px(), _rail_px(layer), _patch_px(), _ring_px())
	MapGroupState.set_channel(MapGroupState.Kind.NATION, other, MapGroupState.CH_LIFT, 0.0)
	TestFixtures.check(res, "with only another group lifted the marker, rail branch, terrain patch and blend ring stay at 0",
		off == Vector4.ZERO and other != group, "other %d got %s" % [other, off])


#Baked route nodes hold the nation and the unlifted ground point; vehicles read the lift from block_lift under them.
#The hall station node follows that rule: its point stays at the planned station height whatever the group lift.
static func _case_station_node(res: Dictionary, group: int) -> void:
	var net: RouteNetwork = MapData.routes()
	var link: Dictionary = GuildHallState.link()
	var si: Array = link.get("station_img", [0.0, 0.0])
	var want: Vector3 = MapSpace.img_to_world(Vector2(float(si[0]), float(si[1])), float(link.get("station_y", 0.0)))
	var seen: PackedStringArray = PackedStringArray()
	var ok: bool = true
	for v: float in [0.0, 1.0]:
		MapGroupState.set_channel(MapGroupState.Kind.NATION, group, MapGroupState.CH_LIFT, v)
		var st: RouteNode = net.node(GuildRailLink.hall_station(net))
		ok = ok and st != null and st.kind == RouteNode.Kind.STATION and st.nation == GuildHallState.nation_id() \
			and st.pos.is_equal_approx(want)
		seen.append(str(st.pos) if st != null else "none")
	MapGroupState.set_channel(MapGroupState.Kind.NATION, group, MapGroupState.CH_LIFT, 0.0)
	TestFixtures.check(res, "the hall station node keeps the hall nation and the unlifted station point at lift 0 and full",
		ok, "want %s got %s" % [want, ", ".join(seen)])


static func _case_round_trip(res: Dictionary, group: int) -> void:
	var d: Dictionary = GuildHallState.to_dict()
	GuildHallState.clear()
	GuildHallState.from_dict(d)
	var kept: int = GuildHallState.group_id()
	var bare: Dictionary = d.duplicate(true)
	bare.erase("group")
	GuildHallState.clear()
	GuildHallState.from_dict(bare)
	TestFixtures.check(res, "the lift group survives to_dict and from_dict, and a dict without it reads it from the site",
		int(d.get("group", -1)) == group and kept == group and GuildHallState.group_id() == group,
		"saved %s kept %d derived %d" % [str(d.get("group")), kept, GuildHallState.group_id()])
	GuildHallState.clear()
	GuildHallState.from_dict(d)


#Lift of the track; NAN when its vertices disagree.
static func _rail_px(layer: GuildRailLayer) -> float:
	var out: float = NAN
	for b: int in layer.lift_groups():
		var px: float = GuildHallState.group_lift_px(b)
		if is_nan(out):
			out = px
		elif not is_equal_approx(out, px):
			return NAN
	return out


#Chunks under the reserve that hold a rebuilt mesh.
static func _patched_chunks() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c: Vector2i in MapSpace.chunks_in_rect(_reserve()):
		if MapTerrainPatch.mesh_for(c) != null:
			out.append(c)
	return out


static func _reserve() -> Rect2:
	return Rect2(Vector2(GuildHallState.origin()), Vector2(MapTerrainPatch.RESERVE_PX))


#Lift of the blend ring: every ring block the patch changed lies under a rebuilt top quad tagged with the block_lift
#class of that block, and at least one sits in the hall group. NAN when a quad disagrees or none is in the hall group.
static func _ring_px() -> float:
	var r: Rect2 = _reserve()
	var grown: Rect2 = r.grow(MapTerrainPatch.BLEND_PX)
	var base: Image = MapData.block_level()
	var lift: Image = MapData.block_lift()
	var b0: Vector2i = MapSpace.img_to_block(grown.position).max(Vector2i.ZERO)
	var b1: Vector2i = MapSpace.img_to_block(grown.end).min(base.get_size() - Vector2i.ONE)
	var hall: int = 0
	for by: int in range(b0.y, b1.y + 1):
		for bx: int in range(b0.x, b1.x + 1):
			var b: Vector2i = Vector2i(bx, by)
			var p: Vector2 = Vector2(bx * MapConst.BLOCK_PX + 1, by * MapConst.BLOCK_PX + 1)
			if r.has_point(p) or MapTerrainPatch.level_at_block(b) == base.get_pixel(bx, by).r8:
				continue
			var cls: int = BakeLiftGroups.lift_class(lift.get_pixel(bx, by).r8)
			var tag: int = _top_tag(MapSpace.block_to_chunk(b), b)
			if tag < 0 or BakeLiftGroups.lift_class(tag) != cls:
				return NAN
			if cls == GuildHallState.group_id():
				hall += 1
	return GuildHallState.lift_px() if hall > 0 else NAN


#CUSTOM0 byte 0 of the rebuilt top quad over block b in chunk c; -1 when none covers it. Top quads come first in the
#mesh, one per merged top record of the patched level, in record order.
static func _top_tag(c: Vector2i, b: Vector2i) -> int:
	var mesh: ArrayMesh = MapTerrainPatch.mesh_for(c)
	if mesh == null or mesh.get_surface_count() == 0:
		return -1
	var tags: Variant = mesh.surface_get_arrays(0)[Mesh.ARRAY_CUSTOM0]
	var river: Image = MapData.baked_image(&"river_mask")
	var trail: Image = MapData.baked_image(&"trail_mask")
	var tops: PackedInt32Array = BakeTerrainGreedy.merge_chunk(MapTerrainPatch.patched_level(), MapData.block_lift(), c,
		river, MapData.baked_image(&"pond_mask"), trail.get_data() if trail != null else PackedByteArray())
	for i: int in range(0, tops.size(), BakeTerrainGreedy.STRIDE):
		if b.x >= tops[i] and b.x < tops[i] + tops[i + 2] and b.y >= tops[i + 1] and b.y < tops[i + 1] + tops[i + 3]:
			var k: int = i / BakeTerrainGreedy.STRIDE * 16
			return (tags as PackedByteArray)[k] if tags is PackedByteArray and k < (tags as PackedByteArray).size() else -1
	return -1


#Lift the terrain shader gives the levelled reserve: every rebuilt chunk under it carries the hall group in its
#CUSTOM0 byte 0, and every reserve block reads the same lift from block_lift, the image the remesh tags from. NAN when
#a rebuilt chunk lacks the group or the blocks disagree.
static func _patch_px() -> float:
	var chunks: Array[Vector2i] = _patched_chunks()
	if chunks.is_empty():
		return NAN
	for c: Vector2i in chunks:
		var mesh: ArrayMesh = MapTerrainPatch.mesh_for(c)
		var found: bool = false
		for s: int in mesh.get_surface_count():
			var tags: Variant = mesh.surface_get_arrays(s)[Mesh.ARRAY_CUSTOM0]
			if not tags is PackedByteArray:
				continue
			for i: int in range(0, (tags as PackedByteArray).size(), 4):
				found = found or BakeLiftGroups.lift_class((tags as PackedByteArray)[i]) == GuildHallState.group_id()
		if not found:
			return NAN
	var r: Rect2 = _reserve()
	var b0: Vector2i = MapSpace.img_to_block(r.position)
	var b1: Vector2i = MapSpace.img_to_block(r.end - Vector2.ONE)
	var out: float = NAN
	for by: int in range(b0.y, b1.y + 1):
		for bx: int in range(b0.x, b1.x + 1):
			var px: float = GuildHallState.group_lift_px(BakeLiftGroups.lift_class(MapData.block_lift().get_pixel(bx, by).r8))
			if is_nan(out):
				out = px
			elif not is_equal_approx(out, px):
				return NAN
	return out

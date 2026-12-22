class_name RouteMeasure extends RefCounted
#Measured travel between two image px points over the baked route network, as legs with km and minutes per mode.
#Headless: reads MapData.routes(), the nation blocks and the walk grids; network km cached until reset().
#Train: connectors at caravan rate plus a rail leg between two different stations.
#Foot: searched walks over the patched ground to the ENTRY_NODES nearest foot nodes at each end and the network between
#them. One walk end to end competes only when the snapped ends lie within DIRECT_BLOCKS blocks of each other and the
#weighted km of the best chain is at least the on-path rate times the straight km or none joins them, or when
#always_walk is set. A walk leg carries pts (image px), w (cumulative weighted km per point) and parts; its minutes
#come from the weighted km.
#The foot network holds the foot edges and the baked connectors, weighed by FootCost for the party class; the
#connectors under the guild hall or over a block changed by a patch are left out.
#A walk crosses a wall cell only on the corridor of a gate open under the gate bits of the measure; the foot, entry and
#trip memo rows are keyed by those bits. With a gate open, a chain of walks through the open gate centres competes at
#any distance, and the route with every gate closed competes too, so opening a gate never raises the cost.
#Road and foot entry walks and point walks of the TripAccess anchors come from the baked table row by row: a row serves
#while its window meets no block a standing trail or terrain patch changed and not the guild hall reserve, and a GATED
#row only while every gate of the measure is closed. Any other row falls back to the search.

#Multiplier on straight-line km for legs off the network.
const OFF_NET_MULT: float = 1.0
const CONNECTOR_KEY: String = "caravan"
const TREE_CAP: int = 64
const FOOT_KEY: String = "foot"
const FOOT_MASK: int = RouteEdge.MODE_FOOT | RouteEdge.MODE_CUT
const ENTRY_NODES: int = 3
#An end block that cannot be walked moves to the nearest walkable block within this many blocks.
const SNAP_BLOCKS: int = 16
#Longest straight block distance between the snapped ends at which the end to end walk competes, unless always_walk.
const DIRECT_BLOCKS: int = 128
const MEMO_CAP: int = 4096
#Side in blocks of the tiles the changed blocks are filed under for the trip access row filter.
const KEEP_TILE: int = 32

#"a:b:mask:cost" -> network weight of the pair
static var _cache: Dictionary = {}
#Vector3i(source node, mask, cost) -> PackedFloat64Array weight to every node
static var _trees: Dictionary = {}
#Vector3i(source node, mask, cost) -> true once a pair search ran from it
static var _missed: Dictionary = {}
static var _warned: bool = false
#[mode key, from img, to img, exempt, gate bits] -> foot result, valid while the patch revisions equal _rev
static var _foot_memo: Dictionary = {}
#[point, outward, exempt, mask, gate bits] -> the walks between that point and its nearest foot nodes
static var _entry_memo: Dictionary = {}
#[point, exempt, gate bits] -> true once a pass of warm_start for them ran with no walk left owed
static var _warmed: Dictionary = {}
#[from block, to block, exempt, gate bits] -> [search result, window pad, bound km] of a walk on the cached walk
#ground: a found walk and a miss answer every bound, a walk stopped at its bound answers each bound at or under it.
static var _walk_memo: Dictionary = {}
#Connector filter state, kept through reset(): the network it applies to, the trail, terrain and hall revisions it
#was built at, the baked rows and the indices of the rows applied (null while every row is applied).
static var _cut_net: RouteNetwork = null
static var _cut_rev: Vector3i = Vector3i(-1, -1, -1)
static var _cut_rows: Array = []
static var _cut_kept: Variant = null
static var _rev: Vector2i = Vector2i(-1, -1)
static var _ground: WalkGround = null
static var _search: GridWalkSearch = null
#Bytes read by the snap stub test: the patched block_level, then the baked river_mask, pond_mask, wall_occ, bridge_occ,
#fort_occ and palisade_occ images.
static var _stub_grids: Array[PackedByteArray] = []
#mask -> [network, node count, PackedInt32Array ids, PackedVector2Array img px] of the nodes with an edge of mask
static var _mask_nodes: Dictionary = {}
#[top mode, from img, to img, exempt, home nation, hall revision, gate bits] -> trip result, cleared with the foot memo
static var _trip_memo: Dictionary = {}
#Baked air landings, read once; reset() keeps them.
static var _air: MapAirLandings = null
static var _air_loaded: bool = false
#[set key, from img] -> TripPlanner.air_tree of that set
static var _air_trees: Dictionary = {}
#Gate bits of the measure in progress and the depth of nested measures; the walk ground gate hook reads them.
static var _gates: int = 0
static var _gate_depth: int = 0
#The baked trip access index, read on the first call and kept through reset() with every shard it loaded; _access_on
#switches the lookups.
static var _access: TripAccess = null
static var _access_loaded: bool = false
static var _access_on: bool = true
static var _access_given: bool = false
#Trip access row filter: the table and Vector3i(trail, terrain, hall revision) it was built for, the changed blocks of
#the standing patches by KEEP_TILE tile (Vector2i -> PackedInt32Array of block indices, grid width _keep_w), the hall
#reserve in blocks and the verdict of each row index read so far.
static var _keep_table: TripAccess = null
static var _keep_rev: Vector3i = Vector3i(-1, -1, -1)
static var _keep_tiles: Dictionary = {}
static var _keep_w: int = MapConst.BLOCKS_X
static var _keep_hall: Rect2i = Rect2i()
static var _keep_rows: Dictionary = {}
#While _pads_on: Vector4i(from block, to block) -> pad of the window the last walk between them was searched in.
static var _pads_on: bool = false
static var _pads: Dictionary = {}
#Searched walks since the session start; reset() keeps the count.
static var _walk_searches: int = 0
#[lo, hi, gate bits] of each pair of snapped ends whose narrow window holds no walk, lo and hi ordered by (y, x): a
#miss is the same in both directions, for both classes and for every limit, so a later walk of the pair starts wide.
static var _narrow_miss: Dictionary = {}
static var _narrow_skips: int = 0
#Pairs keyed as in _narrow_miss whose wide window holds no walk either: no walk joins them in either direction, for
#either class or any bound, so a later walk of the pair is a miss with no search.
static var _wide_miss: Dictionary = {}
#Cells closed by walk searches since the session start, and the most one walk search closed since
#take_closed_peak() last ran; reset() keeps both.
static var _walk_closed: int = 0
static var _closed_peak: int = 0
#Pass state between defer_begin and defer_end: the clock and pop limit of the parked search, and whether the pass met
#a walk it could not finish.
static var _defer: bool = false
static var _defer_until: int = -1
static var _defer_pops: int = -1
static var _pending: bool = false
#The parked walk: memo key, ends, bound, stage, narrow_cut, wide result, class, gate bits and its ground.
static var _park: Dictionary = {}
static var _park_search: GridWalkSearch = null
static var _round_frame: int = -1


#exempt picks the foot class of a party exempt from climbing; other modes ignore it. gates is the bits value of the
#wall gates the walk may pass (-1: the bits of the measure in progress, else MapWallGates.bits()).
static func measure(from_img: Vector2, to_img: Vector2, mode_key: String, exempt: bool = false,
		gates: int = -1) -> Dictionary:
	var prev: int = _gate_enter(gates)
	var res: Dictionary = _measure_at(from_img, to_img, mode_key, exempt)
	_gate_leave(prev)
	return res


#Bits of the wall gates a call with gates passes: gates when 0 or more, else the bits of the measure in progress, else
#MapWallGates.bits().
static func gate_bits(gates: int = -1) -> int:
	if gates >= 0:
		return gates
	return _gates if _gate_depth > 0 else MapWallGates.bits()


static func _gate_enter(gates: int) -> int:
	var prev: int = _gates
	_gates = gate_bits(gates)
	_gate_depth += 1
	return prev


static func _gate_leave(prev: int) -> void:
	_gates = prev
	_gate_depth -= 1


static func _measure_at(from_img: Vector2, to_img: Vector2, mode_key: String, exempt: bool) -> Dictionary:
	if GuiTypes.travel_mode(mode_key).is_empty():
		return _result(false, "mode", [])
	if from_img == to_img:
		return _result(true, "", [])
	var net: RouteNetwork = MapData.routes()
	if net == null:
		if not _warned:
			_warned = true
			push_warning("RouteMeasure: no route network baked; distances fall back")
		return _result(false, "no_network", [])
	var mask: int = RouteEdge.mode_of(mode_key)
	if mask == 0:
		return _result(true, "", [_off_leg(&"air", mode_key, from_img, to_img, -1, -1)])
	if mask == RouteEdge.MODE_TRAIN:
		return _train(net, from_img, to_img, mode_key)
	if mask == RouteEdge.MODE_FOOT:
		return _foot_memoized(net, from_img, to_img, mode_key, exempt)
	var road: Dictionary = _road_legs(net, from_img, to_img, mask, mode_key)
	return _result(true, "straight" if bool(road["straight"]) else "", road["legs"])


static func minutes_for(km_value: float, mode_key: String) -> int:
	var m: Dictionary = GuiTypes.travel_mode(mode_key)
	if m.is_empty():
		return 0
	var rate: float = float(m.get("km_per_day", 0))
	if rate <= 0.0:
		return 0
	return roundi(km_value / rate * 1440.0)


#base, a measure on the caravan mask, with every leg at the rate of mode_key: measure() for another caravan mask mode.
static func rerated(base: Dictionary, mode_key: String) -> Dictionary:
	if GuiTypes.travel_mode(mode_key).is_empty():
		return _result(false, "mode", [])
	var legs: Array[Dictionary] = []
	for leg: Dictionary in base["legs"]:
		var out: Dictionary = _leg(leg["mode"], mode_key, float(leg["km"]), int(leg["from_node"]), int(leg["to_node"]),
			leg["from_img"], leg["to_img"])
		var w_v: Variant = leg.get("w", null)
		if w_v is PackedFloat32Array and not (w_v as PackedFloat32Array).is_empty():
			var w: PackedFloat32Array = w_v
			var pts: PackedVector2Array = leg["pts"]
			out["pts"] = pts.duplicate()
			out["w"] = w.duplicate()
			out["parts"] = (leg.get("parts", {}) as Dictionary).duplicate(true)
			out["minutes"] = minutes_for(w[w.size() - 1], mode_key)
		legs.append(out)
	return _result(bool(base["ok"]), String(base["reason"]), legs)


static func reset() -> void:
	_cache.clear()
	_trees.clear()
	_missed.clear()
	_warned = false
	_foot_memo.clear()
	_entry_memo.clear()
	_warmed.clear()
	_walk_memo.clear()
	_rev = Vector2i(-1, -1)
	_ground = null
	_search = null
	_stub_grids = []
	_mask_nodes = {}
	_trip_memo.clear()
	_air_trees.clear()
	_narrow_miss.clear()
	_wide_miss.clear()
	_round_frame = -1
	_drop_park()


#A chained trip of top_mode as legs from TripPlanner: ok false with reason "mode" for a mode it has no row for. A train
#boards at the hall station when the hall rail link serves from_img; the head walk applies once a hall is placed. An
#air row flies over the set air_key(home_nation) gives (-1: the hall nation).
#Returns a copy, so a caller that edits it leaves the memo intact. gates as in measure().
static func trip(top_mode: String, from_img: Vector2, to_img: Vector2, exempt: bool = false,
		home_nation: int = -1, gates: int = -1) -> Dictionary:
	var prev: int = _gate_enter(gates)
	var res: Dictionary = _trip_at(top_mode, from_img, to_img, exempt, home_nation)
	_gate_leave(prev)
	return res


static func _trip_at(top_mode: String, from_img: Vector2, to_img: Vector2, exempt: bool,
		home_nation: int) -> Dictionary:
	if not TripPlanner.has_mode(top_mode):
		return _result(false, "mode", [])
	if from_img == to_img:
		return _result(true, "", [])
	var net: RouteNetwork = MapData.routes()
	if net == null:
		return _result(false, "no_network", [])
	var start: int = _start_station(net, from_img)
	_sync_revisions()
	var home: int = _home_of(home_nation)
	var key: Array = [top_mode, from_img, to_img, exempt, home, GuildHallState.revision(), _gates]
	var hit: Variant = _trip_memo.get(key, null)
	if hit is Dictionary:
		return (hit as Dictionary).duplicate(true)
	var air_s: MapAirLandings.AirSet = null
	var tree: Dictionary = {}
	if bool((TripPlanner.ROWS[top_mode] as Dictionary).get("air", false)):
		var set_key: String = air_key(home)
		var air: MapAirLandings = air_landings()
		air_s = air.air_set(set_key) if air != null else null
		if air_s != null and air_s.free_at(from_img) and not TripPlanner.air_line_clear(air_s, from_img, to_img):
			tree = air_tree(set_key, from_img)
	var res: Dictionary = TripPlanner.plan(top_mode, net, from_img, to_img, exempt, start, GuildHallState.is_placed(),
		air_s, tree)
	if _pending:
		return res
	if _trip_memo.size() >= MEMO_CAP:
		_trip_memo.clear()
	_trip_memo[key] = res
	return res.duplicate(true)


#True when the trip memo holds the pair for top_mode, the class, the home nation and the gate bits under the current
#revisions.
static func trip_memoized(top_mode: String, from_img: Vector2, to_img: Vector2, exempt: bool = false,
		home_nation: int = -1, gates: int = -1) -> bool:
	_sync_revisions()
	return _trip_memo.has([top_mode, from_img, to_img, exempt, _home_of(home_nation), GuildHallState.revision(),
		gate_bits(gates)])


#The station a train trip from from_img boards at: the hall station when the hall rail link serves from_img, else -1.
static func _start_station(net: RouteNetwork, from_img: Vector2) -> int:
	var hall: int = GuildRailLink.hall_station(net)
	return hall if hall >= 0 and GuildRailLink.serves(from_img) else -1


#True once a warm_start pass ran for p, the class and the gates and the entry walks of p in both directions on the
#road and the foot mask are held, in the entry memo or served by the trip access table. Before the walk ground of the
#current revisions is built, true only after such a pass; true when p or the map has no walk ground or routes. Builds
#no walk ground.
static func start_warm(p: Vector2, exempt: bool, gates: int = 0) -> bool:
	var net: RouteNetwork = MapData.routes()
	_sync_revisions()
	if net == null:
		return true
	var prev: int = _gate_enter(gates)
	var warmed: bool = _warmed.has([p, exempt, _gates])
	var held: bool = true
	if _ground == null:
		held = warmed
	elif _snap(_ground, p).x >= 0:
		held = warmed
		for mask: int in [TripPlanner.ROAD_MASK, RouteEdge.MODE_FOOT]:
			for outward: bool in [true, false]:
				if held and not _entry_memo.has([p, outward, exempt, mask, _gates]):
					var out: Array[Dictionary] = []
					held = _baked_entries(net, p, outward, exempt, mask, -1, {}, out)
	_gate_leave(prev)
	return held


#Searches the walks a trip from p looks up on its side for the class under gates: the entry walks start_warm tests and
#the train head walks of TripPlanner. Inside a pass a walk that does not finish parks as in any other lookup.
static func warm_start(p: Vector2, exempt: bool, gates: int = 0) -> void:
	var net: RouteNetwork = MapData.routes()
	if net == null:
		return
	var prev: int = _gate_enter(gates)
	for mask: int in [TripPlanner.ROAD_MASK, RouteEdge.MODE_FOOT]:
		for outward: bool in [true, false]:
			_entry_walks_at(p, outward, exempt, mask, -1, {}, false)
	TripPlanner.warm_head(net, p, exempt, _start_station(net, p), GuildHallState.is_placed())
	if not _pending:
		_warmed[[p, exempt, _gates]] = true
	_gate_leave(prev)


static func _home_of(home_nation: int) -> int:
	return GuildHallState.nation_id() if home_nation < 0 else home_nation


#The baked air landings, read on the first call and kept; null when none are baked.
static func air_landings() -> MapAirLandings:
	if not _air_loaded:
		_air_loaded = true
		_air = MapAirLandings.load_baked()
	return _air


#Key of the air landing set a hall in home_nation flies over (-1: the hall nation): MapAirLandings.SET_ALL when the hall
#nation is no avoided nation, else the set baked for it, SET_ALL when none is.
static func air_key(home_nation: int) -> String:
	var home: int = _home_of(home_nation)
	var air: MapAirLandings = air_landings()
	if air == null or MapNoFly.avoided(home).size() == MapNoFly.NATIONS.size():
		return MapAirLandings.SET_ALL
	return air.set_key(home)


#TripPlanner.air_tree of from_img over the set key, memoized until reset(); empty when the set is missing. The result
#is shared with the memo: callers read it and never edit it.
static func air_tree(key: String, from_img: Vector2) -> Dictionary:
	var air: MapAirLandings = air_landings()
	var s: MapAirLandings.AirSet = air.air_set(key) if air != null else null
	if s == null:
		return {}
	var memo_key: Array = [key, from_img]
	var hit: Variant = _air_trees.get(memo_key, null)
	if hit is Dictionary:
		return hit
	if _air_trees.size() >= MEMO_CAP:
		_air_trees.clear()
	var tree: Dictionary = TripPlanner.air_tree(s, from_img)
	_air_trees[memo_key] = tree
	return tree


#Air trees held by the memo of air_tree.
static func air_tree_count() -> int:
	return _air_trees.size()


#Walks between p and each of its ENTRY_NODES nearest nodes that carry an edge of mask, out of p when outward, else
#into p: [{node, cost, leg}], leg empty when p sits on the node; empty when p has no walkable block in reach.
#With limit 0 or more, a node whose walk takes more than limit minutes less its minutes in floors (node to minutes) may
#be left out, and so may a node floors does not hold. With tight, limit -1 means no limit at first, and the limit drops
#after each found walk to the floor of its node plus its minutes. gates as in measure().
static func entry_walks(p: Vector2, outward: bool, exempt: bool, mask: int, limit: int = -1,
		floors: Dictionary = {}, gates: int = -1, tight: bool = false) -> Array[Dictionary]:
	var prev: int = _gate_enter(gates)
	var out: Array[Dictionary] = _entry_walks_at(p, outward, exempt, mask, limit, floors, tight)
	_gate_leave(prev)
	return out


#True when entry_walks of p for mask would search no walk: its list is memoized, or p is an anchor whose baked rows
#all serve. gates as in measure().
static func entries_held(p: Vector2, outward: bool, exempt: bool, mask: int, gates: int = -1) -> bool:
	var prev: int = _gate_enter(gates)
	var net: RouteNetwork = MapData.routes()
	var held: bool = net != null and walk_ground() != null and _entries_held(net, p, outward, exempt, mask)
	_gate_leave(prev)
	return held


static func _entries_held(net: RouteNetwork, p: Vector2, outward: bool, exempt: bool, mask: int) -> bool:
	return _entries_listed(net, p, outward, exempt, mask) is Array


#The entry list of p held with no search: the memoized list, else the baked rows when they all serve, else null.
static func _entries_listed(net: RouteNetwork, p: Vector2, outward: bool, exempt: bool, mask: int) -> Variant:
	var hit: Variant = _entry_memo.get([p, outward, exempt, mask, _gates], null)
	if hit is Array:
		return hit
	var rows: Array[Dictionary] = []
	if (mask == TripPlanner.ROAD_MASK or mask == RouteEdge.MODE_FOOT) \
			and _baked_entries(net, p, outward, exempt, mask, -1, {}, rows):
		return rows
	return null


#The one entry walk of entry_walks(p, outward, exempt, mask) that meets node, read from the memoized list, else from
#the baked rows when they all serve, else searched alone; empty when node is not among the nearest nodes of p, sits
#on p, has no walk, or a pass left its walk unfinished. gates as in measure().
static func entry_walk(p: Vector2, outward: bool, exempt: bool, mask: int, node: int, gates: int = -1) -> Dictionary:
	var prev: int = _gate_enter(gates)
	var leg: Dictionary = _entry_walk_at(p, outward, exempt, mask, node)
	_gate_leave(prev)
	return leg


static func _entry_walk_at(p: Vector2, outward: bool, exempt: bool, mask: int, node: int) -> Dictionary:
	var net: RouteNetwork = MapData.routes()
	var ground: WalkGround = walk_ground()
	if net == null or ground == null or not _nearest_foot_nodes(net, p, mask).has(node):
		return {}
	var n_img: Vector2 = _node_img(net, node)
	var pb: Vector2i = _snap(ground, p)
	var nb: Vector2i = _snap(ground, n_img)
	if n_img == p or pb.x < 0 or nb.x < 0:
		return {}
	var listed: Variant = _entries_listed(net, p, outward, exempt, mask)
	if listed is Array:
		for e: Dictionary in (listed as Array):
			if int(e["node"]) == node:
				return e["leg"]
		return {}
	ground.exempt = exempt
	var leg: Dictionary = _walk(ground, p, pb, n_img, nb, -1, node) if outward else \
		_walk(ground, n_img, nb, p, pb, node, -1)
	ground.exempt = false
	return {} if leg.has("limited") else leg


static func _entry_walks_at(p: Vector2, outward: bool, exempt: bool, mask: int, limit: int,
		floors: Dictionary, tight: bool) -> Array[Dictionary]:
	var net: RouteNetwork = MapData.routes()
	var ground: WalkGround = walk_ground()
	if net == null or ground == null:
		return []
	var pb: Vector2i = _snap(ground, p)
	if pb.x < 0:
		return []
	var out: Array[Dictionary] = []
	if (mask == TripPlanner.ROAD_MASK or mask == RouteEdge.MODE_FOOT) \
			and _baked_entries(net, p, outward, exempt, mask, limit, floors, out):
		return out
	ground.exempt = exempt
	out = _entries(ground, net, p, pb, outward, exempt, mask, limit, floors, tight)
	ground.exempt = false
	return out


#The searched walk from p to q as a foot leg off node na to node nb (-1 for a point); empty when no walk joins them or
#the snapped ends lie more than DIRECT_BLOCKS blocks apart. With limit 0 or more, also empty when the walk takes more
#than limit minutes. gates as in measure().
static func point_walk(p: Vector2, q: Vector2, na: int, nb: int, exempt: bool, limit: int = -1,
		gates: int = -1) -> Dictionary:
	var prev: int = _gate_enter(gates)
	var leg: Dictionary = _point_walk_at(p, q, na, nb, exempt, limit)
	_gate_leave(prev)
	return leg


static func _point_walk_at(p: Vector2, q: Vector2, na: int, nb: int, exempt: bool, limit: int) -> Dictionary:
	var ground: WalkGround = walk_ground()
	if ground == null:
		return {}
	var pb: Vector2i = _snap(ground, p)
	var qb: Vector2i = _snap(ground, q)
	if pb.x < 0 or qb.x < 0 or Vector2(pb - qb).length() > DIRECT_BLOCKS:
		return {}
	var baked: Variant = _baked_pair(p, q, na, nb, exempt)
	if baked is Dictionary:
		var row: Dictionary = baked
		return {} if limit >= 0 and not row.is_empty() and int(row["minutes"]) > limit else row
	ground.exempt = exempt
	var leg: Dictionary = _walk(ground, p, pb, q, qb, na, nb, _limit_km(limit))
	ground.exempt = false
	if leg.has("limited") or (limit >= 0 and not leg.is_empty() and int(leg["minutes"]) > limit):
		return {}
	return leg


#The trip access table the lookups read: null while switched off, when none current is baked or once a shard of it
#failed to load or fit its index.
static func trip_access() -> TripAccess:
	if not _access_loaded:
		_access_loaded = true
		_access = TripAccess.load_baked()
	return _access if _access_on and _access != null and not _access.is_off() else null


#Switches the table lookups on or off; a given table replaces the baked one (null when its header is stale) until a
#call without one.
static func use_trip_access(on: bool, table: TripAccess = null) -> void:
	_access_on = on
	if table != null:
		_access = table if table.is_current() else null
		_access_loaded = true
		_access_given = true
	elif _access_given:
		_access_given = false
		_access_loaded = false


#True while no trail or terrain patch stands on the baked walk ground.
static func ground_as_baked() -> bool:
	return not MapTrailPatch.active() and not MapTerrainPatch.active()


static func _access_table() -> TripAccess:
	return trip_access()


#True when row r of t may serve: it is not GATED while a gate of the measure is open, and its window meets neither the
#guild hall reserve nor a block a standing trail or terrain patch changed.
static func access_row_kept(t: TripAccess, r: int) -> bool:
	if _gates != 0 and t.gated(r):
		return false
	_sync_row_filter(t)
	var hit: Variant = _keep_rows.get(r, null)
	if hit is bool:
		return hit
	var keep: bool = _window_clear(t.window(r))
	_keep_rows[r] = keep
	return keep


#[kept, skipped] over every row of t under the current patches and hall; gates as in measure().
static func access_row_counts(t: TripAccess, gates: int = -1) -> Vector2i:
	var prev: int = _gate_enter(gates)
	var kept: int = 0
	for r: int in t.row_count():
		kept += 1 if access_row_kept(t, r) else 0
	_gate_leave(prev)
	return Vector2i(kept, t.row_count() - kept)


static func _sync_row_filter(t: TripAccess) -> void:
	var rev: Vector3i = Vector3i(MapTrailPatch.revision(), MapTerrainPatch.revision(), GuildHallState.revision())
	if t == _keep_table and rev == _keep_rev:
		return
	_keep_table = t
	_keep_rev = rev
	_keep_rows.clear()
	_keep_tiles.clear()
	var level: Image = MapData.block_level()
	_keep_w = level.get_width() if level != null else MapConst.BLOCKS_X
	var changed: Array[PackedInt32Array] = []
	if MapTrailPatch.active():
		changed.append(MapTrailPatch.changed_blocks())
	if MapTerrainPatch.active():
		changed.append(MapTerrainPatch.changed_blocks())
	for list: PackedInt32Array in changed:
		for j: int in list:
			var tile: Vector2i = Vector2i(floori(float(j % _keep_w) / KEEP_TILE), floori(float(j) / _keep_w / KEEP_TILE))
			if not _keep_tiles.has(tile):
				_keep_tiles[tile] = PackedInt32Array()
			var bucket: PackedInt32Array = _keep_tiles[tile]
			bucket.append(j)
			_keep_tiles[tile] = bucket
	_keep_hall = Rect2i()
	if GuildHallState.is_placed():
		var o: Vector2i = GuildHallState.origin()
		var lo: Vector2i = MapSpace.img_to_block(Vector2(o))
		var hi: Vector2i = MapSpace.img_to_block(Vector2(o + MapTerrainPatch.RESERVE_PX))
		_keep_hall = Rect2i(lo, hi - lo + Vector2i.ONE)


static func _window_clear(win: Rect2i) -> bool:
	if _keep_hall.has_area() and _keep_hall.intersects(win):
		return false
	if _keep_tiles.is_empty():
		return true
	var grid: Rect2i = win.intersection(Rect2i(0, 0, _keep_w, MapConst.BLOCKS_Y))
	if not grid.has_area():
		return true
	var lo: Vector2i = grid.position / KEEP_TILE
	var hi: Vector2i = (grid.end - Vector2i.ONE) / KEEP_TILE
	for ty: int in range(lo.y, hi.y + 1):
		for tx: int in range(lo.x, hi.x + 1):
			var list: Variant = _keep_tiles.get(Vector2i(tx, ty), null)
			if not (list is PackedInt32Array):
				continue
			for j: int in list as PackedInt32Array:
				if grid.has_point(Vector2i(j % _keep_w, floori(float(j) / _keep_w))):
					return false
	return true


#Count of grid walks searched since the session start.
static func walk_searches() -> int:
	return _walk_searches


#Count of walk searches since the session start that began in the wide window on a known narrow miss.
static func narrow_skips() -> int:
	return _narrow_skips


#Bake capture of walk windows: while on, each searched walk records the pad of the window it was found in (the wide
#one after a narrow miss); every call clears the record.
static func record_windows(on: bool) -> void:
	_pads_on = on
	_pads.clear()


#Block window the walk from p to q depends on: the snap reach of both points one block wider, merged with the search
#window of the pad recorded for their snapped ends (the wide pad when none is) one block wider, clipped to the walk
#ground; an empty Rect2i without walk ground.
static func walk_window(p: Vector2, q: Vector2) -> Rect2i:
	var ground: WalkGround = walk_ground()
	if ground == null:
		return Rect2i()
	var reach: Vector2i = Vector2i.ONE * (SNAP_BLOCKS + 1)
	var span: Vector2i = reach * 2 + Vector2i.ONE
	var win: Rect2i = Rect2i(MapSpace.img_to_block(p) - reach, span).merge(Rect2i(MapSpace.img_to_block(q) - reach, span))
	var pb: Vector2i = _snap(ground, p)
	var qb: Vector2i = _snap(ground, q)
	if pb.x >= 0 and qb.x >= 0:
		var pad: float = float(_pads.get(Vector4i(pb.x, pb.y, qb.x, qb.y), GridWalkSearch.WIDE_PAD))
		win = win.merge(GridWalkSearch.window(pb, qb, pad, ground.w, ground.h).grow(1))
	return win.intersection(Rect2i(0, 0, ground.w, ground.h))


#Appends the baked entry walks of anchor p to its nodes of mask (the road or the foot mask) to out as _entries gives
#them; false when a row is not baked or may not serve.
static func _baked_entries(net: RouteNetwork, p: Vector2, outward: bool, exempt: bool, mask: int, limit: int,
		floors: Dictionary, out: Array[Dictionary]) -> bool:
	var t: TripAccess = _access_table()
	var a: int = t.anchor_index(p) if t != null else -1
	if a < 0:
		return false
	var rows: Array[Dictionary] = []
	for id: int in _nearest_foot_nodes(net, p, mask):
		if _node_img(net, id) == p:
			rows.append({"node": id, "cost": 0.0, "leg": {}})
			continue
		var r: int = t.entry_row(a, id, outward, exempt)
		if r < 0 or not access_row_kept(t, r):
			return false
		var read: Variant = t.leg_of(r, -1 if outward else id, id if outward else -1)
		if not (read is Dictionary):
			return false
		var row: Dictionary = read
		var lim: int = limit
		if limit >= 0 and not floors.is_empty():
			lim = limit - int(floors.get(id, limit + 1))
		if row.is_empty() or (limit >= 0 and (lim < 0 or int(row["minutes"]) > lim)):
			continue
		rows.append({"node": id, "cost": float(row["cost"]), "leg": row})
	out.append_array(rows)
	return true


#The baked direct walk leg from anchor p to anchor q, null when the table holds no row for them or the row may not
#serve.
static func _baked_pair(p: Vector2, q: Vector2, na: int, nb: int, exempt: bool) -> Variant:
	var t: TripAccess = _access_table()
	var a: int = t.anchor_index(p) if t != null else -1
	var b: int = t.anchor_index(q) if a >= 0 else -1
	var r: int = t.pair_row(a, b, exempt) if b >= 0 else -1
	return t.leg_of(r, na, nb) if r >= 0 and access_row_kept(t, r) else null


#The walk block point_walk snaps p to, (-1, -1) when none lies near or no walk ground is baked.
static func snap_block(p: Vector2) -> Vector2i:
	var ground: WalkGround = walk_ground()
	return _snap(ground, p) if ground != null else Vector2i(-1, -1)


#Network km between two nodes over mask; -1.0 when no path joins them or no network is baked.
static func network_km(a: int, b: int, mask: int) -> float:
	var net: RouteNetwork = MapData.routes()
	if net == null or a < 0 or b < 0:
		return -1.0
	return _network_km(net, a, b, mask)


#Image px of node id, Vector2.ZERO when the node or the network is missing.
static func node_img(id: int) -> Vector2:
	var net: RouteNetwork = MapData.routes()
	return _node_img(net, id) if net != null else Vector2.ZERO


#Costs of the walk leg on the current walk ground in the walk class exempt under the gate bits gates, where 0 means
#every gate closed: the head stub, the tail stub, then each block step between its inner points in order. Empty when
#no walk ground stands, the leg holds fewer than 3 points or an inner point lies off the ground.
static func leg_costs(leg: Dictionary, exempt: bool, gates: int) -> PackedFloat64Array:
	var out: PackedFloat64Array = PackedFloat64Array()
	var ground: WalkGround = walk_ground()
	var pts: PackedVector2Array = leg.get("pts", PackedVector2Array()) as PackedVector2Array
	var n: int = pts.size()
	if ground == null or n < 3:
		return out
	var idx: PackedInt32Array = PackedInt32Array()
	for i: int in range(1, n - 1):
		var b: Vector2i = MapSpace.img_to_block(pts[i])
		if b.x < 0 or b.y < 0 or b.x >= ground.w or b.y >= ground.h:
			return out
		idx.append(b.y * ground.w + b.x)
	var prev_gates: int = _gate_enter(gates)
	var was: bool = ground.exempt
	ground.exempt = exempt
	var scratch: Dictionary = {}
	out.append(_stub(ground, scratch, pts[0], pts[1]))
	out.append(_stub(ground, scratch, pts[n - 2], pts[n - 1]))
	for i: int in range(1, idx.size()):
		out.append(ground.step_cost(idx[i - 1], idx[i]))
	ground.exempt = was
	_gate_leave(prev_gates)
	return out


#A leg with the keys of every measured leg, its minutes at the rate of rate_key.
static func make_leg(mode: StringName, rate_key: String, km_value: float, na: int, nb: int, p: Vector2,
		q: Vector2) -> Dictionary:
	return _leg(mode, rate_key, km_value, na, nb, p, q)


#{ok, reason, km, minutes, legs} summed from legs.
static func make_result(ok: bool, reason: String, legs: Array[Dictionary]) -> Dictionary:
	return _result(ok, reason, legs)


#Foot measure without the memo; always_walk lets the end to end walk compete whatever the road km or distance.
#ok true with reason "road_only" when an end has no walkable block in reach or no walk joins it, but the network does;
#ok false with reason "no_walk" when the network does not join the ends and no walk was found; the end to end walk is
#searched only within DIRECT_BLOCKS unless always_walk. gates as in measure().
static func foot(from_img: Vector2, to_img: Vector2, always_walk: bool = false, exempt: bool = false,
		gates: int = -1) -> Dictionary:
	var net: RouteNetwork = MapData.routes()
	if net == null:
		return _result(false, "no_network", [])
	if from_img == to_img:
		return _result(true, "", [])
	_sync_revisions()
	var prev: int = _gate_enter(gates)
	var res: Dictionary = _foot(net, from_img, to_img, always_walk, exempt)
	if _gates != 0:
		var open: int = _gates
		_gates = 0
		var closed: Dictionary = _foot(net, from_img, to_img, always_walk, exempt)
		_gates = open
		res = _cheaper(res, closed)
	_gate_leave(prev)
	return res.duplicate(true)


#Minutes of a foot result with every leg that carries parts priced for the exempt class; a leg without parts is on
#path and keeps its minutes. An upper bound of the exempt search, read from one stored route.
static func exempt_minutes(res: Dictionary) -> int:
	var total: int = 0
	for leg: Dictionary in res.get("legs", []):
		var parts: Variant = leg.get("parts", null)
		if parts is Dictionary and not (parts as Dictionary).is_empty():
			total += minutes_for(FootCost.price(parts as Dictionary, true), FOOT_KEY)
		else:
			total += int(leg["minutes"])
	return total


#Revisions of the trail patch (x) and the terrain patch (y); a move drops the foot memo and the walk ground.
static func revisions() -> Vector2i:
	return Vector2i(MapTrailPatch.revision(), MapTerrainPatch.revision())


#True when the foot memo holds the pair for the class and the gate bits under the current patch revisions.
static func memoized(from_img: Vector2, to_img: Vector2, mode_key: String, exempt: bool = false,
		gates: int = -1) -> bool:
	_sync_revisions()
	return _foot_memo.has([mode_key, from_img, to_img, exempt, gate_bits(gates)])


#Walk ground of the map with the terrain and trail patches applied, cached until a patch revision moves.
static func walk_ground() -> WalkGround:
	_sync_revisions()
	if _ground == null:
		_ground = build_ground()
		_search = _ground.search() if _ground != null else null
		_stub_grids = _gather_stub_grids(_ground)
	return _ground


#A new walk ground: patched levels and trails, every other grid from the bake; null without a baked block_level.
static func build_ground() -> WalkGround:
	var level: Image = MapData.block_level()
	if level == null:
		return null
	var grids: Dictionary = {}
	for key: String in WalkGround.KEYS:
		if key == "settle_level" or key == "route_level":
			continue
		var img: Image = MapData.baked_image(StringName(key))
		if img != null and img.get_size() == level.get_size():
			grids[key] = img.get_data()
	grids["block_level"] = MapData.level_bytes()
	grids["trail_mask"] = MapTrailPatch.trail_bytes()
	var ground: WalkGround = WalkGround.new(grids, level.get_width(), level.get_height())
	ground.gate_hook = func(j: int) -> bool: return gate_open(j)
	return ground


#Gate hook of the walk ground: true when block j lies on the corridor of a gate open under the measure in progress.
static func gate_open(j: int) -> bool:
	return MapWallGates.passes(j, _gates)


#Vector3(x, z, radius) in map px of every row that carries the CROSSING bit (the baked crossing points); empty without
#rows.
static func crossing_discs(zones: MapVehicleZones) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	if zones == null:
		return out
	for i: int in zones.count():
		if zones.has_kind(i, MapVehicleZones.Kind.CROSSING):
			var c: Vector2 = zones.center(i)
			out.append(Vector3(c.x, c.y, zones.radius_of(i)))
	return out


#True when the centre of block j (grid width w) lies inside any of discs (map px).
static func in_discs(discs: PackedVector3Array, j: int, w: int) -> bool:
	var b: Vector2 = Vector2(float(j % w), float(floori(float(j) / float(w))))
	var c: Vector2 = MapSpace.img_to_map((b + Vector2(0.5, 0.5)) * float(MapConst.BLOCK_PX))
	for d: Vector3 in discs:
		if c.distance_squared_to(Vector2(d.x, d.y)) <= d.z * d.z:
			return true
	return false


#Indices of the connector rows to keep: a row is dropped when a point of its pts (flat image px x, y) lies in hall
#(an empty rect holds none) or its block (grid width w) is in a changed list.
static func connector_rows_kept(rows: Array, hall: Rect2, changed: Array[PackedInt32Array], w: int) -> PackedInt32Array:
	var hit: Dictionary = {}
	for list: PackedInt32Array in changed:
		for j: int in list:
			hit[j] = true
	var out: PackedInt32Array = PackedInt32Array()
	for i: int in rows.size():
		var row: Variant = rows[i]
		if not (row is Dictionary):
			continue
		var flat: Array = (row as Dictionary).get("pts", []) as Array
		var keep: bool = true
		for k: int in flat.size() >> 1:
			var p: Vector2 = Vector2(float(flat[2 * k]), float(flat[2 * k + 1]))
			var b: Vector2i = MapSpace.img_to_block(p)
			if (hall.has_area() and hall.has_point(p)) or hit.has(b.y * w + b.x):
				keep = false
				break
		if keep:
			out.append(i)
	return out


#Rebuilds the connector set of net when a patch revision or the hall revision moved: the baked rows that pass
#connector_rows_kept are applied, and every memo drops when the applied set changed, since ids are renumbered.
static func _sync_connectors(net: RouteNetwork) -> void:
	var rev: Vector3i = Vector3i(MapTrailPatch.revision(), MapTerrainPatch.revision(), GuildHallState.revision())
	if net == _cut_net and rev == _cut_rev:
		return
	if net != _cut_net:
		_cut_net = net
		_cut_kept = null
		var data: Variant = MapData.read_json(MapData.BAKED_DIR + MapData.SHORTCUTS_FILE)
		var rows: Variant = (data as Dictionary).get("connectors", []) if data is Dictionary else []
		_cut_rows = rows as Array if rows is Array else []
	_cut_rev = rev
	if _cut_rows.is_empty():
		return
	var level: Image = MapData.block_level()
	var w: int = level.get_width() if level != null else MapConst.BLOCKS_X
	var hall: Rect2 = Rect2(Vector2(GuildHallState.origin()), Vector2(MapTerrainPatch.RESERVE_PX)) \
		if GuildHallState.is_placed() else Rect2()
	var changed: Array[PackedInt32Array] = [MapTrailPatch.changed_blocks(), MapTerrainPatch.changed_blocks()]
	var kept: PackedInt32Array = connector_rows_kept(_cut_rows, hall, changed, w)
	var all: bool = kept.size() == _cut_rows.size()
	if (_cut_kept == null and all) or (_cut_kept is PackedInt32Array and _cut_kept == kept):
		return
	_cut_kept = null if all else kept
	var rows_kept: Array = []
	for i: int in kept:
		rows_kept.append(_cut_rows[i])
	net.apply_shortcuts({"connectors": rows_kept})
	reset()


static func _sync_revisions() -> void:
	var net: RouteNetwork = MapData.routes()
	if net != null:
		_sync_connectors(net)
	var rev: Vector2i = revisions()
	if rev != _rev:
		_rev = rev
		_foot_memo.clear()
		_entry_memo.clear()
		_warmed.clear()
		_walk_memo.clear()
		_trip_memo.clear()
		_narrow_miss.clear()
		_wide_miss.clear()
		_ground = null
		_search = null
		_stub_grids = []
		_drop_park()


static func _gather_stub_grids(ground: WalkGround) -> Array[PackedByteArray]:
	var out: Array[PackedByteArray] = []
	if ground == null:
		return out
	var n: int = ground.w * ground.h
	out.append(MapData.level_bytes())
	for key: StringName in [&"river_mask", &"pond_mask", &"wall_occ", &"bridge_occ", &"fort_occ", &"palisade_occ"]:
		var img: Image = MapData.baked_image(key)
		var bytes: PackedByteArray = img.get_data() if img != null else PackedByteArray()
		if bytes.size() != n:
			bytes = PackedByteArray()
			bytes.resize(n)
		out.append(bytes)
	return out


#True when block j is outside the grids, water off a deck, a wall cell the gate hook does not pass, a fort cell or a
#palisade cell: a snap stub may not cross it. Rail bed cells are no barrier.
static func _stub_barrier(j: int) -> bool:
	var level: PackedByteArray = _stub_grids[0]
	if j < 0 or j >= level.size():
		return true
	var deck: bool = _stub_grids[4][j] == WalkGround.DECK
	if not deck and ((level[j] & WalkGround.LEVEL_BITS) < MapConst.LEVEL_SHORE or _stub_grids[1][j] != 0 \
			or _stub_grids[2][j] != 0):
		return true
	if _stub_grids[5][j] != 0 or _stub_grids[6][j] != 0:
		return true
	return _stub_grids[3][j] == WalkGround.WALL_CELL and not gate_open(j)


#The straight stub a to b sampled every 0.5 px: -1 when a sample past the block of a touches a stub barrier or two
#sampled blocks in a row, not both ramped, differ by 2 or more terraces, 1 when every sampled block is on a path and
#every rise is between ramped blocks, else 0.
static func _stub_sample(ground: WalkGround, a: Vector2, b: Vector2) -> int:
	var steps: int = maxi(1, ceili(a.distance_to(b) / 0.5))
	var on: bool = true
	var last: int = -1
	var last_t: int = 0
	var last_ramp: bool = false
	for i: int in steps + 1:
		var c: Vector2i = MapSpace.img_to_block(a.lerp(b, float(i) / float(steps)))
		if c.x < 0 or c.y < 0 or c.x >= ground.w or c.y >= ground.h:
			return -1
		var j: int = c.y * ground.w + c.x
		if j == last:
			continue
		var start: bool = last < 0
		var barrier: bool = not _stub_grids.is_empty() and _stub_barrier(j)
		if barrier and not start:
			return -1
		var t: int = ground.terrace(j)
		var here_ramp: bool = ground.ramped(j)
		var rise: bool = not start and last_t >= 0 and t != last_t and not (last_ramp and here_ramp)
		if rise and absi(t - last_t) >= 2:
			return -1
		last = j
		last_t = -1 if barrier else t
		last_ramp = here_ramp
		on = on and ground.on_path(j) and not rise
	return 1 if on else 0


#A copy of the memoized result, so a caller that edits it leaves the memo intact.
#An exempt result with no up or down part and no end to end walk is also the normal optimum and fills that row.
#With gates open the row of the closed gates competes, since a route with every gate closed holds under any bits.
static func _foot_memoized(net: RouteNetwork, from_img: Vector2, to_img: Vector2, mode_key: String,
		exempt: bool) -> Dictionary:
	_sync_revisions()
	var key: Array = [mode_key, from_img, to_img, exempt, _gates]
	var hit: Variant = _foot_memo.get(key, null)
	if hit is Dictionary:
		return (hit as Dictionary).duplicate(true)
	var res: Dictionary = _foot(net, from_img, to_img, false, exempt)
	if _gates != 0:
		var open: int = _gates
		_gates = 0
		var closed: Dictionary = _foot_memoized(net, from_img, to_img, mode_key, exempt)
		_gates = open
		res = _cheaper(res, closed)
	if _pending:
		return res
	if _foot_memo.size() >= MEMO_CAP:
		_foot_memo.clear()
	_foot_memo[key] = res
	var normal_key: Array = [mode_key, from_img, to_img, false, _gates]
	if exempt and _climb_free(res) and not _foot_memo.has(normal_key):
		_foot_memo[normal_key] = res.duplicate(true)
	return res.duplicate(true)


#True when res is a found route with no up or down part and no walk leg that joins no network node.
static func _climb_free(res: Dictionary) -> bool:
	if not bool(res["ok"]) or String(res["reason"]) != "":
		return false
	var parts: Dictionary = res.get("parts", {}) as Dictionary
	if float(parts.get(FootCost.UP, 0.0)) > 0.0 or float(parts.get(FootCost.DOWN, 0.0)) > 0.0:
		return false
	for leg: Dictionary in res["legs"]:
		if int(leg["from_node"]) < 0 and int(leg["to_node"]) < 0:
			return false
	return true


#The cheaper in minutes of two foot results; an ok result beats one that is not ok, a tie keeps a.
static func _cheaper(a: Dictionary, b: Dictionary) -> Dictionary:
	if bool(a["ok"]) != bool(b["ok"]):
		return a if bool(a["ok"]) else b
	return b if int(b["minutes"]) < int(a["minutes"]) else a


static func _foot(net: RouteNetwork, from_img: Vector2, to_img: Vector2, always_walk: bool, exempt: bool) -> Dictionary:
	var ground: WalkGround = walk_ground()
	if ground == null:
		return _foot_result(false, "no_walk", [], 0)
	ground.exempt = exempt
	var res: Dictionary = _foot_on(ground, net, from_img, to_img, always_walk, exempt)
	ground.exempt = false
	return res


static func _foot_on(ground: WalkGround, net: RouteNetwork, from_img: Vector2, to_img: Vector2, always_walk: bool,
		exempt: bool) -> Dictionary:
	var cost: int = RouteGraph.COST_FOOT_EXEMPT if exempt else RouteGraph.COST_FOOT
	var fb: Vector2i = _snap(ground, from_img)
	var tb: Vector2i = _snap(ground, to_img)
	var snapped: int = int(fb.x >= 0 and fb != MapSpace.img_to_block(from_img)) \
		+ int(tb.x >= 0 and tb != MapSpace.img_to_block(to_img))
	var best: Array[Dictionary] = []
	var best_w: float = INF
	var both: bool = fb.x >= 0 and tb.x >= 0
	var starts: Array[Dictionary] = []
	var ends: Array[Dictionary] = []
	if both:
		var s_list: Variant = _entries_listed(net, from_img, true, exempt, RouteEdge.MODE_FOOT)
		var e_list: Variant = _entries_listed(net, to_img, false, exempt, RouteEdge.MODE_FOOT)
		if s_list is Array and not (e_list is Array):
			starts.assign(s_list)
			ends = _foot_bounded(ground, net, from_img, fb, to_img, tb, false, starts, exempt)
		elif e_list is Array and not (s_list is Array):
			ends.assign(e_list)
			starts = _foot_bounded(ground, net, from_img, fb, to_img, tb, true, ends, exempt)
		else:
			starts = _foot_entries(ground, net, from_img, fb, true, exempt, s_list)
			ends = _foot_entries(ground, net, to_img, tb, false, exempt, e_list)
	var pick: Array[Dictionary] = []
	for s: Dictionary in starts:
		for e: Dictionary in ends:
			var net_w: float = _network_km(net, int(s["node"]), int(e["node"]), FOOT_MASK, cost)
			if net_w < 0.0:
				continue
			var total: float = float(s["cost"]) + net_w + float(e["cost"])
			if total < best_w:
				best_w = total
				pick = [s, e]
	if not pick.is_empty():
		best = _chain(net, pick[0], pick[1], cost)
	var near: bool = Vector2(fb - tb).length() <= DIRECT_BLOCKS
	var ratio: bool = near and best_w >= FootCost.mult(FootCost.ON, exempt) * MapConst.km(from_img.distance_to(to_img))
	if both and (always_walk or ratio):
		var direct: Dictionary = _walk(ground, from_img, fb, to_img, tb, -1, -1)
		if not direct.is_empty() and not direct.has("limited") and float(direct["cost"]) < best_w:
			best_w = float(direct["cost"])
			best = [direct]
	if both and _gates != 0:
		var via: Dictionary = _gate_walks(ground, from_img, fb, to_img, tb, best_w, exempt)
		if not via.is_empty():
			best_w = float(via["cost"])
			best = via["legs"]
	if best_w < INF:
		return _foot_result(true, "", best, snapped)
	var road: Array[Dictionary] = _road_only(net, from_img, to_img)
	return _foot_result(not road.is_empty(), "road_only" if not road.is_empty() else "no_walk", road, snapped)


#Cheapest chain of walks from p (block pb) to q (block qb) through the centres of open gates, each open gate at most
#once and in any order: {cost, legs}, empty when no chain costs less than bound. A chain whose straight length priced
#on path reaches the best cost so far is not searched.
static func _gate_walks(ground: WalkGround, p: Vector2, pb: Vector2i, q: Vector2, qb: Vector2i, bound: float,
		exempt: bool) -> Dictionary:
	var pts: Array[Vector2] = [p]
	var blocks: Array[Vector2i] = [pb]
	for i: int in MapWallGates.count():
		if ((_gates >> i) & 1) == 0:
			continue
		var g: Vector2 = MapWallGates.point_of(i)
		var gb: Vector2i = _snap(ground, g) if g.x >= 0.0 else Vector2i(-1, -1)
		if gb.x >= 0:
			pts.append(g)
			blocks.append(gb)
	var last: int = pts.size()
	pts.append(q)
	blocks.append(qb)
	var on_mult: float = FootCost.mult(FootCost.ON, exempt)
	var walks: Dictionary = {}
	var best: Dictionary = {}
	var best_w: float = bound
	for order: PackedInt32Array in _gate_orders(last - 1):
		var stops: PackedInt32Array = PackedInt32Array([0])
		stops.append_array(order)
		stops.append(last)
		var straight: float = 0.0
		for k: int in range(1, stops.size()):
			straight += MapConst.km(pts[stops[k - 1]].distance_to(pts[stops[k]]))
		if straight * on_mult >= best_w:
			continue
		var legs: Array[Dictionary] = []
		var w: float = 0.0
		for k: int in range(1, stops.size()):
			var a: int = stops[k - 1]
			var b: int = stops[k]
			if blocks[a] == blocks[b]:
				continue
			var pair: Vector2i = Vector2i(a, b)
			if not walks.has(pair):
				walks[pair] = _walk(ground, pts[a], blocks[a], pts[b], blocks[b], -1, -1)
			var leg: Dictionary = walks[pair]
			if leg.is_empty() or leg.has("limited"):
				w = INF
				break
			w += float(leg["cost"])
			legs.append(leg)
			if w >= best_w:
				break
		if w < best_w and not legs.is_empty():
			best_w = w
			best = {"cost": w, "legs": legs}
	return best


#Every ordered sequence of distinct values 1 to n holding at least one value.
static func _gate_orders(n: int) -> Array[PackedInt32Array]:
	var out: Array[PackedInt32Array] = []
	var grow: Array[PackedInt32Array] = [PackedInt32Array()]
	while not grow.is_empty():
		var seq: PackedInt32Array = grow.pop_back()
		for v: int in range(1, n + 1):
			if seq.has(v):
				continue
			var next: PackedInt32Array = seq.duplicate()
			next.append(v)
			out.append(next)
			grow.append(next)
	return out


#The foot entry walks of p: listed when it holds the list read with no search, else searched.
static func _foot_entries(ground: WalkGround, net: RouteNetwork, p: Vector2, pb: Vector2i, outward: bool,
		exempt: bool, listed: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if listed is Array:
		out.assign(listed)
		return out
	return _entries(ground, net, p, pb, outward, exempt)


#The foot entry walks of the side that is not held, the start side when outward, else the end side: each node is
#searched only as far as a chain through it can still reach the best total over held and the walks found so far.
#When the ends lie within DIRECT_BLOCKS and every chain costs at least the straight km on path, the direct walk is
#searched first and seeds the best with the higher of its cost and that straight km.
static func _foot_bounded(ground: WalkGround, net: RouteNetwork, from_img: Vector2, fb: Vector2i, to_img: Vector2,
		tb: Vector2i, outward: bool, held: Array[Dictionary], exempt: bool) -> Array[Dictionary]:
	var cost: int = RouteGraph.COST_FOOT_EXEMPT if exempt else RouteGraph.COST_FOOT
	var p: Vector2 = from_img if outward else to_img
	var floors: Dictionary = {}
	var lowest: float = INF
	for id: int in _nearest_foot_nodes(net, p, RouteEdge.MODE_FOOT):
		var f: float = INF
		for h: Dictionary in held:
			var net_w: float = _network_km(net, id, int(h["node"]), FOOT_MASK, cost) if outward else \
				_network_km(net, int(h["node"]), id, FOOT_MASK, cost)
			if net_w >= 0.0:
				f = minf(f, float(h["cost"]) + net_w)
		if f < INF:
			floors[id] = f
			lowest = minf(lowest, f)
	if floors.is_empty():
		var none: Array[Dictionary] = []
		return none
	var seed: float = INF
	var straight: float = FootCost.mult(FootCost.ON, exempt) * MapConst.km(from_img.distance_to(to_img))
	if Vector2(fb - tb).length() <= DIRECT_BLOCKS and lowest >= straight:
		var direct: Dictionary = _walk(ground, from_img, fb, to_img, tb, -1, -1)
		if not direct.is_empty() and not direct.has("limited"):
			seed = maxf(float(direct["cost"]), straight)
	return _entries(ground, net, p, fb if outward else tb, outward, exempt, RouteEdge.MODE_FOOT, -1, {}, false, floors,
		seed)


#A bound widened so that a total equal to it within float rounding still passes.
static func _widened(bound: float) -> float:
	return bound * (1.0 + 1e-9) + 1e-9


#Walks between the point p (block pb) and each of its nearest foot nodes, out of p when outward, else into p:
#[{node, cost, leg}], leg empty when p sits on the node. With limit 0 or more and floors (node to minutes), a node is
#searched for at most limit less its floor; with tight the limit starts at limit (none for -1) and drops after each
#found walk to the floor of its node plus its minutes. With km_floors (node to search-cost km) the same runs in km
#from seed_km over floor plus cost. A node cut short or missing from the floors in use is left out, and a list missing
#such a node is not memoized.
static func _entries(ground: WalkGround, net: RouteNetwork, p: Vector2, pb: Vector2i, outward: bool,
		exempt: bool, mask: int = RouteEdge.MODE_FOOT, limit: int = -1, floors: Dictionary = {}, tight: bool = false,
		km_floors: Dictionary = {}, seed_km: float = INF) -> Array[Dictionary]:
	var key: Array = [p, outward, exempt, mask, _gates]
	var hit: Variant = _entry_memo.get(key, null)
	if hit is Array:
		return hit
	var out: Array[Dictionary] = []
	var cut: bool = false
	var in_km: bool = not km_floors.is_empty()
	var by_floor: bool = not in_km and not floors.is_empty() and (tight or limit >= 0)
	var top: int = limit
	var best_km: float = seed_km
	for id: int in _nearest_foot_nodes(net, p, mask):
		var n_img: Vector2 = _node_img(net, id)
		if n_img == p:
			out.append({"node": id, "cost": 0.0, "leg": {}})
			if tight and by_floor and floors.has(id):
				top = _lower(top, int(floors[id]))
			if in_km and km_floors.has(id):
				best_km = minf(best_km, float(km_floors[id]))
			continue
		var nb: Vector2i = _snap(ground, n_img)
		if nb.x < 0:
			continue
		var bound: float = INF
		if in_km:
			bound = _widened(best_km) - float(km_floors.get(id, INF))
			if bound < 0.0 or is_nan(bound):
				cut = true
				continue
		elif by_floor:
			if not floors.has(id):
				cut = true
				continue
			if top >= 0:
				var lim: int = top - int(floors[id])
				if lim < 0:
					cut = true
					continue
				bound = _limit_km(lim)
		elif limit >= 0:
			bound = _limit_km(limit)
		var leg: Dictionary = _walk(ground, p, pb, n_img, nb, -1, id, bound) if outward else \
			_walk(ground, n_img, nb, p, pb, id, -1, bound)
		if leg.has("limited"):
			cut = true
		elif not leg.is_empty():
			out.append({"node": id, "cost": float(leg["cost"]), "leg": leg})
			if tight and by_floor:
				top = _lower(top, int(floors[id]) + int(leg["minutes"]))
			if in_km:
				best_km = minf(best_km, float(km_floors[id]) + float(leg["cost"]))
	if cut or _pending:
		return out
	if _entry_memo.size() >= MEMO_CAP:
		_entry_memo.clear()
	_entry_memo[key] = out
	return out


static func _lower(top: int, m: int) -> int:
	return m if top < 0 else mini(top, m)


#Entry walk, the network path split into road legs and connector legs, exit walk.
static func _chain(net: RouteNetwork, s: Dictionary, e: Dictionary, cost: int) -> Array[Dictionary]:
	var legs: Array[Dictionary] = []
	var a: int = int(s["node"])
	var b: int = int(e["node"])
	if not (s["leg"] as Dictionary).is_empty():
		legs.append(s["leg"])
	if a != b:
		legs.append_array(_network_legs(net, net.graph(FOOT_MASK, cost).find(a, b), cost))
	if not (e["leg"] as Dictionary).is_empty():
		legs.append(e["leg"])
	return legs


#Legs of a foot network path: each run of foot edges is one road leg, each connector its own leg with pts, w and parts
#in the walked direction, w spreading the weighted km over the pts by arc length.
static func _network_legs(net: RouteNetwork, path: RoutePath, cost: int) -> Array[Dictionary]:
	var legs: Array[Dictionary] = []
	var run_from: int = -1
	var run_km: float = 0.0
	var at: int = path.node_ids[0] if not path.node_ids.is_empty() else -1
	for i: int in path.edge_ids.size():
		var e: RouteEdge = net.edges[path.edge_ids[i]]
		var nxt: int = path.node_ids[i + 1]
		if (e.mode_mask & RouteEdge.MODE_CUT) == 0:
			if run_from < 0:
				run_from = at
			run_km += e.length_km
			at = nxt
			continue
		if run_from >= 0:
			legs.append(_leg(&"road", FOOT_KEY, run_km, run_from, at, _node_img(net, run_from), _node_img(net, at)))
			run_from = -1
			run_km = 0.0
		legs.append(_cut_leg(net, e, at, nxt, cost))
		at = nxt
	if run_from >= 0:
		legs.append(_leg(&"road", FOOT_KEY, run_km, run_from, at, _node_img(net, run_from), _node_img(net, at)))
	return legs


static func _cut_leg(net: RouteNetwork, e: RouteEdge, from_node: int, to_node: int, cost: int) -> Dictionary:
	var parts: Dictionary = e.foot_parts(from_node).duplicate()
	var weighted: float = FootCost.price(parts, cost == RouteGraph.COST_FOOT_EXEMPT)
	var pts: PackedVector2Array = e.pts.duplicate()
	if from_node == e.b and e.a != e.b:
		pts.reverse()
	var leg: Dictionary = _leg(&"cut", FOOT_KEY, e.length_km, from_node, to_node, _node_img(net, from_node),
		_node_img(net, to_node))
	var w: PackedFloat32Array = PackedFloat32Array()
	w.resize(pts.size())
	var arc: float = 0.0
	for i: int in range(1, pts.size()):
		arc += pts[i - 1].distance_to(pts[i])
	var run: float = 0.0
	for i: int in pts.size():
		if i > 0:
			run += pts[i - 1].distance_to(pts[i])
		w[i] = weighted * run / arc if arc > 0.0 else weighted * float(i) / float(maxi(1, pts.size() - 1))
	leg["minutes"] = minutes_for(weighted, FOOT_KEY)
	leg["pts"] = pts
	leg["w"] = w
	leg["parts"] = parts
	return leg


#The network leg between the foot nodes nearest each end, with no walk to or from it; empty when none joins them.
static func _road_only(net: RouteNetwork, from_img: Vector2, to_img: Vector2) -> Array[Dictionary]:
	var legs: Array[Dictionary] = []
	var a: int = net.nearest_node(MapSpace.img_to_map(from_img), RouteEdge.MODE_FOOT)
	var b: int = net.nearest_node(MapSpace.img_to_map(to_img), RouteEdge.MODE_FOOT)
	var km_value: float = _network_km(net, a, b, RouteEdge.MODE_FOOT) if a >= 0 and b >= 0 and a != b else -1.0
	if km_value > 0.0:
		legs.append(_leg(&"road", FOOT_KEY, km_value, a, b, _node_img(net, a), _node_img(net, b)))
	return legs


#Searched walk leg from p (block pb) to q (block qb) with a wider window on a miss; empty when none exists.
#The stubs between the exact points and the first and last block centres are priced on path when every sampled block
#is on a path, else flat.
#cost is the search cost plus both stubs; w is the same total re-priced step by step along pts.
#With a bound (search-cost km), {limited: true} when the search cost surely passes it. A walk the narrow window misses
#by the bound and the wide window finds is searched again unbounded in the narrow window, so a leg always equals the
#unbounded one.
static func _walk(ground: WalkGround, p: Vector2, pb: Vector2i, q: Vector2, qb: Vector2i, na: int, nb: int,
		bound: float = INF) -> Dictionary:
	var found: Dictionary = _searched_walk(ground, pb, qb, bound)
	if not bool(found["ok"]):
		return {"limited": true} if bool(found["limited"]) else {}
	var cells: PackedVector2Array = found["pts"]
	var parts: Dictionary = (found["parts"] as Dictionary).duplicate()
	var pts: PackedVector2Array = PackedVector2Array([p])
	pts.append_array(cells)
	pts.append(q)
	var w: PackedFloat32Array = PackedFloat32Array()
	w.resize(pts.size())
	w[0] = 0.0
	var prev: int = pb.y * ground.w + pb.x
	var head: float = _stub(ground, parts, p, cells[0])
	var run: float = head
	w[1] = run
	for i: int in range(1, cells.size()):
		var b: Vector2i = MapSpace.img_to_block(cells[i])
		var j: int = b.y * ground.w + b.x
		run += ground.step_cost(prev, j)
		w[i + 1] = run
		prev = j
	var tail: float = _stub(ground, parts, cells[cells.size() - 1], q)
	run += tail
	w[pts.size() - 1] = run
	if run <= 0.0:
		return {}
	var px: float = 0.0
	for i: int in range(1, pts.size()):
		px += pts[i - 1].distance_to(pts[i])
	var leg: Dictionary = _leg(&"off", FOOT_KEY, MapConst.km(px), na, nb, p, q)
	leg["minutes"] = minutes_for(run, FOOT_KEY)
	leg["pts"] = pts
	leg["w"] = w
	leg["parts"] = parts
	leg["cost"] = float(found["w"]) + head + tail
	return leg


#Search result between snapped ends pb and qb for the class of ground under the gate bits in progress, held in the
#walk memo; a held result that answers bound (search-cost km, INF for none) counts no search and records its window
#pad again. A pair with a known narrow miss is searched in the wide window alone and still counts one search; a pair
#with a known wide miss is a miss with no search.
static func _searched_walk(ground: WalkGround, pb: Vector2i, qb: Vector2i, bound: float) -> Dictionary:
	var key: Array = [pb, qb, ground.exempt, _gates]
	var held: Variant = _walk_memo.get(key)
	if held != null and _answers(held, bound):
		if _pads_on:
			_pads[Vector4i(pb.x, pb.y, qb.x, qb.y)] = (held as Array)[1]
		return (held as Array)[0]
	var miss: Array = _miss_key(pb, qb)
	if _wide_miss.has(miss):
		if _pads_on:
			_pads[Vector4i(pb.x, pb.y, qb.x, qb.y)] = GridWalkSearch.WIDE_PAD
		return {"ok": false, "pts": PackedVector2Array(), "w": INF, "parts": {}, "limited": false}
	if _defer:
		return _deferred_walk(ground, key, pb, qb, bound)
	_walk_searches += 1
	var found: Dictionary = {}
	var pad: float = GridWalkSearch.WIDE_PAD
	var closed: int = 0
	if _narrow_miss.has(miss):
		_narrow_skips += 1
		found = _search.find(pb, qb, GridWalkSearch.WIDE_PAD, bound)
		closed += _search.closed
		_note_wide(miss, found)
	else:
		found = _search.find(pb, qb, GridWalkSearch.PAD, bound)
		closed += _search.closed
		pad = GridWalkSearch.PAD if bool(found["ok"]) else GridWalkSearch.WIDE_PAD
		if not bool(found["ok"]):
			var narrow_cut: bool = bool(found["limited"])
			if not narrow_cut:
				_note_miss(miss)
			found = _search.find(pb, qb, GridWalkSearch.WIDE_PAD, bound)
			closed += _search.closed
			_note_wide(miss, found)
			if bool(found["ok"]) and narrow_cut:
				var narrow: Dictionary = _search.find(pb, qb)
				closed += _search.closed
				if bool(narrow["ok"]):
					found = narrow
				else:
					_note_miss(miss)
	_walk_closed += closed
	_closed_peak = maxi(_closed_peak, closed)
	if _pads_on:
		_pads[Vector4i(pb.x, pb.y, qb.x, qb.y)] = pad
	if _walk_memo.size() >= MEMO_CAP:
		_walk_memo.clear()
	_walk_memo[key] = [found, pad, bound]
	return found


#True when the walk memo row answers an ask under bound: a found walk, a miss, or a walk stopped at a bound at or
#above it.
static func _answers(row: Array, bound: float) -> bool:
	var found: Dictionary = row[0]
	return bool(found["ok"]) or not bool(found["limited"]) or float(row[2]) >= bound


#True when the walk memo holds a row for key that answers bound.
static func _memo_answers(key: Array, bound: float) -> bool:
	var held: Variant = _walk_memo.get(key)
	return held != null and _answers(held, bound)


#Records the pair of miss as a wide miss when the wide window search found ended with no walk and no bound stop.
static func _note_wide(miss: Array, found: Dictionary) -> void:
	if bool(found["ok"]) or bool(found["limited"]):
		return
	if _wide_miss.size() >= MEMO_CAP:
		_wide_miss.clear()
	_wide_miss[miss] = true


#Cells closed by walk searches since the session start.
static func walk_closed() -> int:
	return _walk_closed


#Most cells one walk search closed since the last call; the call starts the count again.
static func take_closed_peak() -> int:
	var peak: int = _closed_peak
	_closed_peak = 0
	return peak


static func _miss_key(pb: Vector2i, qb: Vector2i) -> Array:
	if pb.y < qb.y or (pb.y == qb.y and pb.x <= qb.x):
		return [pb, qb, _gates]
	return [qb, pb, _gates]


static func _note_miss(miss: Array) -> void:
	if _narrow_miss.size() >= MEMO_CAP:
		_narrow_miss.clear()
	_narrow_miss[miss] = true


#Starts a pass: walk searches past until budget_usec from now (-1: no clock) or pops pops of the parked search (-1:
#no count) park instead of finishing. A pass never replaces a parked walk.
static func defer_begin(budget_usec: int, pops: int = -1) -> void:
	_defer = true
	_pending = false
	_defer_until = Time.get_ticks_usec() + budget_usec if budget_usec >= 0 else -1
	_defer_pops = pops


#Ends a pass; true when it met a walk it could not finish, so its results must be dropped. A pass writes no trip,
#foot or entry memo once it met such a walk.
static func defer_end() -> bool:
	var dropped: bool = _pending
	_defer = false
	_pending = false
	return dropped


#True while a walk search waits to be continued by defer_advance.
static func parked() -> bool:
	return not _park.is_empty()


#Continues the parked walk under its own class and gate bits as a pass would; true when it finished into the walk
#memo or does not apply (the walk ground changed or a memo row answers its bound), with nothing parked after.
static func defer_advance(budget_usec: int, pops: int = -1) -> bool:
	if _park.is_empty():
		return true
	var ground: WalkGround = walk_ground()
	if _park.is_empty() or ground == null or _park["ground"] != ground \
			or _memo_answers(_park["key"], float(_park["bound"])):
		_park = {}
		return true
	var held_exempt: bool = ground.exempt
	var held_gates: int = _gates
	ground.exempt = bool(_park["exempt"])
	_gates = int(_park["gates"])
	var until: int = Time.get_ticks_usec() + budget_usec if budget_usec >= 0 else -1
	var done: bool = _park_run(until, pops)
	if done:
		_park_store()
	ground.exempt = held_exempt
	_gates = held_gates
	return done


#Marks the daily round as stepping this process frame; the claim ends by itself one frame after its last renewal.
static func round_claim() -> void:
	_round_frame = Engine.get_process_frames()


#True while the daily round claimed the parked search in this process frame or the one before.
static func round_claimed() -> bool:
	return _round_frame >= 0 and Engine.get_process_frames() - _round_frame <= 1


#Search result of the walk key under bound inside a pass: finished from the parked search within the pass limits, else
#{ok false, limited true} with the pass marked pending. A parked search serves only its own key at a bound at or
#above the asked one; any other ask leaves it parked and marks the pass pending. A park begun here takes bound.
static func _deferred_walk(ground: WalkGround, key: Array, pb: Vector2i, qb: Vector2i, bound: float) -> Dictionary:
	if not _park.is_empty() and _memo_answers(_park["key"], float(_park["bound"])):
		_park = {}
	if _pending or (not _park.is_empty() and (_park["key"] != key or float(_park["bound"]) < bound)):
		_pending = true
		return _unfinished()
	if _park.is_empty():
		_walk_searches += 1
		if _park_search == null or _park_search.ground != ground:
			_park_search = ground.search()
		var miss: Array = _miss_key(pb, qb)
		var known: bool = _narrow_miss.has(miss)
		_narrow_skips += 1 if known else 0
		_park = {"key": key, "pb": pb, "qb": qb, "bound": bound, "stage": 1 if known else 0, "closed": 0,
			"narrow_cut": false, "wide": {}, "exempt": ground.exempt, "gates": _gates, "ground": ground, "miss": miss}
		_park_search.begin(pb, qb, GridWalkSearch.WIDE_PAD if known else GridWalkSearch.PAD, float(_park["bound"]))
	if not _park_run(_defer_until, _defer_pops):
		_pending = true
		return _unfinished()
	return _park_store()


static func _unfinished() -> Dictionary:
	return {"ok": false, "pts": PackedVector2Array(), "w": INF, "parts": {}, "limited": true}


#Advances the parked search through the stages of _searched_walk: the narrow window, the wide one after a miss, and
#the narrow one unbounded after a bounded narrow miss the wide window found; a pair with a known narrow miss begins at
#the wide one. True once the walk is decided; with a pop limit a call also ends where a stage begins.
static func _park_run(until_usec: int, pops: int) -> bool:
	var s: GridWalkSearch = _park_search
	while true:
		if s.advance(until_usec, pops) == GridWalkSearch.RUNNING:
			return false
		var found: Dictionary = s.result()
		var stage: int = int(_park["stage"])
		_park["closed"] = int(_park["closed"]) + s.closed
		if stage == 1:
			_note_wide(_park["miss"], found)
		var pb: Vector2i = _park["pb"]
		var qb: Vector2i = _park["qb"]
		if stage == 0 and not bool(found["ok"]):
			_park["narrow_cut"] = bool(found["limited"])
			if not bool(found["limited"]):
				_note_miss(_park["miss"])
			_park["stage"] = 1
			s.begin(pb, qb, GridWalkSearch.WIDE_PAD, float(_park["bound"]))
		elif stage == 1 and bool(found["ok"]) and bool(_park["narrow_cut"]):
			_park["wide"] = found
			_park["stage"] = 2
			s.begin(pb, qb)
		else:
			if stage == 2 and not bool(found["ok"]):
				_note_miss(_park["miss"])
			_park["found"] = found if stage != 2 or bool(found["ok"]) else _park["wide"]
			return true
		if pops >= 0:
			return false
	return false


#Stores the decided parked walk in the walk memo under its own bound as _searched_walk would, empties the park and
#returns the result.
static func _park_store() -> Dictionary:
	var found: Dictionary = _park["found"]
	var pad: float = GridWalkSearch.PAD if int(_park["stage"]) == 0 else GridWalkSearch.WIDE_PAD
	var pb: Vector2i = _park["pb"]
	var qb: Vector2i = _park["qb"]
	if _pads_on:
		_pads[Vector4i(pb.x, pb.y, qb.x, qb.y)] = pad
	if _walk_memo.size() >= MEMO_CAP:
		_walk_memo.clear()
	_walk_memo[_park["key"]] = [found, pad, float(_park["bound"])]
	_walk_closed += int(_park["closed"])
	_closed_peak = maxi(_closed_peak, int(_park["closed"]))
	_park = {}
	return found


#Drops the parked walk and its search; a pass in progress keeps its pending state, so a result it gave for the walk
#stays dropped.
static func _drop_park() -> void:
	_park = {}
	_park_search = null


#Weighted foot km above which a walk takes more than limit minutes, with one minute to spare; INF for a limit below 0.
static func _limit_km(limit: int) -> float:
	if limit < 0:
		return INF
	var rate: float = float(GuiTypes.travel_mode(FOOT_KEY).get("km_per_day", 0))
	if rate <= 0.0:
		return INF
	return float(limit + 1) * rate / 1440.0


#Prices the straight stub a to b at FootCost.ON when every sampled block is on a path, else at FootCost.FLAT.
static func _stub(ground: WalkGround, parts: Dictionary, a: Vector2, b: Vector2) -> float:
	var km_value: float = MapConst.km(a.distance_to(b))
	var kind: String = FootCost.ON if _stub_sample(ground, a, b) == 1 else FootCost.FLAT
	parts[kind] = float(parts.get(kind, 0.0)) + km_value
	return km_value * FootCost.mult(kind, false)


#Block of p, or the nearest walkable block within SNAP_BLOCKS whose stub from p crosses no water, wall cell the gate
#hook does not pass, fort cell, palisade cell or rise of 2 or more terraces off a path past the block of p;
#Vector2i(-1, -1) when none.
static func _snap(ground: WalkGround, p: Vector2) -> Vector2i:
	var b: Vector2i = MapSpace.img_to_block(p)
	if b.x >= 0 and b.y >= 0 and b.x < ground.w and b.y < ground.h and ground.walkable(b.y * ground.w + b.x):
		return b
	var span: int = 2 * SNAP_BLOCKS + 1
	var order: PackedInt32Array = PackedInt32Array()
	for dy: int in range(-SNAP_BLOCKS, SNAP_BLOCKS + 1):
		for dx: int in range(-SNAP_BLOCKS, SNAP_BLOCKS + 1):
			var d: int = dx * dx + dy * dy
			var c: Vector2i = b + Vector2i(dx, dy)
			if d > SNAP_BLOCKS * SNAP_BLOCKS or c.x < 0 or c.y < 0 or c.x >= ground.w or c.y >= ground.h:
				continue
			if ground.walkable(c.y * ground.w + c.x):
				order.append((d * span + dy + SNAP_BLOCKS) * span + dx + SNAP_BLOCKS)
	order.sort()
	for code: int in order:
		var c: Vector2i = b + Vector2i(code % span - SNAP_BLOCKS, floori(float(code) / float(span)) % span - SNAP_BLOCKS)
		if _stub_sample(ground, p, (Vector2(c) + Vector2(0.5, 0.5)) * float(MapConst.BLOCK_PX)) >= 0:
			return c
	return Vector2i(-1, -1)


#Ids of the ENTRY_NODES nodes with an edge of mask nearest the image point p, nearest first.
static func nearest_foot_nodes(net: RouteNetwork, p: Vector2, mask: int = RouteEdge.MODE_FOOT) -> PackedInt32Array:
	return _nearest_foot_nodes(net, p, mask)


static func _nearest_foot_nodes(net: RouteNetwork, p: Vector2, mask: int = RouteEdge.MODE_FOOT) -> PackedInt32Array:
	var held: Array = _mask_nodes.get(mask, [])
	if held.is_empty() or held[0] != net or int(held[1]) != net.nodes.size():
		var ids: PackedInt32Array = PackedInt32Array()
		var at: PackedVector2Array = PackedVector2Array()
		for i: int in net.nodes.size():
			if net.node(i) != null and not net.edges_of(i, mask).is_empty():
				ids.append(i)
				at.append(_node_img(net, i))
		held = [net, net.nodes.size(), ids, at]
		_mask_nodes[mask] = held
	var all_ids: PackedInt32Array = held[2]
	var all_at: PackedVector2Array = held[3]
	var near: PackedInt32Array = PackedInt32Array()
	var dist: PackedFloat64Array = PackedFloat64Array()
	for k: int in all_ids.size():
		var d: float = p.distance_squared_to(all_at[k])
		if near.size() >= ENTRY_NODES and d >= dist[near.size() - 1]:
			continue
		var at_i: int = near.size()
		while at_i > 0 and dist[at_i - 1] > d:
			at_i -= 1
		near.insert(at_i, all_ids[k])
		dist.insert(at_i, d)
		if near.size() > ENTRY_NODES:
			near.resize(ENTRY_NODES)
			dist.resize(ENTRY_NODES)
	return near


#A foot result: _result plus the summed parts (network legs count as on path) and the count of ends snapped.
static func _foot_result(ok: bool, reason: String, legs: Array[Dictionary], snapped: int) -> Dictionary:
	var res: Dictionary = _result(ok, reason, legs)
	var parts: Dictionary = {}
	for leg: Dictionary in legs:
		var lp: Dictionary = leg.get("parts", {FootCost.ON: float(leg["km"])}) as Dictionary
		for kind: Variant in lp:
			parts[kind] = float(parts.get(kind, 0.0)) + float(lp[kind])
	res["parts"] = parts
	res["snapped"] = snapped
	return res


#Nation id of the station a train to to_img arrives at; -1 when no network or no station.
static func train_nation(to_img: Vector2) -> int:
	var net: RouteNetwork = MapData.routes()
	if net == null:
		return -1
	var sb: int = net.nearest_node(MapSpace.img_to_map(to_img), RouteEdge.MODE_TRAIN, RouteNode.Kind.STATION)
	return MapData.nation_at_img(_node_img(net, sb)) if sb >= 0 else -1


static func _train(net: RouteNetwork, from_img: Vector2, to_img: Vector2, mode_key: String) -> Dictionary:
	var hall: int = GuildRailLink.hall_station(net)
	var sa: int = net.nearest_node(MapSpace.img_to_map(from_img), RouteEdge.MODE_TRAIN, RouteNode.Kind.STATION)
	var sb: int = net.nearest_node(MapSpace.img_to_map(to_img), RouteEdge.MODE_TRAIN, RouteNode.Kind.STATION)
	if hall >= 0:
		sa = hall if GuildRailLink.serves(from_img) else sa
		sb = hall if GuildRailLink.serves(to_img) else sb
	if sa < 0 or sb < 0:
		return _result(false, "no_station", [])
	if sa == sb:
		return _result(false, "no_rail", [])
	var rail_km: float = _network_km(net, sa, sb, RouteEdge.MODE_TRAIN)
	if rail_km < 0.0:
		return _result(false, "no_rail", [])
	var sa_img: Vector2 = _node_img(net, sa)
	var sb_img: Vector2 = _node_img(net, sb)
	var legs: Array[Dictionary] = _connector(net, from_img, sa_img)
	legs.append(_leg(&"rail", mode_key, rail_km, sa, sb, sa_img, sb_img))
	legs.append_array(_connector(net, sb_img, to_img))
	return _result(true, "", legs)


static func _connector(net: RouteNetwork, a_img: Vector2, b_img: Vector2) -> Array[Dictionary]:
	var legs: Array[Dictionary] = []
	var off: Dictionary = _off_leg(&"off", CONNECTOR_KEY, a_img, b_img, -1, -1)
	if float(off["km"]) <= 0.0:
		return legs
	var road: Array[Dictionary] = _road_legs(net, a_img, b_img, RouteEdge.MODE_CARAVAN, CONNECTOR_KEY)["legs"]
	if road.is_empty() or _sum_km(road) <= float(off["km"]):
		return road
	legs.append(off)
	return legs


#Off leg to the nearest node of mask, the network path, off leg out; one straight off leg when no path joins them.
static func _road_legs(net: RouteNetwork, from_img: Vector2, to_img: Vector2, mask: int, rate_key: String) -> Dictionary:
	var a: int = net.nearest_node(MapSpace.img_to_map(from_img), mask)
	var b: int = net.nearest_node(MapSpace.img_to_map(to_img), mask)
	var path_km: float = _network_km(net, a, b, mask) if a >= 0 and b >= 0 else -1.0
	var legs: Array[Dictionary] = []
	if path_km < 0.0:
		legs.append(_off_leg(&"off", rate_key, from_img, to_img, -1, -1))
		return {"legs": legs, "straight": true}
	var a_img: Vector2 = _node_img(net, a)
	var b_img: Vector2 = _node_img(net, b)
	_append_off(legs, rate_key, from_img, a_img, -1, a)
	if a != b:
		legs.append(_leg(&"road", rate_key, path_km, a, b, a_img, b_img))
	_append_off(legs, rate_key, b_img, to_img, b, -1)
	return {"legs": legs, "straight": false}


#Network weight between two nodes for mask under a RouteGraph cost (km for COST_KM), cached; -1.0 when no path
#joins them. A source node that misses the pair cache a second time gets one search to every node, read for its later
#targets.
static func _network_km(net: RouteNetwork, a: int, b: int, mask: int, cost: int = RouteGraph.COST_KM) -> float:
	if a == b:
		return 0.0
	var src: Vector3i = Vector3i(a, mask, cost)
	if _trees.has(src):
		var dist: PackedFloat64Array = _trees[src]
		return -1.0 if b < 0 or b >= dist.size() or dist[b] == INF else dist[b]
	var key: String = "%d:%d:%d:%d" % [a, b, mask, cost]
	if _cache.has(key):
		return float(_cache[key])
	if _missed.has(src):
		if _trees.size() >= TREE_CAP:
			_trees.clear()
		_trees[src] = net.graph(mask, cost).distances(a)
		return _network_km(net, a, b, mask, cost)
	_missed[src] = true
	var path: RoutePath = net.route(a, b, mask) if cost == RouteGraph.COST_KM else \
		(net.graph(mask, cost).find(a, b) if net.node(a) != null and net.node(b) != null else null)
	var empty: bool = path == null or path.is_empty()
	_cache[key] = -1.0 if empty else (path.length_km if cost == RouteGraph.COST_KM else net.graph(mask, cost).cost_of(path))
	return float(_cache[key])


static func _append_off(legs: Array[Dictionary], rate_key: String, p: Vector2, q: Vector2, na: int, nb: int) -> void:
	var leg: Dictionary = _off_leg(&"off", rate_key, p, q, na, nb)
	if float(leg["km"]) > 0.0:
		legs.append(leg)


static func _off_leg(mode: StringName, rate_key: String, p: Vector2, q: Vector2, na: int, nb: int) -> Dictionary:
	return _leg(mode, rate_key, MapConst.km(p.distance_to(q)) * OFF_NET_MULT, na, nb, p, q)


static func _leg(mode: StringName, rate_key: String, km_value: float, na: int, nb: int, p: Vector2,
		q: Vector2) -> Dictionary:
	return {"mode": mode, "rate_key": rate_key, "km": km_value, "minutes": minutes_for(km_value, rate_key),
		"from_node": na, "to_node": nb, "from_img": p, "to_img": q}


static func _node_img(net: RouteNetwork, id: int) -> Vector2:
	var n: RouteNode = net.node(id)
	return MapSpace.map_to_img(Vector2(n.pos.x, n.pos.z)) if n != null else Vector2.ZERO


static func _sum_km(legs: Array[Dictionary]) -> float:
	var total: float = 0.0
	for leg: Dictionary in legs:
		total += float(leg["km"])
	return total


static func _result(ok: bool, reason: String, legs: Array[Dictionary]) -> Dictionary:
	var minutes: int = 0
	for leg: Dictionary in legs:
		minutes += int(leg["minutes"])
	return {"ok": ok, "reason": reason, "km": _sum_km(legs), "minutes": minutes, "legs": legs}

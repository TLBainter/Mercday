@tool
class_name VehicleWalks extends RefCounted

#Coach walks: road owners, caravan rural postman closed walks, two road halves, pair requirements, spur tips and
#the walk checks (turn only at sites, a bridge at most twice); seeded jitter only breaks pairing ties.

const SEED := 9091
const JITTER := 1e-6

#Closed walk from start over every edge in edges; node ids out.
static func postman(net: RouteNetwork, edges: PackedInt32Array, start: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array([start])
	for eid: int in postman_edges(net, edges, start):
		out.append(net.edge(eid).other(out[out.size() - 1]))
	return out

#Edge ids of the postman walk in riding order: req deduped, non-site dead ends run on to the nearest site,
#parts joined, odd nodes paired by shortest paths, rides past two cut by two, then U-turns off a site spliced out.
static func postman_edges(net: RouteNetwork, edges: PackedInt32Array, start: int, temples: Dictionary = {}) -> PackedInt32Array:
	var multi: PackedInt32Array = unique(edges)
	_settle_ends(net, multi)
	for eid: int in shrine_chains(net, multi, temples):
		while multi.has(eid): multi.remove_at(multi.find(eid))
	var touched: Dictionary = {start: true}
	for eid: int in multi:
		for n: int in [net.edge(eid).a, net.edge(eid).b]: touched[n] = true
	_join_parts(net, multi, touched.keys(), start)
	var deg: Dictionary = _degrees(net, multi)
	var odd: PackedInt32Array = PackedInt32Array()
	for n: int in deg.keys():
		if int(deg[n]) % 2 == 1: odd.append(n)
	odd.sort()
	_pair_odd(net, multi, odd)
	return _unturn(net, _euler(net, _trim(multi), start), start)

#Two halves around the two settlements farthest apart by road km; edges out of their road reach form half 2.
static func split_halves(net: RouteNetwork, edges: PackedInt32Array) -> Array[PackedInt32Array]:
	var sites: PackedInt32Array = PackedInt32Array()
	for eid: int in edges:
		for n: int in [net.edge(eid).a, net.edge(eid).b]:
			if net.node(n).kind == RouteNode.Kind.SETTLEMENT and not sites.has(n): sites.append(n)
	var both: Array[PackedInt32Array] = [edges.duplicate(), edges.duplicate()]
	if sites.size() < 2:
		return both
	var best_d: float = -1.0
	var best_s: int = sites[0]
	var best_t: int = sites[1]
	var dist: Dictionary = {}
	for s: int in sites:
		var d: PackedFloat64Array = dijkstra(net, PackedInt32Array([s]))[0]
		dist[s] = d
		for t: int in sites:
			if t > s and d[t] < INF and d[t] > best_d:
				best_d = d[t]
				best_s = s
				best_t = t
	var da: PackedFloat64Array = dist[best_s]
	var db: PackedFloat64Array = dist[best_t]
	var h: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
	for eid: int in edges:
		var e: RouteEdge = net.edge(eid)
		var a: float = minf(da[e.a], da[e.b])
		var k: int = 2 if a == INF else (0 if a <= minf(db[e.a], db[e.b]) else 1)
		h[k] = h[k] + PackedInt32Array([eid])
	if not h[2].is_empty():
		both.assign([h[0] + h[1], h[2]])
	elif not (h[0].is_empty() or h[1].is_empty()): both.assign([h[0], h[1]])
	return both

#Road owner per node: capital nations own their non-bridge nodes, other nodes take the nearest owned node by
#road, and both ends of a bridge take the owner of the end nearer its owner, so no group ends mid-bridge.
static func owners(net: RouteNetwork, caps: Dictionary) -> PackedInt32Array:
	var own: PackedInt32Array = PackedInt32Array()
	var src: PackedInt32Array = PackedInt32Array()
	for n: RouteNode in net.nodes:
		own.append(n.nation if caps.has(n.nation) and n.kind != RouteNode.Kind.BRIDGE else 0)
		if own[n.id] > 0: src.append(n.id)
	var res: Array = dijkstra(net, src)
	var prev: PackedInt32Array = res[1]
	for i: int in own.size():
		var k: int = i
		var guard: int = 0
		while own[k] == 0 and prev[k] >= 0 and guard < own.size():
			k = net.edge(prev[k]).other(k)
			guard += 1
		own[i] = own[k]
	for e: RouteEdge in net.edges:
		if e.bridge_id >= 0 and e.allows(RouteEdge.MODE_CARAVAN):
			var near: int = own[e.a] if res[0][e.a] <= res[0][e.b] else own[e.b]
			own[e.a] = near
			own[e.b] = near
	return own

#Caravan edges of dead-end spurs, peeled from degree 1 nodes that are no settlement or station; coaches ride them.
static func spurs(net: RouteNetwork) -> Dictionary:
	var cut: Dictionary = {}
	var grew: bool = true
	while grew:
		grew = false
		for n: int in net.nodes.size():
			var live: Array = Array(net.graph(RouteEdge.MODE_CARAVAN).edges_at(n)).filter(func(eid: int) -> bool: return not cut.has(eid))
			if live.size() == 1 and not _town(net, n):
				cut[live[0]] = true
				grew = true
	return cut

#Edge ids (id -> true) of the dead-end chains at temples with one caravan edge, cut back over the edges in ids
#(empty: every caravan edge) until a fork, a node with no further edge, or a town; coaches never ride them.
static func shrine_chains(net: RouteNetwork, ids: PackedInt32Array, temples: Dictionary) -> Dictionary:
	var cut: Dictionary = {}
	var keep: Callable = func(e: int) -> bool: return not cut.has(e) and (ids.is_empty() or ids.has(e))
	var g: RouteGraph = net.graph(RouteEdge.MODE_CARAVAN)
	for t: int in temples:
		var n: int = t if t >= 0 and t < net.nodes.size() and g.edges_at(t).size() == 1 else -1
		while n >= 0:
			var live: Array = Array(g.edges_at(n)).filter(keep)
			if live.size() == 1: cut[live[0]] = true
			n = net.edge(live[0]).other(n) if live.size() == 1 and not _town(net, net.edge(live[0]).other(n)) else -1
	return cut

#Pair coach edges: the group plus the capital path; an acyclic set (edges < nodes) adds a second capital
#path sharing no edge with the first, so the coach loops; with none it stays an out-and-back between capitals.
static func pair_req(net: RouteNetwork, group: PackedInt32Array, ca: int, cb: int) -> PackedInt32Array:
	var path: PackedInt32Array = path_to(net, dijkstra(net, PackedInt32Array([ca]))[1], cb)
	var req: PackedInt32Array = unique(group + path)
	var nodes: Dictionary = {}
	for eid: int in req: nodes.merge({net.edge(eid).a: true, net.edge(eid).b: true})
	if req.size() >= nodes.size():
		return req
	var ban: Dictionary = {}
	for eid: int in path: ban[eid] = true
	return unique(req + path_to(net, dijkstra(net, PackedInt32Array([ca]), ban)[1], cb))

#Caravan km from every source, edges in ban skipped; returns [dist PackedFloat64Array, prev edge PackedInt32Array].
static func dijkstra(net: RouteNetwork, sources: PackedInt32Array, ban: Dictionary = {}) -> Array:
	var g: RouteGraph = net.graph(RouteEdge.MODE_CARAVAN)
	var dist: PackedFloat64Array = PackedFloat64Array()
	dist.resize(net.nodes.size())
	dist.fill(INF)
	var prev: PackedInt32Array = PackedInt32Array()
	prev.resize(net.nodes.size())
	prev.fill(-1)
	var heap: RouteHeap = RouteHeap.new()
	for s: int in sources:
		dist[s] = 0.0
		heap.push(0.0, s)
	while heap.count > 0:
		var top: float = heap.keys[0]
		var n: int = heap.pop()
		if top > dist[n]: continue
		for eid: int in g.edges_at(n):
			if ban.has(eid): continue
			var e: RouteEdge = net.edge(eid)
			var o: int = e.other(n)
			if dist[n] + e.length_km < dist[o]:
				dist[o] = dist[n] + e.length_km
				prev[o] = eid
				heap.push(dist[o], o)
	return [dist, prev]

static func path_to(net: RouteNetwork, prev: PackedInt32Array, dst: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	var n: int = dst
	while n >= 0 and prev[n] >= 0 and out.size() <= net.edges.size():
		out.append(prev[n])
		n = net.edge(prev[n]).other(n)
	out.reverse()
	return out

static func unique(ids: PackedInt32Array) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for eid: int in ids:
		if not out.has(eid): out.append(eid)
	return out

#Turn sites: settlements, stations and caravan dead ends (one caravan edge, not a loop).
static func site(net: RouteNetwork, n: int) -> bool:
	var at: PackedInt32Array = net.graph(RouteEdge.MODE_CARAVAN).edges_at(n)
	return _town(net, n) or (at.size() == 1 and net.edge(at[0]).other(n) != n)

#Spur tips: map px end points of the caravan dead ends that are no settlement or station, as the paths ride them.
static func tips(net: RouteNetwork) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for n: int in net.nodes.size():
		if site(net, n) and not _town(net, n):
			var at: PackedInt32Array = net.graph(RouteEdge.MODE_CARAVAN).edges_at(n)
			var line: PackedVector2Array = VehicleJoins.polyline_edges(net, at, net.edge(at[0]).other(n))
			out.append_array(line.slice(line.size() - 1))
	return out

static func _town(net: RouteNetwork, n: int) -> bool:
	return net.node(n).kind == RouteNode.Kind.SETTLEMENT or net.node(n).kind == RouteNode.Kind.STATION

#Off-site U-turns (an edge ridden straight back at a node that is no site, the cycle wrap included) and the most
#rides of one bridge edge in a closed walk; the bake fails above 0 and 2.
static func faults(net: RouteNetwork, ids: PackedInt32Array, start: int) -> Vector2i:
	var rides: Dictionary = {}
	var bad: int = 0
	var cur: int = start
	for i: int in ids.size():
		var e: RouteEdge = net.edge(ids[i])
		cur = e.other(cur)
		if e.bridge_id >= 0: rides[ids[i]] = int(rides.get(ids[i], 0)) + 1
		bad += int(ids[(i + 1) % ids.size()] == ids[i] and e.a != e.b and not site(net, cur))
	return Vector2i(bad, int(rides.values().max()) if not rides.is_empty() else 0)

static func _degrees(net: RouteNetwork, multi: PackedInt32Array) -> Dictionary:
	var deg: Dictionary = {}
	for eid: int in multi:
		for n: int in [net.edge(eid).a, net.edge(eid).b]: deg[n] = int(deg.get(n, 0)) + 1
	return deg

#Prim-style joining: the part holding start reaches the nearest other touched node until all are joined.
static func _join_parts(net: RouteNetwork, multi: PackedInt32Array, nodes: Array, start: int) -> void:
	var joined: Dictionary = {start: true}
	var grow: Callable = func(edge_ids: PackedInt32Array) -> void:
		var stack: Array = joined.keys()
		while not stack.is_empty():
			var n: int = stack.pop_back()
			for eid: int in edge_ids:
				var o: int = net.edge(eid).other(n)
				if o >= 0 and not joined.has(o):
					joined[o] = true
					stack.append(o)
	grow.call(multi)
	while nodes.any(func(n: int) -> bool: return not joined.has(n)):
		var res: Array = dijkstra(net, PackedInt32Array(joined.keys()))
		var best: int = -1
		for n: int in nodes:
			if not joined.has(n) and res[0][n] < INF and (best < 0 or res[0][n] < res[0][best]): best = n
		if best < 0: return
		multi.append_array(path_to(net, res[1], best))
		grow.call(multi)

#Greedy shortest pairing of odd nodes; each pair adds its shortest path as duplicated edges.
static func _pair_odd(net: RouteNetwork, multi: PackedInt32Array, odd: PackedInt32Array) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED
	var cand: Array = []
	var prevs: Dictionary = {}
	for i: int in odd.size():
		var res: Array = dijkstra(net, PackedInt32Array([odd[i]]))
		prevs[odd[i]] = res[1]
		for j: int in range(i + 1, odd.size()):
			if res[0][odd[j]] < INF:
				cand.append([res[0][odd[j]] + rng.randf() * JITTER, odd[i], odd[j]])
	cand.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var done: Dictionary = {}
	for c: Array in cand:
		if done.has(c[1]) or done.has(c[2]): continue
		done.merge({c[1]: true, c[2]: true})
		multi.append_array(path_to(net, prevs[c[1]], c[2]))

#Runs each non-site dead end of the required edges on to its nearest site, never back over its own edge.
static func _settle_ends(net: RouteNetwork, multi: PackedInt32Array) -> void:
	var deg: Dictionary = _degrees(net, multi)
	var sites: PackedInt32Array = PackedInt32Array(range(net.nodes.size()).filter(func(n: int) -> bool: return site(net, n)))
	for eid: int in multi.duplicate():
		for n: int in [net.edge(eid).a, net.edge(eid).b]:
			if int(deg[n]) == 1 and not site(net, n): multi.append_array(path_to(net, dijkstra(net, sites, {eid: true})[1], n))

#Keeps at most two copies of each edge, with the count's parity, so the walk still closes over every edge.
static func _trim(multi: PackedInt32Array) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for eid: int in unique(multi):
		var c: int = multi.count(eid)
		for _k: int in (c if c <= 2 else 2 - c % 2): out.append(eid)
	return out

#Hierholzer walk over the edge multiset from start; the stack holds (node, slot edge ridden in) pairs, so the
#edge ids out (riding order) are the multiset slots themselves, parallel edges included.
static func _euler(net: RouteNetwork, multi: PackedInt32Array, start: int) -> PackedInt32Array:
	var inc: Dictionary = {}
	for slot: int in multi.size():
		var e: RouteEdge = net.edge(multi[slot])
		for n: int in ([e.a] if e.a == e.b else [e.a, e.b]):
			var row: PackedInt32Array = inc.get(n, PackedInt32Array())
			row.append(slot)
			inc[n] = row
	var used: PackedByteArray = PackedByteArray()
	used.resize(multi.size())
	var ptr: Dictionary = {}
	var stack: PackedInt32Array = PackedInt32Array([start, -1])
	var out: PackedInt32Array = PackedInt32Array()
	while not stack.is_empty():
		var n: int = stack[stack.size() - 2]
		var row: PackedInt32Array = inc.get(n, PackedInt32Array())
		var k: int = int(ptr.get(n, 0))
		while k < row.size() and used[row[k]] == 1: k += 1
		ptr[n] = k
		if k == row.size():
			if stack[stack.size() - 1] >= 0: out.append(stack[stack.size() - 1])
			stack.resize(stack.size() - 2)
		else:
			used[row[k]] = 1
			stack.append_array(PackedInt32Array([net.edge(multi[row[k]]).other(n), multi[row[k]]]))
	out.reverse()
	return out

#Splices out U-turns off a site, the cycle wrap included: the closed sub-walk between the U-turn node and another
#visit of it is ridden in reverse, so the edge in is not the edge out; a remaining dead end is left to the gate.
static func _unturn(net: RouteNetwork, ids: PackedInt32Array, start: int) -> PackedInt32Array:
	for _pass: int in ids.size():
		var w: PackedInt32Array = PackedInt32Array([start])
		for eid: int in ids: w.append(net.edge(eid).other(w[w.size() - 1]))
		var cut: Vector2i = Vector2i(-1, -1)
		for i: int in ids.size():
			var e: RouteEdge = net.edge(ids[i])
			if cut.x < 0 and ids[(i + ids.size() - 1) % ids.size()] == ids[i] and e.a != e.b and not site(net, w[i]):
				var j: int = w.find(w[i], i + 1)
				if j < 0: j = w.find(w[i])
				if j != i and (i > 0 or j < ids.size()): cut = Vector2i(mini(i, j), maxi(i, j))
		if cut.x < 0: return ids
		var mid: PackedInt32Array = ids.slice(cut.x, cut.y)
		mid.reverse()
		ids = ids.slice(0, cut.x) + mid + ids.slice(cut.y)
	return ids

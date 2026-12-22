class_name ApproachSight

#The approach sight run: the longest straight open line, in paces, between two cells on a shortest route from the
#party to a monster. Caverns cut a lane when the route falls short of SIGHT_RUN; every other map only measures it.

const SIGHT_RUN := 20
#Most sight lanes a cavern cuts over one party route.
const SIGHT_PASSES := 3
const NO_PAIR := Vector2i(-1, -1)


#Chebyshev distance in paces.
static func paces(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


#Steps from the nearest seed over open, 8-way; a diagonal step needs both orthogonal cells open, as a Size 1 walker
#does.
static func _dist_field(open: Dictionary, seeds: Array[Vector2i]) -> Dictionary:
	var dist: Dictionary = {}
	var queue: Array[Vector2i] = []
	for s: Vector2i in seeds:
		if open.has(s) and not dist.has(s):
			dist[s] = 0
			queue.append(s)
	var qi: int = 0
	while qi < queue.size():
		var curr: Vector2i = queue[qi]
		qi += 1
		for d: Vector2i in PathCost.DIRS8:
			var nb: Vector2i = curr + d
			if open.has(nb) and not dist.has(nb) and _no_corner_cut(open, curr, d):
				dist[nb] = int(dist[curr]) + 1
				queue.append(nb)
	return dist


#Cells from the from-cell nearest `to` down the distance field to `to`; [] when none reaches it. The walk keeps its
#last direction while that still leads down, so a straight lane stays straight on the route.
static func route_path(open: Dictionary, from_cells: Array[Vector2i], to: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	var to_cells: Array[Vector2i] = [to]
	var dist: Dictionary = _dist_field(open, to_cells)
	var at := NO_PAIR
	var best: int = 1 << 30
	for cell: Vector2i in from_cells:
		if dist.has(cell) and int(dist[cell]) < best:
			best = int(dist[cell])
			at = cell
	if at == NO_PAIR:
		return path
	path.append(at)
	var last := Vector2i.ZERO
	while at != to:
		var want: int = int(dist[at]) - 1
		var next := NO_PAIR
		if last != Vector2i.ZERO and int(dist.get(at + last, -1)) == want and _no_corner_cut(open, at, last):
			next = at + last
		else:
			for d: Vector2i in PathCost.DIRS8:
				if int(dist.get(at + d, -1)) == want and _no_corner_cut(open, at, d):
					next = at + d
					break
		last = next - at
		at = next
		path.append(at)
	return path


#Every cell on some shortest route from the from-cells to `to`, nearest the from-cells first; [] when none reaches it.
static func route_cells(open: Dictionary, from_cells: Array[Vector2i], to: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var to_cells: Array[Vector2i] = [to]
	var dist_to: Dictionary = _dist_field(open, to_cells)
	var dist_from: Dictionary = _dist_field(open, from_cells)
	if not dist_from.has(to):
		return out
	var total: int = int(dist_from[to])
	for cell: Vector2i in dist_from.keys():
		if dist_to.has(cell) and int(dist_from[cell]) + int(dist_to[cell]) == total:
			out.append(cell)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if int(dist_from[a]) != int(dist_from[b]):
			return int(dist_from[a]) < int(dist_from[b])
		return a < b)
	return out


static func _no_corner_cut(open: Dictionary, from: Vector2i, d: Vector2i) -> bool:
	return d.x == 0 or d.y == 0 or (open.has(from + Vector2i(d.x, 0)) and open.has(from + Vector2i(0, d.y)))


#Every supercover cell of the line p->q, both orthogonals of each diagonal step included, plus p itself.
static func line_cells(p: Vector2i, q: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = [p]
	for s: Dictionary in LineOfSight.line_steps(p, q):
		out.append(s["c"] as Vector2i)
		for o: Vector2i in (s["o"] as Array):
			out.append(o)
	return out


static func line_open(open: Dictionary, p: Vector2i, q: Vector2i) -> bool:
	for cell: Vector2i in line_cells(p, q):
		if not open.has(cell):
			return false
	return true


static func closed_on_line(open: Dictionary, p: Vector2i, q: Vector2i) -> int:
	var seen: Dictionary = {}
	for cell: Vector2i in line_cells(p, q):
		if not open.has(cell):
			seen[cell] = true
	return seen.size()


#Path indices (i, j) of the open line that spans the most paces; NO_PAIR for a path under two cells.
static func run_pair(open: Dictionary, path: Array[Vector2i]) -> Vector2i:
	var best := NO_PAIR
	var best_d: int = -1
	for i: int in range(path.size()):
		for j: int in range(path.size() - 1, i, -1):
			var d: int = paces(path[i], path[j])
			if d <= best_d:
				continue
			if line_open(open, path[i], path[j]):
				best_d = d
				best = Vector2i(i, j)
	return best


static func run_on(open: Dictionary, path: Array[Vector2i]) -> int:
	var pair: Vector2i = run_pair(open, path)
	return 0 if pair == NO_PAIR else paces(path[pair.x], path[pair.y])


#For each i the first later index SIGHT_RUN paces away; the pair whose line crosses the fewest closed cells wins,
#ties to the pair nearer the path's end. NO_PAIR when no two cells lie SIGHT_RUN apart.
static func best_stretch(open: Dictionary, path: Array[Vector2i]) -> Vector2i:
	var best := NO_PAIR
	var best_closed: int = 1 << 30
	for i: int in range(path.size()):
		for j: int in range(i + 1, path.size()):
			if paces(path[i], path[j]) < SIGHT_RUN:
				continue
			var closed: int = closed_on_line(open, path[i], path[j])
			if closed <= best_closed:
				best_closed = closed
				best = Vector2i(i, j)
			break
	return best


#Path indices of the two cells farthest apart; NO_PAIR for a path under two cells.
static func farthest_pair(path: Array[Vector2i]) -> Vector2i:
	var best := NO_PAIR
	var best_d: int = -1
	for i: int in range(path.size()):
		for j: int in range(i + 1, path.size()):
			var d: int = paces(path[i], path[j])
			if d > best_d:
				best_d = d
				best = Vector2i(i, j)
	return best


#The run on a live map: open is every cell a Size 1 body stands on at the party's floor, and the route cells run
#from spawn centre A to the monster nearest it. 0 when the state holds no monster or no battlefield.
static func measure(state: BattleState) -> int:
	var field: BattlefieldArea = state.battlefield
	if field == null:
		return 0
	var from: Vector2i = field.spawn_center_a
	var target := NO_PAIR
	var target_d: int = 1 << 30
	for t: int in range(1, state.teams.size()):
		for b: Battler in state.teams[t]:
			if not (b is Monster):
				continue
			var cell: Vector2i = state.get_position(b)
			if paces(cell, from) < target_d:
				target_d = paces(cell, from)
				target = cell
	if target == NO_PAIR:
		return 0
	var fl: int = 0
	if not state.teams.is_empty() and not (state.teams[0] as Array).is_empty():
		fl = state.get_floor((state.teams[0] as Array)[0])
	var open: Dictionary = {}
	for y: int in range(field.length):
		for x: int in range(field.width):
			if PathHelper.is_standable(Vector3i(x, y, fl), field, 1):
				open[Vector2i(x, y)] = true
	open[from] = true
	open[target] = true
	var from_cells: Array[Vector2i] = [from]
	return run_on(open, route_cells(open, from_cells, target))


#The battle log line for the run; "" when no team past the first holds a monster.
static func log_line(state: BattleState) -> String:
	for t: int in range(1, state.teams.size()):
		for b: Battler in state.teams[t]:
			if b is Monster:
				return "SIGHT: approach sight run %d paces (want %d)" % [measure(state), SIGHT_RUN]
	return ""

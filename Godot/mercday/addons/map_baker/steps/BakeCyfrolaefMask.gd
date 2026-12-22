@tool
class_name BakeCyfrolaefMask extends MapBakeStep

#The Cyfrolaef mask over MapCyfrolaefTable.bbox(), one texel per MASK_TEXEL image px. West of the line joining the
#two east wall ends a texel is inside on land south of the gw_miliim wall and north of the gw_buern wall that belongs
#to nation MapCyfrolaefTable.NATION, or lies within WALL_FILL px of both a wall piece and that nation, so the area
#reaches the inner wall face; past either wall end the wall line runs on level. East of that line a texel of the
#nation is inside only between the two wall lines run on level, END_CLEAR px or more from any wall piece and within a
#noisy reach of the line (END_REACH) or of a point source (its Radius times END_POINT_REACH), so the area runs a ragged
#way past the wall ends and round the impact there, never round the outer faces of the end towers. Only the largest
#connected inside region is kept, so no islet off the coast counts. R and B are chamfer distances in image px (R to
#any outside texel, B to a placed piece of either wall, growing by END_WALL_RAMP per px past the end line), G and A
#the source strengths of MapCyfrolaefTable.strength_at. META_KEY stores the source hash. The ground image holds the
#land height per texel blurred over GROUND_FINE (R) and GROUND_BROAD (G) texels, land texels only, the highest land
#within GROUND_REACH texels (B) and the highest source strength within it
#(A). The spill image (SPILL_KEY) weighs the coastal spill: a texel outside counts as open when it is neither land
#past a wall line or past the east end line nor within WALL_HOLD texels of a wall piece, nor water past a wall line
#along that wall. Over open texels the spill eases from 1 at the inside edge to 0 at Coast Spill px along the open way,
#and only where every closed texel lies SPILL_SPLIT px further off than the inside does, so it thins out before a wall
#or a foreign shore; the weight is cut to SPILL_LEVELS levels. An inside texel takes the weight of the nearest texel
#outside.

const STAGE := 11
const NORTH_WALL: String = "gw_miliim"
const SOUTH_WALL: String = "gw_buern"
#Image px kept clear on the inner face of a wall.
const WALL_GAP: float = 4.0
const WALL_FILL: float = 120.0
const WALL_HOLD: float = 1.5
#Least and greatest image px past the line joining the east wall ends the area runs on, picked per texel by slow noise
#of END_NOISE_PX period, and the image px it stays clear of any wall piece past that line.
const END_REACH: Vector2 = Vector2(36.0, 110.0)
const END_NOISE_PX: float = 56.0
const END_CLEAR: float = 32.0
#Least and greatest share of a point source's Radius the area reaches round it past the end line.
const END_POINT_REACH: Vector2 = Vector2(0.8, 1.15)
#Image px of wall distance added per px past the end line, so no wall effect holds out there.
const END_WALL_RAMP: float = 3.0
const SPILL_SPLIT: float = 60.0
const SPILL_LEVELS: float = 8.0
#Passes of the open-way distance, each a forward and a backward sweep, so it bends round headlands.
const SPILL_ROUNDS: int = 3
const SQRT2: float = 1.41421356
const FAR: float = 1.0e6

var _w: int = 0
var _h: int = 0
var _end_noise: FastNoiseLite = null


func _init() -> void:
	inputs = PackedStringArray(["block_nation", "block_level", "wall_placements", MapCyfrolaefTable.SOURCES_PATH,
		MapCyfrolaefTable.PARAMS_PATH])
	outputs = PackedStringArray([MapCyfrolaefTable.MASK_KEY, MapCyfrolaefTable.GROUND_KEY, MapCyfrolaefTable.SPILL_KEY,
		MapCyfrolaefTable.META_KEY])


func run(ctx: MapBakeContext) -> bool:
	var nat: Image = ctx.get_image("block_nation")
	var level: Image = ctx.get_image("block_level")
	var walls: Variant = ctx.get_value("wall_placements")
	if nat == null or level == null or not (walls is Dictionary):
		return ctx.fail("BakeCyfrolaefMask: block_nation, block_level or wall_placements missing")
	var table: MapCyfrolaefTable = MapCyfrolaefTable.from_rows(TsvReader.load_header_rows(MapCyfrolaefTable.SOURCES_PATH),
		TsvReader.load_header_rows(MapCyfrolaefTable.PARAMS_PATH))
	for e: String in table.errors:
		ctx.log(e)
	_w = MapCyfrolaefTable.MASK_SIZE.x
	_h = MapCyfrolaefTable.MASK_SIZE.y
	var north: PackedFloat32Array = _wall_line(walls["pieces"], NORTH_WALL)
	var south: PackedFloat32Array = _wall_line(walls["pieces"], SOUTH_WALL)
	if north.is_empty() or south.is_empty():
		return ctx.fail("BakeCyfrolaefMask: %s or %s has no placed pieces" % [NORTH_WALL, SOUTH_WALL])
	var bytes: PackedByteArray = nat.get_data()
	var bw: int = nat.get_width()
	var bh: int = nat.get_height()
	var inside: PackedByteArray = PackedByteArray()
	var land: PackedByteArray = PackedByteArray()
	var own: PackedByteArray = PackedByteArray()
	inside.resize(_w * _h)
	land.resize(_w * _h)
	own.resize(_w * _h)
	for y: int in _h:
		for x: int in _w:
			var p: Vector2 = _img(x, y)
			var b: Vector2i = Vector2i(clampi(int(p.x / MapConst.BLOCK_PX), 0, bw - 1),
				clampi(int(p.y / MapConst.BLOCK_PX), 0, bh - 1))
			var id: int = bytes[b.y * bw + b.x] & MapData.NATION_MASK
			land[y * _w + x] = 1 if id != 0 else 0
			own[y * _w + x] = 1 if id == MapCyfrolaefTable.NATION else 0
	var to_wall: PackedFloat32Array = _distance(_wall_seed(walls["pieces"]), false)
	var to_own: PackedFloat32Array = _distance(own, false)
	var fill: float = WALL_FILL / MapCyfrolaefTable.MASK_TEXEL
	var ne: Vector2 = _east_end(walls["pieces"], NORTH_WALL)
	var se: Vector2 = _east_end(walls["pieces"], SOUTH_WALL)
	var east_n: Vector2 = Vector2(se.y - ne.y, ne.x - se.x).normalized()
	for y: int in _h:
		for x: int in _w:
			var i: int = y * _w + x
			var p: Vector2 = _img(x, y)
			var past_end: float = (p - ne).dot(east_n)
			if past_end >= 0.0:
				var between: bool = p.y > north[x] + WALL_GAP and p.y < south[x] - WALL_GAP
				var clear: bool = to_wall[i] * MapCyfrolaefTable.MASK_TEXEL >= END_CLEAR
				var reach: bool = past_end <= _end_reach(p) or _round_point(table, p)
				inside[i] = own[i] if between and clear and reach else 0
				continue
			var walled: bool = land[i] == 1 and p.y > north[x] + WALL_GAP and p.y < south[x] - WALL_GAP
			var ours: bool = own[i] == 1 or (to_wall[i] <= fill and to_own[i] <= fill)
			inside[i] = 1 if walled and ours else 0
	_keep_largest(inside)
	var edge_seed: PackedByteArray = PackedByteArray()
	edge_seed.resize(_w * _h)
	for i: int in _w * _h:
		edge_seed[i] = 1 - inside[i]
	var edge: Array = _chamfer(edge_seed, true)
	var to_edge: PackedFloat32Array = edge[0]
	var closed: PackedByteArray = PackedByteArray()
	closed.resize(_w * _h)
	var spans: Array[Vector2] = [_x_span(walls["pieces"], NORTH_WALL), _x_span(walls["pieces"], SOUTH_WALL)]
	for y: int in _h:
		for x: int in _w:
			var i: int = y * _w + x
			var p: Vector2 = _img(x, y)
			var past: bool = (p.y <= north[x] and p.x >= spans[0].x and p.x <= spans[0].y) or (p.y >= south[x]
				and p.x >= spans[1].x and p.x <= spans[1].y)
			var foreign: bool = land[i] == 1 and ((p - ne).dot(east_n) >= 0.0 or p.y <= north[x] or p.y >= south[x])
			closed[i] = 1 if inside[i] == 0 and (to_wall[i] <= WALL_HOLD or past or foreign) else 0
	var spill: PackedByteArray = _spill(inside, closed, edge[1], table.num("Coast Spill"))
	var out: PackedByteArray = PackedByteArray()
	out.resize(_w * _h * 4)
	var src: PackedFloat32Array = PackedFloat32Array()
	src.resize(_w * _h)
	for y: int in _h:
		for x: int in _w:
			var i: int = y * _w + x
			var s: Vector2 = table.strength_at(_img(x, y))
			src[i] = clampf(s.x, 0.0, 1.0) if inside[i] == 1 else 0.0
			out[i * 4] = mini(255, roundi(to_edge[i] * MapCyfrolaefTable.MASK_TEXEL)) if inside[i] == 1 else 0
			out[i * 4 + 1] = roundi(clampf(s.x, 0.0, 1.0) * 255.0)
			var ramp: float = maxf((_img(x, y) - ne).dot(east_n), 0.0) * END_WALL_RAMP
			out[i * 4 + 2] = mini(255, roundi(to_wall[i] * MapCyfrolaefTable.MASK_TEXEL + ramp)) if inside[i] == 1 else 0
			out[i * 4 + 3] = roundi(clampf(s.y, 0.0, 1.0) * 255.0)
	ctx.put_image(MapCyfrolaefTable.MASK_KEY, Image.create_from_data(_w, _h, false, Image.FORMAT_RGBA8, out), true)
	ctx.put_image(MapCyfrolaefTable.GROUND_KEY, _ground(level, land, src), true)
	ctx.put_image(MapCyfrolaefTable.SPILL_KEY, Image.create_from_data(_w, _h, false, Image.FORMAT_R8, spill), true)
	ctx.put_json(MapCyfrolaefTable.META_KEY, {"version": 1, "source_hash": table.source_hash()})
	return not ctx.failed


func _img(x: int, y: int) -> Vector2:
	return MapCyfrolaefTable.MASK_ORIGIN + (Vector2(x, y) + Vector2(0.5, 0.5)) * MapCyfrolaefTable.MASK_TEXEL


#Image px past the east end line the area runs on at img p, between the END_REACH bounds by fractal noise.
func _end_reach(p: Vector2) -> float:
	if _end_noise == null:
		_end_noise = FastNoiseLite.new()
		_end_noise.seed = 7
		_end_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_end_noise.frequency = 1.0 / END_NOISE_PX
		_end_noise.fractal_octaves = 3
	var v: float = clampf(_end_noise.get_noise_2dv(p) * 0.9 + 0.5, 0.0, 1.0)
	return lerpf(END_REACH.x, END_REACH.y, v)


#True when img p lies within a noisy share of a point source's Radius.
func _round_point(table: MapCyfrolaefTable, p: Vector2) -> bool:
	var v: float = inverse_lerp(END_REACH.x, END_REACH.y, _end_reach(p))
	for s: Dictionary in table.sources:
		if s["kind"] == "point" and p.distance_to(s["a"]) <= float(s["radius"]) * lerpf(END_POINT_REACH.x,
				END_POINT_REACH.y, v):
			return true
	return false


#RGBAF image of the land height per texel (the mean of its blocks) blurred over GROUND_FINE (R) and GROUND_BROAD (G)
#texels, weighting land texels only so the sea does not pull the coast down; B the highest of R and the unblurred
#block tops and A the highest source strength src within GROUND_REACH texels, so a ray finds the top of every mist
#column it can cross.
func _ground(level: Image, land: PackedByteArray, src: PackedFloat32Array) -> Image:
	var codes: PackedByteArray = level.get_data()
	var lw: int = level.get_width()
	var lh: int = level.get_height()
	var per: int = maxi(1, roundi(MapCyfrolaefTable.MASK_TEXEL / MapConst.BLOCK_PX))
	var hw: PackedFloat32Array = PackedFloat32Array()
	var wt: PackedFloat32Array = PackedFloat32Array()
	var tops: PackedFloat32Array = PackedFloat32Array()
	hw.resize(_w * _h)
	wt.resize(_w * _h)
	tops.resize(_w * _h)
	for y: int in _h:
		for x: int in _w:
			var p: Vector2 = MapCyfrolaefTable.MASK_ORIGIN + Vector2(x, y) * MapCyfrolaefTable.MASK_TEXEL
			var b0: Vector2i = Vector2i(int(p.x / MapConst.BLOCK_PX), int(p.y / MapConst.BLOCK_PX))
			var sum: float = 0.0
			var top: float = 0.0
			for dy: int in per:
				for dx: int in per:
					var bx: int = clampi(b0.x + dx, 0, lw - 1)
					var by: int = clampi(b0.y + dy, 0, lh - 1)
					var ly: float = MapCyfrolaefTable.level_y(codes[by * lw + bx])
					sum += ly
					top = maxf(top, ly)
			var i: int = y * _w + x
			var w: float = 1.0 if land[i] == 1 else 0.001
			hw[i] = sum / float(per * per) * w
			wt[i] = w
			tops[i] = top
	var fine: PackedFloat32Array = _ratio(_blur(hw, MapCyfrolaefTable.GROUND_FINE), _blur(wt, MapCyfrolaefTable.GROUND_FINE))
	var broad: PackedFloat32Array = _ratio(_blur(hw, MapCyfrolaefTable.GROUND_BROAD),
		_blur(wt, MapCyfrolaefTable.GROUND_BROAD))
	for i: int in _w * _h:
		tops[i] = maxf(tops[i], fine[i])
	var high: PackedFloat32Array = _spread_max(tops, MapCyfrolaefTable.GROUND_REACH)
	var strong: PackedFloat32Array = _spread_max(src, MapCyfrolaefTable.GROUND_REACH)
	var rgba: PackedFloat32Array = PackedFloat32Array()
	rgba.resize(_w * _h * 4)
	for i: int in _w * _h:
		rgba[i * 4] = fine[i]
		rgba[i * 4 + 1] = broad[i]
		rgba[i * 4 + 2] = high[i]
		rgba[i * 4 + 3] = strong[i]
	return Image.create_from_data(_w, _h, false, Image.FORMAT_RGBAF, rgba.to_byte_array())


#Separable running max of radius r texels with clamped edges.
func _spread_max(src: PackedFloat32Array, r: int) -> PackedFloat32Array:
	var tmp: PackedFloat32Array = PackedFloat32Array()
	tmp.resize(src.size())
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(src.size())
	for y: int in _h:
		for x: int in _w:
			var m: float = -FAR
			for k: int in range(maxi(0, x - r), mini(_w, x + r + 1)):
				m = maxf(m, src[y * _w + k])
			tmp[y * _w + x] = m
	for x: int in _w:
		for y: int in _h:
			var m: float = -FAR
			for k: int in range(maxi(0, y - r), mini(_h, y + r + 1)):
				m = maxf(m, tmp[k * _w + x])
			out[y * _w + x] = m
	return out


#Clears every inside texel outside the largest 4-connected inside region.
func _keep_largest(inside: PackedByteArray) -> void:
	var label: PackedInt32Array = PackedInt32Array()
	label.resize(_w * _h)
	var best: int = 0
	var best_size: int = 0
	var next: int = 0
	for start: int in _w * _h:
		if inside[start] == 0 or label[start] != 0:
			continue
		next += 1
		label[start] = next
		var stack: PackedInt32Array = PackedInt32Array([start])
		var size: int = 0
		while not stack.is_empty():
			var i: int = stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			size += 1
			var x: int = i % _w
			for j: int in [i - 1 if x > 0 else -1, i + 1 if x < _w - 1 else -1, i - _w, i + _w]:
				if j >= 0 and j < _w * _h and inside[j] == 1 and label[j] == 0:
					label[j] = next
					stack.append(j)
		if size > best_size:
			best_size = size
			best = next
	for i: int in _w * _h:
		if label[i] != best:
			inside[i] = 0


#1 on the texels under a placed piece of either wall, 0 elsewhere.
func _wall_seed(pieces: Array) -> PackedByteArray:
	var seed: PackedByteArray = PackedByteArray()
	seed.resize(_w * _h)
	for p: Variant in pieces:
		if not (p is Dictionary) or not [NORTH_WALL, SOUTH_WALL].has(str(p.get("wall", ""))):
			continue
		var c: Vector2i = Vector2i(((Vector2(float(p["x"]), float(p["z"])) - MapCyfrolaefTable.MASK_ORIGIN)
			/ MapCyfrolaefTable.MASK_TEXEL).floor())
		if c.x >= 0 and c.y >= 0 and c.x < _w and c.y < _h:
			seed[c.y * _w + c.x] = 1
	return seed


func _ratio(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(a.size())
	for i: int in a.size():
		out[i] = a[i] / maxf(b[i], 1.0e-6)
	return out


#Two passes of a separable box blur of radius r texels with clamped edges.
func _blur(src: PackedFloat32Array, r: int) -> PackedFloat32Array:
	var a: PackedFloat32Array = src.duplicate()
	var tmp: PackedFloat32Array = PackedFloat32Array()
	tmp.resize(a.size())
	var inv: float = 1.0 / float(2 * r + 1)
	for _pass: int in 2:
		for y: int in _h:
			var s: float = 0.0
			for k: int in range(-r, r + 1):
				s += a[y * _w + clampi(k, 0, _w - 1)]
			for x: int in _w:
				tmp[y * _w + x] = s * inv
				s += a[y * _w + clampi(x + r + 1, 0, _w - 1)] - a[y * _w + clampi(x - r, 0, _w - 1)]
		for x: int in _w:
			var s: float = 0.0
			for k: int in range(-r, r + 1):
				s += tmp[clampi(k, 0, _h - 1) * _w + x]
			for y: int in _h:
				a[y * _w + x] = s * inv
				s += tmp[clampi(y + r + 1, 0, _h - 1) * _w + x] - tmp[clampi(y - r, 0, _h - 1) * _w + x]
	return a


#Image px of the easternmost piece of the wall inside the mask rect.
func _east_end(pieces: Array, wall: String) -> Vector2:
	var box: Rect2 = MapCyfrolaefTable.bbox()
	var best: Vector2 = Vector2(-FAR, 0.0)
	for p: Variant in pieces:
		if not (p is Dictionary) or str(p.get("wall", "")) != wall:
			continue
		var at: Vector2 = Vector2(float(p["x"]), float(p["z"]))
		if box.has_point(at) and at.x > best.x:
			best = at
	return best


#Wall y (image px) per texel column: the mean z of the wall's pieces in the column, gaps filled linearly and held level
#past both ends; empty when the wall has no pieces.
func _wall_line(pieces: Array, wall: String) -> PackedFloat32Array:
	var sum: PackedFloat32Array = PackedFloat32Array()
	var count: PackedInt32Array = PackedInt32Array()
	sum.resize(_w)
	count.resize(_w)
	for p: Variant in pieces:
		if not (p is Dictionary) or str(p.get("wall", "")) != wall:
			continue
		var cx: int = floori((float(p["x"]) - MapCyfrolaefTable.MASK_ORIGIN.x) / MapCyfrolaefTable.MASK_TEXEL)
		if cx >= 0 and cx < _w:
			sum[cx] += float(p["z"])
			count[cx] += 1
	var known: PackedInt32Array = PackedInt32Array()
	for x: int in _w:
		if count[x] > 0:
			sum[x] /= count[x]
			known.append(x)
	if known.is_empty():
		return PackedFloat32Array()
	var line: PackedFloat32Array = PackedFloat32Array()
	line.resize(_w)
	for x: int in _w:
		if x <= known[0]:
			line[x] = sum[known[0]]
		elif x >= known[known.size() - 1]:
			line[x] = sum[known[known.size() - 1]]
	for k: int in known.size() - 1:
		var a: int = known[k]
		var b: int = known[k + 1]
		for x: int in range(a, b + 1):
			line[x] = lerpf(sum[a], sum[b], float(x - a) / float(maxi(b - a, 1)))
	return line


#Image px x range (min, max) of the wall's pieces.
func _x_span(pieces: Array, wall: String) -> Vector2:
	var span: Vector2 = Vector2(FAR, -FAR)
	for p: Variant in pieces:
		if p is Dictionary and str(p.get("wall", "")) == wall:
			span = Vector2(minf(span.x, float(p["x"])), maxf(span.y, float(p["x"])))
	return span


#Spill byte per texel as the header sets out; near holds the nearest outside texel of each inside texel.
func _spill(inside: PackedByteArray, closed: PackedByteArray, near: PackedInt32Array, margin: float) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(_w * _h)
	if margin <= 0.0:
		return out
	var open: PackedByteArray = PackedByteArray()
	open.resize(_w * _h)
	for i: int in _w * _h:
		open[i] = 1 if inside[i] == 0 and closed[i] == 0 else 0
	var d_in: PackedFloat32Array = _chamfer(inside, false, open, SPILL_ROUNDS)[0]
	var d_out: PackedFloat32Array = _distance(closed, true)
	var texel: float = MapCyfrolaefTable.MASK_TEXEL
	for i: int in _w * _h:
		if open[i] == 0:
			continue
		var w: float = pow(1.0 - clampf(d_in[i] * texel / margin, 0.0, 1.0), 1.5) \
			* smoothstep(0.0, SPILL_SPLIT, (d_out[i] - d_in[i]) * texel)
		out[i] = roundi(roundf(w * SPILL_LEVELS) / SPILL_LEVELS * 255.0)
	for i: int in _w * _h:
		if inside[i] == 1 and near[i] >= 0:
			out[i] = out[near[i]]
	return out


func _distance(seed: PackedByteArray, rim: bool) -> PackedFloat32Array:
	return _chamfer(seed, rim)[0]


#Chamfer distance in texels from each texel to the nearest seed texel, and that seed's index (-1 for the rim); with rim
#the texels past the mask rect count as seeds one texel out. Given open, only open texels take a distance, over rounds
#forward and backward sweep pairs, so the distance bends round the closed texels.
func _chamfer(seed: PackedByteArray, rim: bool, open: PackedByteArray = PackedByteArray(), rounds: int = 1) -> Array:
	var d: PackedFloat32Array = PackedFloat32Array()
	var idx: PackedInt32Array = PackedInt32Array()
	d.resize(_w * _h)
	idx.resize(_w * _h)
	for i: int in _w * _h:
		d[i] = 0.0 if seed[i] == 1 else FAR
		idx[i] = i if seed[i] == 1 else -1
	if rim:
		for y: int in _h:
			for x: int in _w:
				var i: int = y * _w + x
				if (x == 0 or y == 0 or x == _w - 1 or y == _h - 1) and d[i] > 1.0:
					d[i] = 1.0
					idx[i] = -1
	var gated: bool = not open.is_empty()
	var steps: Array[Vector3] = [Vector3(-1, 0, 1.0), Vector3(0, -1, 1.0), Vector3(-1, -1, SQRT2), Vector3(1, -1, SQRT2)]
	for pass_i: int in 2 * rounds:
		var back: bool = pass_i % 2 == 1
		var dir: int = -1 if back else 1
		for yy: int in _h:
			var y: int = _h - 1 - yy if back else yy
			for xx: int in _w:
				var x: int = _w - 1 - xx if back else xx
				var i: int = y * _w + x
				if d[i] == 0.0 or (gated and open[i] == 0):
					continue
				for s: Vector3 in steps:
					var nx: int = x + int(s.x) * dir
					var ny: int = y + int(s.y) * dir
					if nx < 0 or ny < 0 or nx >= _w or ny >= _h:
						continue
					var j: int = ny * _w + nx
					if d[j] + s.z < d[i]:
						d[i] = d[j] + s.z
						idx[i] = idx[j]
	return [d, idx]

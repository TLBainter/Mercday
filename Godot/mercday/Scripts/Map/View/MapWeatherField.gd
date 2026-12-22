class_name MapWeatherField extends Node

#Weather sampled at world positions. A point's look is its zone kind's full look, giving way to the storm look of the
#kind mix (MapStormKindMix) as the cloud strength rises from 0 to MapWeatherSim.SYSTEM_WINS, so a storm edge eases in.
#The frame look is the centre weighted mean of the point looks over a FRAME_GRID of view rays. A GRID x GRID texture
#(map_weather_field) over a square box around the framed ground holds each cell's rain, snow, dust and cloud amounts,
#weather grade and gained fog density for the shaders, with zone values eased between zone centres so no zone edge
#shows as a straight line; a rebuild eases from the shown values to the new ones over BLEND_S through map_weather_box.w,
#so neither a weather change nor a box move pops. An edge of 0 in map_weather_box tells the shaders to use the frame
#globals instead.

const GRID: int = 32
#Layers: 0 rain, snow, dust, cloud; 1 grade rgb, desaturation; 2 gained fog density, shimmer, pollen.
const LAYERS: int = 3
const CELLS: int = GRID * GRID
const FRAME_GRID: Vector2i = Vector2i(8, 6)
#Weight of a frame corner sample against the centre one.
const EDGE_WEIGHT: float = 0.35
const BOX_GROW: float = 1.3
const BOX_MIN_PX: float = 512.0
const BOX_MAX_PX: float = 6000.0
#A box this many times the framed edge shrinks.
const BOX_SHRINK: float = 1.8
#Px of slack on the edge test, so a box stored at float precision from the same framing does not read as too small.
const BOX_SLACK_PX: float = 1.0
const BLEND_S: float = 1.0
#Largest cell change below which a rebuild keeps the shown values without a blend.
const REBUILD_EPS: float = 0.002
#Frame share at which a system counts as over the view.
const OVER_SHARE: float = 0.05
const STRIDE: int = LAYERS * 4
#Cell offsets within this of a whole cell read that cell alone.
const WHOLE_EPS: float = 0.001
const ZONE_PX: float = MapWeatherSim.ZONE_CELLS * MapClimate.CELL_PX
#Patch strength over which an atmosphere patch eases in from the zone look, and the storm strength band over which a
#storm takes the patch's place.
const PATCH_EASE: float = 0.25
const PATCH_STORM: Vector2 = Vector2(0.2, 0.6)
#Look keys a patch only raises: the zone's rain, snow, dust and cloud stay under a patch, except under a hushing kind.
const PATCH_KEEP: PackedStringArray = ["rain", "snow", "dust", "cloud"]
#A patch kind whose Fog Density reaches HUSH_FOG hushes: under it the zone's rain, snow, dust and cloud ease toward the
#kind's own values like the rest of the look, so a fog bank holds no rain inside or at its rim.
const HUSH_FOG: float = 0.6
#Steps per unit in which cache keys hold strengths and angles; positions and sizes step by one cell (a frame look's
#by a quarter of a frame sample spacing).
const KEY_STEPS: float = 16.0
const LOOK_CELL_DIV: float = 4.0
const PATCH_KEY_CELLS: float = 2.0
const PATCH_KEY_STEPS: float = 8.0
#Kind mix lattice nodes per side: one at every other cell centre and one past the last.
const LATTICE: int = GRID / 2 + 1

#Last grid_values and frame_look results with the inputs keys they were built from; equal keys return them.
static var _grid_key: PackedFloat64Array = PackedFloat64Array()
static var _grid_out: PackedVector4Array = PackedVector4Array()
static var _look_key: PackedFloat64Array = PackedFloat64Array()
static var _look_out: Dictionary = {}
static var _storm_key: PackedFloat64Array = PackedFloat64Array()
static var _storm_out: Array = []
static var _patch_key: PackedFloat64Array = PackedFloat64Array()
static var _patch_out: Array = []
static var _plain_key: PackedFloat64Array = PackedFloat64Array()
static var _plain_out: Array = []
static var _full: Dictionary = {}
static var _full_of: int = 0

#Cells are layer major, one Vector4 per cell at (layer * GRID + y) * GRID + x, the texture's row order.
var _image: Image = null
var _texture: ImageTexture = null
var _from: PackedVector4Array = PackedVector4Array()
var _to: PackedVector4Array = PackedVector4Array()
var _box: Rect2 = Rect2()
var _blend: float = 1.0
var _on: bool = false


func _init() -> void:
	name = "WeatherField"
	_from.resize(CELLS * LAYERS)
	_to.resize(CELLS * LAYERS)
	_image = Image.create_empty(GRID, GRID * LAYERS * 2, false, Image.FORMAT_RGBAF)
	_texture = ImageTexture.create_from_image(_image)
	set_process(false)


func texture() -> ImageTexture:
	return _texture


func box() -> Rect2:
	return _box


func is_on() -> bool:
	return _on


func is_blending() -> bool:
	return is_processing()


#Binds the texture and turns the field off so the shaders read the frame globals.
func bind() -> void:
	MapUniforms.bind_texture(&"map_weather_field", _texture)
	set_off()


func set_off() -> void:
	_on = false
	set_process(false)
	MapUniforms.set_weather_box(Vector4.ZERO)


#True when rect, the framed ground, has left the box or the box is BOX_SHRINK times its edge.
func needs_box(rect: Rect2) -> bool:
	if not _on or not _box.has_area():
		return true
	var edge: float = box_edge(rect)
	return not _box.encloses(rect) or edge > _box.size.x + BOX_SLACK_PX or edge * BOX_SHRINK < _box.size.x


static func box_edge(rect: Rect2) -> float:
	return clampf(maxf(rect.size.x, rect.size.y) * BOX_GROW, BOX_MIN_PX, BOX_MAX_PX)


#Builds the cells for the weather at now over a box around rect (the box moves only when needs_box), and eases from
#the shown values to them.
func rebuild(s: MapWeatherSim, rect: Rect2, now: int, gain: float) -> void:
	if s == null:
		set_off()
		return
	var shown: PackedVector4Array = _shown_values()
	var old_box: Rect2 = _box
	var was_on: bool = _on
	if needs_box(rect):
		var edge: float = box_edge(rect)
		_box = Rect2(rect.get_center() - Vector2(edge, edge) * 0.5, Vector2(edge, edge))
	var cells: PackedVector4Array = grid_values(s, _box, now, gain)
	if not was_on:
		_from = cells
	elif old_box != _box:
		_from = _resample(shown, old_box, _box)
	else:
		_from = shown
	_to = cells
	_on = true
	if _within(_from, _to, REBUILD_EPS):
		_from = _to
		_blend = 1.0
		set_process(false)
	else:
		_blend = 0.0
		set_process(true)
	_upload()
	_write_box()


#Ends a blend on the newest cells.
func settle() -> void:
	if not _on:
		return
	_from = _to
	_blend = 1.0
	set_process(false)
	_upload()
	_write_box()


func _process(delta: float) -> void:
	if _blend >= 1.0:
		set_process(false)
		return
	_blend = minf(1.0, _blend + delta / BLEND_S)
	if _blend >= 1.0:
		settle()
		return
	_write_box()


func _write_box() -> void:
	MapUniforms.set_weather_box(Vector4(_box.position.x, _box.position.y, _box.size.x, MapEase.smoothstep_q(_blend)))


#True when no component of two cell sets differs by more than eps.
static func _within(a: PackedVector4Array, b: PackedVector4Array, eps: float) -> bool:
	if a == b:
		return true
	for k: int in a.size():
		var d: Vector4 = (a[k] - b[k]).abs()
		if maxf(maxf(d.x, d.y), maxf(d.z, d.w)) > eps:
			return false
	return true


#Values the shaders show now: the eased mix of the from and to cells.
func _shown_values() -> PackedVector4Array:
	if not _on:
		return PackedVector4Array()
	var t: float = MapEase.smoothstep_q(_blend)
	if t >= 1.0:
		return _to
	var out: PackedVector4Array = _to.duplicate()
	for k: int in out.size():
		out[k] = _from[k].lerp(_to[k], t)
	return out


#Values of cells laid over new_box read bilinearly from values over old_box, clamped at its edges like the shaders.
#A box moved by whole cells copies the cells.
static func _resample(values: PackedVector4Array, old_box: Rect2, new_box: Rect2) -> PackedVector4Array:
	var lo: PackedInt32Array = PackedInt32Array()
	var hi: PackedInt32Array = PackedInt32Array()
	var f: PackedVector2Array = PackedVector2Array()
	var whole: bool = true
	for i: int in GRID:
		var g: Vector2 = _cell_of(old_box, cell_centre(new_box, i, i))
		var r: Vector2 = g.round()
		g.x = r.x if absf(g.x - r.x) < WHOLE_EPS else g.x
		g.y = r.y if absf(g.y - r.y) < WHOLE_EPS else g.y
		whole = whole and g == r
		lo.append_array([floori(g.x), floori(g.y)])
		hi.append_array([mini(floori(g.x) + 1, GRID - 1), mini(floori(g.y) + 1, GRID - 1)])
		f.append(g - g.floor())
	var out: PackedVector4Array = PackedVector4Array()
	if whole:
		for layer: int in LAYERS:
			for y: int in GRID:
				var r0: int = layer * CELLS + lo[y * 2 + 1] * GRID
				for x: int in GRID:
					out.append(values[r0 + lo[x * 2]])
		return out
	#Each source row read in x once per layer, then rows mixed in y.
	for layer: int in LAYERS:
		var rows: Dictionary = {}
		for y: int in GRID:
			var a: PackedVector4Array = _resample_row(values, layer * CELLS + lo[y * 2 + 1] * GRID, lo, hi, f, rows)
			var b: PackedVector4Array = _resample_row(values, layer * CELLS + hi[y * 2 + 1] * GRID, lo, hi, f, rows)
			var fy: float = f[y].y
			for x: int in GRID:
				out.append(a[x].lerp(b[x], fy))
	return out


static func _resample_row(values: PackedVector4Array, r: int, lo: PackedInt32Array, hi: PackedInt32Array,
		f: PackedVector2Array, rows: Dictionary) -> PackedVector4Array:
	if rows.has(r):
		return rows[r]
	var row: PackedVector4Array = PackedVector4Array()
	row.resize(GRID)
	for x: int in GRID:
		row[x] = values[r + lo[x * 2]].lerp(values[r + hi[x * 2]], f[x].x)
	rows[r] = row
	return row


#Cell grid position of image px p over box_rect, clamped to the edge cell centres.
static func _cell_of(box_rect: Rect2, p: Vector2) -> Vector2:
	var g: Vector2 = (p - box_rect.position) / box_rect.size * float(GRID) - Vector2(0.5, 0.5)
	return g.clamp(Vector2.ZERO, Vector2(GRID - 1, GRID - 1))


#STRIDE values at image px p read bilinearly from cell values over box.
static func read_cells(values: PackedVector4Array, box_rect: Rect2, p: Vector2) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(STRIDE)
	if values.size() < CELLS * LAYERS or not box_rect.has_area():
		return out
	var g: Vector2 = _cell_of(box_rect, p)
	var x0: int = floori(g.x)
	var y0: int = floori(g.y)
	var x1: int = mini(x0 + 1, GRID - 1)
	var y1: int = mini(y0 + 1, GRID - 1)
	var fx: float = g.x - x0
	var fy: float = g.y - y0
	for layer: int in LAYERS:
		var base: int = layer * CELLS
		var a: Vector4 = values[base + y0 * GRID + x0].lerp(values[base + y0 * GRID + x1], fx)
		var v: Vector4 = a.lerp(values[base + y1 * GRID + x0].lerp(values[base + y1 * GRID + x1], fx), fy)
		for c: int in 4:
			out[layer * 4 + c] = v[c]
	return out


#Shown cell values at image px p, as the shaders read them; empty while off.
func values_at(p: Vector2) -> PackedFloat32Array:
	return read_cells(_shown_values(), _box, p) if _on else PackedFloat32Array()


static func cell_centre(box_rect: Rect2, x: int, y: int) -> Vector2:
	return box_rect.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * box_rect.size / float(GRID)


#The from cells fill the top half of the image and the to cells the bottom, in cell order.
func _upload() -> void:
	var cells: PackedVector4Array = _from + _to
	_image.set_data(GRID, GRID * LAYERS * 2, false, Image.FORMAT_RGBAF, cells.to_byte_array())
	_texture.update(_image)


#True when patch kind ids hush the zone's rain, snow, dust and cloud under it.
static func hushes(id: StringName) -> bool:
	var prof: Dictionary = MapAtmosphere.kinds().profile(id)
	return not prof.is_empty() and (prof["fog"] as Vector4).w >= HUSH_FOG


#Per kind layer values: rain, snow, dust, cloud; grade rgb, desaturation; fog density and three unused.
static func kind_values(kind: StringName, s: float) -> PackedVector4Array:
	return MapStormKindMix.layer_values(MapAtmosphere.kinds().scaled(kind, s))


#kind_values(kind, 1.0), kept per kind while the kinds table stays the same.
static func full_values(kind: StringName) -> PackedVector4Array:
	var kinds: MapWeatherKinds = MapAtmosphere.kinds()
	if _full_of != kinds.get_instance_id():
		_full_of = kinds.get_instance_id()
		_full.clear()
	if not _full.has(kind):
		_full[kind] = kind_values(kind, 1.0)
	return _full[kind]


#Kind of the zone under image px p; clear off the climate grid.
static func zone_kind(s: MapWeatherSim, p: Vector2) -> StringName:
	var c: int = s.climate.cell_at(p)
	if c < 0 or c >= s.climate.w * s.climate.h:
		return MapAtmosphere.CLEAR
	return s.climate.table.kind_ids[s.zones[s.zone_of(c)]]


#Weight of the storm look against the zone look at cloud strength s_c.
static func system_weight(s_c: float) -> float:
	return smoothstep(0.0, MapWeatherSim.SYSTEM_WINS, s_c)


#The look at image px p: {look, zone (kind), base (the patch kind where an atmosphere patch wins, else the zone kind),
#kind (the largest weight kind, base at weight 1 - w), storm_kind (largest weight kind of the storm mix, base without
#one), system (id of the strongest storm, -1 for none), r (its radius px, 0 for none), st (strength union), w (storm
#weight), sp (patch strength after the storm share)}. An atmosphere patch eases the zone look toward its kind look at
#its strength, never lowering the zone's rain, snow, dust or cloud unless the kind hushes; the storm look, the mix
#weighted mean of the shaped kind looks, goes over that. zones keeps each zone kind's full look across calls; a look
#read from it is shared, so the caller must not change the returned look. patch, when given, is the MapAtmoSim.point
#result at p.
static func point_look(s: MapWeatherSim, p: Vector2, now: int, zones: Dictionary = {}, patch: Dictionary = {}) -> Dictionary:
	var kinds: MapWeatherKinds = MapAtmosphere.kinds()
	var zone: StringName = zone_kind(s, p)
	var sys: Dictionary = s.mix_at(p, now)
	var mix: MapStormKindMix = s.climate.kind_mix()
	var w: float = system_weight(mix.s_c) if not sys.is_empty() else 0.0
	var look: Dictionary = zones.get(zone, {})
	if look.is_empty():
		look = kinds.scaled(zone, 1.0)
		zones[zone] = look
	var st: float = mix.s if not sys.is_empty() else 0.0
	if patch.is_empty():
		patch = s.atmo.point(p, now) if s.atmo != null else {"s": 0.0, "kind": &""}
	var sp: float = _patch_share(float(patch["s"]), st)
	var base: StringName = zone
	if sp > 0.0:
		var patch_kind: StringName = patch["kind"]
		var eased: Dictionary = MapWeatherKinds.lerp_look(look, kinds.scaled(patch_kind, sp), smoothstep(0.0, PATCH_EASE, sp))
		if not hushes(patch_kind):
			for key: String in PATCH_KEEP:
				eased[key] = maxf(float(look.get(key, 0.0)), float(eased.get(key, 0.0)))
		look = eased
		if sp >= MapWeatherSim.SYSTEM_WINS:
			base = patch_kind
	var kind: StringName = base
	var storm_kind: StringName = base
	if w > 0.0:
		var storm: Dictionary = {}
		var acc: float = 0.0
		for k: int in mix.weights.size():
			var wk: float = mix.weights[k]
			if wk <= 0.0:
				continue
			acc += wk
			var one: Dictionary = kinds.shaped(mix.kinds[k], mix.s, mix.s_c, mix.flash)
			storm = one if storm.is_empty() else MapWeatherKinds.lerp_look(storm, one, wk / acc)
		look = MapWeatherKinds.lerp_look(look, storm, w)
		storm_kind = mix.top_kind()
		if w * mix.weights[mix.kinds.find(storm_kind)] > 1.0 - w:
			kind = storm_kind
	return {"look": look, "zone": zone, "base": base, "kind": kind, "storm_kind": storm_kind,
		"system": int(sys["id"]) if not sys.is_empty() else -1, "r": s.r_at(sys, now) if not sys.is_empty() else 0.0,
		"st": st, "w": w, "sp": sp}


#Patch strength sp left where the storm strength union is st: storms take over between PATCH_STORM.x and .y.
static func _patch_share(sp: float, st: float) -> float:
	return sp * (1.0 - smoothstep(PATCH_STORM.x, PATCH_STORM.y, st))


#Snapshots as packed arrays for _patch_row: {at, ext, i, k (sqrt aspect), r, cos, sin (of -turn), edge, slot (index
#into kinds)} and kinds, the distinct patch kinds.
static func _pack_snaps(snaps: Array[Dictionary]) -> Dictionary:
	var at: PackedVector2Array = PackedVector2Array()
	var f: Array[PackedFloat32Array] = []
	for k: int in 7:
		f.append(PackedFloat32Array())
	var slot: PackedInt32Array = PackedInt32Array()
	var kinds_in: Array[StringName] = []
	for snap: Dictionary in snaps:
		at.append(snap["at"])
		var turn: float = float(snap["turn"])
		var row: Array[float] = [float(snap["ext"]), float(snap["i"]), sqrt(float(snap["aspect"])),
			maxf(float(snap["r"]), 1.0), cos(-turn), sin(-turn), float(snap["edge"])]
		for k: int in 7:
			f[k].append(row[k])
		if not kinds_in.has(snap["kind"]):
			kinds_in.append(snap["kind"])
		slot.append(kinds_in.find(snap["kind"]))
	return {"at": at, "ext": f[0], "i": f[1], "k": f[2], "r": f[3], "cos": f[4], "sin": f[5], "edge": f[6], "slot": slot,
		"kinds": kinds_in}


#Strongest patch strength (MapAtmoSim.strength_of) per column of the row at img px y, over the packed snapshots
#idx, into best and its kind slot into slot; columns with no patch read 0 and -1. at_x holds evenly spaced column
#centres.
static func _patch_row(pk: Dictionary, idx: PackedInt32Array, at_x: PackedFloat32Array, y: float,
		best: PackedFloat32Array, slot: PackedInt32Array) -> void:
	best.fill(0.0)
	slot.fill(-1)
	var at: PackedVector2Array = pk["at"]
	var ext: PackedFloat32Array = pk["ext"]
	var amp: PackedFloat32Array = pk["i"]
	var ks: PackedFloat32Array = pk["k"]
	var rs: PackedFloat32Array = pk["r"]
	var cs: PackedFloat32Array = pk["cos"]
	var sn: PackedFloat32Array = pk["sin"]
	var edge: PackedFloat32Array = pk["edge"]
	var slots: PackedInt32Array = pk["slot"]
	var step: float = at_x[1] - at_x[0] if at_x.size() > 1 else 0.0
	#Past 1 + EDGE_RAG radii before the ragged edge divide the distance is 1 or more at any lobe phase.
	var outer: float = (1.0 + MapAtmoSim.EDGE_RAG) * (1.0 + MapAtmoSim.EDGE_RAG)
	for j: int in idx:
		var cx: float = at[j].x
		var dy: float = y - at[j].y
		var e: float = ext[j]
		var x0: int = 0
		var x1: int = at_x.size() - 1
		if step > 0.0:
			x0 = maxi(ceili((cx - e - at_x[0]) / step), 0)
			x1 = mini(floori((cx + e - at_x[0]) / step), x1)
		var c: float = cs[j]
		var sj: float = sn[j]
		var k2: float = ks[j] * ks[j]
		var inv_r2: float = 1.0 / (rs[j] * rs[j])
		for x: int in range(x0, x1 + 1):
			var dx: float = at_x[x] - cx
			if absf(dx) > e:
				continue
			var vx: float = dx * c - dy * sj
			var vy: float = dx * sj + dy * c
			var d2: float = (vx * vx / k2 + vy * vy * k2) * inv_r2
			if d2 >= outer:
				continue
			var d: float = sqrt(d2)
			if d > 0.0:
				d /= 1.0 + MapAtmoSim.EDGE_RAG * sin(MapAtmoSim.EDGE_LOBES * atan2(vy, vx) + edge[j])
			if d >= 1.0:
				continue
			var u: float = 1.0 - d * d
			var v: float = amp[j] * u * u
			if v > best[x]:
				best[x] = v
				slot[x] = slots[j]


#Eases count values of width stride from src at offset a (and a + stride when half) into dst at offset d: a half
#step averages the two and takes the slot of the larger, -1 when both are 0.
static func _patch_ease(src: PackedFloat32Array, src_slot: PackedInt32Array, a: int, stride: int, half: bool,
		dst: PackedFloat32Array, dst_slot: PackedInt32Array, d: int, count: int) -> void:
	for k: int in count:
		var va: float = src[a + k]
		if not half:
			dst[d + k] = va
			dst_slot[d + k] = src_slot[a + k]
			continue
		var vb: float = src[a + stride + k]
		dst[d + k] = (va + vb) * 0.5
		dst_slot[d + k] = src_slot[a + k] if va >= vb else src_slot[a + stride + k]


#Cell values over box_rect for the weather at now; gain scales the fog density like the frame look's. Where storms
#reach a cell its values are the clear values plus the mix weighted kind deltas, rain, snow and dust by the strength
#union s, cloud by s_c^CLOUD_POW, grade by s^GRADE_POW and fog by s^FOG_POW, eased in from the zone values by
#system_weight(s_c). Where an atmosphere patch reaches a cell, the zone values first ease toward the clear values plus
#the patch kind's deltas scaled by its strength, less the storm share; rain, snow, dust and cloud only rise unless the
#kind hushes.
static func grid_values(s: MapWeatherSim, box_rect: Rect2, now: int, gain: float) -> PackedVector4Array:
	var mix: MapStormKindMix = s.climate.kind_mix()
	var centres: PackedVector2Array = PackedVector2Array()
	var radii: PackedFloat64Array = PackedFloat64Array()
	var amps: PackedFloat64Array = PackedFloat64Array()
	var extents: PackedFloat64Array = PackedFloat64Array()
	var aspects: PackedFloat64Array = PackedFloat64Array()
	var turns: PackedFloat64Array = PackedFloat64Array()
	var edges: PackedFloat64Array = PackedFloat64Array()
	var charges: PackedFloat64Array = PackedFloat64Array()
	var cores: PackedInt32Array = PackedInt32Array()
	var cell: float = box_rect.size.x / GRID
	var key: PackedFloat64Array = _key_head(s, cell)
	key.append_array([box_rect.position.x, box_rect.position.y, box_rect.size.x])
	for sys: Dictionary in s.systems:
		var e: float = s.extent(sys, now)
		var at: Vector2 = s.centre_at(sys, now)
		if box_rect.grow(e).has_point(at):
			centres.append(at)
			radii.append(s.r_at(sys, now))
			amps.append(s.i_at(sys, now))
			extents.append(e)
			aspects.append(float((sys["shape"] as Vector3).x))
			turns.append(s.turn_at(sys, now))
			edges.append(MapWeatherSim.edge_phase(sys))
			charges.append(float(sys["charge"]))
			cores.append(s.core_class(sys))
			var n: int = centres.size() - 1
			_key_storm(key, cell, at, radii[n], e, amps[n], turns[n], aspects[n], edges[n], charges[n], cores[n])
	var storm_key: PackedFloat64Array = key.duplicate()
	key.append(gain)
	var snaps: Array[Dictionary] = []
	if s.atmo != null:
		snaps = s.atmo.patches_in(box_rect, now)
	var patch_key: PackedFloat64Array = PackedFloat64Array([box_rect.position.x, box_rect.position.y, box_rect.size.x])
	_key_snaps(patch_key, cell, snaps)
	key.append_array(patch_key)
	if key == _grid_key:
		return _grid_out
	var built: PackedVector4Array = _grid_build(s, box_rect, gain, mix, centres, radii, amps, extents, aspects, turns,
		edges, charges, cores, snaps, storm_key, patch_key)
	_grid_key = key
	_grid_out = built
	return built


#Head of an inputs key: the sim, its climate stamp and zones and the quantum cell.
static func _key_head(s: MapWeatherSim, cell: float) -> PackedFloat64Array:
	return PackedFloat64Array([s.get_instance_id(), s.climate.stamp(), hash(s.zones), cell])


#Appends one storm to key: position and sizes in cell px steps, strengths and angles in 1/KEY_STEPS steps.
static func _key_storm(key: PackedFloat64Array, cell: float, at: Vector2, r: float, e: float, i: float, turn: float,
		aspect: float, edge: float, charge: float, core: int) -> void:
	key.append_array([roundf(at.x / cell), roundf(at.y / cell), roundf(r / cell), roundf(e / cell),
		roundf(i * KEY_STEPS), roundf(turn * KEY_STEPS), roundf(aspect * KEY_STEPS), roundf(edge * KEY_STEPS),
		roundf(charge * KEY_STEPS), core])


#Appends each patch snapshot to key: position and sizes in PATCH_KEY_CELLS cell steps, strengths and angles in
#1/PATCH_KEY_STEPS steps.
static func _key_snaps(key: PackedFloat64Array, cell: float, snaps: Array[Dictionary]) -> void:
	key.append(-snaps.size())
	var c: float = cell * PATCH_KEY_CELLS
	for p: Dictionary in snaps:
		var at: Vector2 = p["at"]
		key.append_array([roundf(at.x / c), roundf(at.y / c), roundf(float(p["r"]) / c), roundf(float(p["ext"]) / c),
			roundf(float(p["i"]) * PATCH_KEY_STEPS), roundf(float(p["turn"]) * PATCH_KEY_STEPS),
			roundf(float(p["aspect"]) * PATCH_KEY_STEPS), roundf(float(p["edge"]) * PATCH_KEY_STEPS), hash(p["kind"]),
			int(p["id"])])


#[hit, s, w, v] of the storms over a GRID over box_rect, cell major: hit 1 where a storm reaches the cell (then one row
#flag per row), s the strength union, w the system weight and v the three layer values times w, LAYERS per cell. The
#kind mix resolves on a lattice at every other cell centre and eases bilinearly to the cells between; reach is tested
#per cell. Kept for equal storm keys.
static func _storm_layer(s: MapWeatherSim, box_rect: Rect2, mix: MapStormKindMix, centres: PackedVector2Array,
		radii: PackedFloat64Array, amps: PackedFloat64Array, extents: PackedFloat64Array, aspects: PackedFloat64Array,
		turns: PackedFloat64Array, edges: PackedFloat64Array, charges: PackedFloat64Array, cores: PackedInt32Array,
		key: PackedFloat64Array) -> Array:
	if key == _storm_key:
		return _storm_out
	var hit: PackedByteArray = PackedByteArray()
	hit.resize(CELLS + GRID)
	var ls: PackedFloat32Array = PackedFloat32Array()
	ls.resize(CELLS)
	var lw: PackedFloat32Array = PackedFloat32Array()
	lw.resize(CELLS)
	var lv: PackedVector4Array = PackedVector4Array()
	lv.resize(CELLS * LAYERS)
	if not centres.is_empty():
		mix.prepare()
		var cell: float = box_rect.size.x / GRID
		var n: int = LATTICE
		#Per lattice node: a done flag, then (s, w, 0, 0) and the three layer values times w.
		var done: PackedByteArray = PackedByteArray()
		done.resize(n * n)
		var nv: PackedVector4Array = PackedVector4Array()
		nv.resize(n * n * 4)
		#Per storm the rotation by -turn, the squared axis scale and 1 / r of MapWeatherSim.reach_at; a smooth distance
		#under inner is inside the skirt and one past outer outside it at any lobe phase.
		var rc: PackedFloat64Array = PackedFloat64Array()
		var rsn: PackedFloat64Array = PackedFloat64Array()
		var rk2: PackedFloat64Array = PackedFloat64Array()
		var rinv: PackedFloat64Array = PackedFloat64Array()
		for i: int in centres.size():
			rc.append(cos(-turns[i]))
			rsn.append(sin(-turns[i]))
			rk2.append(maxf(aspects[i], 0.01))
			rinv.append(1.0 / maxf(radii[i], 1.0))
		var inner: float = MapWeatherSim.SKIRT * (1.0 - MapWeatherSim.EDGE_RAG)
		var outer: float = MapWeatherSim.SKIRT * (1.0 + MapWeatherSim.EDGE_RAG)
		var reach: PackedInt32Array = PackedInt32Array()
		for y: int in GRID:
			var qy: float = box_rect.position.y + (y + 0.5) * cell
			reach.resize(0)
			for i: int in centres.size():
				if absf(centres[i].y - qy) < extents[i]:
					reach.append(i)
			if reach.is_empty():
				continue
			var b0: int = y >> 1
			var tb: float = 0.5 if y & 1 else 0.0
			for x: int in GRID:
				var q: Vector2 = Vector2(box_rect.position.x + (x + 0.5) * cell, qy)
				var reached: bool = false
				for i: int in reach:
					var dx: float = q.x - centres[i].x
					if absf(dx) > extents[i]:
						continue
					var dy: float = qy - centres[i].y
					var vx: float = dx * rc[i] - dy * rsn[i]
					var vy: float = dx * rsn[i] + dy * rc[i]
					var ds: float = sqrt(vx * vx / rk2[i] + vy * vy * rk2[i]) * rinv[i]
					if ds < inner:
						reached = true
						break
					if ds >= outer or edges[i] < 0.0 and ds >= MapWeatherSim.SKIRT:
						continue
					if edges[i] >= 0.0:
						ds /= 1.0 + MapWeatherSim.EDGE_RAG * sin(MapWeatherSim.EDGE_LOBES * atan2(vy, vx) + edges[i])
					if ds < MapWeatherSim.SKIRT:
						reached = true
						break
				if not reached:
					continue
				var c: int = y * GRID + x
				hit[c] = 1
				hit[CELLS + y] = 1
				var a0: int = x >> 1
				var ta: float = 0.5 if x & 1 else 0.0
				var acc: Vector4 = Vector4.ZERO
				var a1: Vector4 = Vector4.ZERO
				var a2: Vector4 = Vector4.ZERO
				var a3: Vector4 = Vector4.ZERO
				for corner: int in 4:
					var u: int = corner & 1
					var v: int = corner >> 1
					var wt: float = (ta if u else 1.0 - ta) * (tb if v else 1.0 - tb)
					if wt <= 0.0:
						continue
					var nd: int = (b0 + v) * n + a0 + u
					if done[nd] == 0:
						done[nd] = 1
						var at: Vector2 = box_rect.position + Vector2(2 * (a0 + u) + 0.5, 2 * (b0 + v) + 0.5) * cell
						_storm_node(s, mix, at, centres, radii, amps, extents, aspects, turns, edges, charges, cores, nv, nd * 4)
					acc += nv[nd * 4] * wt
					a1 += nv[nd * 4 + 1] * wt
					a2 += nv[nd * 4 + 2] * wt
					a3 += nv[nd * 4 + 3] * wt
				ls[c] = acc.x
				lw[c] = acc.y
				lv[c * LAYERS] = a1
				lv[c * LAYERS + 1] = a2
				lv[c * LAYERS + 2] = a3
	_storm_key = key
	_storm_out = [hit, ls, lw, lv]
	return _storm_out


#Writes at nv[j] the storm mix at q: (s, w, 0, 0) then the three layer values times w; zero where no storm reaches q.
static func _storm_node(s: MapWeatherSim, mix: MapStormKindMix, q: Vector2, centres: PackedVector2Array,
		radii: PackedFloat64Array, amps: PackedFloat64Array, extents: PackedFloat64Array, aspects: PackedFloat64Array,
		turns: PackedFloat64Array, edges: PackedFloat64Array, charges: PackedFloat64Array, cores: PackedInt32Array,
		nv: PackedVector4Array, j: int) -> void:
	var any: bool = false
	for i: int in centres.size():
		if absf(centres[i].x - q.x) > extents[i] or absf(centres[i].y - q.y) > extents[i]:
			continue
		var d: float = MapWeatherSim.reach_at(centres[i], radii[i], q, aspects[i], turns[i], edges[i])
		if d >= MapWeatherSim.SKIRT:
			continue
		if not any:
			mix.begin()
			any = true
		mix.add(cores[i], MapWeatherSim.profile(d) * amps[i], MapWeatherSim.profile(d / MapWeatherSim.SKIRT) * amps[i],
			charges[i], d)
	if not any:
		return
	var cl_w: int = s.climate.w
	var cl_h: int = s.climate.h
	var fx: float = clampf(q.x / MapClimate.CELL_PX - 0.5, 0.0, cl_w - 1.0)
	var fy: float = clampf(q.y / MapClimate.CELL_PX - 0.5, 0.0, cl_h - 1.0)
	var x0: int = floori(fx)
	var y0: int = floori(fy)
	var x1: int = mini(x0 + 1, cl_w - 1)
	var y1: int = mini(y0 + 1, cl_h - 1)
	mix.sample_cells(y0 * cl_w + x0, y0 * cl_w + x1, y1 * cl_w + x0, y1 * cl_w + x1, fx - x0, fy - y0)
	mix.resolve()
	var w: float = system_weight(mix.s_c)
	nv[j] = Vector4(mix.s, w, 0.0, 0.0)
	if w <= 0.0:
		return
	var d0: Vector4 = Vector4.ZERO
	var d1: Vector4 = Vector4.ZERO
	var d2: Vector4 = Vector4.ZERO
	for k: int in mix.weights.size():
		var wk: float = mix.weights[k]
		if wk <= 0.0:
			continue
		var m: int = k * MapStormKindMix.LAYERS
		d0 += mix.deltas[m] * wk
		d1 += mix.deltas[m + 1] * wk
		d2 += mix.deltas[m + 2] * wk
	var ks: float = clampf(mix.s, 0.0, 1.0)
	nv[j + 1] = (mix.clear[0] + d0 * Vector4(ks, ks, ks, pow(mix.s_c, MapStormKindMix.CLOUD_POW))) * w
	nv[j + 2] = (mix.clear[1] + d1 * pow(ks, MapStormKindMix.GRADE_POW)) * w
	nv[j + 3] = (mix.clear[2] + d2 * pow(ks, MapStormKindMix.FOG_POW)) * w


#[at_x, at_y, rows] of a GRID over box_rect before storms and patches: the cell centre coordinates and per row
#[layer 0, layer 1, layer 2, gained layer 2] of the zone values. Kept for an equal sim, zones, box and gain.
static func _plain_grid(s: MapWeatherSim, box_rect: Rect2, gain: float) -> Array:
	var pkey: PackedFloat64Array = PackedFloat64Array([s.get_instance_id(), hash(s.zones), s.zw, s.zh, box_rect.position.x,
		box_rect.position.y, box_rect.size.x, gain])
	if pkey == _plain_key:
		return _plain_out
	#Zone values ease from one zone centre to the next along each axis, so a zone edge is a ramp ZONE_PX wide.
	var at_x: PackedFloat32Array = PackedFloat32Array()
	var at_y: PackedFloat32Array = PackedFloat32Array()
	var cx: PackedInt32Array = PackedInt32Array()
	var wx: PackedFloat32Array = PackedFloat32Array()
	var cy: PackedInt32Array = PackedInt32Array()
	var wy: PackedFloat32Array = PackedFloat32Array()
	for i: int in GRID:
		var q: Vector2 = cell_centre(box_rect, i, i)
		at_x.append(q.x)
		at_y.append(q.y)
		var ax: Array = zone_span(q.x, s.zw)
		var ay: Array = zone_span(q.y, s.zh)
		cx.append(ax[0])
		cx.append(ax[1])
		wx.append(ax[2])
		cy.append(ay[0])
		cy.append(ay[1])
		wy.append(ay[2])
	var kind_cache: Dictionary = {}
	var fog_gain: Vector4 = Vector4(gain, 1.0, 1.0, 1.0)
	#Layer values of each zone row eased across its columns, built once per zone row the box covers.
	var zone_rows: Dictionary = {}
	for i: int in cy.size():
		var zr: int = cy[i]
		if zone_rows.has(zr):
			continue
		var q0: PackedVector4Array = PackedVector4Array()
		var q1: PackedVector4Array = PackedVector4Array()
		var q2: PackedVector4Array = PackedVector4Array()
		for x: int in GRID:
			var za: int = s.zones[zr * s.zw + cx[x * 2]]
			var zb: int = s.zones[zr * s.zw + cx[x * 2 + 1]]
			var a: PackedVector4Array = _kind_values_of(s, za, kind_cache)
			if za == zb:
				q0.append(a[0])
				q1.append(a[1])
				q2.append(a[2])
				continue
			var b: PackedVector4Array = _kind_values_of(s, zb, kind_cache)
			var t: float = wx[x]
			q0.append(a[0].lerp(b[0], t))
			q1.append(a[1].lerp(b[1], t))
			q2.append(a[2].lerp(b[2], t))
		zone_rows[zr] = [q0, q1, q2]
	#Every row starts from its two zone rows eased by its wy (fog layer before and after the gain), built once per
	#Every row starts from its two zone rows eased by its wy (fog layer before and after the gain), built once per
	#distinct pair and weight.
	var plain_rows: Dictionary = {}
	var rows: Array = []
	for y: int in GRID:
		var ra: Array = zone_rows[cy[y * 2]]
		var rb: Array = zone_rows[cy[y * 2 + 1]]
		#Two zone rows with the same values ease to those values at any weight.
		var same: bool = ra[0] == rb[0] and ra[1] == rb[1] and ra[2] == rb[2]
		var key: Vector3 = Vector3(cy[y * 2], cy[y * 2], 0.0) if same else Vector3(cy[y * 2], cy[y * 2 + 1], wy[y])
		if not plain_rows.has(key):
			var a0: PackedVector4Array = ra[0]
			var a1: PackedVector4Array = ra[1]
			var a2: PackedVector4Array = ra[2]
			var b0: PackedVector4Array = rb[0]
			var b1: PackedVector4Array = rb[1]
			var b2: PackedVector4Array = rb[2]
			var t: float = wy[y]
			var p0: PackedVector4Array = PackedVector4Array()
			var p1: PackedVector4Array = PackedVector4Array()
			var p2: PackedVector4Array = PackedVector4Array()
			var p2g: PackedVector4Array = PackedVector4Array()
			p0.resize(GRID)
			p1.resize(GRID)
			p2.resize(GRID)
			p2g.resize(GRID)
			for x: int in GRID:
				p0[x] = a0[x].lerp(b0[x], t)
				p1[x] = a1[x].lerp(b1[x], t)
				p2[x] = a2[x].lerp(b2[x], t)
				p2g[x] = p2[x] * fog_gain
			plain_rows[key] = [p0, p1, p2, p2g]
		rows.append(plain_rows[key])
	_plain_key = pkey
	_plain_out = [at_x, at_y, rows]
	return _plain_out

#Grid values of grid_values from its packed storms and patch snapshots.
static func _grid_build(s: MapWeatherSim, box_rect: Rect2, gain: float, mix: MapStormKindMix,
		centres: PackedVector2Array, radii: PackedFloat64Array, amps: PackedFloat64Array, extents: PackedFloat64Array,
		aspects: PackedFloat64Array, turns: PackedFloat64Array, edges: PackedFloat64Array, charges: PackedFloat64Array,
		cores: PackedInt32Array, snaps: Array[Dictionary], storm_key: PackedFloat64Array,
		patch_key: PackedFloat64Array) -> PackedVector4Array:
	var cols: PackedByteArray = PackedByteArray()
	cols.resize(GRID)
	var pl: Array = _patch_layer(snaps, box_rect, patch_key)
	var clear_v: PackedVector4Array = full_values(MapAtmosphere.CLEAR) if not snaps.is_empty() else []
	#Per patch kind slot: the kind's full values less the clear ones, layers 0 to 2.
	var deltas: Array[PackedVector4Array] = []
	var hush: PackedByteArray = PackedByteArray()
	for k: StringName in pl[0]:
		var full: PackedVector4Array = full_values(k)
		deltas.append(PackedVector4Array([full[0] - clear_v[0], full[1] - clear_v[1], full[2] - clear_v[2]]))
		hush.append(1 if hushes(k) else 0)
	var row_best: PackedFloat32Array = PackedFloat32Array()
	row_best.resize(GRID)
	var row_slot: PackedInt32Array = PackedInt32Array()
	row_slot.resize(GRID)
	var pg: Array = _plain_grid(s, box_rect, gain)
	var at_x: PackedFloat32Array = pg[0]
	var at_y: PackedFloat32Array = pg[1]
	var plains: Array = pg[2]
	var layer: Array = _storm_layer(s, box_rect, mix, centres, radii, amps, extents, aspects, turns, edges, charges, cores,
		storm_key)
	var l_hit: PackedByteArray = layer[0]
	var l_s: PackedFloat32Array = layer[1]
	var l_w: PackedFloat32Array = layer[2]
	var l_v: PackedVector4Array = layer[3]
	var h_best: PackedFloat32Array = pl[1]
	var h_slot: PackedInt32Array = pl[2]
	var p_lo: PackedInt32Array = pl[3]
	var p_hi: PackedInt32Array = pl[4]
	var fog_gain: Vector4 = Vector4(gain, 1.0, 1.0, 1.0)
	var cv0: Vector4 = clear_v[0] if not clear_v.is_empty() else Vector4.ZERO
	var cv1: Vector4 = clear_v[1] if not clear_v.is_empty() else Vector4.ZERO
	var cv2: Vector4 = clear_v[2] if not clear_v.is_empty() else Vector4.ZERO
	var out: PackedVector4Array = PackedVector4Array()
	var out1: PackedVector4Array = PackedVector4Array()
	var out2: PackedVector4Array = PackedVector4Array()
	for y: int in GRID:
		var plain: Array = plains[y]
		var lo: int = GRID
		var hi: int = -1
		if not p_lo.is_empty():
			var b0: int = y >> 1
			var b1: int = b0 + (y & 1)
			lo = mini(p_lo[b0], p_lo[b1])
			hi = maxi(p_hi[b0], p_hi[b1])
		var c0: int = y * GRID
		var stormy: bool = l_hit[GRID * GRID + y] != 0
		if not stormy and hi < lo:
			out.append_array(plain[0])
			out1.append_array(plain[1])
			out2.append_array(plain[3])
			continue
		var r0: PackedVector4Array = (plain[0] as PackedVector4Array).duplicate()
		var r1: PackedVector4Array = (plain[1] as PackedVector4Array).duplicate()
		var r2: PackedVector4Array = (plain[3] as PackedVector4Array).duplicate()
		var z2: PackedVector4Array = plain[2]
		if lo <= hi:
			_patch_ease(h_best, h_slot, (y >> 1) * GRID + lo, GRID, y & 1 == 1, row_best, row_slot, lo, hi - lo + 1)
		if not stormy:
			for x: int in range(lo, hi + 1):
				var sp0: float = row_best[x]
				if sp0 <= 0.0:
					continue
				var pd: PackedVector4Array = deltas[row_slot[x]]
				var e0: float = smoothstep(0.0, PATCH_EASE, sp0)
				var v0: Vector4 = r0[x].lerp(cv0 + pd[0] * sp0, e0)
				r0[x] = v0 if hush[row_slot[x]] != 0 else r0[x].max(v0)
				r1[x] = r1[x].lerp(cv1 + pd[1] * sp0, e0)
				r2[x] = z2[x].lerp(cv2 + pd[2] * sp0, e0) * fog_gain
			out.append_array(r0)
			out1.append_array(r1)
			out2.append_array(r2)
			continue
		#Columns a storm reaches (bit 1) or a patch reaches (bit 2).
		cols.fill(0)
		for x: int in GRID:
			cols[x] = l_hit[c0 + x]
		for x: int in range(lo, hi + 1):
			cols[x] |= 2
		for x: int in GRID:
			if cols[x] == 0:
				continue
			if cols[x] == 2:
				var sp1: float = row_best[x]
				if sp1 > 0.0:
					var pe: PackedVector4Array = deltas[row_slot[x]]
					var e1: float = smoothstep(0.0, PATCH_EASE, sp1)
					var v1: Vector4 = r0[x].lerp(cv0 + pe[0] * sp1, e1)
					r0[x] = v1 if hush[row_slot[x]] != 0 else r0[x].max(v1)
					r1[x] = r1[x].lerp(cv1 + pe[1] * sp1, e1)
					r2[x] = z2[x].lerp(cv2 + pe[2] * sp1, e1) * fog_gain
				continue
			var c: int = c0 + x
			var zv2: Vector4 = z2[x]
			var sp: float = 0.0
			if cols[x] & 2 and row_best[x] > 0.0:
				sp = _patch_share(row_best[x], l_s[c])
			if sp > 0.0:
				var dv: PackedVector4Array = deltas[row_slot[x]]
				var e: float = smoothstep(0.0, PATCH_EASE, sp)
				var v2: Vector4 = r0[x].lerp(cv0 + dv[0] * sp, e)
				r0[x] = v2 if hush[row_slot[x]] != 0 else r0[x].max(v2)
				r1[x] = r1[x].lerp(cv1 + dv[1] * sp, e)
				zv2 = zv2.lerp(cv2 + dv[2] * sp, e)
				r2[x] = zv2 * fog_gain
			var w: float = l_w[c]
			if w <= 0.0:
				continue
			var j3: int = c * LAYERS
			var keep: float = 1.0 - w
			r0[x] = r0[x] * keep + l_v[j3]
			r1[x] = r1[x] * keep + l_v[j3 + 1]
			r2[x] = (zv2 * keep + l_v[j3 + 2]) * fog_gain
		out.append_array(r0)
		out1.append_array(r1)
		out2.append_array(r2)
	out.append_array(out1)
	out.append_array(out2)
	return out


#[kinds, h_best, h_slot, p_lo, p_hi] of the patch snapshots over a GRID over box_rect: patch strengths and kind slots
#(indices into kinds) on the lattice, eased across the columns into h_best and h_slot, LATTICE rows of GRID, and per
#lattice row the first and last grid column with a strength over 0. Empty arrays when there are no snapshots. Kept
#for equal patch keys; a build with no snapshots leaves the kept layer in place.
static func _patch_layer(snaps: Array[Dictionary], box_rect: Rect2, key: PackedFloat64Array) -> Array:
	if snaps.is_empty():
		return [[], PackedFloat32Array(), PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
	if key == _patch_key:
		return _patch_out
	var pk: Dictionary = _pack_snaps(snaps)
	var p_best: PackedFloat32Array = PackedFloat32Array()
	var p_slot: PackedInt32Array = PackedInt32Array()
	var h_best: PackedFloat32Array = PackedFloat32Array()
	var h_slot: PackedInt32Array = PackedInt32Array()
	var p_lo: PackedInt32Array = PackedInt32Array()
	var p_hi: PackedInt32Array = PackedInt32Array()
	if not snaps.is_empty():
		var cell: float = box_rect.size.x / GRID
		var lx: PackedFloat32Array = PackedFloat32Array()
		for a: int in LATTICE:
			lx.append(box_rect.position.x + (2 * a + 0.5) * cell)
		var nb: PackedFloat32Array = PackedFloat32Array()
		nb.resize(LATTICE)
		var ns: PackedInt32Array = PackedInt32Array()
		ns.resize(LATTICE)
		var idx: PackedInt32Array = PackedInt32Array()
		var p_any: PackedByteArray = PackedByteArray()
		p_any.resize(LATTICE)
		p_lo.resize(LATTICE)
		p_lo.fill(GRID)
		p_hi.resize(LATTICE)
		p_hi.fill(-1)
		var p_at: PackedVector2Array = pk["at"]
		var p_ext: PackedFloat32Array = pk["ext"]
		for b: int in LATTICE:
			var ly: float = box_rect.position.y + (2 * b + 0.5) * cell
			idx.resize(0)
			for j: int in snaps.size():
				if absf(p_at[j].y - ly) < p_ext[j]:
					idx.append(j)
			nb.fill(0.0)
			ns.fill(-1)
			if not idx.is_empty():
				_patch_row(pk, idx, lx, ly, nb, ns)
				p_any[b] = 1
			p_best.append_array(nb)
			p_slot.append_array(ns)
		h_best.resize(LATTICE * GRID)
		h_slot.resize(LATTICE * GRID)
		h_slot.fill(-1)
		for b: int in LATTICE:
			if p_any[b] == 0:
				continue
			for x: int in GRID:
				var a: int = b * LATTICE + (x >> 1)
				var o: int = b * GRID + x
				var va: float = p_best[a]
				var vb: float = p_best[a + 1] if x & 1 else va
				if va <= 0.0 and vb <= 0.0:
					continue
				h_best[o] = (va + vb) * 0.5
				h_slot[o] = p_slot[a] if va >= vb else p_slot[a + 1]
				p_lo[b] = mini(p_lo[b], x)
				p_hi[b] = maxi(p_hi[b], x)
	_patch_key = key
	_patch_out = [pk["kinds"], h_best, h_slot, p_lo, p_hi]
	return _patch_out


#[zone a, zone b, weight] along one axis at world coordinate v: the zones whose centres bracket v among count zones,
#and b's smoothstep share; past the outer centres both are the outer zone.
static func zone_span(v: float, count: int) -> Array:
	var u: float = v / ZONE_PX - 0.5
	var i: int = floori(u)
	var last: int = maxi(count - 1, 0)
	return [clampi(i, 0, last), clampi(i + 1, 0, last), smoothstep(0.0, 1.0, u - i)]


#Full layer values of the climate table kind at index id, cached in kind_cache by id.
static func _kind_values_of(s: MapWeatherSim, id: int, kind_cache: Dictionary) -> PackedVector4Array:
	if not kind_cache.has(id):
		kind_cache[id] = full_values(s.climate.table.kind_ids[id])
	return kind_cache[id]


#Centre weight of a frame sample at screen position (sx, sy), each -1..1.
static func frame_weight(sx: float, sy: float) -> float:
	var d: float = clampf(Vector2(sx, sy).length() / sqrt(2.0), 0.0, 1.0)
	return lerpf(1.0, EDGE_WEIGHT, d * d)


#[points, weights] of a FRAME_GRID laid over rect, top row at rect's top; stands in for the view in tests.
static func frame_grid(rect: Rect2) -> Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var ws: PackedFloat32Array = PackedFloat32Array()
	for y: int in FRAME_GRID.y:
		for x: int in FRAME_GRID.x:
			var u: Vector2 = Vector2((float(x) + 0.5) / FRAME_GRID.x, (float(y) + 0.5) / FRAME_GRID.y)
			pts.append(rect.position + u * rect.size)
			ws.append(frame_weight(u.x * 2.0 - 1.0, 1.0 - u.y * 2.0))
	return [pts, ws]


#[points, weights] where a FRAME_GRID of view rays meets the ground at the camera target; misses drop.
static func frame_samples(cam: MapCamera) -> Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var ws: PackedFloat32Array = PackedFloat32Array()
	var view: Vector2 = Vector2(MapConst.RENDER_SIZE)
	if cam.is_inside_tree():
		view = cam.get_viewport().get_visible_rect().size
	var ty: float = tan(deg_to_rad(MapConst.CAM_FOV) * 0.5)
	var tx: float = ty * view.x / maxf(view.y, 1.0)
	var eye: Vector3 = cam.global_position
	var b: Basis = cam.global_transform.basis
	var ground: float = cam.ground_y(cam.target())
	for y: int in FRAME_GRID.y:
		for x: int in FRAME_GRID.x:
			var sx: float = lerpf(-1.0, 1.0, (float(x) + 0.5) / FRAME_GRID.x)
			var sy: float = lerpf(1.0, -1.0, (float(y) + 0.5) / FRAME_GRID.y)
			var hit: Variant = MapCurve.ray_hit(eye, MapCamera.view_ray(b, sx * tx, sy * ty).normalized(), ground)
			if hit != null:
				pts.append(hit as Vector2)
				ws.append(frame_weight(sx, sy))
	return [pts, ws]


#Frame look over points with weights: {look (weighted mean), peak (Vector3 rain, snow, dust maxima), peak_cloud,
#peak_fog (fog density maximum), peak_shimmer and peak_pollen (their maxima), kind (the kind with the largest weight),
#system (id of the system with the largest share, -1 when none reaches OVER_SHARE), share (system id -> 0..1 weighted
#share of the frame), strikes (Array of {pos, rate, system, r}: each stormy point's flash rate times its weight share,
#the system that reaches it or -1, and the strike light radius there)}; empty without points. Points of a system under
#OVER_SHARE leave the strikes and the look's flash rate to MapCloudLightning.
static func frame_look(s: MapWeatherSim, points: PackedVector2Array, weights: PackedFloat32Array, now: int) -> Dictionary:
	if s == null or points.is_empty():
		return {}
	var snaps: Array[Dictionary] = []
	var area: Rect2 = Rect2(points[0], Vector2.ZERO)
	for p: Vector2 in points:
		area = area.expand(p)
	if s.atmo != null:
		snaps = s.atmo.patches_in(area, now)
	var cell: float = maxf(maxf(area.size.x, area.size.y) / FRAME_GRID.x / LOOK_CELL_DIV, 1.0)
	var key: PackedFloat64Array = _key_head(s, cell)
	key.append_array([hash(points), hash(weights)])
	for sys: Dictionary in s.systems:
		var e: float = s.extent(sys, now)
		var c: Vector2 = s.centre_at(sys, now)
		if area.grow(e).has_point(c):
			_key_storm(key, cell, c, s.r_at(sys, now), e, s.i_at(sys, now), s.turn_at(sys, now),
				float((sys["shape"] as Vector3).x), MapWeatherSim.edge_phase(sys), float(sys["charge"]), s.core_class(sys))
			key.append_array([int(sys["id"]), hash(sys["kind"])])
	_key_snaps(key, cell, snaps)
	if key == _look_key:
		return _look_out.duplicate(true)
	var built: Dictionary = _frame_build(s, points, weights, now, snaps)
	_look_key = key
	_look_out = built.duplicate(true)
	return built


#Frame look of frame_look over its patch snapshots.
static func _frame_build(s: MapWeatherSim, points: PackedVector2Array, weights: PackedFloat32Array, now: int,
		snaps: Array[Dictionary]) -> Dictionary:
	var acc: Dictionary = {}
	var total: float = 0.0
	var peak: Vector3 = Vector3.ZERO
	var peak_cloud: float = 0.0
	var peak_fog: float = 0.0
	var peak_shimmer: float = 0.0
	var peak_pollen: float = 0.0
	var by_kind: Dictionary = {}
	var share: Dictionary = {}
	var strikes: Array = []
	var zones: Dictionary = {}
	for i: int in points.size():
		var wt: float = weights[i] if i < weights.size() else 1.0
		if wt <= 0.0:
			continue
		var pl: Dictionary = point_look(s, points[i], now, zones, MapAtmoSim.point_of(snaps, points[i]))
		var look: Dictionary = pl["look"]
		total += wt
		acc = look.duplicate() if acc.is_empty() else MapWeatherKinds.lerp_look(acc, look, wt / total)
		peak = peak.max(Vector3(float(look.get("rain", 0.0)), float(look.get("snow", 0.0)), float(look.get("dust", 0.0))))
		peak_cloud = maxf(peak_cloud, float(look.get("cloud", 0.0)))
		peak_fog = maxf(peak_fog, (look.get("fog", Vector4.ZERO) as Vector4).w)
		peak_shimmer = maxf(peak_shimmer, float(look.get("shimmer", 0.0)))
		peak_pollen = maxf(peak_pollen, float(look.get("pollen", 0.0)))
		var w: float = float(pl["w"])
		by_kind[pl["base"]] = float(by_kind.get(pl["base"], 0.0)) + wt * (1.0 - w)
		if int(pl["system"]) >= 0:
			by_kind[pl["storm_kind"]] = float(by_kind.get(pl["storm_kind"], 0.0)) + wt * w
			share[int(pl["system"])] = float(share.get(int(pl["system"]), 0.0)) + wt * w
		var rate: float = float(look.get("flash_rate", 0.0))
		if rate > 0.0:
			strikes.append({"pos": points[i], "rate": rate * wt, "system": int(pl["system"]) if w > 0.0 else -1,
				"r": MapLightning.radius_for(float(pl["r"]) if w >= 0.5 else 0.0)})
	if total <= 0.0:
		return {}
	var kind: StringName = MapAtmosphere.CLEAR
	var kind_w: float = -1.0
	for k: StringName in by_kind:
		if float(by_kind[k]) > kind_w:
			kind_w = float(by_kind[k])
			kind = k
	var system: int = -1
	var sys_share: float = OVER_SHARE
	for id: int in share:
		share[id] = float(share[id]) / total
		if float(share[id]) >= sys_share:
			sys_share = float(share[id])
			system = id
	var kept: Array = []
	var flashes: float = 0.0
	for st: Dictionary in strikes:
		var id: int = int(st["system"])
		if id >= 0 and float(share.get(id, 0.0)) < OVER_SHARE:
			continue
		st["rate"] = float(st["rate"]) / total
		flashes += float(st["rate"])
		kept.append(st)
	acc["flash_rate"] = flashes
	acc["name"] = MapAtmosphere.kinds().profile(kind).get("name", acc.get("name", ""))
	return {"look": acc, "peak": peak, "peak_cloud": peak_cloud, "peak_fog": peak_fog, "peak_shimmer": peak_shimmer,
		"peak_pollen": peak_pollen, "kind": kind, "system": system, "share": share, "strikes": kept}

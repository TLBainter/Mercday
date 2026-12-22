class_name GuildHall
extends Node3D

#The drawn guild hall: one body and one roof mesh per piece (each built part, each bedroom, the corridors and the
#grounds) on the placed reserve. A piece rebuilds only when its signature changes; a part under construction shows
#its target level inside a scaffold. The renovation stage picks the kit style through KITS.

const NODE_NAME: String = "GuildHall"
const SHADER: Shader = preload("res://Scripts/Map/Shaders/map_guild.gdshader")
const RESERVE: Rect2i = Rect2i(0, 0, 27, 30)
const PLAZA: Rect2i = Rect2i(22, 15, 5, 7)
const KEY_HALLS: String = "halls"
const KEY_GROUNDS: String = "grounds"
const BED_PREFIX: String = "bed:"
#World units the meshes stand above the reserve floor.
const LIFT: float = 0.05
const HIGHLIGHT: StringName = &"highlight"
#Kit style per renovation stage; a stage without its own style draws with the nearest one, the lower on a tie.
const KITS: Dictionary = {0: preload("res://Scripts/Map/Guild/GuildKitPoor.gd"),
	1: preload("res://Scripts/Map/Guild/GuildKitAverage.gd"), 2: preload("res://Scripts/Map/Guild/GuildKitModern.gd"),
	3: preload("res://Scripts/Map/Guild/GuildKitGilded.gd")}

static var _styles: Dictionary = {}

#Set by attach; every change marks it dirty so the map redraws.
var gate: MapRenderGate = null

var _material: ShaderMaterial = null
var _roof_material: ShaderMaterial = null
var _sigs: Dictionary = {}
var _lit: StringName = &""
var _roof_fade: float = 0.0


#Adds the hall beside the map camera of view, once; returns it, or null when view has no camera yet.
static func attach(view: MapView) -> GuildHall:
	var camera: MapCamera = view.camera() if view != null else null
	if camera == null or camera.get_parent() == null:
		return null
	var parent: Node = camera.get_parent()
	var found: GuildHall = parent.get_node_or_null(NODE_NAME) as GuildHall
	if found != null:
		return found
	var out: GuildHall = GuildHall.new()
	out.name = NODE_NAME
	out.gate = view.gate()
	parent.add_child(out)
	GuildZoom.attach(view, out)
	GuildWalkers.attach(view)
	return out


#Level part id shows: the target level while it is under construction.
static func shown_level(id: StringName) -> int:
	var lv: int = GuildBuild.level(id)
	if GuildBuild.is_busy(id):
		lv = maxi(lv, int(GuildBuild.job(id).get("to", lv)))
	return lv


static func _standing(id: StringName) -> bool:
	return GuildBuild.is_built(id) or GuildBuild.is_busy(id)


#Piece key -> {kind, level, rects (tile rects the piece stays inside), patios, scaffold}, from the build state; the
#grounds also carry gaps (GuildKitCommon.fence_gaps form). A base part draws at kit level 1 from its level 0.
static func specs() -> Dictionary:
	var out: Dictionary = {}
	var renovating: bool = GuildBuild.is_busy(GuildBuild.KEY_RENOVATE)
	for key: Variant in GuildBuild.parts():
		var id: StringName = key as StringName
		if id in GuildBuild.UNCOUNTED:
			continue
		var p: GuildPartData = GuildBuild.part(id)
		var lv: int = shown_level(id)
		if p == null or (lv < 1 and not GuildBuild.BASE_PARTS.has(id)):
			continue
		var patios: Array[Rect2i] = []
		if id == &"tavern" and lv >= 3:
			patios = p.level_row(3).get("rects", patios) as Array[Rect2i]
		var shown: int = lv + 1 if GuildBuild.BASE_PARTS.has(id) else lv
		out[String(id)] = {"kind": String(id), "level": shown, "rects": p.rects_at(lv), "patios": patios,
			"scaffold": renovating or GuildBuild.is_busy(id)}
	var beds: GuildPartData = GuildBuild.part(GuildBuild.KEY_BEDS)
	var n: int = shown_level(GuildBuild.KEY_BEDS)
	var slots: Array[Rect2i] = beds.rects_at(beds.max_level) if beds != null else []
	var bed_rects: Array[Rect2i] = []
	for i: int in mini(n, slots.size()):
		var newest: bool = GuildBuild.is_busy(GuildBuild.KEY_BEDS) and i == n - 1
		var busy: bool = renovating or newest or GuildBuild.is_busy(GuildBuild.KEY_BED_QUALITY)
		var r: Array[Rect2i] = [slots[i]]
		out[BED_PREFIX + str(i + 1)] = {"kind": "bed", "level": maxi(1, GuildBuild.bed_quality()), "rects": r,
			"patios": _none(), "scaffold": busy}
		bed_rects.append(slots[i])
	var halls: Array[Rect2i] = hall_rects(bed_rects)
	if not halls.is_empty():
		out[KEY_HALLS] = {"kind": KEY_HALLS, "level": 1, "rects": halls, "patios": _none(), "scaffold": false}
	var grounds: Array[Rect2i] = [RESERVE]
	#One fence gate per built exit path and one where the laid rail branch leaves; with neither the fence is closed.
	var gates: Array = GuildPaths.fence_gates(GuildHallState.paths(), GuildHallState.link())
	out[KEY_GROUNDS] = {"kind": KEY_GROUNDS, "level": 1, "rects": grounds, "patios": _none(), "scaffold": false,
		"gaps": GuildKitCommon.fence_gaps(gates)}
	return out


#Corridor tile rects joining the built parts and bedrooms.
static func hall_rects(bed_rects: Array[Rect2i]) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	if _standing(GuildBuild.PART_TELEPORT) and _standing(&"library"):
		out.append(Rect2i(23, 8, 1, 1))
	if _standing(GuildBuild.PART_STATION) or _standing(GuildBuild.PART_STABLES) or _standing(GuildBuild.PART_SKYDOCKS):
		out.append(Rect2i(7, 6, 10, 1))
	if _standing(GuildBuild.PART_BARRACKS):
		out.append(Rect2i(7, 8, 2, 4))
	if not bed_rects.is_empty():
		var y0: int = 20 if GuildBuild.level(&"tavern") >= 2 else 18
		out.append(Rect2i(13, y0, 1, 25 - y0))
		var xa: int = 13
		var xb: int = 14
		for r: Rect2i in bed_rects:
			xa = mini(xa, r.position.x)
			xb = maxi(xb, r.end.x)
		out.append(Rect2i(xa, 25, xb - xa, 1))
	return out


static func _none() -> Array[Rect2i]:
	return []


static func units(rects: Array[Rect2i]) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for r: Rect2i in rects:
		out.append(GuildKitCommon.rect_units(r))
	return out


#Kit style of renovation stage stage.
static func style_for(stage: int) -> GuildKitStyle:
	var best: int = -1
	for k: Variant in KITS:
		var s: int = int(k)
		if best < 0 or absi(s - stage) < absi(best - stage) or (absi(s - stage) == absi(best - stage) and s < best):
			best = s
	if not _styles.has(best):
		_styles[best] = (KITS[best] as GDScript).new()
	return _styles[best] as GuildKitStyle


#World y of the hall floor: the middle of the reserve levels, never below the terrain patch floor.
static func floor_y() -> float:
	var lv: int = (GuildHallState.level_lo() + GuildHallState.level_hi() + 1) >> 1
	return MapSpace.level_to_y(maxi(MapTerrainPatch.MIN_LEVEL, lv))


#The kit holding the body and roof quads of the piece key described by spec.
static func build(key: String, spec: Dictionary) -> GuildKitCommon:
	var kit: GuildKitCommon = GuildKitCommon.new(style_for(GuildBuild.stage()))
	var kind: String = str(spec["kind"])
	var rects: Array[Rect2] = units(spec["rects"] as Array[Rect2i])
	var lv: int = int(spec["level"])
	match kind:
		"bed":
			kit.build_bed(rects[0], lv)
		KEY_HALLS:
			kit.build_halls(rects)
		KEY_GROUNDS:
			kit.build_grounds(rects[0], GuildKitCommon.rect_units(PLAZA), spec.get("gaps", {}) as Dictionary)
		_:
			kit.build_part(kind, lv, rects, units(spec["patios"] as Array[Rect2i]))
	if bool(spec["scaffold"]) and not rects.is_empty():
		var wrap: Rect2 = rects[0]
		if kind == "tavern" and lv >= 2 and rects.size() > 1:
			wrap = wrap.merge(rects[1])
		kit.scaffold(wrap, kit.height_of(kind, lv), key)
	return kit


func _ready() -> void:
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"front_drop_y", GuildKitCommon.FRONT_DROP * GuildKitCommon.SY)
	_roof_material = ShaderMaterial.new()
	_roof_material.shader = SHADER
	_roof_material.set_shader_parameter(&"roof_layer", true)
	GuildHallState.changed_hooks.append(refresh)
	GuildBuild.changed_hooks.append(refresh)
	refresh()
	var marker: GuildHallMarker = get_parent().get_node_or_null(GuildHallMarker.NODE_NAME) as GuildHallMarker
	if marker != null:
		marker.refresh()


func _exit_tree() -> void:
	GuildHallState.changed_hooks.erase(refresh)
	GuildBuild.changed_hooks.erase(refresh)


#Tints every piece of part id; bedroom ids tint every bedroom; an empty id clears it.
func highlight(id: StringName) -> void:
	_lit = id
	for child: Node in get_children():
		var mi: MeshInstance3D = child as MeshInstance3D
		if mi != null:
			mi.set_instance_shader_parameter(HIGHLIGHT, 1.0 if _matches(str(mi.get_meta(&"piece", ""))) else 0.0)
	_mark()


func lit() -> StringName:
	return _lit


#Fades the roofs out and drops the front walls by f 0..1; roofs hide outright at 1.
func set_roof_fade(f: float) -> void:
	f = clampf(f, 0.0, 1.0)
	if f == _roof_fade:
		return
	_roof_fade = f
	_material.set_shader_parameter(&"roof_fade", f)
	_roof_material.set_shader_parameter(&"roof_fade", f)
	for child: Node in get_children():
		if child.has_meta(&"roof"):
			(child as Node3D).visible = f < 1.0
	_mark()


func roof_fade() -> float:
	return _roof_fade


#Piece key -> body plus roof vertex count of the drawn pieces.
func vertex_counts() -> Dictionary:
	var out: Dictionary = {}
	for child: Node in get_children():
		var mi: MeshInstance3D = child as MeshInstance3D
		if mi == null:
			continue
		var key: String = str(mi.get_meta(&"piece", ""))
		out[key] = int(out.get(key, 0)) + int(mi.get_meta(&"verts", 0))
	return out


func refresh() -> void:
	_mark()
	if not GuildHallState.is_placed():
		for child: Node in get_children():
			remove_child(child)
			child.queue_free()
		_sigs.clear()
		return
	position = MapSpace.img_to_world(Vector2(GuildHallState.origin()), floor_y() + LIFT)
	_material.set_shader_parameter(&"lift_group", GuildHallState.group_id())
	_roof_material.set_shader_parameter(&"lift_group", GuildHallState.group_id())
	var all: Dictionary = specs()
	for key: Variant in _sigs.keys():
		if not all.has(key):
			_drop(str(key))
	for key: Variant in all:
		var k: String = str(key)
		var sig: String = var_to_str(all[key]) + "|" + str(GuildBuild.stage())
		if _sigs.get(k, "") == sig:
			continue
		_drop(k)
		_sigs[k] = sig
		var kit: GuildKitCommon = build(k, all[key])
		_add(k, "body", kit.body)
		_add(k, "roof", kit.roof)


func _add(key: String, part: String, buf: GuildKitCommon.Buf) -> void:
	if buf.vertex_count() == 0:
		return
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = key.replace(":", "_") + "_" + part
	mi.mesh = buf.mesh()
	mi.material_override = _material
	if part == "roof":
		mi.material_override = _roof_material
		mi.set_meta(&"roof", true)
		mi.visible = _roof_fade < 1.0
	mi.set_meta(&"piece", key)
	mi.set_meta(&"verts", buf.vertex_count())
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = MapConst.CURVE_CULL_MARGIN
	add_child(mi)
	mi.set_instance_shader_parameter(HIGHLIGHT, 1.0 if _matches(key) else 0.0)


func _drop(key: String) -> void:
	_sigs.erase(key)
	for child: Node in get_children():
		if str(child.get_meta(&"piece", "")) == key:
			remove_child(child)
			child.queue_free()


func _matches(key: String) -> bool:
	if _lit == &"":
		return false
	if key == String(_lit):
		return true
	if key.begins_with(BED_PREFIX):
		return _lit == GuildBuild.KEY_BEDS or _lit == GuildBuild.KEY_BED_QUALITY
	return key == String(_lit)


func _mark() -> void:
	if gate != null and is_instance_valid(gate):
		gate.mark_dirty()

class_name GuildAutoPlace
extends RefCounted

#Picks the default hall site for a nation: deterministic for a seed. Rungs, tried in order:
#0 reserves of the area nearest the anchor, 1 reserves of the other areas, 2 the first passing reserve without a rail
#link, 3 any passing reserve on an 8 px lattice around the anchor, 4 the centre of the largest area (fallback).
#Only the first RAIL_TRIES passing reserves get a rail plan, so a pick costs at most that many plans.

const RUNG_NEAREST: int = 0
const RUNG_OTHER: int = 1
const RUNG_NO_RAIL: int = 2
const RUNG_LATTICE: int = 3
const RUNG_FALLBACK: int = 4
const TRIES_PER_AREA: int = 16
const RAIL_TRIES: int = 3
const LATTICE_PX: int = 8
const LATTICE_RANGE_PX: int = 640

#Called with a site dictionary; returns a dictionary with an ok flag. Unset means every site has a rail link.
static var rail_planner: Callable = GuildRailLink.plan


#{ok, origin, img, lo, hi, nation, group, rung, fallback}; anchor defaults to the home settlement label.
static func pick(nation: int, seed_value: int, anchor: Vector2 = Vector2.ZERO, layers: Dictionary = {}) -> Dictionary:
	var from: Vector2 = anchor if anchor != Vector2.ZERO else LocationPoint.home().img_px
	var areas: Array[Dictionary] = GuildSites.areas(nation)
	areas.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return Vector2(a["centre"]).distance_squared_to(from) < Vector2(b["centre"]).distance_squared_to(from))
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var rail_left: int = RAIL_TRIES
	var first: Dictionary = {}
	for a: int in areas.size():
		var origins: Array = _shuffled(areas[a]["origins"] as Array, rng)
		for k: int in mini(TRIES_PER_AREA, origins.size()):
			var site: Dictionary = _site(origins[k] as Vector2i, layers)
			if site.is_empty():
				continue
			if not rail_planner.is_valid():
				return _result(site, RUNG_NEAREST if a == 0 else RUNG_OTHER, false)
			if first.is_empty():
				first = site
			if _rail_ok(site):
				return _result(site, RUNG_NEAREST if a == 0 else RUNG_OTHER, false)
			rail_left -= 1
			if rail_left <= 0:
				return _result(first, RUNG_NO_RAIL, false)
	if not first.is_empty():
		return _result(first, RUNG_NO_RAIL, false)
	var near: Dictionary = _lattice(nation, from, layers)
	if not near.is_empty():
		return _result(near, RUNG_LATTICE, false)
	return _fallback(nation, areas, from, layers)


static func _shuffled(list: Array, rng: RandomNumberGenerator) -> Array:
	var out: Array = list.duplicate()
	for i: int in range(out.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: Variant = out[i]
		out[i] = out[j]
		out[j] = t
	return out


static func _lattice(nation: int, from: Vector2, layers: Dictionary) -> Dictionary:
	var base: Vector2i = Vector2i(from) - GuildSites.RESERVE_CENTRE
	base = Vector2i(roundi(base.x / float(LATTICE_PX)) * LATTICE_PX, roundi(base.y / float(LATTICE_PX)) * LATTICE_PX)
	for ring: int in range(0, LATTICE_RANGE_PX / LATTICE_PX + 1):
		for dy: int in range(-ring, ring + 1):
			for dx: int in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				var site: Dictionary = _site(base + Vector2i(dx, dy) * LATTICE_PX, layers)
				if not site.is_empty() and int(site["nation"]) == nation:
					return site
	return {}


static func _fallback(nation: int, areas: Array, from: Vector2, layers: Dictionary) -> Dictionary:
	var origin: Vector2i = Vector2i(from) - GuildSites.RESERVE_CENTRE
	var best: int = -1
	for a: Dictionary in areas:
		if int(a["count"]) > best:
			best = int(a["count"])
			origin = a["centre"]
	push_warning("GuildAutoPlace: no clear reserve in nation %d, using %s" % [nation, origin])
	var info: Dictionary = GuildSiteCheck.check(origin, layers)
	var site: Dictionary = {"origin": origin, "img": GuildSites.label_point(origin), "lo": int(info["lo"]),
		"hi": int(info["hi"]), "nation": nation, "group": int(info["group"])}
	return _result(site, RUNG_FALLBACK, true)


#A site dictionary for a reserve that passes the check; empty otherwise.
static func _site(origin: Vector2i, layers: Dictionary) -> Dictionary:
	var info: Dictionary = GuildSiteCheck.check(origin, layers)
	if not bool(info["ok"]):
		return {}
	return {"origin": origin, "img": GuildSites.label_point(origin), "lo": int(info["lo"]), "hi": int(info["hi"]),
		"nation": int(info["nation"]), "group": int(info["group"])}


static func _rail_ok(site: Dictionary) -> bool:
	var plan: Variant = rail_planner.call(site)
	return plan is Dictionary and bool((plan as Dictionary).get("ok", false))


static func _result(site: Dictionary, rung: int, fallback: bool) -> Dictionary:
	var out: Dictionary = site.duplicate()
	out["ok"] = true
	out["rung"] = rung
	out["fallback"] = fallback
	return out

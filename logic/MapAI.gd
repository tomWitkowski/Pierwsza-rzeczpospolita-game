class_name MapAI
extends RefCounted
## Proste AI oddziałów na mapie strategicznej: patrol wokół "domu", pościg za
## graczem, ucieczka przed silniejszym. Czysta logika na słownikach; ruch po
## siatce nawigacji robi scena (MapParty.gd). `cfg` = battle.json -> map_parties.


## Nowa banda z szablonu. pos: Vector2 (x, z) na mapie.
static func make_party(template: Dictionary, id: int, pos: Vector2, rng: RandomNumberGenerator) -> Dictionary:
	var units := {}
	var spec: Dictionary = template.get("units", {})
	for uid in spec:
		var r: Array = spec[uid]
		var n := rng.randi_range(int(r[0]), int(r[1]))
		if n > 0:
			units[uid] = n
	if units.is_empty() and not spec.is_empty():
		units[spec.keys()[0]] = 1
	return { "id": id, "name": template.get("name", "Banda"), "faction": template.get("faction", "bandy"),
		"units": units, "x": pos.x, "z": pos.y, "home_x": pos.x, "home_z": pos.y,
		"mode": "roam", "tx": pos.x, "tz": pos.y }


static func size_of(p: Dictionary) -> int:
	var n := 0
	for uid in p.get("units", {}):
		n += int(p.units[uid])
	return n


## Tryb na teraz: "flee", "chase" albo "roam".
## player_safe: gracz w mieście lub tuż przy nim (bandy tam nie zaglądają).
## hostile: czy ten oddział jest wrogi graczowi (bandy zawsze, frakcje zależnie od stosunków).
static func decide(p: Dictionary, player_pos: Vector2, own_strength: float, player_strength: float,
		player_safe: bool, cfg: Dictionary, hostile := true) -> String:
	if not hostile:
		return "roam"
	var d := Vector2(p.x, p.z).distance_to(player_pos)
	var ratio := own_strength / maxf(player_strength, 0.01)
	if d < float(cfg.aggro_radius) and ratio < float(cfg.flee_strength_ratio):
		return "flee"
	if player_safe:
		return "roam"
	if d < float(cfg.aggro_radius):
		return "chase"
	if p.get("mode", "") == "chase" and d < float(cfg.give_up_radius):
		return "chase"
	return "roam"


## Punkt, do którego banda zmierza w danym trybie.
static func goal(p: Dictionary, mode: String, player_pos: Vector2, cfg: Dictionary, rng: RandomNumberGenerator) -> Vector2:
	var here := Vector2(p.x, p.z)
	match mode:
		"chase":
			return player_pos
		"flee":
			var away := (here - player_pos)
			away = away.normalized() if away.length() > 0.01 else Vector2.RIGHT
			return here + away * 6.0
		_:
			var t := Vector2(p.get("tx", p.x), p.get("tz", p.z))
			if here.distance_to(t) < 0.6:
				var home := Vector2(p.home_x, p.home_z)
				var a := rng.randf() * TAU
				var r := sqrt(rng.randf()) * float(cfg.roam_radius)
				t = home + Vector2(cos(a), sin(a)) * r
			return t


static func speed(mode: String, cfg: Dictionary) -> float:
	var s := float(cfg.speed_units_per_hour)
	if mode == "chase":
		s *= float(cfg.chase_speed_mult)
	elif mode == "flee":
		s *= float(cfg.flee_speed_mult)
	return s


## Czy gracz jest w "bezpiecznej" strefie (przy mieście, miasteczku albo twierdzy).
static func is_safe_spot(pos: Vector2, locations: Array, cfg: Dictionary) -> bool:
	var r := float(cfg.safe_radius_around_towns)
	for loc in locations:
		if loc.get("type", "") != "village" and pos.distance_to(Vector2(loc.x, loc.z)) < r:
			return true
	return false


## Miejsce narodzin nowej bandy: w pobliżu losowej wsi/miasteczka, daleko od gracza.
## is_land: Callable(x, z) -> bool. Zwraca null, gdy się nie udało.
static func pick_spawn(locations: Array, player_pos: Vector2, cfg: Dictionary, rng: RandomNumberGenerator,
		is_land: Callable, faction := "") -> Variant:
	var types: Array = cfg.spawn_near_types
	var candidates := locations.filter(func(l): return l.get("faction", "") == faction) if faction != "" \
		else locations.filter(func(l): return types.has(l.get("type", "")))
	if candidates.is_empty():
		return null
	var rr: Array = cfg.spawn_radius
	for attempt in 30:
		var loc: Dictionary = candidates[rng.randi_range(0, candidates.size() - 1)]
		var a := rng.randf() * TAU
		var r := rng.randf_range(float(rr[0]), float(rr[1]))
		var p := Vector2(loc.x, loc.z) + Vector2(cos(a), sin(a)) * r
		if p.distance_to(player_pos) < float(cfg.spawn_min_player_distance):
			continue
		if faction == "" and is_safe_spot(p, locations, cfg):
			continue
		if is_land.call(p.x, p.y):
			return p
	return null


## Losowy szablon według wag ("weight", domyślnie 1).
static func pick_template(templates: Array, rng: RandomNumberGenerator) -> Dictionary:
	var total := 0.0
	for t in templates:
		total += float(t.get("weight", 1))
	var r := rng.randf() * total
	for t in templates:
		r -= float(t.get("weight", 1))
		if r <= 0.0:
			return t
	return templates.back()

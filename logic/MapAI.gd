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
	# wódz z urazą (nemezis) goni gracza także wtedy, gdy jego strona nie jest wroga
	if not hostile and not bool(p.get("nemesis", false)):
		return "roam"
	var mods := Lords.map_mods(p) if p.has("lord_id") else { "aggro_mult": 1.0, "flee_mult": 1.0, "give_up_mult": 1.0 }
	var d := Vector2(p.x, p.z).distance_to(player_pos)
	var ratio := own_strength / maxf(player_strength, 0.01)
	var aggro := float(cfg.aggro_radius) * float(mods.aggro_mult)
	if d < aggro and ratio < float(cfg.flee_strength_ratio) * float(mods.flee_mult):
		return "flee"
	if player_safe:
		return "roam"
	if d < aggro:
		return "chase"
	if p.get("mode", "") == "chase" and d < float(cfg.give_up_radius) * float(mods.give_up_mult):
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


## Czy dwie strony są wrogami na mapie: bandy wszystkim, reszta wg stosunków we factions.json.
static func are_enemies(fa: String, fb: String, factions: Dictionary, cfg := {}) -> bool:
	if fa == fb:
		return false
	if fa == "bandy" or fb == "bandy" or fa == "pomiot" or fb == "pomiot":
		return true
	var rel := int(factions.get(fa, {}).get("relations", {}).get(fb, 0))
	return rel <= int(cfg.get("rival_relation", -40))


## Najbliższy wrogi oddział w promieniu rival_aggro_radius, który nie jest dużo silniejszy.
static func pick_rival(p: Dictionary, others: Array, cfg: Dictionary, factions: Dictionary) -> Dictionary:
	return _nearest_enemy(p, others, cfg, factions, false)


## Najbliższy wrogi oddział w promieniu, który jest wyraźnie silniejszy (przed nim się ucieka).
static func pick_threat(p: Dictionary, others: Array, cfg: Dictionary, factions: Dictionary) -> Dictionary:
	return _nearest_enemy(p, others, cfg, factions, true)


static func _nearest_enemy(p: Dictionary, others: Array, cfg: Dictionary, factions: Dictionary, stronger: bool) -> Dictionary:
	var here := Vector2(p.x, p.z)
	var radius := float(cfg.get("rival_aggro_radius", 7.0))
	var own := BattleRules.party_strength(p.get("units", {}), _units())
	# cechy wodza: porywczy nie ucieka przed silniejszymi, ostrożny ucieka wcześniej
	var flee_mult := float(Lords.map_mods(p).flee_mult) if p.has("lord_id") else 1.0
	var best := {}
	var bd := radius
	for o in others:
		if int(o.get("id", -1)) == int(p.get("id", -2)):
			continue
		if not are_enemies(String(p.get("faction", "bandy")), String(o.get("faction", "bandy")), factions, cfg):
			continue
		var d := here.distance_to(Vector2(o.x, o.z))
		if d >= bd:
			continue
		var ratio := own / maxf(BattleRules.party_strength(o.get("units", {}), _units()), 0.01)
		var much_stronger := ratio < float(cfg.get("flee_strength_ratio", 0.4)) * flee_mult
		if much_stronger != stronger:
			continue
		bd = d
		best = o
	return best


static func speed(mode: String, cfg: Dictionary) -> float:
	var s := float(cfg.speed_units_per_hour)
	if mode == "chase" or mode == "hunt":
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


## Losowy szablon według wag ("weight", domyślnie 1). Szablony z "min_day" pojawiają się
## dopiero od tego dnia gry (day = 0: bez filtra).
static func pick_template(templates: Array, rng: RandomNumberGenerator, day := 0) -> Dictionary:
	if day > 0:
		var ok := templates.filter(func(t): return int(t.get("min_day", 0)) <= day)
		if not ok.is_empty():
			templates = ok
	var total := 0.0
	for t in templates:
		total += float(t.get("weight", 1))
	var r := rng.randf() * total
	for t in templates:
		r -= float(t.get("weight", 1))
		if r <= 0.0:
			return t
	return templates.back()


## Baza jednostek z autoloadu DataDB (bez odwołania po nazwie, żeby klasa kompilowała się także w narzędziach -s).
static func _units() -> Dictionary:
	var db = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("DataDB")
	return db.units if db else {}

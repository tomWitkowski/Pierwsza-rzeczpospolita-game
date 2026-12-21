class_name Fairy
extends RefCounted
## Królestwo Zaklętej Puszczy (frakcja "basn"): baśniowa potęga z niemieckich lasów, elfowie, krasnoludy,
## jeźdźcy na jeleniach i niedźwiedziach, a w późnej wojnie smok. Drugi co do wielkości i najbardziej
## zaczepny wróg Rzeczypospolitej: od `start_day` co kilka dni wysyła armię na polskie miasto, najpierw
## przy zachodniej granicy (Śląsk, Wielkopolska, Pomorze). Marsz, oblężenie i zdobycie robi WarSim;
## gracz odbija grody oblężeniem, a armie na mapie rozbija w polu.
## Czysta logika; stan w GameState.basn. Liczby w data/basn.json (DataDB.basn_cfg).

const FACTION := "basn"


static func cfg() -> Dictionary:
	return _db().basn_cfg


static func default_state() -> Dictionary:
	return { "launched": 0, "started": false, "dragons": 0 }


static func start_day() -> int:
	return int(cfg().get("start_day", 44))


static func active(gs) -> bool:
	return int(gs.day) >= start_day()


static func owner_of(gs, loc_id: String) -> String:
	return String(gs.location_owner.get(loc_id, _db().get_location(loc_id).get("faction", "")))


static func is_held(gs, loc_id: String) -> bool:
	return owner_of(gs, loc_id) == FACTION


## Wszystkie miejsca w rękach Królestwa (te z danych i zdobyte).
static func places(gs) -> Array:
	var out: Array = []
	for id in _db().locations:
		if is_held(gs, String(id)):
			out.append(String(id))
	return out


static func armies_of(gs) -> int:
	var n := 0
	for p in gs.map_parties:
		if WarSim.is_army(p) and p.get("faction", "") == FACTION:
			n += 1
	return n


static func front() -> Vector2:
	var f: Dictionary = cfg().get("war", {}).get("front", {})
	return Vector2(float(f.get("x", -52.0)), float(f.get("z", -14.0)))


## Armia z szablonu basn.json w punkcie `at`, maszerująca na `goal`.
static func make_army(template_id: String, id: int, at: Vector2, goal: String, rng: RandomNumberGenerator) -> Dictionary:
	var t: Dictionary = cfg().get("templates", {}).get(template_id, {})
	if t.is_empty():
		return {}
	var d := MapAI.make_party(t, id, at, rng)
	d["army"] = true
	d["goal"] = goal
	d["state"] = "march" if goal != "" else "hold"
	d["siege_left"] = 0.0
	d["hold_left"] = float(WarSim.cfg().get("hold_days", 14)) * 24.0
	return d


## Wylosowany szablon dostępny w danym dniu (wagi i min_day z danych).
static func pick_template(day: int, rng: RandomNumberGenerator) -> String:
	var list: Array = []
	var total := 0.0
	for t in cfg().get("war", {}).get("templates", []):
		if int(t.get("min_day", 0)) <= day:
			list.append(t)
			total += float(t.get("weight", 1))
	if list.is_empty():
		return ""
	var roll := rng.randf() * total
	for t in list:
		roll -= float(t.get("weight", 1))
		if roll <= 0.0:
			return String(t.id)
	return String(list.back().id)


## Codzienna próba wyprawy. Zwraca { army } albo {} (armia jeszcze nie dodana do map_parties).
static func launch(gs, rng: RandomNumberGenerator) -> Dictionary:
	var w: Dictionary = cfg().get("war", {})
	if w.is_empty() or not active(gs):
		return {}
	if armies_of(gs) >= int(w.get("max_armies", 5)):
		return {}
	if rng.randf() >= float(w.get("launch_chance_per_day", 0.24)):
		return {}
	if places(gs).is_empty():
		return {}
	var tid := pick_template(int(gs.day), rng)
	if tid == "":
		return {}
	var ctx := Chronicle.war_ctx(gs)
	# najpierw gród najbliższy polskiej granicy, od niego najbliższe wrogie miasta
	var o0 := WarSim.pick_origin(FACTION, front(), ctx)
	if o0 == "":
		return {}
	var ol: Dictionary = _db().get_location(o0)
	var target := WarSim.pick_target(FACTION, Vector2(float(ol.x), float(ol.z)), false, ctx, rng)
	if target == "":
		return {}
	var tl: Dictionary = _db().get_location(target)
	if Vector2(float(ol.x), float(ol.z)).distance_to(Vector2(float(tl.x), float(tl.z))) > float(w.get("reach", 95.0)):
		return {}
	# wyrusza z najbliższego własnego grodu względem celu
	var o := WarSim.pick_origin(FACTION, Vector2(float(tl.x), float(tl.z)), ctx)
	var from: Dictionary = _db().get_location(o if o != "" else o0)
	var a := make_army(tid, int(gs.next_party_id), Vector2(float(from.x), float(from.z)), target, rng)
	return {} if a.is_empty() else { "army": a }


## Czy w składzie armii jest smok.
static func has_dragon(army: Dictionary) -> bool:
	return int(army.get("units", {}).get("smok_basni", 0)) > 0


## Autoload DataDB pobrany z drzewa (bez odwołania po nazwie: klasa kompiluje się też w narzędziach -s).
static func _db():
	return (Engine.get_main_loop() as SceneTree).root.get_node("DataDB")

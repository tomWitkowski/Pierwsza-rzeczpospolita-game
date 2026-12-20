class_name Swedes
extends RefCounted
## Szwedzi: zdyscyplinowane armie Królestwa Szwecji wchodzą od północnego zachodu (Pomorze Przednie)
## albo lądują z okrętów pod Gdańskiem. Od `start_day` maszerują na miasta wroga przez WarSim
## (marsz, oblężenie, zdobycie); odbija je gracz oblężeniem albo armie Rzeczypospolitej.
## W bitwie mają wysokie morale i armatę pułkową, ale w kanionie, górach i miasteczku słabną (apply_terrain).
## Czysta logika; stan w GameState.swedes. Liczby w data/swedes.json (DataDB.swedes_cfg).

const FACTION := "szwecja"


static func cfg() -> Dictionary:
	return _db().swedes_cfg


static func default_state() -> Dictionary:
	return { "landings": 0, "started": false }


static func start_day() -> int:
	return int(cfg().get("start_day", 200))


static func active(gs) -> bool:
	return int(gs.day) >= start_day()


static func owner_of(gs, loc_id: String) -> String:
	return String(gs.location_owner.get(loc_id, _db().get_location(loc_id).get("faction", "")))


static func is_held(gs, loc_id: String) -> bool:
	return owner_of(gs, loc_id) == FACTION


## Wszystkie miejsca w rękach Szwedów (te z danych i zdobyte).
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


static func landing_point() -> Vector2:
	var l: Dictionary = cfg().get("war", {}).get("landing", {})
	return Vector2(float(l.get("x", 0.0)), float(l.get("z", 0.0)))


## Armia z szablonu swedes.json w punkcie `at`, maszerująca na `goal`.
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


## Cele desantu: miejsca z listy `landing.goals`, które nie są jeszcze szwedzkie ani oblegane.
static func landing_goals(gs) -> Array:
	var busy := {}
	for p in gs.map_parties:
		if WarSim.is_army(p) and String(p.get("goal", "")) != "":
			busy[String(p.goal)] = true
	var out: Array = []
	for id in cfg().get("war", {}).get("landing", {}).get("goals", []):
		if _db().locations.has(id) and not busy.has(id) and not is_held(gs, String(id)):
			out.append(String(id))
	return out


## Codzienna próba wyprawy. Zwraca { army, landing: bool } albo {} (armia jeszcze nie dodana do map_parties).
static func launch(gs, rng: RandomNumberGenerator) -> Dictionary:
	var w: Dictionary = cfg().get("war", {})
	if w.is_empty() or not active(gs):
		return {}
	if armies_of(gs) >= int(w.get("max_armies", 2)):
		return {}
	if rng.randf() >= float(w.get("launch_chance_per_day", 0.16)):
		return {}
	var tid := pick_template(int(gs.day), rng)
	if tid == "":
		return {}
	var held := places(gs)
	var goals := landing_goals(gs)
	var by_sea: bool = held.is_empty() or rng.randf() < float(w.get("landing_chance", 0.3))
	if by_sea and not goals.is_empty():
		var goal: String = goals[rng.randi_range(0, goals.size() - 1)]
		var a := make_army(tid, int(gs.next_party_id), landing_point(), goal, rng)
		return {} if a.is_empty() else { "army": a, "landing": true }
	if held.is_empty():
		return {}
	var ctx := Chronicle.war_ctx(gs)
	var o0 := WarSim.pick_origin(FACTION, Vector2(-50.0, -30.0), ctx)
	if o0 == "":
		return {}
	var ol: Dictionary = _db().get_location(o0)
	var target := WarSim.pick_target(FACTION, Vector2(float(ol.x), float(ol.z)), false, ctx, rng)
	if target == "":
		return {}
	var tl: Dictionary = _db().get_location(target)
	if Vector2(float(ol.x), float(ol.z)).distance_to(Vector2(float(tl.x), float(tl.z))) > float(w.get("reach", 70.0)):
		return {}
	var o := WarSim.pick_origin(FACTION, Vector2(float(tl.x), float(tl.z)), ctx)
	var from: Dictionary = _db().get_location(o if o != "" else o0)
	var a2 := make_army(tid, int(gs.next_party_id), Vector2(float(from.x), float(from.z)), target, rng)
	return {} if a2.is_empty() else { "army": a2, "landing": false }


## Poprawki do bitwy zależne od pola: morale początkowe i tempo marszu jednostek szwedzkich.
## `sim` to BattleSim; `terrain` to klucz pola ("kanion", "gory", "miasto", "steppe"...).
static func apply_terrain(sim, terrain: String) -> void:
	var m: Dictionary = cfg().get("terrain", {}).get(terrain, {})
	if m.is_empty():
		return
	var add := float(m.get("morale_add", 0.0))
	var sm := float(m.get("speed_mult", 1.0))
	for u in sim.units:
		if u.faction != FACTION:
			continue
		u.morale_max = maxf(u.morale_max + add, 10.0)
		u.morale = clampf(u.morale + add, 5.0, u.morale_max)
		u.speed *= sm


## Autoload DataDB pobrany z drzewa (bez odwołania po nazwie: klasa kompiluje się też w narzędziach -s).
static func _db():
	return (Engine.get_main_loop() as SceneTree).root.get_node("DataDB")

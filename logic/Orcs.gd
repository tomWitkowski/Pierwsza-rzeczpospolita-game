class_name Orcs
extends RefCounted
## Orkowie z Sudetów: twierdza Kłowisko i Zębata Brama na południowym zachodzie, wyprawy
## wojenne na pobliskie wsie, miasteczka i forty, zajęte miejsca i ich odbijanie.
## W przeciwieństwie do Pomiotu to nie zaraza, tylko wojsko: miejsca zajmują armie (WarSim),
## a gracz odbija je, rozbijając załogę po dojściu pod bramę.
## Czysta logika na stanie `gs` (autoload GameState albo zamiennik w testach) z polami:
##   orcs { prev: id -> poprzedni właściciel, down_until: dzień }, location_owner, map_parties, day, next_party_id.
## Liczby w data/orcs.json (DataDB.orcs_cfg).

const FACTION := "orkowie"


static func cfg() -> Dictionary:
	return _db().orcs_cfg


static func default_state() -> Dictionary:
	return { "prev": {}, "down_until": 0 }


static func home_id() -> String:
	return String(cfg().get("home", "klowisko"))


static func gate_id() -> String:
	return String(cfg().get("gate", "zebata_brama"))


static func defender() -> String:
	return String(cfg().get("defender", "rp"))


static func start_day() -> int:
	return int(cfg().get("start_day", 28))


static func owner_of(gs, loc_id: String) -> String:
	return String(gs.location_owner.get(loc_id, _db().get_location(loc_id).get("faction", "")))


static func is_held(gs, loc_id: String) -> bool:
	return owner_of(gs, loc_id) == FACTION


static func is_home(loc_id: String) -> bool:
	return loc_id == home_id()


## Wszystkie miejsca, którymi dziś władają orkowie (twierdza i brama też, dopóki ich nie odbito).
static func places(gs) -> Array:
	var out: Array = []
	for id in _db().locations:
		if is_held(gs, String(id)):
			out.append(String(id))
	return out


## Miejsca zdobyte na innych (bez twierdzy i bramy z danych).
static func conquered(gs) -> Array:
	return places(gs).filter(func(id): return _db().get_location(String(id)).get("faction", "") != FACTION)


## Czy twierdza milczy po porażce wodza.
static func is_down(gs) -> bool:
	return int(gs.day) < int(gs.orcs.get("down_until", 0))


## Czy inwazja już trwa i nie jest uśpiona.
static func active(gs) -> bool:
	return int(gs.day) >= start_day() and not is_down(gs)


static func _pos(id: String) -> Vector2:
	var l: Dictionary = _db().get_location(id)
	return Vector2(float(l.get("x", 0.0)), float(l.get("z", 0.0)))


# --- wyprawy ---

static func armies_of(gs) -> int:
	var n := 0
	for p in gs.map_parties:
		if WarSim.is_army(p) and p.get("faction", "") == FACTION:
			n += 1
	return n


## Armia orków z szablonu orcs.json, stojąca w miejscu `from_loc`.
static func make_army(template_id: String, id: int, from_loc: Dictionary, goal: String, rng: RandomNumberGenerator) -> Dictionary:
	var t: Dictionary = cfg().get("templates", {}).get(template_id, {})
	if t.is_empty():
		return {}
	var d := MapAI.make_party(t, id, Vector2(float(from_loc.x), float(from_loc.z)), rng)
	d["army"] = true
	d["goal"] = goal
	d["state"] = "march" if goal != "" else "hold"
	d["siege_left"] = 0.0
	d["hold_left"] = float(WarSim.cfg().get("hold_days", 14)) * 24.0
	return d


## Wylosowany szablon wyprawy dostępny w danym dniu (wagi i min_day z danych).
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


## Cele na wyprawę: miejsca nienależące do orków w zasięgu ich ziem. [{ id, from, d }] od najbliższych.
static func candidates(gs) -> Array:
	var w: Dictionary = cfg().get("war", {})
	var origins := places(gs)
	var busy := {}
	for p in gs.map_parties:
		if WarSim.is_army(p) and String(p.get("goal", "")) != "":
			busy[String(p.goal)] = true
	var types: Array = w.get("target_types", ["village", "town", "fort"]).duplicate()
	if int(gs.day) >= int(w.get("city_min_day", 120)):
		types.append("city")
	var reach := float(w.get("reach", 34.0))
	var home_range := float(w.get("home_range", 27.0))
	var out: Array = []
	for id in _db().locations:
		var sid := String(id)
		if busy.has(sid) or is_held(gs, sid) or owner_of(gs, sid) == "pomiot":
			continue
		if not (String(_db().get_location(sid).get("type", "")) in types):
			continue
		var best := INF
		var from_id := ""
		for o in origins:
			var d := _pos(o).distance_to(_pos(sid))
			if d < best:
				best = d
				from_id = o
		if best <= reach and _pos(sid).distance_to(_pos(home_id())) <= home_range:
			out.append({ "id": sid, "from": from_id, "d": best })
	out.sort_custom(func(a, b): return a.d < b.d)
	return out


## Codzienna próba wyprawy. Nowa armia (jeszcze nie dodana do map_parties) albo {}.
static func launch(gs, rng: RandomNumberGenerator) -> Dictionary:
	var w: Dictionary = cfg().get("war", {})
	if w.is_empty() or not active(gs):
		return {}
	if armies_of(gs) >= int(w.get("max_armies", 2)):
		return {}
	if conquered(gs).size() >= int(w.get("max_places", 7)):
		return {}
	if rng.randf() >= float(w.get("launch_chance_per_day", 0.12)):
		return {}
	var cands := candidates(gs)
	if cands.is_empty():
		return {}
	var pick: Dictionary = cands[rng.randi_range(0, mini(int(w.get("pick_nearest", 2)), cands.size()) - 1)]
	var tid := pick_template(int(gs.day), rng)
	if tid == "":
		return {}
	return make_army(tid, int(gs.next_party_id), _db().get_location(String(pick.from)), String(pick.id), rng)


# --- zdobycie i odbicie ---

## Wojna wielkich armii zdobyła miejsce (WarSim "captured"). Orkowie zapamiętują poprzedniego właściciela;
## gdy miejsce odbił ktoś inny, znika załoga orków, która mogła tam czekać na gracza.
static func on_captured(gs, loc_id: String, from: String, faction: String) -> void:
	if faction == FACTION:
		if from != FACTION and from != "":
			gs.orcs.prev[loc_id] = from
		return
	if from == FACTION:
		gs.orcs.prev.erase(loc_id)
		clear_garrison(gs, loc_id)


static func clear_garrison(gs, loc_id: String) -> void:
	for p in gs.map_parties.duplicate():
		if p.get("garrison_of", "") == loc_id:
			gs.map_parties.erase(p)


## Pokonano załogę zajętego miejsca: wraca do poprzedniego właściciela (albo obrońcy).
## Zwraca { loc, to, fame, relation, defender, defender_relation } albo {} gdy nie było czego odbijać.
static func retake(gs, loc_id: String) -> Dictionary:
	if not is_held(gs, loc_id) or is_home(loc_id):
		return {}
	var rc: Dictionary = cfg().get("retake", {})
	var to := String(gs.orcs.prev.get(loc_id, ""))
	if to == "" or to == FACTION:
		to = defender()
	if _db().get_location(loc_id).get("faction", "") == to:
		gs.location_owner.erase(loc_id)
	else:
		gs.location_owner[loc_id] = to
	gs.orcs.prev.erase(loc_id)
	if bool(rc.get("recruit_pool_reset", true)):
		gs.recruit_pools.erase(loc_id)
	gs.sieges.erase(loc_id)
	clear_garrison(gs, loc_id)
	return { "loc": loc_id, "to": to, "fame": int(rc.get("fame", 40)), "relation": int(rc.get("relation", 10)),
		"defender": defender(), "defender_relation": int(rc.get("defender_relation", 8)) }


## Pokonano wodza w Kłowisku: orkowie rozpierzchają się na kilka tygodni (bez nowych wypraw).
static func stronghold_defeated(gs) -> Dictionary:
	var sc: Dictionary = cfg().get("stronghold_defeat", {})
	gs.orcs["down_until"] = int(gs.day) + int(sc.get("down_days", 40))
	clear_garrison(gs, home_id())
	return { "until": int(gs.orcs.down_until), "fame": int(sc.get("fame", 150)), "relation": int(sc.get("relation", 22)),
		"defender": defender() }


# --- oddziały ---

## Załoga miejsca zajętego przez orków (Kłowisko i Zębata Brama mają własne). Pozycja: obok miejsca, od strony `from`.
static func make_garrison(loc_id: String, id: int, from: Vector2, rng: RandomNumberGenerator) -> Dictionary:
	var g: Dictionary = cfg().get("garrisons", {})
	var key := "home" if is_home(loc_id) else ("gate" if loc_id == gate_id() else ("stronghold" if Strongholds.is_stronghold(loc_id) else "default"))
	var tpl: Dictionary = g.get(key, {})
	if tpl.is_empty():
		return {}
	var here := _pos(loc_id)
	var dir := (from - here).normalized() if from.distance_to(here) > 0.01 else Vector2.RIGHT
	var d := MapAI.make_party(tpl, id, here + dir * float(g.get("offset", 1.8)), rng)
	d["garrison_of"] = loc_id
	d["home_x"] = here.x
	d["home_z"] = here.y
	return d


## Autoload DataDB pobrany z drzewa (bez odwołania po nazwie: klasa kompiluje się też w narzędziach -s).
static func _db():
	return (Engine.get_main_loop() as SceneTree).root.get_node("DataDB")

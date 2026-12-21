class_name Infection
extends RefCounted
## Pomiot: zakażenie ziemi wokół gniazda, upadek grodów, wyprawy roju i odbijanie miejsc.
## Czysta logika na stanie `gs` (autoload GameState albo zamiennik w testach) z polami:
##   location_owner, infection (id -> 0..1), infection_prev (id -> poprzedni właściciel),
##   infection_shield (id -> dzień, do którego miejsce jest wolne od zarazy), nest_down_until (dzień),
##   infection_started, map_parties, day.
## Liczby w data/infection.json. Miejsca bierzemy po id, a brak miejsc w danych jest cicho pomijany.

const FACTION := "pomiot"


static func cfg() -> Dictionary:
	return _db().infection_cfg


static func nest_id() -> String:
	return String(cfg().get("nest", "gniazdo"))


## Obszar, po którym rozlewa się zaraza: północ z danych plus (gdy podano stan gry)
## każde miejsce Pomiotu, każde już zakażone i pas frontu wokół zajętych grodów –
## rój, który zdobywa miasta na południu, niesie zarazę ze sobą.
static func region(gs = null) -> Array:
	var out: Array = []
	for id in cfg().get("region", []):
		if _db().locations.has(id):
			out.append(String(id))
	if gs == null:
		return out
	var held: Array = []
	for id in _db().locations:
		if owner_of(gs, String(id)) == FACTION:
			held.append(String(id))
			if not out.has(String(id)):
				out.append(String(id))
	for id in gs.infection.keys():
		if _db().locations.has(id) and not out.has(String(id)):
			out.append(String(id))
	var fr := float(cfg().get("spread", {}).get("frontier_radius", 30.0))
	for id in _db().locations:
		if out.has(String(id)):
			continue
		for h in held:
			if _pos(String(id)).distance_to(_pos(h)) < fr:
				out.append(String(id))
				break
	# twierdze orków (Kłowisko, Zębata Brama) i frakcje odporne z danych (np. królestwo baśni) nie ulegają zarazie ani rojowi
	var immune: Array = cfg().get("immune_factions", ["orkowie"])
	return out.filter(func(id): return not (String(_db().get_location(String(id)).get("faction", "")) in immune))


static func is_nest(loc_id: String) -> bool:
	return loc_id == nest_id()


static func owner_of(gs, loc_id: String) -> String:
	return String(gs.location_owner.get(loc_id, _db().get_location(loc_id).get("faction", "")))


static func is_pomiot_held(gs, loc_id: String) -> bool:
	return owner_of(gs, loc_id) == FACTION


static func level(gs, loc_id: String) -> float:
	return float(gs.infection.get(loc_id, 0.0))


static func pomiot_places(gs) -> Array:
	var out: Array = []
	for id in region(gs):
		if is_pomiot_held(gs, id):
			out.append(id)
	return out


## Czy gniazdo jest "uśpione" po porażce Matki.
static func nest_down(gs) -> bool:
	return int(gs.day) < int(gs.nest_down_until)


static func _pos(id: String) -> Vector2:
	var l: Dictionary = _db().get_location(id)
	return Vector2(float(l.get("x", 0.0)), float(l.get("z", 0.0)))


## Początkowe zajęcia (Aalborg, Skagen), raz na grę. Bezpieczne przy braku tych miejsc w danych.
static func ensure_start(gs) -> void:
	if gs.infection_started:
		return
	gs.infection_started = true
	for id in cfg().get("start_owned", {}):
		if not _db().locations.has(id) or is_pomiot_held(gs, id):
			continue
		gs.infection_prev[id] = String(cfg().start_owned[id])
		gs.location_owner[id] = FACTION
		gs.infection[id] = 1.0
	for id in region():
		if is_pomiot_held(gs, id):
			gs.infection[id] = 1.0


# --- codzienne zakażanie ---

## Jeden dzień: Pomiot trzyma swoje na 1.0, zaraza sączy się do sąsiadów, pokonane miejsca się oczyszczają,
## w pełni zakażone padają. Zwraca zdarzenia: { type: "fell" | "cleansed", loc, from }.
static func step_day(gs) -> Array:
	var events: Array = []
	var c := cfg()
	if c.is_empty():
		return events
	ensure_start(gs)
	var ids := region(gs)
	var base := region()
	var sp: Dictionary = c.get("spread", {})
	var outer := float(sp.get("outer_rate_mult", 0.45))
	var down := nest_down(gs)
	var snapshot := {}
	for id in ids:
		snapshot[id] = 1.0 if is_pomiot_held(gs, id) else float(gs.infection.get(id, 0.0))
	var radius := float(sp.get("radius", 40.0))
	var min_src := float(sp.get("min_source", 0.35))
	var rate := float(sp.get("rate_per_day", 0.08))
	var cap := float(sp.get("max_daily", 0.12))
	var decay := float(sp.get("natural_decay", 0.01))
	var types: Array = sp.get("types", ["town"])
	var nest_cfg: Dictionary = c.get("nest_defeat", {})
	for id in ids:
		if is_pomiot_held(gs, id):
			gs.infection[id] = 1.0
			continue
		var lv := float(snapshot[id])
		var shielded := int(gs.day) <= int(gs.infection_shield.get(id, 0))
		var gain := 0.0
		if not down and not shielded and _db().get_location(id).get("type", "") in types:
			for sid in ids:
				if sid == id or float(snapshot[sid]) < min_src:
					continue
				var d := _pos(id).distance_to(_pos(sid))
				if d >= radius:
					continue
				gain += rate * float(snapshot[sid]) * (1.0 - d / radius)
		if not base.has(id):
			gain *= outer  # poza północą zaraza pełznie wolniej
		gain = minf(gain, cap)
		if lv > 0.0 or gain > 0.0:
			var dec := decay
			if shielded:
				dec = float(c.get("retake", {}).get("recede_per_day", 0.12))
			if down:
				dec = float(nest_cfg.get("recede_all_per_day", 0.08))
			lv += gain - dec
		lv = clampf(lv, 0.0, 1.0)
		if lv <= 0.001:
			gs.infection.erase(id)
		else:
			gs.infection[id] = lv
		var cp: Dictionary = c.get("capture", {})
		if lv >= float(cp.get("level", 0.995)) and _can_fall(gs, id, cp):
			var from := owner_of(gs, id)
			capture(gs, id)
			events.append({ "type": "fell", "loc": id, "from": from })
	return events


static func _can_fall(gs, id: String, cp: Dictionary) -> bool:
	if down_for_capture(gs) or id in cfg().get("never_capture", []):
		return false
	if not (_db().get_location(id).get("type", "") in cp.get("types", ["town"])):
		return false
	var here := _pos(id)
	for p in gs.map_parties:
		if p.get("faction", "") == FACTION and Vector2(float(p.x), float(p.z)).distance_to(here) <= float(cp.get("army_radius", 5.0)):
			return true
	# poza północą grody (nie wsie) padają tylko pod wojskiem roju – samą zarazą nie
	if not region().has(id) and String(_db().get_location(id).get("type", "")) != "village":
		return false
	for sid in pomiot_places(gs):
		if sid != id and _pos(sid).distance_to(here) <= float(cp.get("adjacent_radius", 16.0)):
			return true
	return false


static func down_for_capture(gs) -> bool:
	return nest_down(gs)


## Miejsce przechodzi do Pomiotu (zapamiętujemy poprzedniego właściciela).
static func capture(gs, loc_id: String) -> void:
	var from := owner_of(gs, loc_id)
	if from == FACTION:
		return
	gs.infection_prev[loc_id] = from
	gs.location_owner[loc_id] = FACTION
	gs.infection[loc_id] = 1.0
	gs.infection_shield.erase(loc_id)
	gs.recruit_pools.erase(loc_id)
	gs.sieges.erase(loc_id)


## Wojna wielkich armii zdobyła miejsce (WarSim "captured"): notujemy poprzedniego właściciela.
static func on_captured(gs, loc_id: String, from: String, faction: String) -> void:
	if faction != FACTION:
		return
	if from != FACTION:
		gs.infection_prev[loc_id] = from
	gs.infection[loc_id] = 1.0
	gs.infection_shield.erase(loc_id)


# --- odbijanie ---

## Pokonano załogę: miejsce wraca do poprzedniego właściciela, zakażenie zaczyna ustępować.
## Zwraca { loc, to, fame, relation, defender, defender_relation } albo {} gdy nic nie było do odbicia.
static func retake(gs, loc_id: String) -> Dictionary:
	if not is_pomiot_held(gs, loc_id) or is_nest(loc_id):
		return {}
	var rc: Dictionary = cfg().get("retake", {})
	var to := String(gs.infection_prev.get(loc_id, ""))
	if to == "" or to == FACTION:
		to = String(cfg().get("defender", "dania"))
	if _db().get_location(loc_id).get("faction", "") == to:
		gs.location_owner.erase(loc_id)
	else:
		gs.location_owner[loc_id] = to
	gs.infection_prev.erase(loc_id)
	gs.infection[loc_id] = float(rc.get("level_after", 0.8))
	gs.infection_shield[loc_id] = int(gs.day) + int(rc.get("shield_days", 12))
	gs.recruit_pools.erase(loc_id)
	gs.sieges.erase(loc_id)
	for p in gs.map_parties.duplicate():
		if p.get("garrison_of", "") == loc_id:
			gs.map_parties.erase(p)
	return { "loc": loc_id, "to": to, "fame": int(rc.get("fame", 45)), "relation": int(rc.get("relation", 12)),
		"defender": String(cfg().get("defender", "dania")), "defender_relation": int(rc.get("defender_relation", 10)) }


## Pokonano Matkę w gniazdzie: gniazdo cichnie na kilka tygodni, a zaraza wszędzie ustępuje szybciej.
static func nest_defeated(gs) -> Dictionary:
	var nc: Dictionary = cfg().get("nest_defeat", {})
	gs.nest_down_until = int(gs.day) + int(nc.get("down_days", 45))
	for id in gs.infection.keys():
		if not is_pomiot_held(gs, id):
			gs.infection[id] = maxf(0.0, float(gs.infection[id]) - float(nc.get("recede_all_per_day", 0.08)) * float(nc.get("recede_mult", 2.5)))
			if float(gs.infection[id]) <= 0.001:
				gs.infection.erase(id)
	for p in gs.map_parties.duplicate():
		if p.get("garrison_of", "") == nest_id():
			gs.map_parties.erase(p)
	return { "until": gs.nest_down_until, "fame": int(nc.get("fame", 160)), "relation": int(nc.get("relation", 25)),
		"defender": String(cfg().get("defender", "dania")) }


## Rozbito armię Pomiotu oblegającą miejsce: zakażenie tam słabnie i na jakiś czas nie wraca.
static func on_army_beaten(gs, army: Dictionary) -> void:
	if army.get("faction", "") != FACTION or army.get("state", "") != "siege":
		return
	var gid := String(army.get("goal", ""))
	var ab: Dictionary = cfg().get("army_beaten", {})
	if gid == "" or is_pomiot_held(gs, gid):
		return
	var lv := maxf(0.0, level(gs, gid) - float(ab.get("recede", 0.35)))
	if lv <= 0.001:
		gs.infection.erase(gid)
	else:
		gs.infection[gid] = lv
	gs.infection_shield[gid] = int(gs.day) + int(ab.get("shield_days", 5))


# --- oddziały ---

## Załoga miejsca zajętego przez Pomiot (gniazdo ma Matkę). Pozycja: obok miejsca, od strony `from`.
static func make_garrison(loc_id: String, id: int, from: Vector2, rng: RandomNumberGenerator) -> Dictionary:
	var g: Dictionary = cfg().get("garrisons", {})
	var key := "nest" if is_nest(loc_id) else ("stronghold" if Strongholds.is_stronghold(loc_id) else "default")
	var tpl: Dictionary = g.get(key, g.get("default", {}) if key == "stronghold" else {})
	if tpl.is_empty():
		return {}
	var here := _pos(loc_id)
	var dir := (from - here).normalized() if from.distance_to(here) > 0.01 else Vector2.RIGHT
	var d := MapAI.make_party(tpl, id, here + dir * float(g.get("offset", 1.8)), rng)
	d["garrison_of"] = loc_id
	d["home_x"] = here.x
	d["home_z"] = here.y
	return d


static func find_garrison(parties: Array, loc_id: String) -> Dictionary:
	for p in parties:
		if p.get("garrison_of", "") == loc_id:
			return p
	return {}


## Armia roju na wyprawie (jak WarSim.make_army, ale z szablonów infection.json).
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


static func armies_of_pomiot(gs) -> int:
	var n := 0
	for p in gs.map_parties:
		if WarSim.is_army(p) and p.get("faction", "") == FACTION:
			n += 1
	return n


## Codzienna próba wyprawy roju z zajętego miejsca na najbliższe niezajęte w regionie. Nowa armia albo {}.
static func launch(gs, rng: RandomNumberGenerator) -> Dictionary:
	var w: Dictionary = cfg().get("war", {})
	if w.is_empty() or int(gs.day) < int(w.get("start_day", 18)) or nest_down(gs):
		return {}
	if armies_of_pomiot(gs) >= int(w.get("max_armies", 2)):
		return {}
	if rng.randf() >= float(w.get("launch_chance_per_day", 0.09)):
		return {}
	var origins := pomiot_places(gs)
	if origins.is_empty():
		return {}
	var busy := {}
	for p in gs.map_parties:
		if WarSim.is_army(p) and String(p.get("goal", "")) != "":
			busy[String(p.goal)] = true
	var cands: Array = []
	for id in region(gs):
		if is_pomiot_held(gs, id) or busy.has(id) or is_nest(id) or String(_db().get_location(id).get("faction", "")) == "orkowie":
			continue
		if not (_db().get_location(id).get("type", "") in w.get("target_types", ["town"])):
			continue
		var best := INF
		var from_id := ""
		for o in origins:
			var d := _pos(o).distance_to(_pos(id))
			if d < best:
				best = d
				from_id = o
		cands.append({ "id": id, "from": from_id, "d": best })
	if cands.is_empty():
		return {}
	cands.sort_custom(func(a, b): return a.d < b.d)
	var pick: Dictionary = cands[rng.randi_range(0, mini(2, cands.size()) - 1)]
	var tids: Array = w.get("templates", ["pomiot_roj"])
	var weights: Array = w.get("template_weights", [])
	var total := 0.0
	for i in tids.size():
		total += float(weights[i]) if i < weights.size() else 1.0
	var roll := rng.randf() * total
	var tid := String(tids[0])
	for i in tids.size():
		roll -= float(weights[i]) if i < weights.size() else 1.0
		if roll <= 0.0:
			tid = String(tids[i])
			break
	return make_army(tid, int(gs.next_party_id), _db().get_location(String(pick.from)), String(pick.id), rng)


## Czy do gry należą te jednostki frakcji, których nie wolno werbować.
static func recruitable(unit: Dictionary) -> bool:
	return not (String(unit.get("faction", "")) in _db().economy().get("never_recruit_factions", [FACTION]))


## Autoload DataDB pobrany z drzewa (bez odwołania po nazwie: klasa kompiluje się też w narzędziach -s).
static func _db():
	return (Engine.get_main_loop() as SceneTree).root.get_node("DataDB")

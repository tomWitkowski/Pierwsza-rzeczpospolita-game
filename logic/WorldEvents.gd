class_name WorldEvents
extends RefCounted
## Zdarzenia świata (data/world_events.json): co kilka dni jedno losowe, niezależne od tego,
## gdzie jest gracz. Bunt chłopów, zaraza bydła, jarmark, pożar miasta, dezercje, najazd czambułu.
## Czysta logika: działa na obiekcie stanu `gs` (GameState albo jego atrapa z polami day,
## map_parties, next_party_id, raided_until, recruit_pools, world_state, parties_dirty).
## Stan trwały to słownik gs.world_state:
##   last { id: dzień }, last_any, next_check, mods { miejsce: { until, food_mult, spread_mult, dear[] } },
##   fires { miejsce: dzień końca pożaru }.


## Co dzień: ewentualnie odpala jedno zdarzenie. Zwraca listy wyników:
## { id, kind, loc, title, text, toast, kind_ui, party_id }.
static func step_day(gs, cfg: Dictionary, rng: RandomNumberGenerator, locations := {}) -> Array:
	var out: Array = []
	if cfg.is_empty():
		return out
	var locs: Dictionary = locations if not locations.is_empty() else _locations()
	var c: Dictionary = cfg.get("config", {})
	var st: Dictionary = gs.world_state
	prune(st, int(gs.day))
	if int(gs.day) < int(c.get("start_day", 4)) or int(gs.day) < int(st.get("next_check", 0)):
		return out
	st["next_check"] = int(gs.day) + int(c.get("check_every_days", 3))
	if rng.randf() >= float(c.get("chance", 0.5)):
		return out
	if int(gs.day) - int(st.get("last_any", -1000)) < int(c.get("global_cooldown_days", 2)):
		return out
	var pool: Array = eligible(cfg.get("events", []), int(gs.day), st)
	while not pool.is_empty():
		var ev: Dictionary = pick(pool, rng)
		pool.erase(ev)
		var r := apply(gs, ev, c, rng, locs)
		if r.is_empty():
			continue
		if not st.has("last"):
			st["last"] = {}
		st.last[String(ev.id)] = int(gs.day)
		st["last_any"] = int(gs.day)
		out.append(r)
		break
	return out


## Zdarzenia dozwolone dziś (min_day i cooldown).
static func eligible(events: Array, day: int, st: Dictionary) -> Array:
	var out: Array = []
	var last: Dictionary = st.get("last", {})
	for ev in events:
		if day < int(ev.get("min_day", 0)):
			continue
		if last.has(String(ev.id)) and day - int(last[String(ev.id)]) < int(ev.get("cooldown_days", 10)):
			continue
		out.append(ev)
	return out


static func pick(events: Array, rng: RandomNumberGenerator) -> Dictionary:
	var total := 0.0
	for ev in events:
		total += float(ev.get("weight", 1))
	var r := rng.randf() * total
	for ev in events:
		r -= float(ev.get("weight", 1))
		if r <= 0.0:
			return ev
	return events.back()


## Wykonuje zdarzenie. Zwraca wynik albo {}, gdy nie ma gdzie go zastosować.
static func apply(gs, ev: Dictionary, c: Dictionary, rng: RandomNumberGenerator, locs: Dictionary) -> Dictionary:
	match String(ev.get("kind", "")):
		"revolt":
			return _revolt(gs, ev, c, rng, locs)
		"spawn":
			return _spawn(gs, ev, c, rng, locs)
		"price":
			return _price(gs, ev, rng, locs)
		"fair":
			return _fair(gs, ev, rng, locs)
		"fire":
			return _fire(gs, ev, rng, locs)
	return {}


# --- rodzaje zdarzeń ---

static func _revolt(gs, ev: Dictionary, c: Dictionary, rng: RandomNumberGenerator, locs: Dictionary) -> Dictionary:
	var alive := 0
	for p in gs.map_parties:
		if bool(p.get("revolt", false)):
			alive += 1
	if alive >= int(ev.get("max_alive", 1)):
		return {}
	var villages := _places(gs, locs, ev.get("village_factions", []), ["village"])
	if villages.is_empty():
		return {}
	var v: Dictionary = villages[rng.randi_range(0, villages.size() - 1)]
	var tpl := { "name": ev.get("name", "Bunt chłopów"), "faction": "bandy", "units": ev.get("units", {}) }
	var party := _make_at(gs, tpl, v, c, rng)
	party["revolt"] = true
	party["army"] = true
	party["siege_left"] = 0.0
	party["hold_left"] = float(ev.get("hold_days", 6)) * 24.0
	party["goal"] = ""
	party["state"] = "hold"
	var target := {}
	if rng.randf() < float(ev.get("march_chance", 0.5)):
		target = _revolt_target(gs, ev, v, locs)
	if not target.is_empty():
		party["goal"] = String(target.id)
		party["state"] = "march"
	gs.map_parties.append(party)
	gs.parties_dirty = true
	var vn := String(v.get("name", v.id))
	var march := not target.is_empty()
	var tn := String(target.get("name", ""))
	return { "id": String(ev.id), "kind": "revolt", "loc": String(v.id), "party_id": int(party.id),
		"toast": _fmt(String(ev.get("toast_march" if march else "toast", "")), [vn, tn] if march else [vn]),
		"title": _fmt(String(ev.get("title", "")), [vn]),
		"text": _fmt(String(ev.get("text_march" if march else "text", "")), [vn, tn] if march else [vn]),
		"kind_ui": "bad" }


static func _revolt_target(gs, ev: Dictionary, from: Dictionary, locs: Dictionary) -> Dictionary:
	var best := {}
	var bd := float(ev.get("max_target_distance", 50.0))
	var besieged := WarSim.besieged(gs.map_parties)
	var busy := {}
	for p in gs.map_parties:
		if bool(p.get("army", false)) and String(p.get("goal", "")) != "":
			busy[String(p.goal)] = true
	for l in _places(gs, locs, ev.get("target_factions", []), ev.get("target_types", ["town"])):
		if besieged.has(l.id) or busy.has(l.id):
			continue
		var d := Vector2(float(from.x), float(from.z)).distance_to(Vector2(float(l.x), float(l.z)))
		if d < bd:
			bd = d
			best = l
	return best


static func _spawn(gs, ev: Dictionary, c: Dictionary, rng: RandomNumberGenerator, locs: Dictionary) -> Dictionary:
	var types: Array = ["village"] if bool(ev.get("village_only", false)) else ev.get("spawn_types", ["village", "town"])
	var places := _places(gs, locs, ev.get("spawn_factions", []), types)
	if places.is_empty():
		return {}
	var border := String(ev.get("border_to", ""))
	var home: Dictionary
	if border != "":
		# trzy wsie najbliższe granicy z daną frakcją
		var foreign: Array = locs.values().filter(func(l): return String(l.get("faction", "")) == border)
		if foreign.is_empty():
			return {}
		places.sort_custom(func(a, b): return _nearest_dist(a, foreign) < _nearest_dist(b, foreign))
		home = places[rng.randi_range(0, mini(2, places.size() - 1))]
	else:
		home = places[rng.randi_range(0, places.size() - 1)]
	var party := _make_at(gs, ev.get("template", {}), home, c, rng)
	gs.map_parties.append(party)
	gs.parties_dirty = true
	if bool(ev.get("raid_village", false)) and String(home.get("type", "")) == "village":
		gs.raided_until[String(home.id)] = gs.now_hours() + float(c.get("raid_hours", 96))
	var nm := String(home.get("name", home.id))
	return { "id": String(ev.id), "kind": "spawn", "loc": String(home.id), "party_id": int(party.id),
		"toast": _fmt(String(ev.get("toast", "")), [nm]), "title": _fmt(String(ev.get("title", "")), [nm]),
		"text": _fmt(String(ev.get("text", "")), [nm]), "kind_ui": "bad" }


static func _price(gs, ev: Dictionary, rng: RandomNumberGenerator, locs: Dictionary) -> Dictionary:
	var centres := _places(gs, locs, ev.get("village_factions", []), ["village"])
	if centres.is_empty():
		return {}
	var centre: Dictionary = centres[rng.randi_range(0, centres.size() - 1)]
	var until := int(gs.day) + _range(ev.get("duration_days", [8, 12]), rng)
	var radius := float(ev.get("radius", 30.0))
	for l in locs.values():
		if String(l.get("type", "")) == "nest" or Vector2(float(l.x), float(l.z)).distance_to(Vector2(float(centre.x), float(centre.z))) > radius:
			continue
		_add_mod(gs.world_state, String(l.id), { "until": until, "food_mult": float(ev.get("food_mult", 1.5)),
			"dear": ev.get("goods", []) })
	var nm := String(centre.get("name", centre.id))
	return { "id": String(ev.id), "kind": "price", "loc": String(centre.id),
		"toast": _fmt(String(ev.get("toast", "")), [nm]), "title": _fmt(String(ev.get("title", "")), [nm]),
		"text": _fmt(String(ev.get("text", "")), [nm]), "kind_ui": "warn" }


static func _fair(gs, ev: Dictionary, rng: RandomNumberGenerator, locs: Dictionary) -> Dictionary:
	var towns := _places(gs, locs, ev.get("loc_factions", []), ev.get("loc_types", ["town"]))
	if towns.is_empty():
		return {}
	var t: Dictionary = towns[rng.randi_range(0, towns.size() - 1)]
	_add_mod(gs.world_state, String(t.id), { "until": int(gs.day) + _range(ev.get("duration_days", [5, 8]), rng),
		"food_mult": float(ev.get("food_mult", 0.85)), "spread_mult": float(ev.get("spread_mult", 0.4)), "dear": [] })
	var nm := String(t.get("name", t.id))
	return { "id": String(ev.id), "kind": "fair", "loc": String(t.id),
		"toast": _fmt(String(ev.get("toast", "")), [nm]), "title": _fmt(String(ev.get("title", "")), [nm]),
		"text": _fmt(String(ev.get("text", "")), [nm]), "kind_ui": "good" }


static func _fire(gs, ev: Dictionary, rng: RandomNumberGenerator, locs: Dictionary) -> Dictionary:
	var towns := _places(gs, locs, ev.get("loc_factions", []), ev.get("loc_types", ["town"]))
	if towns.is_empty():
		return {}
	var t: Dictionary = towns[rng.randi_range(0, towns.size() - 1)]
	var until := int(gs.day) + _range(ev.get("duration_days", [5, 9]), rng)
	if not gs.world_state.has("fires"):
		gs.world_state["fires"] = {}
	gs.world_state.fires[String(t.id)] = until
	gs.recruit_pools.erase(String(t.id))
	_add_mod(gs.world_state, String(t.id), { "until": until, "food_mult": 1.0, "dear": ev.get("goods", []) })
	var nm := String(t.get("name", t.id))
	return { "id": String(ev.id), "kind": "fire", "loc": String(t.id),
		"toast": _fmt(String(ev.get("toast", "")), [nm]), "title": _fmt(String(ev.get("title", "")), [nm]),
		"text": _fmt(String(ev.get("text", "")), [nm]), "kind_ui": "bad" }


# --- efekty czytane przez resztę gry ---

## Mnożnik ceny prowiantu w miejscu.
static func food_mult(st: Dictionary, loc_id: String, day: int) -> float:
	var m: Dictionary = st.get("mods", {}).get(loc_id, {})
	if m.is_empty() or int(m.get("until", 0)) <= day:
		return 1.0
	return float(m.get("food_mult", 1.0))


## Czy pożar wyludnił werbunek w miejscu.
static func pool_blocked(st: Dictionary, loc_id: String, day: int) -> bool:
	return int(st.get("fires", {}).get(loc_id, 0)) > day


## Konfiguracja towarów z uwzględnieniem aktywnych zdarzeń w miejscu (zaraza: droższe towary,
## jarmark: niższa marża). Bez zdarzeń zwraca ten sam słownik (bez kopiowania).
static func goods_cfg_for(goods_cfg: Dictionary, st: Dictionary, loc_id: String, day: int) -> Dictionary:
	var m: Dictionary = st.get("mods", {}).get(loc_id, {})
	if m.is_empty() or int(m.get("until", 0)) <= day:
		return goods_cfg
	var out: Dictionary = goods_cfg.duplicate()
	var cfg: Dictionary = goods_cfg.get("config", {}).duplicate()
	cfg["spread"] = float(cfg.get("spread", 0.06)) * float(m.get("spread_mult", 1.0))
	out["config"] = cfg
	var dear: Array = m.get("dear", [])
	if not dear.is_empty():
		var rules: Array = goods_cfg.get("rules", []).duplicate()
		rules.append({ "ids": [loc_id], "dear": dear })
		out["rules"] = rules
	return out


## Aktywne zdarzenia w miejscu (do pokazania w UI): lista tekstów.
static func active_labels(st: Dictionary, loc_id: String, day: int) -> Array:
	var out: Array = []
	if pool_blocked(st, loc_id, day):
		out.append("Pożar: brak werbunku do dnia %d" % int(st.fires[loc_id]))
	var m: Dictionary = st.get("mods", {}).get(loc_id, {})
	if not m.is_empty() and int(m.get("until", 0)) > day:
		if float(m.get("spread_mult", 1.0)) < 1.0:
			out.append("Jarmark do dnia %d" % int(m.until))
		elif float(m.get("food_mult", 1.0)) > 1.0:
			out.append("Drożyzna do dnia %d" % int(m.until))
	return out


## Usuwa wygasłe modyfikatory.
static func prune(st: Dictionary, day: int) -> void:
	var mods: Dictionary = st.get("mods", {})
	for k in mods.keys():
		if int(mods[k].get("until", 0)) <= day:
			mods.erase(k)
	var fires: Dictionary = st.get("fires", {})
	for k in fires.keys():
		if int(fires[k]) <= day:
			fires.erase(k)


# --- pomocnicze ---

## Formatuje tekst tylko wtedy, gdy ma miejsca na nazwy (%s).
static func _fmt(t: String, args: Array) -> String:
	return t % args if t.contains("%s") else t


static func _add_mod(st: Dictionary, loc_id: String, mod: Dictionary) -> void:
	if not st.has("mods"):
		st["mods"] = {}
	st.mods[loc_id] = mod


static func _range(r: Array, rng: RandomNumberGenerator) -> int:
	return rng.randi_range(int(r[0]), int(r[1]))


static func _make_at(gs, tpl: Dictionary, loc: Dictionary, c: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var a := rng.randf() * TAU
	var pos := Vector2(float(loc.x), float(loc.z)) + Vector2(cos(a), sin(a)) * float(c.get("spawn_offset", 1.3))
	var party := MapAI.make_party(tpl, int(gs.next_party_id), pos, rng)
	gs.next_party_id = int(gs.next_party_id) + 1
	return party


static func _nearest_dist(l: Dictionary, others: Array) -> float:
	var best := INF
	var p := Vector2(float(l.x), float(l.z))
	for o in others:
		best = minf(best, p.distance_to(Vector2(float(o.x), float(o.z))))
	return best


## Miejsca danych typów, którymi dziś władają podane frakcje (nie Pomiot, nie miejsce, w którym stoi gracz).
static func _places(gs, locs: Dictionary, factions: Array, types: Array) -> Array:
	var out: Array = []
	for id in locs:
		var l: Dictionary = locs[id]
		if not (String(l.get("type", "")) in types):
			continue
		var owner: String = String(gs.location_owner.get(id, l.get("faction", "")))
		if owner == "pomiot" or not (owner in factions):
			continue
		if String(gs.current_location) == String(id):
			continue
		out.append(l)
	out.sort_custom(func(a, b): return String(a.id) < String(b.id))
	return out


static func _locations() -> Dictionary:
	var db = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("DataDB")
	return db.locations if db else {}


## Walidacja danych: nieznane jednostki, frakcje, rodzaje.
static func validate(cfg: Dictionary, units: Dictionary, factions: Dictionary) -> PackedStringArray:
	var errs := PackedStringArray()
	for ev in cfg.get("events", []):
		var id := String(ev.get("id", "?"))
		if not (String(ev.get("kind", "")) in ["revolt", "spawn", "price", "fair", "fire"]):
			errs.append("world_events.%s: nieznany rodzaj" % id)
		var spec: Dictionary = ev.get("units", ev.get("template", {}).get("units", {}))
		for uid in spec:
			if not units.has(uid):
				errs.append("world_events.%s: nieznana jednostka %s" % [id, uid])
		for key in ["village_factions", "spawn_factions", "target_factions", "loc_factions"]:
			for f in ev.get(key, []):
				if not factions.has(f):
					errs.append("world_events.%s: nieznana frakcja %s" % [id, f])
		for key in ["toast", "title", "text"]:
			if String(ev.get(key, "")) == "" and String(ev.get(key + "_march", "x")) == "x":
				errs.append("world_events.%s: brak pola %s" % [id, key])
	return errs

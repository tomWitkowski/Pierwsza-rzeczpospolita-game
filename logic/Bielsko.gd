class_name Bielsko
extends RefCounted
## Bielsko-Biała: górska twierdza Korony przeciw orkom. Obronę (mury, wzgórza) opisuje
## data/sieges.json -> fortresses.bielsko; tu: werbunek górali tylko w Bielsku, wypady własnych armii
## na miejsca zajęte przez orków oraz "Wypad z twierdzy" gracza (wypożyczona załoga).
## Czysta logika na stanie `gs` z polami: bielsko { cooldown_until, loan_until, loan }, party, party_limit(),
## day, map_parties, location_owner, orcs, next_party_id. Liczby w data/bielsko.json (DataDB.bielsko_cfg).


static func cfg() -> Dictionary:
	return _db().bielsko_cfg


static func default_state() -> Dictionary:
	return { "cooldown_until": 0, "loan_until": 0, "loan": {}, "sortie_until": 0 }


static func loc_id() -> String:
	return String(cfg().get("location", "bielsko"))


static func is_bielsko(id: String) -> bool:
	return id == loc_id()


## Czy twierdza jest w rękach Korony (nie orków ani nikogo innego).
static func held_by_crown(gs) -> bool:
	return String(gs.location_owner.get(loc_id(), cfg().get("faction", "rp"))) == String(cfg().get("faction", "rp"))


static func _pos(id: String) -> Vector2:
	var l: Dictionary = _db().get_location(id)
	return Vector2(float(l.get("x", 0.0)), float(l.get("z", 0.0)))


# --- werbunek ---

## Jednostki specjalne (units.json: recruit_at) nie trafiają do zwykłych pul innych miast.
static func generic_recruitable(unit: Dictionary) -> bool:
	return String(unit.get("recruit_at", "")) == ""


## Tygodniowa pula górali dla Bielska (deterministyczna dla tygodnia). {} dla innych miejsc.
static func extra_pool(location_id: String, week: int) -> Dictionary:
	if not is_bielsko(location_id):
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("bielsko:" + str(week))
	var out := {}
	var spec: Dictionary = cfg().get("recruit", {}).get("units", {})
	for uid in spec:
		var r: Array = spec[uid]
		var n := rng.randi_range(int(r[0]), int(r[1]))
		if n > 0 and _db().units.has(uid):
			out[uid] = n
	return out


# --- cele ---

## Miejsca zajęte przez orków w zasięgu `reach` od Bielska: [{ id, d }] od najbliższych.
static func targets(gs, reach: float, skip_busy := true) -> Array:
	var busy := {}
	if skip_busy:
		for p in gs.map_parties:
			if WarSim.is_army(p) and String(p.get("goal", "")) != "":
				busy[String(p.goal)] = true
	var out: Array = []
	for id in Orcs.places(gs):
		if busy.has(id) or (Orcs.is_home(String(id)) and Orcs.is_down(gs)):
			continue
		var d := _pos(loc_id()).distance_to(_pos(String(id)))
		if d <= reach:
			out.append({ "id": String(id), "d": d })
	out.sort_custom(func(a, b): return a.d < b.d)
	return out


static func nearest_target(gs, reach: float) -> String:
	var t := targets(gs, reach, false)
	return "" if t.is_empty() else String(t[0].id)


# --- wypady własnych armii ---

static func sortie_armies(gs) -> int:
	var n := 0
	for p in gs.map_parties:
		if WarSim.is_army(p) and String(p.get("from_bielsko", "")) != "":
			n += 1
	return n


static func pick_template(day: int, rng: RandomNumberGenerator) -> String:
	var list: Array = []
	var total := 0.0
	for t in cfg().get("sortie", {}).get("templates", []):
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


## Codzienna próba wypadu. Nowa armia (jeszcze nie dodana do map_parties) albo {}.
static func launch(gs, rng: RandomNumberGenerator) -> Dictionary:
	var s: Dictionary = cfg().get("sortie", {})
	if s.is_empty() or not held_by_crown(gs) or int(gs.day) < int(s.get("min_day", 0)):
		return {}
	if int(gs.day) < int(gs.bielsko.get("sortie_until", 0)) or sortie_armies(gs) >= int(s.get("max_armies", 1)):
		return {}
	if rng.randf() >= float(s.get("launch_chance_per_day", 0.1)):
		return {}
	var t := targets(gs, float(s.get("reach", 40.0)))
	if t.is_empty():
		return {}
	var pick: Dictionary = t[rng.randi_range(0, mini(int(s.get("pick_nearest", 2)), t.size()) - 1)]
	var tid := pick_template(int(gs.day), rng)
	var tpl: Dictionary = cfg().get("templates", {}).get(tid, {})
	if tid == "" or tpl.is_empty():
		return {}
	var from: Dictionary = _db().get_location(loc_id())
	var d := MapAI.make_party(tpl, int(gs.next_party_id), Vector2(float(from.x), float(from.z)), rng)
	d["army"] = true
	d["goal"] = String(pick.id)
	d["state"] = "march"
	d["siege_left"] = 0.0
	d["hold_left"] = float(WarSim.cfg().get("hold_days", 14)) * 24.0
	d["from_bielsko"] = loc_id()
	gs.bielsko["sortie_until"] = int(gs.day) + int(s.get("cooldown_days", 5))
	return d


# --- Wypad z twierdzy (gracz) ---

## "" gdy wypad możliwy, inaczej powód odmowy (tekst do gracza).
static func sortie_error(gs, relation: int) -> String:
	var p: Dictionary = cfg().get("player_sortie", {})
	var tx: Dictionary = cfg().get("texts", {})
	if not held_by_crown(gs):
		return ""
	if relation < int(p.get("min_relation", 10)):
		return String(tx.get("relation", ""))
	var left := int(gs.bielsko.get("cooldown_until", 0)) - int(gs.day)
	if left > 0:
		return String(tx.get("cooldown", "%d")) % left
	if nearest_target(gs, float(p.get("reach", 45.0))) == "":
		return String(tx.get("no_target", ""))
	return ""


## Wypożycza graczowi załogę (do wolnych miejsc w oddziale). Zwraca { units: {id: n}, target } albo {}.
static func start_sortie(gs, free_slots: int) -> Dictionary:
	var p: Dictionary = cfg().get("player_sortie", {})
	var left := maxi(free_slots, 0)
	var loan := {}
	for uid in p.get("troops", {}):
		var n := mini(int(p.troops[uid]), left)
		if n > 0:
			loan[uid] = n
			left -= n
	if loan.is_empty():
		return {}
	for uid in loan:
		gs.party[uid] = int(gs.party.get(uid, 0)) + int(loan[uid])
	gs.bielsko["loan"] = loan
	gs.bielsko["loan_until"] = int(gs.day) + int(p.get("duration_days", 10))
	gs.bielsko["cooldown_until"] = int(gs.day) + int(p.get("cooldown_days", 14))
	return { "units": loan, "target": nearest_target(gs, float(p.get("reach", 45.0))), "days": int(p.get("duration_days", 10)) }


## Po terminie załoga wraca do twierdzy: znika z oddziału (do wypożyczonej liczby). true, gdy coś zabrano.
static func expire_loan(gs) -> bool:
	var loan: Dictionary = gs.bielsko.get("loan", {})
	if loan.is_empty() or int(gs.day) < int(gs.bielsko.get("loan_until", 0)):
		return false
	for uid in loan:
		var have := int(gs.party.get(uid, 0))
		var rest := have - int(loan[uid])
		if rest > 0:
			gs.party[uid] = rest
		else:
			gs.party.erase(uid)
	gs.bielsko["loan"] = {}
	gs.bielsko["loan_until"] = 0
	return true


static func _db():
	return (Engine.get_main_loop() as SceneTree).root.get_node("DataDB")

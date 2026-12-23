class_name Realm
extends RefCounted
## Własne państwo gracza: proklamacja, szlachta z towarzyszy i wasale z wodzów (armie na mapie),
## dochody, werbunek, wojny, rozejmy i przekonywanie obcych oddziałów.
## Stan w GameState.realm:
##   { founded, name, capital, since, conquered[], truces{ frakcja: dzień }, vassals{ id: {...} } }
## wasal: { id, kind: "noble"|"lord", name, party_id, order, target, down_until }
## Armia wasala to zwykły wpis w map_parties z polami army + vassal. Liczby w data/realm.json.

const ID := "wlasne"
const ORDERS := ["auto", "guard", "attack", "recruit", "follow"]
const ORDER_NAMES := { "auto": "działa samodzielnie", "guard": "strzeże", "attack": "oblega", "recruit": "werbuje ludzi", "follow": "jedzie przy tobie" }
## Strony, z którymi nie ma rozmów.
const WILD := ["bandy", "pomiot", "orkowie"]


static func cfg() -> Dictionary:
	return DataDB.realm


static func default_state() -> Dictionary:
	return { "founded": false, "name": "", "capital": "", "since": 0, "conquered": [], "truces": {}, "vassals": {}, "towns": {} }


static func normalize(raw: Dictionary) -> Dictionary:
	var d := default_state()
	d.founded = bool(raw.get("founded", false))
	d.name = String(raw.get("name", ""))
	d.capital = String(raw.get("capital", ""))
	d.since = int(raw.get("since", 0))
	for l in raw.get("conquered", []):
		d.conquered.append(String(l))
	var tr: Dictionary = raw.get("truces", {})
	for f in tr:
		d.truces[String(f)] = int(tr[f])
	var vs: Dictionary = raw.get("vassals", {})
	for id in vs:
		var v: Dictionary = vs[id]
		d.vassals[String(id)] = { "id": String(id), "kind": String(v.get("kind", "noble")), "name": String(v.get("name", id)),
			"party_id": int(v.get("party_id", -1)), "order": String(v.get("order", "auto")),
			"target": String(v.get("target", "")), "down_until": int(v.get("down_until", 0)) }
	var ts: Dictionary = raw.get("towns", {})
	for id in ts:
		var t: Dictionary = ts[id]
		var e := { "lv": {}, "queue": [], "done": {} }
		for k in t.get("lv", {}):
			e.lv[String(k)] = int(t.lv[k])
		for q in t.get("queue", []):
			e.queue.append({ "uid": String(q.uid), "n": int(q.n), "ready": int(q.ready) })
		for u in t.get("done", {}):
			e.done[String(u)] = int(t.done[u])
		d.towns[String(id)] = e
	return d


static func founded(gs) -> bool:
	return bool(gs.realm.get("founded", false))


static func realm_name(gs) -> String:
	return String(gs.realm.get("name", cfg().default_name))


static func _loc_name(id: String) -> String:
	return String(DataDB.get_location(id).get("name", id))


static func _fac_name(f: String) -> String:
	return String(DataDB.get_faction(f).get("name", f))


## Królestwa, z którymi można prowadzić politykę.
static func powers() -> Array:
	var out := []
	for f in DataDB.factions:
		if f != ID and not WILD.has(f):
			out.append(f)
	return out


static func _shift(gs, f: String, d: int) -> void:
	gs.faction_relations[f] = clampi(gs.relation(f) + d, -100, 100)


## Frakcja państwa istnieje tylko po proklamacji; jej stosunki to stosunki gracza
## (AI mapy i wojny czyta DataDB.factions).
static func sync(gs) -> void:
	if not founded(gs):
		DataDB.factions.erase(ID)
		for f in DataDB.factions:
			DataDB.factions[f].get("relations", {}).erase(ID)
		return
	var rel := {}
	for w in WILD:
		rel[w] = -100
	for f in powers():
		var r: int = gs.relation(f)
		if truce_active(gs, f):
			r = maxi(r, 0)
		rel[f] = r
		var theirs: Dictionary = DataDB.factions[f].get("relations", {})
		theirs[ID] = r
	var mine: Dictionary = DataDB.factions.get(ID, {})
	mine.merge({ "id": ID, "player_relation": 100 })
	mine.merge(cfg().faction)
	mine["name"] = realm_name(gs)
	mine["relations"] = rel
	DataDB.factions[ID] = mine


static func towns(gs) -> Array:
	var out := []
	for id in DataDB.locations:
		if String(gs.location_owner.get(id, "")) == ID:
			out.append(id)
	out.sort()
	return out


static func is_vassal_party(p: Dictionary) -> bool:
	return p.has("vassal")


# ---------------------------------------------------------------- proklamacja

static func found_error(gs, loc_id: String) -> String:
	var c: Dictionary = cfg().found
	if founded(gs):
		return "Masz już własne państwo."
	if Career.in_service(gs):
		return "Najpierw odejdź ze służby: nie można mieć pana i własnej korony."
	var loc := DataDB.get_location(loc_id)
	if not String(loc.get("type", "")) in c.types:
		return "Państwo proklamuje się w mieście, miasteczku albo twierdzy."
	var owner := WarSim.owner_of(loc_id, gs.location_owner, DataDB.locations)
	if owner == "pomiot" or owner == "orkowie":
		return "Najpierw trzeba odbić to miejsce."
	if gs.fame < int(c.min_fame):
		return "Za mała sława (potrzeba: %d)." % int(c.min_fame)
	if gs.party_size() < int(c.min_party):
		return "Potrzebujesz co najmniej %d ludzi." % int(c.min_party)
	if gs.gold < int(c.cost):
		return "Potrzebujesz %d zł." % int(c.cost)
	return ""


static func found(gs, loc_id: String, p_name: String) -> String:
	var err := found_error(gs, loc_id)
	if err != "":
		return err
	gs.gold -= int(cfg().found.cost)
	var owner := WarSim.owner_of(loc_id, gs.location_owner, DataDB.locations)
	var nm := p_name.strip_edges()
	gs.realm.founded = true
	gs.realm.name = nm if nm != "" else String(cfg().default_name)
	gs.realm.capital = loc_id
	gs.realm.since = gs.day
	# miasta zdobyte własną szablą przechodzą pod nową koronę bez sporu
	var mine: Array = [loc_id]
	for l in gs.realm.conquered:
		if WarSim.owner_of(l, gs.location_owner, DataDB.locations) == gs.player_faction and not mine.has(l):
			mine.append(l)
	if not loc_id in gs.realm.conquered and powers().has(owner):
		_shift(gs, owner, int(cfg().found.rebellion_relation))
	for l in mine:
		WarSim.transfer(l, ID, gs.location_owner, gs.sieges, gs.map_parties, DataDB.locations)
		gs.recruit_pools.erase(l)
	gs.player_faction = ID
	gs.faction_relations[ID] = 100
	gs.parties_dirty = true
	sync(gs)
	Chronicle.add_log(gs, { "day": gs.day, "id": "realm_%d" % gs.day, "kind": "event", "kicker": "Nowa korona",
		"title": realm_name(gs), "text": "W %s ogłoszono nowe państwo: %s." % [_loc_name(loc_id), realm_name(gs)] })
	return ""


# ---------------------------------------------------------------- szlachta i wasale

static func is_noble(gs, companion_id: String) -> bool:
	return gs.realm.get("vassals", {}).has(companion_id)


static func party_of(gs, vid: String) -> Dictionary:
	var v: Dictionary = gs.realm.vassals.get(vid, {})
	if v.is_empty() or int(v.party_id) < 0:
		return {}
	var p := WarSim.find_by_id(gs.map_parties, int(v.party_id))
	return p if String(p.get("vassal", "")) == vid else {}


static func cap(gs) -> int:
	var c: Dictionary = cfg().vassal
	return mini(int(c.cap_max), int(c.cap_base) + int(c.cap_per_town) * towns(gs).size())


static func appoint_error(gs, cid: String) -> String:
	if not founded(gs):
		return "Najpierw załóż własne państwo."
	if not gs.companions.has(cid):
		return "Ten człowiek nie jest w twoim poczcie."
	if gs.is_detached(cid):
		return "Najpierw odwołaj jego oddział."
	if gs.companion_injury.has(cid):
		return "Ranny nie przyjmie nadania."
	if gs.gold < int(cfg().appoint.cost):
		return "Nadanie kosztuje %d zł." % int(cfg().appoint.cost)
	if towns(gs).is_empty():
		return "Państwo bez miasta nie ma czego nadać."
	return ""


static func appoint(gs, cid: String) -> String:
	var err := appoint_error(gs, cid)
	if err != "":
		return err
	gs.gold -= int(cfg().appoint.cost)
	gs.companions.erase(cid)
	gs.companion_roles.erase(cid)
	var v := { "id": cid, "kind": "noble", "name": String(DataDB.companions[cid].name), "party_id": -1,
		"order": "auto", "target": "", "down_until": 0 }
	gs.realm.vassals[cid] = v
	_raise_army(gs, v, int(cfg().appoint.start_men))
	return ""


## Zdjęcie nadania (szlachcic wraca do pocztu) albo zwolnienie wasala. Ludzie, którzy się zmieszczą, idą do ciebie.
static func revoke(gs, vid: String) -> void:
	var v: Dictionary = gs.realm.vassals.get(vid, {})
	if v.is_empty():
		return
	var p := party_of(gs, vid)
	if not p.is_empty():
		for uid in p.units:
			var n := mini(int(p.units[uid]), maxi(0, gs.party_limit() - gs.party_size()))
			if n > 0:
				gs.party[uid] = int(gs.party.get(uid, 0)) + n
		gs.map_parties.erase(p)
	gs.realm.vassals.erase(vid)
	if v.kind == "noble":
		gs.companions.append(vid)
	gs.parties_dirty = true


## Jednostki, które można zwerbować w danym miejscu (lud tej ziemi).
static func _roster(loc_id: String) -> Array:
	var f := String(DataDB.get_location(loc_id).get("faction", "rp"))
	var out := []
	for faction in [f, "rp"]:
		for u in DataDB.units_of_faction(faction):
			if int(u.get("tier", 1)) <= 3 and Infection.recruitable(u) and Bielsko.generic_recruitable(u) \
					and int(u.get("recruit_cost", 0)) > 0 and int(u.get("recruit_cost", 0)) < 400:
				out.append(u)
		if not out.is_empty():
			break
	return out


static func _pick_unit(roster: Array, rng: RandomNumberGenerator) -> Dictionary:
	var total := 0.0
	var weights := []
	for u in roster:
		var w: float = [0.0, 6.0, 3.0, 1.0][clampi(int(u.get("tier", 1)), 1, 3)]
		weights.append(w)
		total += w
	var r := rng.randf() * total
	for i in roster.size():
		r -= float(weights[i])
		if r <= 0.0:
			return roster[i]
	return roster.back()


static func _home_town(gs) -> String:
	var t := towns(gs)
	if t.is_empty():
		return ""
	return String(gs.realm.capital) if t.has(String(gs.realm.capital)) else String(t[0])


static func _raise_army(gs, v: Dictionary, men: int) -> Dictionary:
	var home := _home_town(gs)
	if home == "":
		return {}
	var units := {}
	var roster := _roster(home)
	for i in men:
		var u := _pick_unit(roster, gs.rng)
		units[u.id] = int(units.get(u.id, 0)) + 1
	var loc := DataDB.get_location(home)
	var p := MapAI.make_party({ "name": "Chorągiew " + String(v.name), "faction": ID }, gs.next_party_id,
		Vector2(float(loc.x), float(loc.z)), gs.rng)
	p.units = units
	_make_vassal_party(p, String(v.id))
	if v.kind == "lord":
		p["lord_id"] = String(v.id).trim_prefix("lord:")   # ten sam wódz, nie pojawi się drugi raz
	gs.next_party_id += 1
	gs.map_parties.append(p)
	v.party_id = int(p.id)
	gs.parties_dirty = true
	return p


static func _make_vassal_party(p: Dictionary, vid: String) -> void:
	p.faction = ID
	p["vassal"] = vid
	p["army"] = true
	p["state"] = "march"
	p["goal"] = ""
	p["siege_left"] = 0.0
	p["hold_left"] = 1.0e9
	p.erase("escort_until")
	p.erase("nemesis")


static func order(gs, vid: String, kind: String, target := "") -> String:
	var v: Dictionary = gs.realm.vassals.get(vid, {})
	if v.is_empty() or not ORDERS.has(kind):
		return "Nie ma takiego rozkazu."
	var p := party_of(gs, vid)
	if p.is_empty():
		return "Tego chorążego nie ma teraz w polu."
	if kind == "attack":
		var err := attack_error(gs, p, target)
		if err != "":
			return err
	if kind == "guard" and String(gs.location_owner.get(target, "")) != ID:
		return "Strzec można tylko własnych miast."
	v.order = kind
	v.target = target
	_apply(gs, v, p)
	gs.parties_dirty = true
	return ""


static func attack_error(gs, p: Dictionary, target: String) -> String:
	if not attackable(gs, target):
		return "Nie prowadzisz wojny z panem tego miejsca."
	if MapAI.size_of(p) < int(cfg().vassal.attack_min):
		return "Za mało ludzi na oblężenie (potrzeba %d)." % int(cfg().vassal.attack_min)
	return ""


static func at_war(gs, f: String) -> bool:
	return powers().has(f) and f != ID and gs.is_hostile(f)


static func attackable(gs, loc_id: String) -> bool:
	var l := DataDB.get_location(loc_id)
	return String(l.get("type", "")) in ["city", "town", "fort"] and at_war(gs, WarSim.owner_of(loc_id, gs.location_owner, DataDB.locations))


static func _nearest(from: Vector2, ids: Array) -> String:
	var best := ""
	var bd := INF
	for id in ids:
		var l := DataDB.get_location(id)
		var d := from.distance_to(Vector2(float(l.x), float(l.z)))
		if d < bd:
			bd = d
			best = id
	return best


static func _march(p: Dictionary, goal: String) -> void:
	# trwające oblężenie tego samego celu zostaje
	if String(p.get("state", "")) == "siege" and String(p.get("goal", "")) == goal:
		return
	p.state = "march"
	p.goal = goal


## Ustawia stan armii zgodnie z rozkazem (wołane co krok mapy).
static func _apply(gs, v: Dictionary, p: Dictionary) -> void:
	var here := Vector2(float(p.x), float(p.z))
	var mine := towns(gs)
	var size := MapAI.size_of(p)
	var c: Dictionary = cfg().vassal
	var target := String(v.target)
	# cel rozkazu przestał mieć sens (miasto zdobyte, utracone, rozejm)
	if v.order == "attack" and not attackable(gs, target):
		v.order = "guard" if mine.has(target) else "auto"
		v.target = target if mine.has(target) else ""
	if v.order == "guard" and not mine.has(String(v.target)):
		v.order = "auto"
		v.target = ""
	p["order_text"] = String(ORDER_NAMES[v.order]) + (": " + _loc_name(v.target) if v.target != "" else "")
	if v.order == "follow":
		p.state = "follow"
		p.goal = ""
		return
	if v.order == "attack":
		_march(p, v.target)
		return
	if mine.is_empty():
		p.state = "follow"
		p.goal = ""
		return
	if v.order == "recruit":
		if size >= cap(gs):
			v.order = "auto"
		_march(p, _nearest(here, mine))
		return
	var besieged := WarSim.besieged(gs.map_parties)
	var guarded: Array = [v.target] if v.order == "guard" else mine
	var threatened: Array = guarded.filter(func(t): return besieged.has(t) and besieged[t].faction != ID)
	if not threatened.is_empty():
		var t := _nearest(here, threatened)
		p.state = "relief"
		p.goal = ""
		p["target_army"] = int(besieged[t].id)
		p["order_text"] = "idzie z odsieczą: " + _loc_name(t)
		return
	if v.order == "guard":
		_march(p, v.target)
		return
	if String(p.state) == "siege" and attackable(gs, String(p.goal)):
		p["order_text"] = "oblega: " + _loc_name(p.goal)
		return
	if size < int(c.refill_below) or (size < int(c.auto_attack_size) and size < cap(gs)):
		_march(p, _nearest(here, mine))
		return
	var enemy: Array = DataDB.locations.keys().filter(func(id): return attackable(gs, id))
	if not enemy.is_empty():
		_march(p, _nearest(here, enemy))
		p["order_text"] = "rusza na: " + _loc_name(p.goal)
		return
	_march(p, _home_town(gs))


## Krok mapy: rozbite chorągwie i rozkazy.
static func think(gs) -> Array:
	var msgs := []
	if not founded(gs):
		return msgs
	sync(gs)
	for vid in gs.realm.vassals:
		var v: Dictionary = gs.realm.vassals[vid]
		if int(v.party_id) < 0:
			continue
		var p := party_of(gs, vid)
		if p.is_empty():
			v.party_id = -1
			v.down_until = gs.day + int(cfg().vassal.down_days)
			v.order = "auto"
			v.target = ""
			msgs.append({ "text": "%s: chorągiew rozbita. Wróci za %d dni." % [v.name, int(cfg().vassal.down_days)], "kind": "bad" })
			continue
		_apply(gs, v, p)
	return msgs


static func daily_income(gs) -> int:
	var sum := 0
	for t in towns(gs):
		sum += int(cfg().income.get(String(DataDB.get_location(t).get("type", "town")), 0))
	return sum


static func weekly_wages(gs) -> int:
	var w := 0.0
	for vid in gs.realm.vassals:
		var p := party_of(gs, vid)
		if not p.is_empty():
			w += Economy.weekly_wage(p.units, DataDB.units)
	return int(round(w * float(cfg().vassal.wage_mult)))


## Werbunek chorągwi stojącej we własnym mieście. Płaci skarb (złoto gracza).
static func _recruit(gs, p: Dictionary) -> void:
	var c: Dictionary = cfg().vassal
	var here := Vector2(float(p.x), float(p.z))
	var town := _nearest(here, towns(gs))
	if town == "" or WarSim.besieged(gs.map_parties).has(town):
		return
	var l := DataDB.get_location(town)
	if here.distance_to(Vector2(float(l.x), float(l.z))) > float(WarSim.cfg().get("siege_radius", 2.2)):
		return
	var n := mini(int(c.recruit_per_day), cap(gs) - MapAI.size_of(p))
	var roster := _roster(town)
	for u in trainable(gs, town):
		if not roster.has(u):
			roster.append(u)
	for i in n:
		var u := _pick_unit(roster, gs.rng)
		var cost := int(round(float(u.recruit_cost) * float(c.recruit_price_mult)))
		if gs.gold < cost:
			return
		gs.gold -= cost
		p.units[u.id] = int(p.units.get(u.id, 0)) + 1


static func on_new_day(gs, rng: RandomNumberGenerator) -> Array:
	var msgs := []
	for f in gs.realm.truces.keys():
		if gs.day >= int(gs.realm.truces[f]):
			gs.realm.truces.erase(f)
			msgs.append({ "text": "Rozejm dobiegł końca: %s." % _fac_name(f), "kind": "warn" })
	for p in gs.map_parties.duplicate():
		if p.has("escort_until") and gs.day >= int(p.escort_until):
			p.erase("escort_until")
			msgs.append({ "text": "%s odłącza się i wraca do siebie." % p.name, "kind": "info" })
	sync(gs)
	if not founded(gs):
		return msgs
	gs.gold += daily_income(gs)
	if (gs.day - 1) % int(DataDB.economy().get("wage_interval_days", 7)) == 0:
		var w := weekly_wages(gs)
		if w > 0:
			var paid := mini(w, gs.gold)
			gs.gold -= paid
			msgs.append({ "text": "Żołd chorągwi twojego państwa: %d zł." % paid, "kind": "info" if paid == w else "bad" })
	for vid in gs.realm.vassals:
		var v: Dictionary = gs.realm.vassals[vid]
		if int(v.party_id) < 0:
			if gs.day >= int(v.down_until) and not _raise_army(gs, v, int(cfg().appoint.start_men)).is_empty():
				msgs.append({ "text": "%s znów zbiera chorągiew." % v.name, "kind": "good" })
			continue
		var p := party_of(gs, vid)
		if not p.is_empty():
			_recruit(gs, p)
	msgs.append_array(_training_day(gs))
	msgs.append_array(_enemy_attack(gs, rng))
	return msgs


## Wrogie królestwa co jakiś czas wyprawiają armię na twoje miasta.
static func _enemy_attack(gs, rng: RandomNumberGenerator) -> Array:
	var c: Dictionary = cfg().enemy_attacks
	var mine := towns(gs).filter(func(t): return String(DataDB.get_location(t).get("type", "")) != "village")
	if mine.is_empty() or gs.day - int(gs.realm.since) < int(c.grace_days):
		return []
	var coming: Array = gs.map_parties.filter(func(p): return WarSim.is_army(p) and not p.has("vassal") and mine.has(String(p.get("goal", ""))))
	if coming.size() >= int(c.max_at_once):
		return []
	for f in powers():
		if not at_war(gs, f) or coming.any(func(p): return p.faction == f) or rng.randf() >= float(c.chance_per_day):
			continue
		var target := String(mine[rng.randi() % mine.size()])
		var tl := DataDB.get_location(target)
		var ctx := Chronicle.war_ctx(gs)
		var from := WarSim.pick_origin(f, Vector2(float(tl.x), float(tl.z)), ctx)
		if from == "":
			continue
		var a := _faction_party(gs, f, from, c.size, "Wojsko: " + _fac_name(f))
		if a.is_empty():
			continue
		a["army"] = true
		a["state"] = "march"
		a["goal"] = target
		a["siege_left"] = 0.0
		a["hold_left"] = 14.0 * 24.0
		return [{ "text": "%s wyrusza na %s!" % [a.name, tl.name], "kind": "bad" }]
	return []


static func _faction_party(gs, f: String, from: String, size_range: Array, p_name: String) -> Dictionary:
	var roster: Array = DataDB.units_of_faction(f).filter(func(u): return int(u.get("tier", 1)) <= 3 and int(u.get("recruit_cost", 0)) > 0 and int(u.get("recruit_cost", 0)) < 400)
	if roster.is_empty():
		return {}
	var loc := DataDB.get_location(from)
	var p := MapAI.make_party({ "name": p_name, "faction": f }, gs.next_party_id, Vector2(float(loc.x), float(loc.z)), gs.rng)
	var units := {}
	for i in gs.rng.randi_range(int(size_range[0]), int(size_range[1])):
		var u := _pick_unit(roster, gs.rng)
		units[u.id] = int(units.get(u.id, 0)) + 1
	p.units = units
	gs.next_party_id += 1
	gs.map_parties.append(p)
	gs.parties_dirty = true
	return p


# ---------------------------------------------------------------- budynki i szkolenie

static func unit_kind(u: Dictionary) -> String:
	if bool(u.get("mounted", false)):
		return "jazda"
	return "strz" if float(u.get("range", 0.0)) > 3.0 else "piech"


static func town_state(gs, loc_id: String) -> Dictionary:
	if not gs.realm.towns.has(loc_id):
		gs.realm.towns[loc_id] = { "lv": {}, "queue": [], "done": {} }
	return gs.realm.towns[loc_id]


static func building_level(gs, loc_id: String, kind: String) -> int:
	return int(gs.realm.get("towns", {}).get(loc_id, {}).get("lv", {}).get(kind, 0))


static func max_level(loc_id: String) -> int:
	return int(cfg().training.max_level.get(String(DataDB.get_location(loc_id).get("type", "town")), 1))


## Poziom budynku potrzebny dla jednostki. Strzelcy z natury są o szczebel wyżej, więc liczą się łagodniej.
static func required_level(u: Dictionary) -> int:
	var t := int(u.get("tier", 1))
	return maxi(1, t - 1) if unit_kind(u) == "strz" else t


static func build_cost(gs, loc_id: String, kind: String) -> int:
	var lv := building_level(gs, loc_id, kind)
	var costs: Array = cfg().training.level_cost
	return int(costs[lv]) if lv < mini(costs.size(), max_level(loc_id)) else -1


static func build(gs, loc_id: String, kind: String) -> String:
	if String(gs.location_owner.get(loc_id, "")) != ID:
		return "To nie twoje miasto."
	var cost := build_cost(gs, loc_id, kind)
	if cost < 0:
		return "Tu nie da się budować wyżej."
	if gs.gold < cost:
		return "Brakuje złota (%d zł)." % cost
	gs.gold -= cost
	town_state(gs, loc_id).lv[kind] = building_level(gs, loc_id, kind) + 1
	return ""


## Jednostki, które można szkolić w tym mieście przy obecnych budynkach.
static func trainable(gs, loc_id: String) -> Array:
	var peoples := [String(DataDB.get_location(loc_id).get("faction", "rp")), "rp"]
	var out := []
	for u in DataDB.units.values():
		var t := int(u.get("tier", 1))
		if not peoples.has(String(u.faction)) or t > 3 or int(u.get("recruit_cost", 0)) <= 0:
			continue
		if not Infection.recruitable(u) or not Bielsko.generic_recruitable(u):
			continue
		if required_level(u) <= building_level(gs, loc_id, unit_kind(u)):
			out.append(u)
	out.sort_custom(func(a, b): return [unit_kind(a), int(a.tier), a.id] < [unit_kind(b), int(b.tier), b.id])
	return out


static func slots_left(gs, loc_id: String, kind: String) -> int:
	var used := 0
	for q in gs.realm.get("towns", {}).get(loc_id, {}).get("queue", []):
		if unit_kind(DataDB.get_unit(q.uid)) == kind:
			used += int(q.n)
	return maxi(0, int(cfg().training.slots_per_level) * building_level(gs, loc_id, kind) - used)


static func train_days(u: Dictionary) -> int:
	var d: Array = cfg().training.days_per_tier
	return int(d[clampi(int(u.get("tier", 1)) - 1, 0, d.size() - 1)])


static func _enqueue(gs, loc_id: String, u: Dictionary, n: int, cost: int) -> String:
	if String(gs.location_owner.get(loc_id, "")) != ID:
		return "To nie twoje miasto."
	if not trainable(gs, loc_id).has(u):
		return "Brakuje odpowiedniego budynku."
	if n <= 0 or slots_left(gs, loc_id, unit_kind(u)) < n:
		return "Brak wolnych miejsc w szkoleniu."
	if gs.gold < cost:
		return "Brakuje złota (%d zł)." % cost
	gs.gold -= cost
	town_state(gs, loc_id).queue.append({ "uid": u.id, "n": n, "ready": gs.day + train_days(u) })
	return ""


## Nowi rekruci wybranego rodzaju.
static func train(gs, loc_id: String, uid: String, n: int) -> String:
	var u := DataDB.get_unit(uid)
	return _enqueue(gs, loc_id, u, n, int(u.get("recruit_cost", 0)) * n)


static func upgrade_cost(uid: String) -> int:
	var u := DataDB.get_unit(uid)
	var to := DataDB.get_unit(String(u.get("upgrades_to", "")))
	return maxi(10, int(to.get("recruit_cost", 0)) - int(u.get("recruit_cost", 0))) if not to.is_empty() else -1


## Doszkolenie własnych ludzi na lepszą jednostkę: odchodzą na plac ćwiczeń i wracają po kilku dniach.
static func drill_men(gs, loc_id: String, uid: String, n: int) -> String:
	var to := DataDB.get_unit(String(DataDB.get_unit(uid).get("upgrades_to", "")))
	if to.is_empty() or int(gs.party.get(uid, 0)) < n:
		return "Nie masz kogo doszkalać."
	var err := _enqueue(gs, loc_id, to, n, upgrade_cost(uid) * n)
	if err != "":
		return err
	gs.party[uid] = int(gs.party[uid]) - n
	if int(gs.party[uid]) <= 0:
		gs.party.erase(uid)
	return ""


## Odbiór wyszkolonych (tylu, ilu się zmieści). Zwraca liczbę.
static func collect(gs, loc_id: String) -> int:
	if String(gs.location_owner.get(loc_id, "")) != ID:
		return 0
	var done: Dictionary = town_state(gs, loc_id).done
	var got := 0
	for uid in done.keys():
		var n := mini(int(done[uid]), maxi(0, gs.party_limit() - gs.party_size()))
		if n <= 0:
			continue
		gs.party[uid] = int(gs.party.get(uid, 0)) + n
		done[uid] = int(done[uid]) - n
		if int(done[uid]) <= 0:
			done.erase(uid)
		got += n
	return got


static func _training_day(gs) -> Array:
	var msgs := []
	for loc in gs.realm.towns:
		var t: Dictionary = gs.realm.towns[loc]
		if String(gs.location_owner.get(loc, "")) != ID:
			t.queue.clear()
			t.done.clear()
			continue
		for q in t.queue.duplicate():
			if gs.day >= int(q.ready):
				t.queue.erase(q)
				t.done[q.uid] = int(t.done.get(q.uid, 0)) + int(q.n)
				msgs.append({ "text": "%s: wyszkolono %d × %s." % [_loc_name(loc), int(q.n), DataDB.get_unit(q.uid).get("name", q.uid)], "kind": "good" })
	return msgs


# ---------------------------------------------------------------- dyplomacja

static func truce_active(gs, f: String) -> bool:
	return gs.day < int(gs.realm.get("truces", {}).get(f, 0))


static func truce_days_left(gs, f: String) -> int:
	return maxi(0, int(gs.realm.truces.get(f, 0)) - gs.day)


static func truce_cost(gs, f: String) -> int:
	var c: Dictionary = cfg().truce
	return int(c.cost_base) + int(c.cost_per_hostility) * maxi(0, -gs.relation(f))


static func truce_error(gs, f: String) -> String:
	if not powers().has(f):
		return "Z nimi nie ma rozmów."
	if truce_active(gs, f):
		return "Rozejm już trwa."
	if not gs.is_hostile(f):
		return "Nie prowadzicie wojny."
	if gs.gold < truce_cost(gs, f):
		return "Rozejm kosztuje %d zł." % truce_cost(gs, f)
	return ""


static func make_truce(gs, f: String) -> String:
	var err := truce_error(gs, f)
	if err != "":
		return err
	gs.gold -= truce_cost(gs, f)
	gs.realm.truces[f] = gs.day + int(cfg().truce.days)
	gs.faction_relations[f] = maxi(gs.relation(f), int(DataDB.battle.map_parties.get("hostile_relation", -15)) + 1)
	# ich armie odstępują od twoich miast i od ciebie
	for p in gs.map_parties:
		if String(p.get("faction", "")) == f:
			p.erase("nemesis")
			if WarSim.is_army(p) and String(gs.location_owner.get(String(p.get("goal", "")), "")) == ID:
				p.state = "hold"
				p.goal = ""
	sync(gs)
	think(gs)
	gs.parties_dirty = true
	return ""


## Atak na stronę, z którą trwa rozejm.
static func break_truce(gs, f: String) -> bool:
	if not truce_active(gs, f):
		return false
	gs.realm.truces.erase(f)
	_shift(gs, f, int(cfg().truce.break_relation))
	gs.fame = maxi(0, gs.fame - int(cfg().truce.break_fame))
	sync(gs)
	return true


static func declare_war(gs, f: String) -> String:
	if not founded(gs) or not powers().has(f):
		return "Wojnę wypowiada tylko państwo państwu."
	if truce_active(gs, f):
		return "Trwa rozejm."
	gs.faction_relations[f] = mini(gs.relation(f), int(cfg().war_relation))
	sync(gs)
	gs.parties_dirty = true
	return ""


static func gift(gs, f: String) -> String:
	var c: Dictionary = cfg().gift
	if not powers().has(f):
		return "Z nimi nie ma rozmów."
	if gs.gold < int(c.cost):
		return "Brakuje złota (%d zł)." % int(c.cost)
	gs.gold -= int(c.cost)
	_shift(gs, f, int(c.relation))
	sync(gs)
	return ""


static func reinforce_error(gs, f: String) -> String:
	var c: Dictionary = cfg().reinforce
	if not powers().has(f):
		return "Z nimi nie ma rozmów."
	if gs.relation(f) < int(c.min_relation):
		return "Potrzebne stosunki: %d." % int(c.min_relation)
	if gs.map_parties.any(func(p): return p.has("escort_until") and p.faction == f):
		return "Ich chorągiew już jedzie z tobą."
	if gs.gold < int(c.cost):
		return "Brakuje złota (%d zł)." % int(c.cost)
	return ""


## Sojusznicze posiłki: oddział pojawia się przy tobie i jedzie z tobą przez kilka dni.
static func reinforce(gs, f: String) -> String:
	var err := reinforce_error(gs, f)
	if err != "":
		return err
	var c: Dictionary = cfg().reinforce
	var near := _nearest(Vector2(gs.party_position.x, gs.party_position.z), DataDB.locations.keys())
	var p := _faction_party(gs, f, near, c.size, "Posiłki: " + _fac_name(f))
	if p.is_empty():
		return "Nie mają kogo przysłać."
	gs.gold -= int(c.cost)
	p.x = gs.party_position.x + 0.8
	p.z = gs.party_position.z + 0.8
	p["escort_until"] = gs.day + int(c.days)
	_shift(gs, f, int(c.relation))
	sync(gs)
	return ""


# ---------------------------------------------------------------- przekonywanie

static func can_be_persuaded(gs, p: Dictionary) -> bool:
	var f := String(p.get("faction", "bandy"))
	return powers().has(f) and not p.has("vassal") and not p.has("escort_until") and not p.has("garrison_of") \
		and not gs.is_hostile(f) and not bool(p.get("nemesis", false))


## Czy wódz tego oddziału może przejść na stałe do twojego państwa.
static func can_defect(gs, p: Dictionary) -> bool:
	var lid := String(p.get("lord_id", ""))
	return founded(gs) and lid != "" and Lords.defs().has(lid) and not bool(Lords.defs()[lid].get("leader", false)) \
		and not gs.realm.vassals.has("lord:" + lid)


static func persuade_cost(p: Dictionary) -> int:
	return MapAI.size_of(p) * int(cfg().persuade.cost_per_man)


static func persuade_chance(gs, p: Dictionary) -> float:
	var c: Dictionary = cfg().persuade
	var ch: float = float(c.base) + gs.relation(String(p.faction)) * float(c.per_relation) + gs.fame * float(c.per_fame) \
		+ (Hero.attr(gs.hero, "dowodzenie") - 3) * float(c.per_leadership)
	var lid := String(p.get("lord_id", ""))
	if lid != "" and Lords.defs().has(lid):
		ch += Lords.relation(lid) * float(c.per_lord_relation)
		if can_defect(gs, p):
			ch -= 0.15     # zmiana pana na stałe to poważniejsza decyzja
	return clampf(ch, 0.05, 0.9)


static func persuade_error(gs, p: Dictionary) -> String:
	if not can_be_persuaded(gs, p):
		return "Ten oddział nie będzie z tobą rozmawiał."
	if gs.day < int(p.get("asked_until", 0)):
		return "Niedawno odmówili. Spróbuj za kilka dni."
	if gs.gold < persuade_cost(p):
		return "Potrzeba %d zł na obietnice." % persuade_cost(p)
	return ""


## Zwraca { ok, text }. Wódz (gdy masz państwo) zostaje wasalem, inni jadą z tobą kilka dni.
static func persuade(gs, p: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var err := persuade_error(gs, p)
	if err != "":
		return { "ok": false, "text": err }
	var c: Dictionary = cfg().persuade
	if rng.randf() >= persuade_chance(gs, p):
		p["asked_until"] = gs.day + int(c.retry_days)
		return { "ok": false, "text": "%s odmawia. Na razie." % p.name }
	gs.gold -= persuade_cost(p)
	if can_defect(gs, p):
		var lid := String(p.lord_id)
		var vid := "lord:" + lid
		var nm := String(Lords.defs()[lid].name)
		_shift(gs, String(p.faction), int(c.defect_relation))
		var v := { "id": vid, "kind": "lord", "name": nm, "party_id": int(p.id), "order": "auto", "target": "", "down_until": 0 }
		gs.realm.vassals[vid] = v
		_make_vassal_party(p, vid)
		p.name = "Chorągiew " + nm
		sync(gs)
		_apply(gs, v, p)
		gs.parties_dirty = true
		return { "ok": true, "text": "%s przysięga wierność: %s." % [nm, realm_name(gs)] }
	p["escort_until"] = gs.day + int(c.escort_days)
	return { "ok": true, "text": "%s dołącza do ciebie na %d dni." % [p.name, int(c.escort_days)] }

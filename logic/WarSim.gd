class_name WarSim
extends RefCounted
## Wojna wielkich armii: marsz na wrogie miasto, oblężenie, zdobycie albo odsiecz.
## Armie to zwykłe oddziały z GameState.map_parties z dodatkowymi polami:
##   army: true, state: "march" | "siege" | "relief" | "hold", goal: id miejsca,
##   siege_left: godziny do upadku, target_army: id oblegających (odsiecz), hold_left: godziny.
## Czysta logika na słownikach; ruch po mapie robi MapParty. Liczby w chronicle.json -> war.


static func cfg() -> Dictionary:
	return DataDB.chronicle.get("war", {})


static func is_army(p: Dictionary) -> bool:
	return bool(p.get("army", false))


static func armies(parties: Array) -> Array:
	return parties.filter(func(p): return is_army(p))


## Kto dziś włada miejscem (nadpisania z `owners` albo faktyczna frakcja z danych).
static func owner_of(loc_id: String, owners: Dictionary, locations: Dictionary) -> String:
	return String(owners.get(loc_id, locations.get(loc_id, {}).get("faction", "")))


## Nowa armia z szablonu z chronicle.json -> war.templates, stojąca w miejscu `from`.
static func make_army(template_id: String, id: int, from_loc: Dictionary, goal: String, rng: RandomNumberGenerator) -> Dictionary:
	var t: Dictionary = cfg().get("templates", {}).get(template_id, {})
	if t.is_empty():
		return {}
	var d := MapAI.make_party(t, id, Vector2(float(from_loc.x), float(from_loc.z)), rng)
	d["army"] = true
	d["goal"] = goal
	d["state"] = "march" if goal != "" else "hold"
	d["siege_left"] = 0.0
	d["hold_left"] = float(cfg().get("hold_days", 14)) * 24.0
	return d


## Godziny oblężenia dla miejsca danego typu; większa armia szybciej łamie obronę.
static func siege_hours(loc: Dictionary, army: Dictionary, c := {}) -> float:
	var w: Dictionary = c if not c.is_empty() else cfg()
	var days := float(w.get("siege_days", {}).get(loc.get("type", "town"), 4))
	var ref := float(w.get("siege_size_ref", 70))
	var cl: Array = w.get("siege_size_clamp", [0.6, 1.5])
	var factor := clampf(sqrt(ref / maxf(float(MapAI.size_of(army)), 1.0)), float(cl[0]), float(cl[1]))
	# twierdze (sieges.json -> fortresses.<id>.war_siege_mult) wytrzymują dłużej niż zwykłe miejsca tego typu
	var hold := float(SiegeRules.fortress(String(loc.get("id", ""))).get("war_siege_mult", 1.0)) if loc.has("id") and c.is_empty() else 1.0
	return days * 24.0 * factor * hold


static func besieger_of(parties: Array, loc_id: String) -> Dictionary:
	for p in parties:
		if is_army(p) and p.get("state", "") == "siege" and p.get("goal", "") == loc_id:
			return p
	return {}


static func find_by_id(parties: Array, id: int) -> Dictionary:
	for p in parties:
		if int(p.get("id", -1)) == id:
			return p
	return {}


## Miejsca pod oblężeniem: id -> armia.
static func besieged(parties: Array) -> Dictionary:
	var out := {}
	for p in parties:
		if is_army(p) and p.get("state", "") == "siege":
			out[String(p.goal)] = p
	return out


## Jeden krok wojny o `dh` godzin. ctx: { locations, owners (zmieniane), sieges (zmieniane),
## player_location }. Zwraca zdarzenia: { type: siege_start | captured | lifted | disbanded, ... }.
static func tick(parties: Array, dh: float, ctx: Dictionary) -> Array:
	var c := cfg()
	var locs: Dictionary = ctx.locations
	var owners: Dictionary = ctx.owners
	var sieges: Dictionary = ctx.sieges
	var events: Array = []
	for a in parties.duplicate():
		if not is_army(a):
			continue
		match String(a.get("state", "hold")):
			"march":
				var goal: Dictionary = locs.get(String(a.get("goal", "")), {})
				if goal.is_empty():
					a.state = "hold"
					continue
				if owner_of(goal.id, owners, locs) == a.faction:
					if not a.has("vassal"):      # chorągiew wasala stoi w mieście jako załoga
						a.state = "hold"
					continue
				if Vector2(float(a.x), float(a.z)).distance_to(Vector2(float(goal.x), float(goal.z))) <= float(c.get("siege_radius", 2.2)):
					a.state = "siege"
					a.siege_left = siege_hours(goal, a, c)
					if a.has("vassal"):
						a.siege_left *= float(DataDB.realm.get("vassal", {}).get("siege_time_mult", 1.0))
					a.mode = "siege"
					if not sieges.has(goal.id):
						sieges[goal.id] = { "army": int(a.id), "day": int(ctx.get("day", 0)) }
					events.append({ "type": "siege_start", "army": a, "loc": goal.id })
			"siege":
				var gid := String(a.get("goal", ""))
				var left := float(a.get("siege_left", 0.0)) - dh
				# gdy gracz siedzi w mieście, obrona trzyma się do jego wyjścia
				if String(ctx.get("player_location", "")) == gid:
					left = maxf(left, 1.0)
				a.siege_left = left
				if left <= 0.0:
					if not a.has("vassal"):
						parties.erase(a)
					var prev := transfer(gid, String(a.faction), owners, sieges, parties, locs)
					if a.has("vassal"):
						var keep := 1.0 - float(DataDB.realm.get("vassal", {}).get("capture_losses", 0.25))
						for uid in a.units:
							a.units[uid] = maxi(1, int(round(float(a.units[uid]) * keep)))
					events.append({ "type": "captured", "army": a.duplicate(), "loc": gid, "from": prev })
			"relief":
				if find_by_id(parties, int(a.get("target_army", -1))).is_empty():
					a.state = "hold"
					a.goal = ""
			_:
				a["hold_left"] = float(a.get("hold_left", 0.0)) - dh
				if a.hold_left <= 0.0:
					events.append({ "type": "disbanded", "army": a.duplicate(), "loc": "" })
					parties.erase(a)
	# oblężenie, którego sprawcy już nie ma (rozbity w bitwie albo starciu)
	for gid in sieges.keys():
		if bool(sieges[gid].get("player", false)):
			continue      # oblężenie prowadzi gracz (SiegeRules), nie armia z mapy
		var b := find_by_id(parties, int(sieges[gid].get("army", -1)))
		if b.is_empty() or b.get("state", "") != "siege":
			var other := besieger_of(parties, String(gid))
			if not other.is_empty():
				sieges[gid].army = int(other.id)
				continue
			sieges.erase(gid)
			events.append({ "type": "lifted", "loc": String(gid) })
	return events


## Zmiana właściciela miejsca (zdobycie przez armię albo przez gracza): zdejmuje oblężenie,
## a armie, które szły na to miejsce albo je oblegały, przechodzą w postój. Zwraca dawnego właściciela.
static func transfer(loc_id: String, faction: String, owners: Dictionary, sieges: Dictionary, parties: Array, locations: Dictionary) -> String:
	var prev := owner_of(loc_id, owners, locations)
	owners[loc_id] = faction
	sieges.erase(loc_id)
	for o in parties:
		if is_army(o) and o.get("goal", "") == loc_id and o.get("state", "") in ["siege", "march"]:
			o.state = "hold"
	return prev


## Cel marszu dla agresora: najbliższe wrogie miejsce z target_types (retake_only: tylko utracone).
## Zwraca id miejsca albo "".
static func pick_target(faction: String, from: Vector2, retake_only: bool, ctx: Dictionary, rng: RandomNumberGenerator) -> String:
	var c := cfg()
	var locs: Dictionary = ctx.locations
	var facs: Dictionary = ctx.get("factions", DataDB.factions)
	var busy := {}
	for p in ctx.get("parties", []):
		if is_army(p) and p.get("goal", "") != "":
			busy[String(p.goal)] = true
	var cands: Array = []
	for id in locs:
		var l: Dictionary = locs[id]
		if not (l.type in c.get("target_types", ["town"])) or busy.has(id):
			continue
		var own := owner_of(id, ctx.owners, locs)
		if own == faction or own == "pomiot" or (own == "orkowie" and String(l.faction) == "orkowie"):
			continue
		if retake_only:
			if l.faction != faction:
				continue
		elif int(facs.get(faction, {}).get("relations", {}).get(own, 0)) > int(c.get("enemy_relation", -40)):
			continue
		cands.append({ "id": id, "d": from.distance_to(Vector2(float(l.x), float(l.z))) })
	if cands.is_empty():
		return ""
	cands.sort_custom(func(x, y): return x.d < y.d)
	var top := mini(3, cands.size())
	return String(cands[rng.randi_range(0, top - 1)].id)


## Najbliższe miejsce typu miasto/forteca/miasteczko należące do frakcji (skąd wyrusza armia).
static func pick_origin(faction: String, toward: Vector2, ctx: Dictionary, exclude := "") -> String:
	var c := cfg()
	var best := ""
	var bd := INF
	for id in ctx.locations:
		var l: Dictionary = ctx.locations[id]
		if id == exclude or not (l.type in c.get("target_types", ["town"])):
			continue
		if owner_of(id, ctx.owners, ctx.locations) != faction:
			continue
		var d := toward.distance_to(Vector2(float(l.x), float(l.z)))
		if d < bd:
			bd = d
			best = id
	return best


## Codzienna próba wyprawy: zwraca nową armię albo {}. ctx: locations, owners, parties, factions, next_id.
static func launch(day: int, ctx: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var c := cfg()
	if day < int(c.get("auto_start_day", 40)):
		return {}
	var parties: Array = ctx.parties
	if armies(parties).filter(func(p): return not p.has("vassal")).size() >= int(c.get("max_armies", 3)):
		return {}
	if rng.randf() >= float(c.get("launch_chance_per_day", 0.05)):
		return {}
	var ag: Dictionary = c.get("aggressors", {})
	var ids: Array = ag.keys()
	var total := 0.0
	for f in ids:
		total += float(ag[f].get("weight", 1))
	var roll := rng.randf() * total
	var faction: String = ids[0]
	for f in ids:
		roll -= float(ag[f].get("weight", 1))
		if roll <= 0.0:
			faction = f
			break
	var spec: Dictionary = ag[faction]
	var o := pick_origin(faction, Vector2(40, 20), ctx)
	if o == "":
		return {}
	var origin: Dictionary = ctx.locations[o]
	var target := pick_target(faction, Vector2(float(origin.x), float(origin.z)), bool(spec.get("retake_only", false)), ctx, rng)
	if target == "":
		return {}
	# wyrusza z najbliższego własnego miejsca względem celu
	var tl: Dictionary = ctx.locations[target]
	o = pick_origin(faction, Vector2(float(tl.x), float(tl.z)), ctx)
	origin = ctx.locations[o]
	return make_army(String(spec.template), int(ctx.next_id), origin, target, rng)


## Odsiecz dla oblężonego miejsca: armia właściciela z najbliższego własnego miejsca. {} gdy brak.
static func make_relief(besieger: Dictionary, loc_id: String, ctx: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var c := cfg()
	var owner := owner_of(loc_id, ctx.owners, ctx.locations)
	var tid: String = c.get("relief_templates", {}).get(owner, "")
	if tid == "" or rng.randf() >= float(c.get("relief_chance", 0.5)):
		return {}
	var tl: Dictionary = ctx.locations[loc_id]
	var o := pick_origin(owner, Vector2(float(tl.x), float(tl.z)), ctx, loc_id)
	if o == "":
		return {}
	var ol: Dictionary = ctx.locations[o]
	if Vector2(float(ol.x), float(ol.z)).distance_to(Vector2(float(tl.x), float(tl.z))) > float(c.get("relief_max_distance", 70)):
		return {}
	var a := make_army(tid, int(ctx.next_id), ol, "", rng)
	if a.is_empty():
		return {}
	a.state = "relief"
	a.target_army = int(besieger.id)
	a.hold_left = float(c.get("relief_hold_days", 8)) * 24.0
	return a

class_name Chronicle
extends RefCounted
## Kronika 1648-49: kalendarz, wydarzenia fabularne (każde raz, w swoim dniu)
## i obsługa zdarzeń wojny (WarSim). Dane w data/chronicle.json.
## `gs` to stan gry (autoload GameState albo jego zamiennik w testach).


static func cfg() -> Dictionary:
	return DataDB.chronicle


# --- kalendarz ---

static func is_leap(y: int) -> bool:
	return (y % 4 == 0 and y % 100 != 0) or y % 400 == 0


static func days_in_month(y: int, m: int) -> int:
	if m == 2:
		return 29 if is_leap(y) else 28
	return 30 if m in [4, 6, 9, 11] else 31


## Dzień gry (1 = start_date) -> { year, month, day }.
static func date_of(day: int, c := {}) -> Dictionary:
	var conf: Dictionary = c if not c.is_empty() else cfg()
	var s: Dictionary = conf.get("start_date", { "year": 1648, "month": 4, "day": 1 })
	var y := int(s.year)
	var m := int(s.month)
	var d := int(s.day)
	var off := maxi(day - 1, 0)
	while off > 0:
		var left := days_in_month(y, m) - d
		if off <= left:
			d += off
			off = 0
		else:
			off -= left + 1
			d = 1
			m += 1
			if m > 12:
				m = 1
				y += 1
	return { "year": y, "month": m, "day": d }


static func date_text(day: int, c := {}) -> String:
	var conf: Dictionary = c if not c.is_empty() else cfg()
	var dt := date_of(day, conf)
	var names: Array = conf.get("month_names", [])
	return "%d %s %d" % [dt.day, names[dt.month - 1] if dt.month <= names.size() else str(dt.month), dt.year]


# --- wydarzenia ---

## Wydarzenia, których dzień już nadszedł, a które jeszcze się nie odbyły.
## Zwraca [{ event, stale }]; stale = spóźnione o więcej niż stale_days (np. wczytany stary zapis).
static func due(day: int, fired: Array, events: Array, stale_days: int) -> Array:
	var out: Array = []
	for ev in events:
		if int(ev.get("day", 0)) <= day and not fired.has(ev.id):
			out.append({ "event": ev, "stale": day - int(ev.day) > stale_days })
	out.sort_custom(func(a, b): return int(a.event.day) < int(b.event.day))
	return out


## Mnożnik cen werbunku z aktywnych flag kroniki (flagi: nazwa -> do którego dnia).
static func recruit_mult(flags: Dictionary, day: int, c := {}) -> float:
	var conf: Dictionary = c if not c.is_empty() else cfg()
	var m := 1.0
	for f in flags:
		if int(flags[f]) >= day:
			m *= float(conf.get("flags", {}).get(f, {}).get("recruit_mult", 1.0))
	return m


static func add_log(gs, entry: Dictionary) -> void:
	gs.chronicle_log.append(entry)
	var mx := int(cfg().get("log_max", 120))
	while gs.chronicle_log.size() > mx:
		gs.chronicle_log.pop_front()


static func apply_effects(gs, ev: Dictionary) -> void:
	var fx: Dictionary = ev.get("effects", {})
	var rels: Dictionary = fx.get("relations", {})
	for f in rels:
		gs.faction_relations[f] = clampi(gs.relation(f) + int(rels[f]), -100, 100)
	gs.fame = maxi(0, gs.fame + int(fx.get("fame", 0)))
	gs.morale = clampi(gs.morale + int(fx.get("morale", 0)), 0, 100)
	var flags: Dictionary = fx.get("flags", {})
	for f in flags:
		gs.chronicle_flags[f] = gs.day + int(flags[f].get("days", 30))
	var owners: Dictionary = fx.get("owners", {})
	for id in owners:
		gs.location_owner[id] = String(owners[id])
		gs.recruit_pools.erase(id)
		gs.sieges.erase(id)
	for spec in fx.get("armies", []):
		var from_loc: Dictionary = DataDB.get_location(String(spec.get("from", "")))
		if from_loc.is_empty():
			continue
		var a := WarSim.make_army(String(spec.template), gs.next_party_id, from_loc, String(spec.get("goal", "")), gs.rng)
		if a.is_empty():
			continue
		gs.next_party_id += 1
		gs.map_parties.append(a)
		gs.parties_dirty = true


## Codzienny krok kroniki: wydarzenia z kalendarza i losowe wyprawy. Zwraca wpisy do pokazania w oknie.
static func on_new_day(gs) -> Array:
	var shown: Array = []
	var c := cfg()
	if c.is_empty():
		return shown
	for item in due(gs.day, gs.chronicle_fired, c.get("events", []), int(c.get("stale_days", 30))):
		var ev: Dictionary = item.event
		gs.chronicle_fired.append(ev.id)
		if not item.stale:
			apply_effects(gs, ev)
		var entry := { "day": int(ev.day), "id": ev.id, "title": ev.title, "text": ev.text,
			"kicker": ev.get("kicker", "Wieści z kraju"), "kind": "event" }
		add_log(gs, entry)
		if not item.stale:
			shown.append(entry)
	var ctx := war_ctx(gs)
	var a := WarSim.launch(gs.day, ctx, gs.rng)
	if not a.is_empty():
		gs.next_party_id += 1
		gs.map_parties.append(a)
		gs.parties_dirty = true
		var target: String = DataDB.get_location(String(a.goal)).get("name", "")
		gs.notify_war("%s wyrusza na %s." % [a.name, target], "warn")
		add_log(gs, { "day": gs.day, "id": "march_%d" % int(a.id), "kind": "war",
			"title": "%s ruszyło na %s" % [a.name, target], "text": "Wojsko maszeruje na %s." % target })
	return shown


static func war_ctx(gs) -> Dictionary:
	return { "locations": DataDB.locations, "owners": gs.location_owner, "sieges": gs.sieges,
		"parties": gs.map_parties, "factions": DataDB.factions, "next_id": gs.next_party_id,
		"player_location": gs.current_location, "day": gs.day }


## Krok wojny: ruch oblężenia i obsługa zdarzeń (powiadomienia, wpisy, odsiecz).
static func war_step(gs, dh: float) -> Array:
	var ctx := war_ctx(gs)
	var events := WarSim.tick(gs.map_parties, dh, ctx)
	var shown: Array = []
	for e in events:
		var loc_name: String = DataDB.get_location(String(e.get("loc", ""))).get("name", "")
		match e.type:
			"siege_start":
				gs.notify_war("%s oblega: %s." % [e.army.name, loc_name], "bad" if WarSim.owner_of(e.loc, gs.location_owner, DataDB.locations) == gs.player_faction else "warn")
				add_log(gs, { "day": gs.day, "id": "siege_%s_%d" % [e.loc, gs.day], "kind": "war",
					"title": "Oblężenie: %s" % loc_name, "text": "%s stanęło pod murami miasta %s." % [e.army.name, loc_name] })
				ctx.next_id = gs.next_party_id
				var relief := WarSim.make_relief(e.army, e.loc, ctx, gs.rng)
				if not relief.is_empty():
					gs.next_party_id += 1
					gs.map_parties.append(relief)
					gs.parties_dirty = true
			"captured":
				var fname: String = DataDB.get_faction(e.army.faction).get("name", e.army.faction)
				var entry := { "day": gs.day, "id": "capt_%s_%d" % [e.loc, gs.day], "kind": "war",
					"kicker": "Wieści z kraju", "title": "%s padło" % loc_name,
					"text": "%s zdobyło %s po oblężeniu. Od dziś miasto należy do: %s." % [e.army.name, loc_name, fname] }
				add_log(gs, entry)
				shown.append(entry)
				gs.recruit_pools.erase(e.loc)
				Infection.on_captured(gs, String(e.loc), String(e.get("from", "")), String(e.army.faction))
				Orcs.on_captured(gs, String(e.loc), String(e.get("from", "")), String(e.army.faction))
				EventBus.town_captured.emit(String(e.loc), false)
				if e.army.faction != gs.player_faction and DataDB.get_location(e.loc).get("faction", "") == gs.player_faction:
					gs.faction_relations[e.army.faction] = clampi(gs.relation(e.army.faction) + int(WarSim.cfg().get("capture_relation_penalty", -4)), -100, 100)
				gs.parties_dirty = true
			"lifted":
				gs.notify_war("Oblężenie miasta %s zdjęte." % loc_name, "good")
				add_log(gs, { "day": gs.day, "id": "lift_%s_%d" % [e.loc, gs.day], "kind": "war",
					"title": "Odsiecz pod %s" % loc_name, "text": "Oblężenie miasta %s zostało przerwane." % loc_name })
				gs.parties_dirty = true
			"disbanded":
				gs.parties_dirty = true
	return shown


## Gracz rozbił oddział: jeśli to armia oblegająca, nagroda za odsiecz. Zwraca true, gdy tak było.
static func on_army_beaten(gs, army: Dictionary) -> bool:
	if not WarSim.is_army(army):
		return false
	gs.parties_dirty = true
	if army.get("state", "") != "siege":
		return false
	var c := WarSim.cfg()
	var gid := String(army.goal)
	var loc: Dictionary = DataDB.get_location(gid)
	gs.sieges.erase(gid)
	gs.fame += int(c.get("relief_fame", 25))
	var owner := WarSim.owner_of(gid, gs.location_owner, DataDB.locations)
	if owner != "":
		gs.faction_relations[owner] = clampi(gs.relation(owner) + int(c.get("relief_relation", 8)), -100, 100)
	gs.notify_war("Oblężenie miasta %s przerwane! Sława rośnie." % loc.get("name", gid), "good")
	add_log(gs, { "day": gs.day, "id": "relief_%s_%d" % [gid, gs.day], "kind": "war",
		"title": "Odsiecz pod %s" % loc.get("name", gid),
		"text": "Rozbiłeś %s i zdjąłeś oblężenie miasta %s." % [army.get("name", "wojsko"), loc.get("name", gid)] })
	return true

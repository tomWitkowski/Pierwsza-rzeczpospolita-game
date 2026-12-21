class_name Strongholds
extends RefCounted
## Stałe twierdze: pięć orczych w Tatrach (data/orcs.json -> permanent) i cztery gniazda roju
## w Niderlandach (data/infection.json -> permanent). Pokonana załoga milknie na `down_days`,
## a gdyby ktoś zdobył twierdzę (oblężenie, wojna armii), wraca ona w ręce swojej frakcji
## po `respawn_days`. Czysta logika na stanie `gs` z polem
##   strongholds { down: id -> dzień końca ciszy, lost: id -> dzień powrotu do frakcji }, location_owner, sieges,
##   recruit_pools, map_parties, day.

const SOURCES := { "orkowie": "orcs_cfg", "pomiot": "infection_cfg" }


static func default_state() -> Dictionary:
	return { "down": {}, "lost": {} }


static func _section(faction: String) -> Dictionary:
	var db: Node = _db()
	var cfg: Dictionary = db.get(String(SOURCES.get(faction, "orcs_cfg")))
	return cfg.get("permanent", {})


## Id stałych twierdz danej frakcji.
static func ids_of(faction: String) -> Array:
	return _section(faction).get("ids", [])


static func faction_of(loc_id: String) -> String:
	for f in SOURCES:
		if loc_id in ids_of(String(f)):
			return String(f)
	return ""


static func is_stronghold(loc_id: String) -> bool:
	return faction_of(loc_id) != ""


static func all_ids() -> Array:
	var out: Array = []
	for f in SOURCES:
		out.append_array(ids_of(String(f)))
	return out


## Czy załoga milczy po porażce.
static func is_down(gs, loc_id: String) -> bool:
	return int(gs.day) < int(gs.strongholds.get("down", {}).get(loc_id, 0))


static func owner_of(gs, loc_id: String) -> String:
	return String(gs.location_owner.get(loc_id, _db().get_location(loc_id).get("faction", "")))


## Pokonano załogę: twierdza milczy (bez załogi i wypraw z niej). Zwraca { fame, relation, until, faction }.
static func on_defeated(gs, loc_id: String) -> Dictionary:
	var f := faction_of(loc_id)
	var sec := _section(f)
	var until := int(gs.day) + int(sec.get("down_days", 45))
	gs.strongholds.down[loc_id] = until
	clear_garrison(gs, loc_id)
	return { "until": until, "fame": int(sec.get("fame", 100)), "relation": int(sec.get("relation", 10)), "faction": f }


static func clear_garrison(gs, loc_id: String) -> void:
	for p in gs.map_parties.duplicate():
		if p.get("garrison_of", "") == loc_id:
			gs.map_parties.erase(p)


## Jeden dzień: zdobyte twierdze zapisują się do powrotu, cisza po porażce mija, a po terminie twierdza
## wraca do swojej frakcji. Zwraca zdarzenia { type: "returned" | "awake", loc }.
static func step_day(gs) -> Array:
	var ev: Array = []
	for id in all_ids():
		var sid := String(id)
		if not _db().locations.has(sid):
			continue
		var base := faction_of(sid)
		var sec := _section(base)
		if owner_of(gs, sid) != base:
			if not gs.strongholds.lost.has(sid):
				gs.strongholds.lost[sid] = int(gs.day) + int(sec.get("respawn_days", 60))
			elif int(gs.day) >= int(gs.strongholds.lost[sid]):
				gs.location_owner.erase(sid)
				gs.strongholds.lost.erase(sid)
				gs.strongholds.down.erase(sid)
				gs.recruit_pools.erase(sid)
				gs.sieges.erase(sid)
				clear_garrison(gs, sid)
				if base == "pomiot":
					gs.infection[sid] = 1.0
				ev.append({ "type": "returned", "loc": sid })
		elif gs.strongholds.lost.has(sid):
			gs.strongholds.lost.erase(sid)
		if gs.strongholds.down.has(sid) and int(gs.day) >= int(gs.strongholds.down[sid]):
			gs.strongholds.down.erase(sid)
			ev.append({ "type": "awake", "loc": sid })
	return ev


## Autoload DataDB pobrany z drzewa.
static func _db():
	return (Engine.get_main_loop() as SceneTree).root.get_node("DataDB")

class_name Angels
extends RefCounted
## Anioły: rzadka, potężna jednostka strony polskiej (odpowiednik kolosa Pomiotu i trolla orków).
## Trzy drogi: pielgrzymka do sanktuarium (ofiara + czuwanie, potem anioł dołącza do oddziału),
## zstąpienie w trakcie przegrywanej bitwy z Pomiotem lub orkami oraz rzadko anioł w wielkiej
## armii królewskiej na mapie. Czysta logika na słownikach; liczby z data/angels.json.
## Stan w GameState.angel_state: { vigil_day: dzień ofiary (-1 brak), grants: ile już dołączyło }.


static func default_state() -> Dictionary:
	return { "vigil_day": -1, "grants": 0 }


static func unit_id(cfg: Dictionary) -> String:
	return String(cfg.get("unit", "aniol_straznik"))


static func is_angel(uid: String, cfg: Dictionary) -> bool:
	return uid == unit_id(cfg) or uid == String(cfg.get("archangel", "archaniol"))


static func count_in(units: Dictionary, cfg: Dictionary) -> int:
	return int(units.get(unit_id(cfg), 0)) + int(units.get(String(cfg.get("archangel", "archaniol")), 0))


## Stan sanktuarium dla gracza: "" (brak miejsca) / "locked" / "offer" / "vigil" / "ready" / "full".
static func sanctuary_status(cfg: Dictionary, st: Dictionary, location_id: String, fame: int, relation: int,
		day: int, party: Dictionary) -> String:
	var s: Dictionary = cfg.get("sanctuary", {})
	if s.is_empty() or location_id != String(s.get("location", "")):
		return ""
	if int(st.get("grants", 0)) >= int(s.get("max_grants", 3)) or count_in(party, cfg) >= int(s.get("max_in_party", 2)):
		return "full"
	if int(st.get("vigil_day", -1)) >= 0:
		return "ready" if day - int(st.vigil_day) >= int(s.get("vigil_days", 3)) else "vigil"
	if fame < int(s.get("min_fame", 0)) or relation < int(s.get("min_relation", 0)):
		return "locked"
	return "offer"


static func vigil_days_left(cfg: Dictionary, st: Dictionary, day: int) -> int:
	var s: Dictionary = cfg.get("sanctuary", {})
	if int(st.get("vigil_day", -1)) < 0:
		return 0
	return maxi(0, int(s.get("vigil_days", 3)) - (day - int(st.vigil_day)))


## Czy anioł zstępuje na pole bitwy. units: żywe jednostki [{ side, faction, hp }] (side 0 = gracz).
## roll1, roll2: losowania 0..1 (czy zstąpi; czy archanioł). Zwraca uid anioła albo "".
static func descent_pick(cfg: Dictionary, time_s: float, units: Array, already: int, roll1: float, roll2: float) -> String:
	var d: Dictionary = cfg.get("descent", {})
	if d.is_empty() or already >= int(d.get("max_per_battle", 1)) or time_s < float(d.get("min_time_s", 45.0)):
		return ""
	if units.size() < int(d.get("min_fighters", 70)):
		return ""
	var mine := 0.0
	var theirs := 0.0
	var foes := 0
	var foe_f: Array = d.get("foe_factions", [])
	for u in units:
		if int(u.side) == 0:
			mine += float(u.hp)
		else:
			theirs += float(u.hp)
			if String(u.faction) in foe_f:
				foes += 1
	var enemy_n := 0
	for u in units:
		if int(u.side) != 0:
			enemy_n += 1
	if enemy_n == 0 or float(foes) / float(enemy_n) < float(d.get("foe_share_min", 0.3)):
		return ""
	if theirs <= 0.0 or mine / theirs > float(d.get("losing_ratio", 0.55)):
		return ""
	if roll1 >= float(d.get("chance", 0.3)):
		return ""
	return String(cfg.get("archangel", "archaniol")) if roll2 < float(d.get("archangel_chance", 0.1)) else unit_id(cfg)


## Anioł w wielkiej armii królewskiej na mapie (modyfikuje d.units). Zwraca true, gdy dodano.
static func maybe_join_army(cfg: Dictionary, d: Dictionary, day: int, roll: float) -> bool:
	var m: Dictionary = cfg.get("map_armies", {})
	if m.is_empty() or not (String(d.get("faction", "")) in m.get("factions", [])):
		return false
	if day < int(m.get("min_day", 120)):
		return false
	var units: Dictionary = d.get("units", {})
	var n := 0
	for k in units:
		n += int(units[k])
	if n < int(m.get("min_units", 60)) or count_in(units, cfg) >= int(m.get("max_per_army", 1)):
		return false
	if roll >= float(m.get("chance", 0.05)):
		return false
	units[unit_id(cfg)] = int(units.get(unit_id(cfg), 0)) + 1
	return true


static func validate(cfg: Dictionary, units: Dictionary, locations: Dictionary) -> PackedStringArray:
	var errs: PackedStringArray = []
	for k in ["unit", "archangel"]:
		if not units.has(String(cfg.get(k, ""))):
			errs.append("angels.%s: nieznana jednostka" % k)
	if not locations.has(String(cfg.get("sanctuary", {}).get("location", ""))):
		errs.append("angels.sanctuary.location: nieznane miejsce")
	return errs

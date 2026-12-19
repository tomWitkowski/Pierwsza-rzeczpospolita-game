class_name DataValidator
extends RefCounted
## Sprawdza spójność danych z JSON. Czysta logika, testowalna bez scen.

const UNIT_FIELDS := ["id", "name", "faction", "tier", "hp", "attack", "defense", "speed",
	"range", "reload", "mounted", "recruit_cost", "weekly_wage", "xp_to_upgrade", "upgrades_to"]
const LOCATION_TYPES := ["city", "town", "fort", "village"]


static func validate(factions: Dictionary, units: Dictionary, locations: Dictionary,
		balance: Dictionary) -> PackedStringArray:
	var errs: PackedStringArray = []
	if factions.is_empty():
		errs.append("brak frakcji")
	for f in factions.values():
		for other in f.get("relations", {}):
			if not factions.has(other):
				errs.append("frakcja %s: relacja z nieznaną frakcją %s" % [f.id, other])
	for u in units.values():
		for field in UNIT_FIELDS:
			if not u.has(field):
				errs.append("jednostka %s: brak pola %s" % [u.get("id", "?"), field])
		if not factions.has(u.get("faction", "")):
			errs.append("jednostka %s: nieznana frakcja" % u.id)
		var up: String = u.get("upgrades_to", "")
		if up != "":
			if not units.has(up):
				errs.append("jednostka %s: awans do nieznanej %s" % [u.id, up])
			elif units[up].tier <= u.tier:
				errs.append("jednostka %s: awans nie podnosi tieru" % u.id)
	for l in locations.values():
		if not factions.has(l.get("faction", "")):
			errs.append("miejsce %s: nieznana frakcja" % l.id)
		if not l.get("type", "") in LOCATION_TYPES:
			errs.append("miejsce %s: nieznany typ %s" % [l.id, l.get("type", "")])
	var start: Dictionary = balance.get("start", {})
	if not locations.has(start.get("location", "")):
		errs.append("balance.start.location: nieznane miejsce")
	for uid in start.get("party", {}):
		if not units.has(uid):
			errs.append("balance.start.party: nieznana jednostka %s" % uid)
	return errs


static func validate_battle(battle: Dictionary, units: Dictionary, factions: Dictionary) -> PackedStringArray:
	var errs := PackedStringArray()
	for key in ["field", "hero", "combat", "morale", "result", "auto_resolve", "terrain", "map_parties"]:
		if not battle.has(key):
			errs.append("battle.json: brak sekcji %s" % key)
	var tb: Dictionary = battle.get("test_battle", {})
	for side in ["player", "enemy"]:
		for uid in tb.get(side, {}):
			if not units.has(uid):
				errs.append("battle.test_battle.%s: nieznana jednostka %s" % [side, uid])
	for t in battle.get("map_parties", {}).get("templates", []):
		if not factions.has(t.get("faction", "")):
			errs.append("battle.map_parties: nieznana frakcja w %s" % t.get("name", "?"))
		for uid in t.get("units", {}):
			if not units.has(uid):
				errs.append("battle.map_parties.%s: nieznana jednostka %s" % [t.get("name", "?"), uid])
	return errs

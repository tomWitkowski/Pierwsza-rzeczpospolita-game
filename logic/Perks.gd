class_name Perks
extends RefCounted
## Umiejętności bohatera (data/perks.json). Stan: hero.perks (lista id) i
## hero.perk_points. Efekty to słownik klucz -> wartość, sumowany po wyuczonych.


static func all(pcfg: Dictionary) -> Array:
	return pcfg.get("perks", [])


static func get_perk(id: String, pcfg: Dictionary) -> Dictionary:
	for p in all(pcfg):
		if p.id == id:
			return p
	return {}


static func has(hero: Dictionary, id: String) -> bool:
	return Array(hero.get("perks", [])).has(id)


static func points(hero: Dictionary) -> int:
	return int(hero.get("perk_points", 0))


## Dopisuje punkty za zdobyte poziomy.
static func on_level_up(hero: Dictionary, levels: int, pcfg: Dictionary) -> void:
	hero["perk_points"] = points(hero) + levels * int(pcfg.get("points_per_level", 1))


## Opis wymagań po polsku.
static func req_text(perk: Dictionary, pcfg: Dictionary, attr_names: Dictionary) -> String:
	var parts := []
	var req: Dictionary = perk.get("req", {})
	for a in req.get("attr", {}):
		parts.append("%s %d" % [attr_names.get(a, a), int(req.attr[a])])
	if req.has("perk"):
		parts.append("umiejętność: " + String(get_perk(req.perk, pcfg).get("name", req.perk)))
	if req.has("level"):
		parts.append("poziom %d" % int(req.level))
	return ", ".join(parts) if not parts.is_empty() else "brak"


## "" gdy można się uczyć, inaczej powód odmowy.
static func can_learn(hero: Dictionary, id: String, pcfg: Dictionary) -> String:
	var p := get_perk(id, pcfg)
	if p.is_empty():
		return "Nie ma takiej umiejętności."
	if has(hero, id):
		return "Już to umiesz."
	var req: Dictionary = p.get("req", {})
	for a in req.get("attr", {}):
		if Hero.attr(hero, a) < int(req.attr[a]):
			return "Za mało atrybutu: %s." % a
	if req.has("perk") and not has(hero, req.perk):
		return "Najpierw naucz się: %s." % get_perk(req.perk, pcfg).get("name", req.perk)
	if int(hero.get("level", 1)) < int(req.get("level", 1)):
		return "Wymagany poziom %d." % int(req.level)
	if points(hero) <= 0:
		return "Brak wolnych punktów umiejętności."
	return ""


static func learn(hero: Dictionary, id: String, pcfg: Dictionary) -> bool:
	if can_learn(hero, id, pcfg) != "":
		return false
	if not hero.has("perks"):
		hero["perks"] = []
	hero.perks.append(id)
	hero["perk_points"] = points(hero) - 1
	return true


## Suma efektu danego rodzaju ze wszystkich wyuczonych umiejętności.
static func sum(hero: Dictionary, kind: String, pcfg: Dictionary) -> float:
	var v := 0.0
	for id in hero.get("perks", []):
		v += float(get_perk(String(id), pcfg).get("effects", {}).get(kind, 0.0))
	return v


## Morale w bitwie: dyscyplina, przywódca (dowódcy oddziałów) i postrach (wróg).
## Wywoływane tuż po sim.setup; hero_stats niesie klucze perk_*.
static func apply_battle(sim: BattleSim, hero_stats: Dictionary) -> void:
	var sm := float(hero_stats.get("perk_squad_morale", 0.0))
	var cm := float(hero_stats.get("perk_commander_morale", 0.0))
	var em := float(hero_stats.get("perk_enemy_morale", 0.0))
	for u in sim.units:
		var d := 0.0
		if u.side == BattleSim.PLAYER:
			d = sm
			if u.squad != null and u.squad.commander != null and u.squad.kind != "hero":
				d += cm
		else:
			d = em
		if d != 0.0:
			u.morale_max = maxf(10.0, u.morale_max + d)
			u.morale = clampf(u.morale + d, 5.0, u.morale_max)

class_name Hero
extends RefCounted
## Bohater jako czyste dane: atrybuty, poziom, ekwipunek. Liczy statystyki
## bitewne (z battle.json hero + atrybuty + przedmioty), premie poza bitwą
## (limit drużyny, ceny) i awanse. Stan to słownik zapisywany w GameState:
## { level, xp, points, attributes: {...}, equipment: { slot: item_id }, inventory: [item_id] }


static func new_hero(hcfg: Dictionary) -> Dictionary:
	var s: Dictionary = hcfg.start
	return { "level": 1, "xp": 0, "points": 0, "attributes": s.attributes.duplicate(),
		"equipment": s.equipment.duplicate(), "inventory": s.get("inventory", []).duplicate(),
		"perks": [], "perk_points": 0 }


static func attr(hero: Dictionary, a: String) -> int:
	return int(hero.get("attributes", {}).get(a, 3))


static func _above(hero: Dictionary, a: String, hcfg: Dictionary) -> float:
	return float(attr(hero, a) - int(hcfg.attribute_base))


static func equipped(hero: Dictionary, slot: String, items: Dictionary) -> Dictionary:
	var id: String = hero.get("equipment", {}).get(slot, "")
	return items.get(id, {})


## Statystyki do BattleSim (nadpisują battle.json hero).
static func battle_stats(hero: Dictionary, base: Dictionary, hcfg: Dictionary, items: Dictionary, pcfg := {}) -> Dictionary:
	var at: Dictionary = hcfg.attributes
	var w := equipped(hero, "weapon", items)
	var p := equipped(hero, "pistol", items)
	var a := equipped(hero, "armor", items)
	var h := equipped(hero, "horse", items)
	var s := {}
	s["hp"] = float(base.hp) + _above(hero, "sila", hcfg) * float(at.sila.hp) + float(a.get("hp", 0)) + float(h.get("hp", 0))
	s["attack"] = float(base.attack) + _above(hero, "sila", hcfg) * float(at.sila.attack) + float(w.get("attack", 0))
	s["defense"] = float(base.defense) + _above(hero, "zrecznosc", hcfg) * float(at.zrecznosc.defense) + float(a.get("defense", 0))
	s["speed"] = (float(base.speed) + float(h.get("speed", 0)) + float(a.get("speed", 0))) * float(h.get("speed_mult", 1.0))
	if h.is_empty():
		s["mounted"] = false
	else:
		s["horse_hp_bonus"] = float(h.get("horse_hp", 0))
	s["reload"] = float(base.reload) * float(w.get("reload_mult", 1.0)) * maxf(0.5, 1.0 + _above(hero, "zrecznosc", hcfg) * float(at.zrecznosc.reload_mult))
	s["range"] = float(w.get("range", base.range))
	s["pistol_attack"] = float(base.pistol_attack) + float(p.get("pistol_attack", 0)) + _above(hero, "zrecznosc", hcfg) * float(at.zrecznosc.pistol_attack)
	s["pistol_reload"] = float(p.get("pistol_reload", base.pistol_reload))
	s["pistol_range"] = float(p.get("pistol_range", base.pistol_range))
	s["trample_damage"] = float(base.trample_damage) + float(w.get("trample", 0)) + float(h.get("trample", 0)) + float(h.get("charge", 0))
	s["weapon_kind"] = w.get("kind", "sabre")
	if not hero.get("perks", []).is_empty():
		_apply_perks(s, hero, base, pcfg)
	return s


## Umiejętności: premie do statystyk bitewnych i klucze perk_* dla morale (Perks.apply_battle).
static func _apply_perks(s: Dictionary, hero: Dictionary, base: Dictionary, pcfg: Dictionary) -> void:
	for k in ["hp", "attack", "defense", "speed", "pistol_range", "pistol_attack", "pistol_reload"]:
		s[k] = float(s[k]) + Perks.sum(hero, k, pcfg)
	s["pistol_reload"] = maxf(1.5, float(s.pistol_reload))
	s["trample_damage"] = float(s.trample_damage) + Perks.sum(hero, "trample", pcfg)
	s["charge_duration"] = float(base.get("charge_duration", 2.2)) + Perks.sum(hero, "charge_duration", pcfg)
	s["charge_cooldown"] = maxf(2.0, float(base.get("charge_cooldown", 8.0)) + Perks.sum(hero, "charge_cooldown", pcfg))
	s["perk_squad_morale"] = Perks.sum(hero, "squad_morale", pcfg)
	s["perk_commander_morale"] = Perks.sum(hero, "commander_morale", pcfg)
	s["perk_enemy_morale"] = Perks.sum(hero, "enemy_morale", pcfg)


static func party_limit_bonus(hero: Dictionary, hcfg: Dictionary) -> int:
	return int(_above(hero, "dowodzenie", hcfg) * float(hcfg.attributes.dowodzenie.party_limit))


static func battle_morale_bonus(hero: Dictionary, hcfg: Dictionary) -> float:
	return _above(hero, "dowodzenie", hcfg) * float(hcfg.attributes.dowodzenie.battle_morale)


## Upust handlowy (0..price_max): kupno * (1 - d), sprzedaż * (1 + d).
static func trade_discount(hero: Dictionary, hcfg: Dictionary, extra := 0.0) -> float:
	var h: Dictionary = hcfg.attributes.handel
	return clampf(float(attr(hero, "handel")) * float(h.price) + extra, 0.0, float(h.price_max))


static func xp_to_next(hero: Dictionary, hcfg: Dictionary) -> int:
	var table: Array = hcfg.level_xp
	var lvl := int(hero.level)
	if lvl >= table.size():
		return -1
	return int(table[lvl]) - int(hero.xp)


## Dodaje doświadczenie; zwraca liczbę zdobytych poziomów.
static func add_xp(hero: Dictionary, xp: int, hcfg: Dictionary) -> int:
	hero.xp = int(hero.xp) + maxi(xp, 0)
	var table: Array = hcfg.level_xp
	var gained := 0
	while int(hero.level) < table.size() and int(hero.xp) >= int(table[int(hero.level)]):
		hero.level = int(hero.level) + 1
		hero.points = int(hero.points) + int(hcfg.points_per_level)
		gained += 1
	return gained


static func raise(hero: Dictionary, a: String, hcfg: Dictionary) -> bool:
	if int(hero.points) <= 0 or not hcfg.attributes.has(a) or attr(hero, a) >= int(hcfg.attribute_max):
		return false
	hero.attributes[a] = attr(hero, a) + 1
	hero.points = int(hero.points) - 1
	return true


## Zakłada przedmiot z sakwy; poprzedni wraca do sakwy.
static func equip(hero: Dictionary, item_id: String, items: Dictionary) -> bool:
	var inv: Array = hero.inventory
	if not inv.has(item_id) or not items.has(item_id):
		return false
	var slot: String = items[item_id].slot
	var old: String = hero.equipment.get(slot, "")
	inv.erase(item_id)
	if old != "":
		inv.append(old)
	hero.equipment[slot] = item_id
	return true


static func buy_price(item: Dictionary, discount: float) -> int:
	return int(round(float(item.price) * (1.0 - discount)))


static func sell_price(item: Dictionary, discount: float, hcfg: Dictionary) -> int:
	return int(round(float(item.price) * float(hcfg.loot.sell_share) * (1.0 + discount)))


## Łup po bitwie: szansa na przedmiot zależna od siły pokonanych.
static func roll_loot(enemy_tiers: int, max_tier: int, hcfg: Dictionary, items: Dictionary, rng: RandomNumberGenerator) -> String:
	var l: Dictionary = hcfg.loot
	var chance := minf(float(l.item_chance_max), enemy_tiers * float(l.item_chance_per_enemy_tier))
	if rng.randf() >= chance:
		return ""
	var pool := []
	for id in items:
		if int(items[id].tier) <= max_tier:
			pool.append(id)
	pool.sort()
	return pool[rng.randi() % pool.size()] if not pool.is_empty() else ""

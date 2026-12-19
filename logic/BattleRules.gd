class_name BattleRules
extends RefCounted
## Wzory walki wspólne dla bitwy 3D i szybkiego rozstrzygnięcia.
## Czysta logika: same liczby, bez scen. `c` to sekcja "combat" z battle.json.


static func hit_chance(attack: float, defense: float, c: Dictionary) -> float:
	return clampf(float(c.hit_base) + (attack - defense) * float(c.hit_per_point), float(c.hit_min), float(c.hit_max))


## Premia za szarżę jazdy: 0 poniżej progu prędkości, do charge_bonus_max przy pełnej.
static func charge_bonus(speed_ratio: float, c: Dictionary) -> float:
	var lo := float(c.charge_min_speed_ratio)
	if speed_ratio <= lo:
		return 0.0
	return float(c.charge_bonus_max) * clampf((speed_ratio - lo) / (1.0 - lo), 0.0, 1.0)


static func melee_damage(attack: float, defense: float, charge: float, rand: float, c: Dictionary) -> float:
	var raw := attack * float(c.damage_mult) * rand * (1.0 + charge) - defense * float(c.defense_soak) * float(c.damage_mult) * 0.4
	return maxf(float(c.min_damage), raw)


## Celność strzału spada liniowo z odległością; poza zasięgiem 0.
static func ranged_accuracy(dist: float, max_range: float, c: Dictionary) -> float:
	if dist > max_range or max_range <= 0.0:
		return 0.0
	return lerpf(float(c.ranged_acc_near), float(c.ranged_acc_far), clampf(dist / max_range, 0.0, 1.0))


static func ranged_damage(attack: float, defense: float, rand: float, c: Dictionary) -> float:
	var raw := attack * float(c.damage_mult) * rand - defense * float(c.ranged_defense_soak) * float(c.damage_mult) * 0.4
	return maxf(float(c.min_damage), raw)


static func is_ranged(unit: Dictionary) -> bool:
	return float(unit.get("range", 0.0)) > 3.0


## Grupa rozkazów: strzelcy / jazda / piechota.
static func group_of(unit: Dictionary) -> String:
	if is_ranged(unit):
		return "ranged"
	return "cav" if unit.get("mounted", false) else "inf"


## Zgrubna siła jednego żołnierza (do porównań na mapie i w AI).
static func unit_strength(unit: Dictionary) -> float:
	var s := float(unit.get("hp", 50)) / 100.0 * (float(unit.get("attack", 5)) + float(unit.get("defense", 2)))
	if unit.get("mounted", false):
		s *= 1.25
	if is_ranged(unit):
		s *= 1.15
	return s


static func party_strength(party: Dictionary, units: Dictionary) -> float:
	var s := 0.0
	for uid in party:
		s += unit_strength(units.get(uid, {})) * int(party[uid])
	return s


## Wybiera do bitwy najwyżej `max_n` ludzi (najpierw najlepszych). Reszta zostaje w taborze.
static func pick_fighters(party: Dictionary, units: Dictionary, max_n: int) -> Dictionary:
	var ids := party.keys()
	ids.sort_custom(func(a, b):
		var ta := int(units.get(a, {}).get("tier", 1))
		var tb := int(units.get(b, {}).get("tier", 1))
		return ta > tb if ta != tb else String(a) < String(b))
	var out := {}
	var left := max_n
	for uid in ids:
		var n := mini(int(party[uid]), left)
		if n > 0:
			out[uid] = n
			left -= n
	return out

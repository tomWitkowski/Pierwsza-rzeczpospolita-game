class_name HeroCombat
extends RefCounted
## Walka bohatera "z siodła": czysta logika (kopia w cwale, cięcia szablą z kombinacją,
## rozrzut strzału, tor pocisku, koń bohatera, pojedynki). Bez stanu – wszystko statyczne,
## liczby z battle.json "hero_combat" i "duel". BattleSim woła te funkcje.

const WEAPONS := ["lance", "saber", "pistol", "musket", "bow"]
const RANGED := ["pistol", "musket", "bow"]


static func is_ranged(w: String) -> bool:
	return RANGED.has(w)


## Uzbrojenie bohatera na start bitwy: kopia (gdy w ręku albo domyślnie), szabla, pistolet
## i broń długa (cfg "long_arm"; "" = brak). hero_stats może podać "long_arm" (np. "bow").
static func loadout(hc: Dictionary, weapon_kind: String, hero_stats: Dictionary, mounted: bool) -> Array:
	var out := []
	if mounted and (weapon_kind == "lance" or bool(hc.get("lance_default", true))):
		out.append("lance")
	out.append("saber")
	out.append("pistol")
	var la := str(hero_stats.get("long_arm", hc.get("long_arm", "musket")))
	if la in ["musket", "bow"]:
		out.append(la)
	return out


## Nazwa broni w słowniku modeli (UnitModels/BattleView: "sabre" zamiast "saber").
static func model_kind(w: String) -> String:
	return "sabre" if w == "saber" else w


# --- automatyczny wybór ataku (przycisk ATAK) ---

## "lance" gdy jedziesz konno z kopią w pędzie, a wróg jest przed tobą w zasięgu szarży;
## w innym razie "sabre". st: { mounted, has_lance, speed_ratio, enemy_dist (< 0 = brak),
## enemy_dot (cos kąta do wroga względem celowania) }, cfg = hero_combat.auto_attack.
static func auto_attack_kind(st: Dictionary, cfg: Dictionary) -> String:
	if not bool(st.get("mounted", false)) or not bool(st.get("has_lance", false)):
		return "sabre"
	if float(st.get("speed_ratio", 0.0)) < float(cfg.get("min_speed_ratio", 0.55)):
		return "sabre"
	var d := float(st.get("enemy_dist", -1.0))
	if d < 0.0 or d > float(cfg.get("lance_range", 20.0)):
		return "sabre"
	if float(st.get("enemy_dot", 0.0)) < float(cfg.get("min_dot", 0.8)):
		return "sabre"
	return "lance"


# --- kopia ---

## Obrażenia kopii: w cwale (speed_ratio ≥ próg) potężny pierwszy cios z odrzutem,
## wolniej – zwykłe pchnięcie. Zwraca { damage, knockback, stagger, morale, impact }.
static func lance_hit(attack: float, speed_ratio: float, lc: Dictionary) -> Dictionary:
	var min_r := float(lc.get("couch_min_speed_ratio", 0.7))
	if speed_ratio < min_r:
		return { "damage": attack * float(lc.get("poke_mult", 0.6)), "knockback": 0.0, "stagger": 0.3,
			"morale": 0.0, "impact": false }
	var k := clampf((speed_ratio - min_r) / maxf(0.01, 1.0 - min_r), 0.0, 1.5)
	var dmg := float(lc.get("base_damage", 40.0)) + attack * float(lc.get("damage_mult", 3.0)) * (0.7 + 0.3 * k)
	return { "damage": dmg, "knockback": float(lc.get("knockback", 4.5)) * (0.75 + 0.25 * k),
		"stagger": float(lc.get("stagger", 1.4)), "morale": float(lc.get("morale_hit", 25.0)), "impact": true }


## Szansa złamania kopii po trafieniu (jeździec w siodle łamie ją częściej).
static func lance_break_chance(lc: Dictionary, target_mounted: bool, impact: bool) -> float:
	if not impact:
		return float(lc.get("break_chance_poke", 0.05))
	return float(lc.get("break_chance_mounted" if target_mounted else "break_chance", 0.35))


# --- szabla ---

## Czy cel jest w łuku cięcia. side: "left" | "right" | "thrust". facing to kąt (atan2(x, y)).
static func in_swing_arc(hero_pos: Vector2, facing: float, side: String, target_pos: Vector2, reach: float, sc: Dictionary) -> bool:
	var rel := target_pos - hero_pos
	var d := rel.length()
	var r := reach + (float(sc.get("thrust_reach_bonus", 0.8)) if side == "thrust" else 0.0)
	if d > r:
		return false
	if d < 0.3:
		return true
	var arcs: Dictionary = sc.get("arc_deg", {})
	var arc := deg_to_rad(float(arcs.get(side, 110.0)))
	var f := Vector2(sin(facing), cos(facing))
	# cięcie z lewej zaczyna się po lewej: łuk przesunięty lekko na stronę zamachu
	var shift := deg_to_rad(float(sc.get("arc_shift_deg", 15.0)))
	var a := f.angle_to(rel)       # + = w prawo od kierunku patrzenia (oś y w dół ekranu)
	if side == "left":
		a += shift
	elif side == "right":
		a -= shift
	return absf(a) <= arc * 0.5


## Licznik kombinacji: kolejne trafione cięcie w oknie czasu po poprzednim podbija serię.
static func next_combo(combo: int, since_last: float, last_hit: bool, sc: Dictionary) -> int:
	var w: Array = sc.get("combo_window", [0.3, 1.1])
	if last_hit and since_last >= float(w[0]) and since_last <= float(w[1]):
		return mini(combo + 1, int(sc.get("combo_max", 4)))
	return 0


## Mnożnik obrażeń cięcia: rodzaj cięcia, seria i naprzemienność stron.
static func swing_mult(side: String, combo: int, alternated: bool, sc: Dictionary) -> float:
	var m := float((sc.get("damage_mult", {}) as Dictionary).get(side, 1.0))
	m *= 1.0 + float(combo) * float(sc.get("combo_step", 0.15))
	if alternated:
		m *= 1.0 + float(sc.get("alternate_bonus", 0.1))
	return m


# --- strzał ---

## Docelowy rozrzut (radiany) przy danej prędkości (0 = stoi, 1 = pełny galop, >1 szarża).
static func spread_target(wc: Dictionary, speed_ratio: float, mounted: bool, hc: Dictionary) -> float:
	var still := deg_to_rad(float(wc.get("spread_still_deg", 1.5)))
	var move := deg_to_rad(float(wc.get("spread_move_deg", 7.0)))
	var s := lerpf(still, move, clampf(speed_ratio, 0.0, 1.0))
	var gr := float(hc.get("gallop_ratio", 0.85))
	if speed_ratio > gr:
		s += deg_to_rad(float(wc.get("spread_gallop_extra_deg", 4.0))) * clampf((speed_ratio - gr) / 0.3, 0.0, 1.0)
	if not mounted:
		s *= float(hc.get("foot_spread_mult", 0.8))
	return s


## Wysokość pocisku nad ziemią po przebyciu d metrów (h0 = wysokość lufy, pitch: + w górę).
static func height_at(d: float, pitch: float, h0: float, drop_k: float) -> float:
	return h0 + d * tan(pitch) - drop_k * d * d


## Odległość, w której pocisk spada na ziemię (albo max_range, gdy wcześniej nie spadnie).
static func ground_range(pitch: float, h0: float, drop_k: float, max_range: float) -> float:
	if drop_k <= 0.0:
		return max_range
	var t := tan(pitch)
	var disc := t * t + 4.0 * drop_k * h0
	var d := (t + sqrt(maxf(disc, 0.0))) / (2.0 * drop_k)
	return minf(d, max_range)


## Pierwszy żołnierz na linii strzału. candidates: obiekty z polami pos, radius, mounted.
## Zwraca { unit, dist } albo {} gdy pudło. Uwzględnia wysokość lotu (strzał ponad głowami).
static func first_on_line(from: Vector2, dir: Vector2, pitch: float, h0: float, drop_k: float, max_range: float,
		candidates: Array, pad: float, ignore = null) -> Dictionary:
	var rng_end := ground_range(pitch, h0, drop_k, max_range)
	var best = null
	var bd := rng_end
	for u in candidates:
		if u == ignore:
			continue
		var rel: Vector2 = u.pos - from
		var along := rel.dot(dir)
		if along <= 0.0 or along > bd:
			continue
		var perp := absf(rel.cross(dir))
		if perp > float(u.radius) + pad:
			continue
		var h := height_at(along, pitch, h0, drop_k)
		var top := 2.7 if u.mounted else 1.9   # czubek głowy (kołpak) piechura / jeźdźca
		if h < 0.0 or h > top:
			continue
		best = u
		bd = along
	if best == null:
		return {}
	return { "unit": best, "dist": bd }


## Spadek obrażeń z odległością (pełne do połowy zasięgu, potem do falloff_min).
static func shot_falloff(dist: float, max_range: float, wc: Dictionary) -> float:
	var half := max_range * 0.5
	if dist <= half:
		return 1.0
	return lerpf(1.0, float(wc.get("falloff_min", 0.55)), clampf((dist - half) / maxf(half, 0.01), 0.0, 1.0))


# --- koń ---

## Podział obrażeń między bohatera i konia. Zwraca Vector2(hero_dmg, horse_dmg).
static func split_damage(dmg: float, mounted: bool, horse_hp: float, hc: Dictionary) -> Vector2:
	if not mounted or horse_hp <= 0.0:
		return Vector2(dmg, 0.0)
	var share := float((hc.get("horse", {}) as Dictionary).get("hit_share", 0.4))
	return Vector2(dmg * (1.0 - share), dmg * share)


# --- pojedynek ---

## Czy dowódca wroga wyzwie bohatera (cechy z lords.json: porywczy/honorowy chętniej, ostrożny rzadziej).
static func duel_offered(lord: Dictionary, dc: Dictionary, roll: float) -> bool:
	if lord.is_empty() or not bool(dc.get("enabled", true)):
		return false
	var p := float(dc.get("offer_chance", 0.45))
	var tm: Dictionary = dc.get("trait_mult", {})
	for t in lord.get("traits", []):
		p *= float(tm.get(str(t), 1.0))
	return roll < clampf(p, 0.0, 1.0)


## Statystyki czempiona (sam dowódca) z definicji jednostki, renomy i mnożników.
static func champion_stats(base: Dictionary, lord: Dictionary, dc: Dictionary) -> Dictionary:
	var s := base.duplicate()
	var m := float(dc.get("champion_mult", 1.4)) * (1.0 + clampf(float(lord.get("renown", 0)) * float(dc.get("renown_k", 0.002)), 0.0, float(dc.get("renown_max", 0.5))))
	for k in ["hp", "attack", "defense"]:
		s[k] = float(base.get(k, 10)) * m
	s["name"] = str(lord.get("name", base.get("name", "Czempion")))
	s["mounted"] = true
	s["range"] = maxf(2.0, minf(float(base.get("range", 2.0)), 2.8))   # pojedynek na białą broń
	s["ranged_attack"] = 0
	return s


## Wynik pojedynku -> zmiana morale: { player: float, enemy: float }. result: won/lost/draw/declined.
static func duel_morale(result: String, dc: Dictionary) -> Dictionary:
	match result:
		"won":
			return { "player": float(dc.get("win_player_morale", 15)), "enemy": -float(dc.get("win_enemy_morale", 20)) }
		"lost":
			return { "player": -float(dc.get("loss_player_morale", 20)), "enemy": float(dc.get("loss_enemy_morale", 12)) }
		"declined":
			return { "player": -float(dc.get("decline_player_morale", 6)), "enemy": float(dc.get("decline_enemy_morale", 4)) }
	return { "player": 0.0, "enemy": 0.0 }

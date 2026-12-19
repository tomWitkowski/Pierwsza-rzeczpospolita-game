class_name BattleWeather
extends RefCounted
## Pogoda i pora dnia w bitwie. Czysta logika: losuje pogodę z wag w
## battle.json ("weather") i zwraca zmodyfikowaną KOPIĘ konfiguracji bitwy,
## więc symulacja nie potrzebuje żadnych zmian.

const KINDS := ["clear", "rain", "fog", "wind"]
const TIMES := ["dawn", "day", "dusk", "night"]


## Pora dnia z godziny gry (0..24) wg "time_hours"; poza przedziałami: noc.
static func time_of_day(hour: float, cfg: Dictionary) -> String:
	var w: Dictionary = cfg.get("weather", {})
	var th: Dictionary = w.get("time_hours", {})
	for t in ["dawn", "day", "dusk"]:
		var r: Array = th.get(t, [])
		if r.size() == 2 and hour >= float(r[0]) and hour < float(r[1]):
			return t
	return "night"


## Losuje pogodę. hour = -1: pora też losowa (potyczka próbna).
static func pick(hour: float, day: int, terrain: String, rng: RandomNumberGenerator, cfg: Dictionary) -> Dictionary:
	var w: Dictionary = cfg.get("weather", {})
	if w.is_empty():
		return { "kind": "clear", "time": "day" }
	var tm := ""
	if hour < 0.0:
		tm = _weighted(w.get("time_weights", {}), TIMES, rng)
	else:
		tm = time_of_day(hour, cfg)
	var weights: Dictionary = (w.get("weights", {}) as Dictionary).duplicate()
	var tk: Dictionary = (w.get("terrain_kind_mult", {}) as Dictionary).get(terrain, {})
	for k in tk:
		weights[k] = float(weights.get(k, 0.0)) * float(tk[k])
	var s: Dictionary = w.get("seasons", {})
	if not s.is_empty():
		var dd := float(posmod(day - 1, int(s.get("days_per_year", 360))))
		var win: Array = s.get("winter_days", [0, 0])
		var sum: Array = s.get("summer_days", [0, 0])
		if dd >= float(win[0]) and dd < float(win[1]):
			weights["fog"] = float(weights.get("fog", 0.0)) * float(s.get("winter_fog_mult", 1.0))
		elif dd >= float(sum[0]) and dd < float(sum[1]):
			weights["rain"] = float(weights.get("rain", 0.0)) * float(s.get("summer_rain_mult", 1.0))
	return { "kind": _weighted(weights, KINDS, rng), "time": tm }


static func _weighted(weights: Dictionary, order: Array, rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for k in order:
		total += maxf(float(weights.get(k, 0.0)), 0.0)
	if total <= 0.0:
		return order[0]
	var r := rng.randf() * total
	for k in order:
		r -= maxf(float(weights.get(k, 0.0)), 0.0)
		if r < 0.0:
			return k
	return order[order.size() - 1]


## Głęboka kopia konfiguracji bitwy z liczbami zmienionymi przez pogodę.
static func apply(battle_cfg: Dictionary, weather: Dictionary) -> Dictionary:
	var out: Dictionary = battle_cfg.duplicate(true)
	var w: Dictionary = battle_cfg.get("weather", {})
	var kd: Dictionary = (w.get("kinds", {}) as Dictionary).get(str(weather.get("kind", "clear")), {})
	var td: Dictionary = (w.get("times", {}) as Dictionary).get(str(weather.get("time", "day")), {})
	var c: Dictionary = out.combat
	var acc := float(kd.get("ranged_acc_mult", 1.0)) * float(td.get("ranged_acc_mult", 1.0))
	c.ranged_acc_near = float(c.ranged_acc_near) * acc
	c.ranged_acc_far = float(c.ranged_acc_far) * acc * float(kd.get("ranged_acc_far_mult", 1.0))
	out.volley.accuracy_mult = float(out.volley.accuracy_mult) * float(kd.get("volley_acc_mult", 1.0))
	c.charge_bonus_max = 1.0 + (float(c.charge_bonus_max) - 1.0) * float(kd.get("charge_bonus_mult", 1.0))
	c.charge_slowdown = minf(float(c.charge_slowdown) * float(kd.get("charge_slowdown_mult", 1.0)), 0.95)
	var add := float(td.get("morale_add", 0.0)) + float(kd.get("morale_add", 0.0))
	out.morale.start_base = float(out.morale.start_base) + add
	out.morale.enemy_start = float(out.morale.enemy_start) + add
	return out


## Polski komunikat na start bitwy (pusty, gdy pogodnie w dzień).
static func describe(weather: Dictionary, battle_cfg: Dictionary) -> String:
	var w: Dictionary = battle_cfg.get("weather", {})
	var parts: Array = []
	for pair in [["kinds", "kind"], ["times", "time"]]:
		var d: Dictionary = (w.get(pair[0], {}) as Dictionary).get(str(weather.get(pair[1], "")), {})
		if str(d.get("toast", "")) != "":
			parts.append(str(d.toast))
	return " ".join(parts)


## Krótka nazwa do menu pauzy, np. "Deszcz, noc".
static func label(weather: Dictionary, battle_cfg: Dictionary) -> String:
	var w: Dictionary = battle_cfg.get("weather", {})
	var kn := str(((w.get("kinds", {}) as Dictionary).get(str(weather.get("kind", "")), {}) as Dictionary).get("name", ""))
	var tn := str(((w.get("times", {}) as Dictionary).get(str(weather.get("time", "")), {}) as Dictionary).get("name", ""))
	return "%s, %s" % [kn, tn.to_lower()]

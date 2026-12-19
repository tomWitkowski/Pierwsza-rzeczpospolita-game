class_name Economy
extends RefCounted
## Ekonomia oddziału: prowiant, żołd, morale, dezercje, werbunek i ceny.
## Czyste funkcje na danych (bez scen) - wszystkie liczby z balance.json["economy"].


## Ile racji zjada oddział dziennie (ludzie + bohater).
static func food_need(party: Dictionary, cfg: Dictionary) -> int:
	return party_size(party) * int(cfg.get("food_per_man_per_day", 1)) + int(cfg.get("hero_food_per_day", 1))


static func party_size(party: Dictionary) -> int:
	var n := 0
	for uid in party:
		n += int(party[uid])
	return n


static func weekly_wage(party: Dictionary, units: Dictionary) -> int:
	var total := 0
	for uid in party:
		total += int(party[uid]) * int(units.get(uid, {}).get("weekly_wage", 0))
	return total


static func party_limit(fame: int, cfg: Dictionary) -> int:
	return int(cfg.get("party_limit_base", 25)) + int(fame * float(cfg.get("party_limit_per_fame", 0.2)))


## Czy dzień jest dniem wypłaty (co wage_interval_days, począwszy od dnia 1 + interwał).
static func is_payday(day: int, cfg: Dictionary) -> bool:
	var every := int(cfg.get("wage_interval_days", 7))
	return day > 1 and (day - 1) % every == 0


static func days_to_payday(day: int, cfg: Dictionary) -> int:
	var every := int(cfg.get("wage_interval_days", 7))
	return every - ((day - 1) % every)


## Jeden dzień życia oddziału. Zmienia przekazany stan:
## { day, gold, food, morale, party } i zwraca listę komunikatów
## [{ text, kind }] (kind: info, good, warn, bad).
static func apply_day(state: Dictionary, units: Dictionary, cfg: Dictionary, rng: RandomNumberGenerator) -> Array:
	var msgs := []
	var max_m := int(cfg.get("morale_max", 100))

	# prowiant
	var need := food_need(state.party, cfg)
	if state.food >= need:
		state.food -= need
	else:
		var missing: int = need - int(state.food)
		state.food = 0
		var drop := int(ceil(float(cfg.get("morale_hunger_per_day", 12)) * missing / maxf(need, 1)))
		state.morale = clampi(state.morale - drop, 0, max_m)
		msgs.append({ "text": "Brak prowiantu! Ludzie głodują (morale -%d)." % drop, "kind": "bad" })

	# żołd
	if is_payday(state.day, cfg):
		var due := weekly_wage(state.party, units)
		if due > 0:
			if state.gold >= due:
				state.gold -= due
				var up := int(cfg.get("morale_paid", 4))
				state.morale = clampi(state.morale + up, 0, max_m)
				msgs.append({ "text": "Wypłacono żołd: %d zł." % due, "kind": "good" })
			else:
				var paid: int = state.gold
				var unpaid := 1.0 - float(paid) / due
				state.gold = 0
				var drop := int(ceil(float(cfg.get("morale_unpaid_max_drop", 25)) * unpaid))
				state.morale = clampi(state.morale - drop, 0, max_m)
				msgs.append({ "text": "Zabrakło na żołd (wypłacono %d z %d zł). Morale -%d." % [paid, due, drop], "kind": "bad" })

	# dezercje przy niskim morale
	var threshold := float(cfg.get("desertion_morale_threshold", 30))
	if state.morale < threshold and party_size(state.party) > 0:
		var chance: float = float(cfg.get("desertion_daily_chance_at_zero", 0.12)) * (1.0 - float(state.morale) / threshold)
		var lost := desert(state.party, chance, rng)
		if lost > 0:
			msgs.append({ "text": "Zdezerterowało ludzi: %d." % lost, "kind": "bad" })
	return msgs


## Każdy człowiek odchodzi z prawdopodobieństwem chance. Zwraca liczbę dezerterów.
static func desert(party: Dictionary, chance: float, rng: RandomNumberGenerator) -> int:
	var lost := 0
	for uid in party.keys():
		var n := int(party[uid])
		var gone := 0
		for i in n:
			if rng.randf() < chance:
				gone += 1
		if gone > 0:
			party[uid] = n - gone
			lost += gone
		if party[uid] <= 0:
			party.erase(uid)
	return lost


## Koszt zwerbowania jednej jednostki; lepsze relacje = taniej.
static func recruit_cost(unit: Dictionary, relation: int, cfg: Dictionary) -> int:
	var factor := 1.0 - relation * float(cfg.get("recruit_price_relation_factor", 0.004))
	return maxi(1, int(round(float(unit.get("recruit_cost", 0)) * factor)))


static func can_recruit_from(relation: int, cfg: Dictionary) -> bool:
	return relation >= int(cfg.get("recruit_min_relation", -30))


## Pula rekrutów dla miejsca w danym tygodniu (deterministyczna dla tej pary).
static func generate_pool(location: Dictionary, faction_units: Array, week: int, cfg: Dictionary) -> Dictionary:
	var pcfg: Dictionary = cfg.get("pool", {}).get(location.get("type", "village"), { "max_tier": 1, "count": [3, 6] })
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(location.get("id", "")) + ":" + str(week))
	var total := rng.randi_range(int(pcfg.count[0]), int(pcfg.count[1]))
	var max_tier := int(pcfg.get("max_tier", 1))
	var t1: Array = faction_units.filter(func(u): return int(u.tier) == 1)
	var t2: Array = faction_units.filter(func(u): return int(u.tier) == 2)
	var pool := {}
	if t1.is_empty() and t2.is_empty():
		return pool
	var share := float(cfg.get("tier2_share", 0.3)) if max_tier >= 2 and not t2.is_empty() else 0.0
	if t1.is_empty():
		share = 1.0
	var t3: Array = faction_units.filter(func(u): return int(u.tier) == 3) if max_tier >= 3 else []
	var share3 := float(cfg.get("tier3_share", 0.14)) if not t3.is_empty() else 0.0
	for i in total:
		var list: Array = t2 if rng.randf() < share else t1
		if share3 > 0.0 and rng.randf() < share3:
			list = t3
		if list.is_empty():
			list = t2 if not t2.is_empty() else t1
		var u: Dictionary = list[rng.randi_range(0, list.size() - 1)]
		pool[u.id] = int(pool.get(u.id, 0)) + 1
	return pool


static func week_of(day: int, cfg: Dictionary) -> int:
	return (day - 1) / int(cfg.get("wage_interval_days", 7))


static func food_bundle_price(location_type: String, cfg: Dictionary) -> int:
	return int(cfg.get("food_price_per_bundle", {}).get(location_type, 5))


static func tavern_round_cost(party: Dictionary, cfg: Dictionary) -> int:
	return maxi(5, (party_size(party) + 1) * int(cfg.get("tavern_round_cost_per_man", 2)))


## Dniówka za służbę w straży miejskiej: (suma poziomów ludzi) × stawka,
## ale nie więcej niż limit danego typu miejsca.
static func guard_pay(party: Dictionary, units: Dictionary, loc_type: String, cfg: Dictionary) -> int:
	var tiers := 0
	for uid in party:
		tiers += int(units.get(uid, {}).get("tier", 1)) * int(party[uid])
	var cap := int((cfg.get("guard_pay_max", {}) as Dictionary).get(loc_type, 0))
	return mini(int(floor(tiers * float(cfg.get("guard_pay_per_tier", 0.0)))), cap)

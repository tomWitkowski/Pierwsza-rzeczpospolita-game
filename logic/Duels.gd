class_name Duels
extends RefCounted
## Pojedynki honorowe w karczmie: zadziorny szlachcic obraża bohatera, a ten ignoruje,
## przeprasza albo wyzywa go "Na szable!". Czysta logika; liczby z data/duels.json.
## Sama walka to bitwa jeden na jednego (Battle.gd, ctx.duel_only → BattleSim.prepare_duel_foe).


static func cfg(data: Dictionary) -> Dictionary:
	return data.get("config", {})


## Wybiera poziom przeciwnika wg sławy (najwyższy, którego min_fame bohater spełnia).
static func tier_for(data: Dictionary, fame: int) -> Dictionary:
	var best: Dictionary = {}
	for t in data.get("tiers", []):
		if fame >= int(t.get("min_fame", 0)) and (best.is_empty() or int(t.min_fame) >= int(best.min_fame)):
			best = t
	return best


## Czy w tej karczmie dojdzie dziś do zaczepki.
static func should_offer(data: Dictionary, fame: int, day: int, last_day: int, roll: float) -> bool:
	var c := cfg(data)
	if not bool(c.get("enabled", true)) or fame < int(c.get("min_fame", 0)):
		return false
	if day - last_day < int(c.get("cooldown_days", 6)):
		return false
	return roll < float(c.get("chance", 0.2))


## Zaczepka: { name, faction, tier, uid, label, famous, insult, mult }. {} gdy brak.
static func make_offer(data: Dictionary, fame: int, faction: String, rng: RandomNumberGenerator) -> Dictionary:
	var t := tier_for(data, fame)
	if t.is_empty():
		return {}
	var c := cfg(data)
	var famous := fame >= int(c.get("famous_min_fame", 150)) and rng.randf() < float(c.get("famous_chance", 0.1)) \
		and not (data.get("famous_names", []) as Array).is_empty()
	var nm := ""
	if famous:
		nm = _pick(data.famous_names, rng)
	else:
		nm = "%s %s" % [_pick(data.get("first_names", ["Jan"]), rng), _pick(data.get("surnames", ["Kowalski"]), rng)]
		if rng.randf() < 0.4:
			nm += " zwany %s" % _pick(data.get("epithets", ["Rębajło"]), rng)
	var insults: Array = data.get("insults", ["%s cię wyzywa."])
	return { "name": nm, "faction": faction, "tier": str(t.id), "uid": str(t.uid), "label": "słynny szermierz" if famous else str(t.label),
		"famous": famous, "insult": str(_pick(insults, rng)) % nm }


static func _pick(arr: Array, rng: RandomNumberGenerator):
	return arr[rng.randi() % arr.size()]


## Statystyki przeciwnika w pojedynku (jednostka bazowa × mnożniki poziomu), pieszo i na szable.
static func foe_stats(data: Dictionary, offer: Dictionary, base: Dictionary) -> Dictionary:
	var t := tier_for_id(data, str(offer.get("tier", "")))
	var c := cfg(data)
	var m := float(c.get("famous_mult", 1.35)) if bool(offer.get("famous", false)) else 1.0
	var s := base.duplicate()
	s["hp"] = float(base.get("hp", 80)) * float(t.get("hp_mult", 1.0)) * m
	s["attack"] = float(base.get("attack", 10)) * float(t.get("attack_mult", 1.0)) * m
	s["defense"] = float(base.get("defense", 5)) * float(t.get("defense_mult", 1.0)) * m
	s["name"] = str(offer.get("name", "Szlachcic"))
	s["mounted"] = false
	s["speed"] = float(c.get("foe_speed", 6.6))
	s["range"] = 2.4
	s["ranged_attack"] = 0
	return s


static func tier_for_id(data: Dictionary, id: String) -> Dictionary:
	for t in data.get("tiers", []):
		if str(t.id) == id:
			return t
	return {}


## Kontekst bitwy (GameState.pending_battle) dla pojedynku.
static func make_ctx(data: Dictionary, offer: Dictionary) -> Dictionary:
	return { "source": "map", "duel_only": offer.duplicate(true), "enemy_id": -1, "enemy_name": "Pojedynek: %s" % offer.get("name", ""),
		"enemy_faction": offer.get("faction", "bandy"), "enemy_units": {}, "terrain": str(cfg(data).get("terrain", "village")) }


## Skutki wyboru: choice = ignore | apologise | win | lose | draw. Zwraca
## { gold, fame, relation, morale, item_tier, text } (gold – zmiana złota, może być ujemna).
static func outcome(data: Dictionary, choice: String, offer: Dictionary) -> Dictionary:
	var o: Dictionary = data.get("outcomes", {}).get(choice, {})
	var out := { "gold": 0, "fame": 0, "relation": int(o.get("relation", 0)), "morale": int(o.get("morale", 0)),
		"item_tier": 0, "text": str(o.get("text", "")) }
	if choice == "win":
		var t := tier_for_id(data, str(offer.get("tier", "")))
		var m := float(cfg(data).get("famous_mult", 1.35)) if bool(offer.get("famous", false)) else 1.0
		out.gold = int(round(float(t.get("reward_gold", 0)) * float(o.get("gold_mult", 1.0)) * m))
		out.fame = int(round(float(t.get("reward_fame", 0)) * float(o.get("fame_mult", 1.0)) * m))
		out.item_tier = int(t.get("item_tier", 1))
	else:
		out.gold = -int(o.get("gold", 0))
		out.fame = int(o.get("fame", 0))
	return out


## Wybiera szablę z nagrody: broń kind "sabre" o poziomie ≤ item_tier, której bohater jeszcze nie ma.
static func pick_reward_item(items: Dictionary, inventory: Array, equipment: Dictionary, item_tier: int, rng: RandomNumberGenerator) -> String:
	var pool := []
	for id in items:
		var it: Dictionary = items[id]
		if str(it.get("slot", "")) == "weapon" and str(it.get("kind", "")) == "sabre" and int(it.get("tier", 1)) <= item_tier \
				and int(it.get("tier", 1)) >= maxi(1, item_tier - 1) and not inventory.has(id) and equipment.get("weapon", "") != id:
			pool.append(id)
	pool.sort()
	return pool[rng.randi() % pool.size()] if not pool.is_empty() else ""


## Stosuje skutki do GameState (gs) i zapisuje dzień zaczepki. Zwraca raport do UI.
static func apply(gs: Node, data: Dictionary, choice: String, offer: Dictionary, rng: RandomNumberGenerator, items := {}, morale_max := 100) -> Dictionary:
	var o := outcome(data, choice, offer)
	gs.gold = maxi(0, gs.gold + int(o.gold))
	gs.fame = maxi(0, gs.fame + int(o.fame))
	gs.morale = clampi(gs.morale + int(o.morale), 0, morale_max)
	var f := str(offer.get("faction", ""))
	if f != "" and int(o.relation) != 0:
		gs.faction_relations[f] = clampi(gs.relation(f) + int(o.relation), -100, 100)
	o["item"] = ""
	if int(o.item_tier) > 0 and rng.randf() < float(cfg(data).get("item_chance", 0.3)):
		var id := pick_reward_item(items, gs.hero.get("inventory", []), gs.hero.get("equipment", {}), int(o.item_tier), rng)
		if id != "":
			gs.hero.inventory.append(id)
			o["item"] = str(items[id].name)
	gs.duel_last_day = gs.day
	return o


## Walidacja data/duels.json.
static func validate(data: Dictionary, units: Dictionary) -> PackedStringArray:
	var errs := PackedStringArray()
	if (data.get("tiers", []) as Array).is_empty():
		errs.append("duels.json: brak poziomów (tiers)")
	for t in data.get("tiers", []):
		if not units.has(str(t.get("uid", ""))):
			errs.append("duels.json: nieznana jednostka %s" % t.get("uid", ""))
	for k in ["first_names", "surnames", "insults", "outcomes"]:
		if not data.has(k):
			errs.append("duels.json: brak %s" % k)
	return errs

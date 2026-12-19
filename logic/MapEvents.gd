class_name MapEvents
extends RefCounted
## Losowe zdarzenia fabularne na mapie strategicznej (data/map_events.json).
## Czysta logika: wybór zdarzenia wg warunków i cooldownów oraz stosowanie wyników
## do słownika stanu (kompatybilnego z polami GameState). Bez scen i autoloadów.

const STAT_KEYS := ["gold", "food", "morale", "fame"]


## Kontekst do warunków. `locations` to lista słowników z DataDB, `rivers` z MapGeo.
static func build_context(state: Dictionary, locations: Array, rivers: Array, cfg: Dictionary) -> Dictionary:
	var p := Vector2(float(state.get("x", 0.0)), float(state.get("z", 0.0)))
	var best := {}
	var bd := INF
	for loc in locations:
		var d := p.distance_to(Vector2(float(loc.x), float(loc.z)))
		if d < bd:
			bd = d
			best = loc
	var hour := float(state.get("hours", 12.0))
	var nf := float(cfg.get("night_from", 21.0))
	var nt := float(cfg.get("night_to", 5.0))
	var ctx := state.duplicate()
	ctx["near_faction_id"] = String(best.get("faction", ""))
	ctx["near_type_id"] = String(best.get("type", ""))
	ctx["near_distance"] = bd
	ctx["night"] = hour >= nf or hour < nt
	ctx["terrain"] = "forest" if p.y < 22.0 else "steppe"
	ctx["near_river"] = river_distance(p, rivers) <= float(cfg.get("river_dist", 3.0))
	return ctx


static func river_distance(p: Vector2, rivers: Array) -> float:
	var best := INF
	for r in rivers:
		var pts = r.points
		for i in range(1, pts.size()):
			var a := Vector2(pts[i - 1].x, pts[i - 1].y)
			var b := Vector2(pts[i].x, pts[i].y)
			best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
	return best


## Czy zdarzenie spełnia warunki w danym kontekście.
static func conditions_met(ev: Dictionary, ctx: Dictionary, cfg: Dictionary) -> bool:
	var c: Dictionary = ev.get("conditions", {})
	if int(ctx.get("day", 1)) < int(c.get("min_day", 0)) or int(ctx.get("day", 1)) > int(c.get("max_day", 100000)):
		return false
	var size := int(ctx.get("party_size", 0))
	if size < int(c.get("min_party", 0)) or size > int(c.get("max_party", 100000)):
		return false
	if int(ctx.get("gold", 0)) < int(c.get("min_gold", 0)) or int(ctx.get("food", 0)) < int(c.get("min_food", 0)):
		return false
	if int(ctx.get("fame", 0)) < int(c.get("min_fame", 0)) or int(ctx.get("wounded", 0)) < int(c.get("min_wounded", 0)):
		return false
	var x := float(ctx.get("x", 0.0))
	var z := float(ctx.get("z", 0.0))
	if x < float(c.get("min_x", -1.0e9)) or x > float(c.get("max_x", 1.0e9)):
		return false
	if z < float(c.get("min_z", -1.0e9)) or z > float(c.get("max_z", 1.0e9)):
		return false
	if c.has("terrain") and not (c.terrain as Array).has(ctx.get("terrain", "")):
		return false
	if c.has("night") and bool(c.night) != bool(ctx.get("night", false)):
		return false
	if c.has("near_river") and bool(c.near_river) != bool(ctx.get("near_river", false)):
		return false
	var nd := float(c.get("near_dist", cfg.get("near_dist", 14.0)))
	if c.has("near_faction"):
		if float(ctx.get("near_distance", INF)) > nd or not (c.near_faction as Array).has(ctx.get("near_faction_id", "")):
			return false
	if c.has("near_type"):
		if float(ctx.get("near_distance", INF)) > nd or not (c.near_type as Array).has(ctx.get("near_type_id", "")):
			return false
	return true


## Losuje zdarzenie. `seen`: id -> godzina gry ostatniego wystąpienia; `last_id` nigdy dwa razy z rzędu.
## Zwraca słownik zdarzenia albo {} gdy nic nie pasuje.
static func pick(events: Array, ctx: Dictionary, rng: RandomNumberGenerator, seen: Dictionary, last_id: String, cfg: Dictionary) -> Dictionary:
	var now := float(ctx.get("now_hours", 0.0))
	var pool: Array = []
	var total := 0.0
	for ev in events:
		var id := String(ev.id)
		if id == last_id:
			continue
		var cd := float(ev.get("cooldown_hours", cfg.get("default_cooldown_hours", 96.0)))
		if seen.has(id) and now - float(seen[id]) < cd:
			continue
		if not conditions_met(ev, ctx, cfg):
			continue
		pool.append(ev)
		total += float(ev.get("weight", 1.0))
	if pool.is_empty():
		return {}
	var r := rng.randf() * total
	for ev in pool:
		r -= float(ev.get("weight", 1.0))
		if r <= 0.0:
			return ev
	return pool.back()


## Czy wybór jest dostępny (koszt w złocie / racjach).
static func choice_available(choice: Dictionary, state: Dictionary) -> bool:
	var req: Dictionary = choice.get("requires", {})
	return int(state.get("gold", 0)) >= int(req.get("gold", 0)) and int(state.get("food", 0)) >= int(req.get("food", 0))


## Szansa powodzenia wyboru z losowaniem (z bonusem od atrybutu bohatera); -1 gdy brak rzutu.
static func success_chance(choice: Dictionary, hero: Dictionary) -> float:
	if not choice.has("roll"):
		return -1.0
	var roll: Dictionary = choice.roll
	var ch := float(roll.get("chance", 0.5))
	if roll.has("bonus_attr"):
		var ba: Dictionary = roll.bonus_attr
		ch += float(Hero.attr(hero, String(ba.attr))) * float(ba.get("per", 0.0)) if not hero.is_empty() else 0.0
	return clampf(ch, 0.05, 0.95)


## Rozstrzyga wybór: zwraca wynik (outcome) do zastosowania.
static func resolve(choice: Dictionary, hero: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	if choice.has("roll"):
		var ok := rng.randf() < success_chance(choice, hero)
		var out: Dictionary = (choice.roll.win if ok else choice.roll.lose).duplicate(true)
		out["success"] = ok
		return out
	return (choice.get("outcome", {}) as Dictionary).duplicate(true)


## Stosuje wynik do stanu: { gold, food, morale, fame, party, wounded, relations, hero, party_limit }.
## Zwraca raport: { text, lines: [opisy zmian], battle: {} lub szablon }.
static func apply(outcome: Dictionary, st: Dictionary, rng: RandomNumberGenerator, units: Dictionary, items: Dictionary, hcfg: Dictionary) -> Dictionary:
	var lines: Array = []
	for k in ["gold", "food", "morale", "fame"]:
		var dv := int(outcome.get(k, 0))
		if dv == 0:
			continue
		var before := int(st.get(k, 0))
		var after := before + dv
		if k == "morale":
			after = clampi(after, 0, 100)
		else:
			after = maxi(after, 0)
		st[k] = after
		var names := { "gold": "zł", "food": "racji", "morale": "morale", "fame": "sławy" }
		lines.append("%+d %s" % [after - before, names[k]])
	var rel: Dictionary = outcome.get("relation", {})
	for f in rel:
		var rels: Dictionary = st.relations
		rels[f] = clampi(int(rels.get(f, 0)) + int(rel[f]), -100, 100)
		lines.append("%+d u: %s" % [int(rel[f]), String(st.get("faction_names", {}).get(f, f))])
	var join: Dictionary = outcome.get("join", {})
	for uid in join:
		var free := int(st.get("party_limit", 1000)) - Economy.party_size(st.party)
		var n := mini(int(join[uid]), maxi(free, 0))
		if n > 0:
			st.party[uid] = int(st.party.get(uid, 0)) + n
			lines.append("+%d %s" % [n, String(units.get(uid, {}).get("name", uid))])
		elif int(join[uid]) > 0:
			lines.append("brak miejsca w oddziale")
	var wn := mini(int(outcome.get("wound", 0)), Economy.party_size(st.party))
	var wounded_total := 0
	for i in wn:
		var uid := _random_unit(st.party, rng)
		if uid == "":
			break
		st.party[uid] -= 1
		if st.party[uid] <= 0:
			st.party.erase(uid)
		st.wounded[uid] = int(st.wounded.get(uid, 0)) + 1
		wounded_total += 1
	if wounded_total > 0:
		lines.append("%d rannych" % wounded_total)
	var hn := int(outcome.get("heal", 0))
	var healed := 0
	for uid in st.wounded.keys():
		while hn > 0 and int(st.wounded[uid]) > 0:
			st.wounded[uid] -= 1
			st.party[uid] = int(st.party.get(uid, 0)) + 1
			hn -= 1
			healed += 1
		if int(st.wounded[uid]) <= 0:
			st.wounded.erase(uid)
	if healed > 0:
		lines.append("%d rannych wraca do szeregu" % healed)
	var ln := int(outcome.get("lose", 0))
	var lost := 0
	for i in ln:
		var uid := _random_unit(st.party, rng)
		if uid == "":
			break
		st.party[uid] -= 1
		if st.party[uid] <= 0:
			st.party.erase(uid)
		lost += 1
	if lost > 0:
		lines.append("−%d ludzi" % lost)
	var xp := int(outcome.get("hero_xp", 0))
	if xp > 0 and not st.get("hero", {}).is_empty():
		var lv := Hero.add_xp(st.hero, xp, hcfg)
		lines.append("+%d dośw." % xp)
		if lv > 0:
			lines.append("awans na poziom %d!" % int(st.hero.level))
	var item := String(outcome.get("item", ""))
	if item != "" and items.has(item) and not st.get("hero", {}).is_empty():
		st.hero.inventory.append(item)
		lines.append("zdobycz: " + String(items[item].get("name", item)))
	return { "text": String(outcome.get("text", "")), "lines": lines, "battle": outcome.get("battle", {}) }


## Losowy człowiek z oddziału (ważony liczebnością); "" gdy pusty.
static func _random_unit(party: Dictionary, rng: RandomNumberGenerator) -> String:
	var total := Economy.party_size(party)
	if total <= 0:
		return ""
	var r := rng.randi_range(1, total)
	for uid in party:
		r -= int(party[uid])
		if r <= 0:
			return uid
	return String(party.keys()[0])


## Sprawdza dane; zwraca listę błędów.
static func validate(data: Dictionary, units: Dictionary, factions: Dictionary, items: Dictionary) -> PackedStringArray:
	var errs := PackedStringArray()
	var ids := {}
	if (data.get("events", []) as Array).is_empty():
		errs.append("map_events: brak zdarzeń")
	for ev in data.get("events", []):
		var id := String(ev.get("id", ""))
		if id == "" or ids.has(id):
			errs.append("map_events: pusty lub powtórzony id %s" % id)
		ids[id] = true
		for f in ["title", "text", "choices"]:
			if not ev.has(f):
				errs.append("%s: brak pola %s" % [id, f])
		var n := (ev.get("choices", []) as Array).size()
		if n < 2 or n > 3:
			errs.append("%s: ma być 2–3 wyborów" % id)
		var c: Dictionary = ev.get("conditions", {})
		for f in c.get("near_faction", []):
			if not factions.has(f):
				errs.append("%s: nieznana frakcja %s" % [id, f])
		for ch in ev.get("choices", []):
			var outs: Array = []
			if ch.has("roll"):
				if not (ch.roll.has("win") and ch.roll.has("lose") and ch.roll.has("chance")):
					errs.append("%s: niepełny roll" % id)
				else:
					outs = [ch.roll.win, ch.roll.lose]
			elif ch.has("outcome"):
				outs = [ch.outcome]
			else:
				errs.append("%s: wybór bez wyniku" % id)
			for o in outs:
				errs.append_array(_validate_outcome(id, o, units, factions, items))
	return errs


static func _validate_outcome(id: String, o: Dictionary, units: Dictionary, factions: Dictionary, items: Dictionary) -> PackedStringArray:
	var errs := PackedStringArray()
	if String(o.get("text", "")) == "":
		errs.append("%s: wynik bez tekstu" % id)
	for uid in o.get("join", {}):
		if not units.has(uid):
			errs.append("%s: nieznana jednostka %s" % [id, uid])
	for f in o.get("relation", {}):
		if not factions.has(f):
			errs.append("%s: nieznana frakcja %s" % [id, f])
	if o.has("item") and not items.has(o.item):
		errs.append("%s: nieznany przedmiot %s" % [id, o.item])
	if o.has("battle"):
		var b: Dictionary = o.battle
		if not factions.has(b.get("faction", "")):
			errs.append("%s: bitwa z nieznaną frakcją" % id)
		for uid in b.get("units", {}):
			if not units.has(uid):
				errs.append("%s: bitwa, nieznana jednostka %s" % [id, uid])
	return errs

class_name Lords
extends RefCounted
## Wodzowie z imienia: cechy, pamięć o graczu, jeńcy w obie strony.
## Dane: data/lords.json. Stan: GameState.lords = { id: { alive, captive_of, relation, renown, memory[], since, met } }.
## Wpisy pamięci: { kind, day, place }. Funkcje bez stanu przyjmują słowniki; reszta czyta GameState / DataDB
## przez drzewo (żeby klasa kompilowała się także w narzędziach -s).


static func _node(n: String) -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node_or_null(n)


static func _data() -> Dictionary:
	var db := _node("DataDB")
	return db.lords_data if db else {}


static func cfg() -> Dictionary:
	return _data().get("config", {})


static func defs() -> Dictionary:
	var db := _node("DataDB")
	return db.lords if db else {}


static func trait_defs() -> Dictionary:
	return _data().get("traits", {})


static func _lords() -> Dictionary:
	var gs := _node("GameState")
	return gs.lords if gs else {}


static func _day() -> int:
	var gs := _node("GameState")
	return int(gs.day) if gs else 1


## Definicja wodza (kopia) albo pusty słownik.
static func def(id: String) -> Dictionary:
	var d: Dictionary = defs().get(id, {})
	return d.duplicate(true)


static func default_state(id: String) -> Dictionary:
	return { "alive": true, "captive_of": "", "relation": 0, "renown": int(defs().get(id, {}).get("renown", 10)),
		"memory": [], "since": 0, "met": false }


## Stan wodza w GameState (tworzy domyślny przy pierwszym dostępie).
static func state(id: String) -> Dictionary:
	var all := _lords()
	if not all.has(id):
		all[id] = default_state(id)
	return all[id]


static func has_trait(id: String, t: String) -> bool:
	return Array(defs().get(id, {}).get("traits", [])).has(t)


static func trait_names(id: String) -> Array:
	var out := []
	for t in defs().get(id, {}).get("traits", []):
		out.append(String(trait_defs().get(t, {}).get("name", t)))
	return out


static func relation(id: String) -> int:
	return int(state(id).get("relation", 0))


static func is_captive(id: String) -> bool:
	return String(state(id).get("captive_of", "")) != ""


static func is_alive(id: String) -> bool:
	return bool(state(id).get("alive", true))


static func leader_of(faction: String) -> String:
	for id in defs():
		var d: Dictionary = defs()[id]
		if d.faction == faction and bool(d.get("leader", false)):
			return id
	# bez oznaczenia: wódz o największej sławie
	var best := ""
	var br := -1
	for id in defs():
		var d: Dictionary = defs()[id]
		if d.faction == faction and int(d.get("renown", 0)) > br:
			br = int(d.get("renown", 0))
			best = id
	return best


# --- pamięć ---

## Zapamiętuje zdarzenie z udziałem gracza i zmienia stosunek wodza. place: id miejsca (opcjonalnie).
static func remember(id: String, event: String, day: int, place := "") -> void:
	if not defs().has(id):
		return
	var st := state(id)
	var mem: Array = st.memory
	mem.append({ "kind": event, "day": day, "place": place })
	var maxn := int(cfg().get("memory_max", 8))
	while mem.size() > maxn:
		mem.pop_front()
	var c := cfg()
	var rd := int(c.get("relation_delta", {}).get(event, 0))
	if rd > 0 and event == "spared":
		for t in defs()[id].get("traits", []):
			rd += int(trait_defs().get(t, {}).get("spare_relation", 0))
	st.relation = clampi(int(st.relation) + rd, -100, 100)
	st.renown = maxi(0, int(st.renown) + int(c.get("renown_delta", {}).get(event, 0)))
	st.met = true


static func has_memory(id: String, kinds: Array) -> bool:
	for m in state(id).memory:
		if kinds.has(String(m.get("kind", ""))):
			return true
	return false


## Fraza z miejscem, np. "pod Białą Cerkwią"; dla nieznanych miejsc "w okolicach: X".
static func place_phrase(place_id: String) -> String:
	if place_id == "":
		return "w polu"
	var p: String = String(cfg().get("places_pod", {}).get(place_id, ""))
	if p != "":
		return p
	var db := _node("DataDB")
	var nm: String = db.get_location(place_id).get("name", "") if db else ""
	return "w okolicach: " + nm if nm != "" else "w polu"


static func nearest_place_id(x: float, z: float) -> String:
	var db := _node("DataDB")
	if db == null:
		return ""
	var best := ""
	var bd := 1e9
	for lid in db.locations:
		var l: Dictionary = db.locations[lid]
		var d := Vector2(float(l.x), float(l.z)).distance_to(Vector2(x, z))
		if d < bd:
			bd = d
			best = lid
	return best


static func memory_text(m: Dictionary) -> String:
	var tpl := String(_data().get("memory_lines", {}).get(String(m.get("kind", "")), ""))
	return tpl.replace("{day}", str(int(m.get("day", 0)))).replace("{place}", place_phrase(String(m.get("place", ""))))


static func memory_lines(id: String, limit := 3) -> Array:
	var out := []
	var mem: Array = state(id).memory
	for i in range(mem.size() - 1, -1, -1):
		out.append(memory_text(mem[i]))
		if out.size() >= limit:
			break
	return out


## Wodzowie, których gracz zna (spotkani albo z pamięcią).
static func known() -> Array:
	var out := []
	for id in _lords():
		if defs().has(id) and (bool(_lords()[id].get("met", false)) or not Array(_lords()[id].get("memory", [])).is_empty()):
			out.append(id)
	out.sort_custom(func(a, b): return int(_lords()[a].get("renown", 0)) > int(_lords()[b].get("renown", 0)))
	return out


# --- wybór wodza do oddziału ---

## Czy wódz ma teraz oddział na mapie.
static func in_field(id: String, parties: Array) -> bool:
	for p in parties:
		if String(p.get("lord_id", "")) == id:
			return true
	return false


static func is_nemesis(id: String) -> bool:
	if not defs().has(id):
		return false
	var st := state(id)
	if not bool(st.alive) or String(st.captive_of) != "":
		return false
	var th := int(cfg().get("nemesis_relation", -30))
	for t in defs()[id].get("traits", []):
		th = maxi(th, int(trait_defs().get(t, {}).get("nemesis_relation", th)))
	# wódz strony, z którą gracz jest w dobrych stosunkach (albo jej służy), nie poluje na niego
	var gs := _node("GameState")
	var fac := String(defs()[id].get("faction", ""))
	if gs != null and fac != "bandy" and fac != "pomiot" and fac != "orkowie" and (int(gs.relation(fac)) >= 0 or String(gs.career.get("faction", "")) == fac):
		return false
	return int(st.relation) <= th and has_memory(id, ["beaten", "handed", "escaped", "dueled"])


## Losuje wodza frakcji, który jest wolny, żywy i nie prowadzi już oddziału. Zwraca "" gdy brak.
## Nemezis (wrogowie gracza z urazą) mają większą wagę.
static func pick_for_party(faction: String, rng: RandomNumberGenerator, exclude := [], parties := [], day := -1) -> String:
	if day < 0:
		day = _day()
	var cand := []
	var weights := []
	var total := 0.0
	for id in defs():
		var d: Dictionary = defs()[id]
		if d.faction != faction or exclude.has(id) or in_field(id, parties):
			continue
		if int(d.get("min_day", 0)) > day:
			continue
		var st := state(id)
		if not bool(st.alive) or String(st.captive_of) != "":
			continue
		var w := float(d.get("roam_weight", 1.0))
		if is_nemesis(id):
			w = maxf(w, 1.0) * float(cfg().get("nemesis_weight", 6.0))
		if w <= 0.0:
			continue
		cand.append(id)
		weights.append(w)
		total += w
	if cand.is_empty():
		return ""
	var r := rng.randf() * total
	for i in cand.size():
		r -= float(weights[i])
		if r <= 0.0:
			return cand[i]
	return cand.back()


## Przypisuje wodza nowo utworzonemu oddziałowi (losowo wg cfg). Zwraca true, jeśli przypisano.
static func assign(party: Dictionary, rng: RandomNumberGenerator, parties := []) -> bool:
	var fac := String(party.get("faction", "bandy"))
	var c := cfg()
	var units: Dictionary = party.get("units", {})
	var size := 0
	for u in units:
		size += int(units[u])
	var chance := float(c.get("chance_by_faction", {}).get(fac, 0.0))
	if fac == "bandy":
		if units.has(String(c.get("bandy_leader_unit", "watazka"))):
			chance = float(c.get("bandy_leader_chance", 0.9))
	elif size < int(c.get("min_party_size", 5)):
		return false
	if rng.randf() >= chance:
		# nemezis wraca zawsze, gdy ma gdzie
		if fac == "bandy" or rng.randf() > 0.5:
			return false
	var id := pick_for_party(fac, rng, [], parties)
	if id == "":
		return false
	party["lord_id"] = id
	party["nemesis"] = is_nemesis(id)
	return true


## Mnożniki zachowania oddziału na mapie wynikające z cech wodza i urazy.
static func map_mods(p: Dictionary) -> Dictionary:
	var m := { "aggro_mult": 1.0, "flee_mult": 1.0, "give_up_mult": 1.0 }
	var id := String(p.get("lord_id", ""))
	if id == "" or not defs().has(id):
		return m
	for t in defs()[id].get("traits", []):
		var td: Dictionary = trait_defs().get(t, {})
		m.aggro_mult = float(m.aggro_mult) * float(td.get("aggro_mult", 1.0))
		m.flee_mult = float(m.flee_mult) * float(td.get("flee_mult", 1.0))
	if bool(p.get("nemesis", false)):
		var mc: Dictionary = cfg().get("map", {})
		m.aggro_mult = float(m.aggro_mult) * float(mc.get("nemesis_aggro_mult", 1.9))
		m.give_up_mult = float(mc.get("nemesis_give_up_mult", 1.8))
		m.flee_mult = float(m.flee_mult) * float(mc.get("nemesis_flee_mult", 0.35))
	return m


## Podpis oddziału: pierwsza linia z imieniem wodza.
static func label_for(p: Dictionary) -> String:
	var id := String(p.get("lord_id", ""))
	if id == "" or not defs().has(id):
		return ""
	return String(defs()[id].name)


# --- okupy i jeńcy ---

static func _ransom_mult(id: String) -> float:
	var m := 1.0
	for t in defs().get(id, {}).get("traits", []):
		m *= float(trait_defs().get(t, {}).get("ransom_mult", 1.0))
	return m


## Okup za wodza wziętego do niewoli przez gracza (zależy od sławy i cech).
static func ransom_amount(id: String) -> int:
	var rc: Dictionary = cfg().get("ransom", {})
	var base := float(rc.get("base", 90)) + float(state(id).get("renown", 10)) * float(rc.get("per_renown", 11))
	return int(round(base * _ransom_mult(id) / 5.0)) * 5


## Nagroda za wydanie jeńca władzom (patronowi).
static func handover_amount(id: String) -> int:
	return int(round(ransom_amount(id) * float(cfg().get("ransom", {}).get("handover_mult", 0.7)) / 5.0)) * 5


## Czy wódz może być wzięty do niewoli (potwory nie biorą jeńców).
static func capturable(id: String) -> bool:
	return defs().has(id) and not bool(defs()[id].get("monster", false)) and is_alive(id)


## Gracz pokonał oddział wodza: trafia on do niewoli gracza.
static func on_defeated(id: String, day: int, place: String) -> void:
	if not defs().has(id):
		return
	remember(id, "beaten", day, place)
	var st := state(id)
	if capturable(id):
		st.captive_of = "player"
		st.since = day


## Opcje rozmowy z jeńcem (w dialogu). Zwraca tablicę słowników { id, text, sub, enabled }.
static func prisoner_options(id: String, gold: int, player_faction: String, hostile_to_player_side: bool) -> Array:
	var out := []
	var ransom := ransom_amount(id)
	out.append({ "id": "ransom", "text": "Weź okup: %d zł" % ransom, "sub": "wykupi się od ręki", "enabled": true })
	out.append({ "id": "release", "text": "Puść wolno", "sub": "stosunki rosną, ty zyskujesz sławę", "enabled": true })
	if hostile_to_player_side:
		out.append({ "id": "handover", "text": "Wydaj władzom: %d zł" % handover_amount(id), "sub": "wróg zostanie w niewoli", "enabled": true })
	out.append({ "id": "keep", "text": "Zatrzymaj w obozie", "sub": "może uciec albo zostanie wykupiony przez swoich", "enabled": true })
	return out


## Stosuje wybór wobec jeńca. st: { gold, fame, morale, faction_relations } (modyfikowany). Zwraca opis skutków.
static func resolve_prisoner(id: String, choice: String, st: Dictionary, day: int, place := "") -> Dictionary:
	var rep := { "text": "", "gold": 0, "fame": 0 }
	var ls := state(id)
	var rc: Dictionary = cfg().get("ransom", {})
	var fac := String(defs().get(id, {}).get("faction", ""))
	match choice:
		"ransom":
			var g := ransom_amount(id)
			st.gold = int(st.gold) + g
			rep.gold = g
			ls.captive_of = ""
			remember(id, "ransomed", day, place)
			rep.text = "%s wykupił się za %d zł." % [defs()[id].name, g]
		"release":
			ls.captive_of = ""
			remember(id, "spared", day, place)
			var f := int(rc.get("fame_spare", 3))
			st.fame = int(st.fame) + f
			rep.fame = f
			var fr: Dictionary = st.get("faction_relations", {})
			if fac != "" and fr.has(fac):
				fr[fac] = clampi(int(fr[fac]) + int(rc.get("faction_relation_spare", 2)), -100, 100)
			rep.text = "%s odjeżdża wolny. Zapamięta ten gest." % defs()[id].name
		"handover":
			var g2 := handover_amount(id)
			st.gold = int(st.gold) + g2
			rep.gold = g2
			var f2 := int(rc.get("fame_hand", 2))
			st.fame = int(st.fame) + f2
			rep.fame = f2
			ls.captive_of = String(st.get("player_faction", "rp"))
			ls.since = day
			remember(id, "handed", day, place)
			var fr2: Dictionary = st.get("faction_relations", {})
			var pf := String(st.get("player_faction", "rp"))
			if fr2.has(pf):
				fr2[pf] = clampi(int(fr2[pf]) + int(rc.get("faction_relation_hand", 3)), -100, 100)
			rep.text = "Jeniec przekazany władzom. Nagroda: %d zł." % g2
		_:
			rep.text = "%s zostaje w obozie pod strażą." % defs()[id].name
	return rep


## Raz dziennie: ucieczki i wykupy jeńców. Zwraca zdarzenia { kind: "escaped"|"ransomed"|"freed", id, gold }.
## Jeniec gracza ucieka z szansą rosnącą z czasem; jego strona wykupuje go po kilku dniach (gracz dostaje część okupu).
## Jeniec w niewoli u władz zostaje wymieniony po exchange_days.
static func daily_step(lords: Dictionary, day: int, rng: RandomNumberGenerator) -> Array:
	var ev := []
	var c: Dictionary = cfg().get("captivity", {})
	for id in lords.keys():
		if not defs().has(id):
			continue
		var st: Dictionary = lords[id]
		var cap := String(st.get("captive_of", ""))
		if cap == "" or not bool(st.get("alive", true)):
			continue
		var held := day - int(st.get("since", day))
		if cap == "player":
			if held >= int(c.get("escape_min_days", 3)):
				var esc := float(c.get("escape_per_day", 0.035))
				if has_trait(id, "ostrozny"):
					esc *= 1.6
				if has_trait(id, "honorowy"):
					esc *= 0.3
				if rng.randf() < esc:
					st.captive_of = ""
					var mem: Array = st.get("memory", [])
					mem.append({ "kind": "escaped", "day": day, "place": "" })
					st.relation = clampi(int(st.get("relation", 0)) + int(cfg().get("relation_delta", {}).get("escaped", -8)), -100, 100)
					ev.append({ "kind": "escaped", "id": id, "gold": 0 })
					continue
			if held >= int(c.get("ransom_min_days", 5)):
				var rp := float(c.get("ransom_per_day", 0.07))
				if has_trait(id, "chciwy"):
					rp *= 1.5
				if rng.randf() < rp:
					var g := int(round(ransom_amount(id) * float(c.get("ransom_payout_mult", 0.8)) / 5.0)) * 5
					st.captive_of = ""
					var mem2: Array = st.get("memory", [])
					mem2.append({ "kind": "ransomed", "day": day, "place": "" })
					ev.append({ "kind": "ransomed", "id": id, "gold": g })
		else:
			if held >= int(c.get("exchange_days", 10)):
				st.captive_of = ""
				ev.append({ "kind": "freed", "id": id, "gold": 0 })
	return ev


# --- jeniec: gracz ---

## Czy gracz po przegranej trafia do niewoli wodza (losowanie).
static func roll_player_capture(id: String, rng: RandomNumberGenerator) -> bool:
	if not defs().has(id) or bool(defs()[id].get("monster", false)):
		return false
	var ch := float(cfg().get("player_capture", {}).get("chance", 0.38))
	if has_trait(id, "okrutny"):
		ch *= 1.2
	if has_trait(id, "honorowy"):
		ch *= 0.8
	return rng.randf() < ch


## Jak wódz traktuje pojmanego gracza. Zwraca { kind: released|ransom|dungeon|cruel, ransom, gold_lost, items_lost, men_share, days }.
static func capture_outcome(id: String, gold: int) -> Dictionary:
	var pc: Dictionary = cfg().get("player_capture", {})
	var o := { "lord_id": id, "kind": "dungeon", "ransom": 0, "gold_lost": 0, "items_lost": 0, "men_share": 0.0, "days": 0 }
	var ransom := int(float(pc.get("ransom_base", 140)) + float(gold) * float(pc.get("ransom_gold_share", 0.45)))
	if has_trait(id, "honorowy") or has_trait(id, "wielkoduszny"):
		o.kind = "released"
		o.gold_lost = int(gold * float(pc.get("honor_gold_share", 0.0)))
		o.days = 0
	elif has_trait(id, "okrutny"):
		o.kind = "cruel"
		o.gold_lost = int(gold * float(pc.get("cruel_gold_share", 0.5)))
		o.items_lost = int(pc.get("cruel_items", 2))
		o.men_share = float(pc.get("cruel_men_share", 0.15))
		o.days = int(pc.get("cruel_days", 6))
		o.ransom = int(ransom * 1.5)
	elif has_trait(id, "chciwy"):
		o.kind = "ransom"
		o.ransom = int(ransom * float(pc.get("ransom_chciwy_mult", 2.2)))
		o.gold_lost = int(gold * float(pc.get("dungeon_gold_share", 0.25)))
		o.items_lost = int(pc.get("dungeon_items", 1))
		o.days = int(pc.get("dungeon_days", 3)) + 2
	else:
		o.kind = "dungeon"
		o.gold_lost = int(gold * float(pc.get("dungeon_gold_share", 0.25)))
		o.items_lost = int(pc.get("dungeon_items", 1))
		o.days = int(pc.get("dungeon_days", 3))
		o.ransom = ransom
	o.ransom = int(round(o.ransom / 5.0)) * 5
	return o


## Szansa ucieczki z niewoli (zręczność bohatera).
static func escape_chance(hero: Dictionary) -> float:
	var pc: Dictionary = cfg().get("player_capture", {})
	var z := int(hero.get("attributes", {}).get("zrecznosc", 3))
	return clampf(float(pc.get("escape_base", 0.25)) + float(z - 3) * float(pc.get("escape_per_zrecznosc", 0.05)), 0.05, float(pc.get("escape_max", 0.8)))


## Wybór gracza w niewoli: "accept" (pogódź się ze stratami), "ransom" (zapłać), "escape" (próba ucieczki).
## st: { gold, hero, party } modyfikowane. Zwraca { days, gold_lost, items_lost: Array, men_lost: Dictionary, escaped, paid, text }.
static func resolve_capture(o: Dictionary, choice: String, st: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var pc: Dictionary = cfg().get("player_capture", {})
	var rep := { "days": 0, "gold_lost": 0, "items_lost": [], "men_lost": {}, "escaped": false, "paid": 0, "text": "" }
	var gold := int(st.gold)
	var kind := String(o.kind)
	if kind == "released":
		rep.gold_lost = mini(gold, int(o.gold_lost))
		st.gold = gold - int(rep.gold_lost)
		rep.text = "Zwycięzca puszcza cię wolno. Zachowujesz konia i broń."
		return rep
	if choice == "ransom" and gold >= int(o.ransom) and int(o.ransom) > 0:
		st.gold = gold - int(o.ransom)
		rep.paid = int(o.ransom)
		rep.days = 1
		rep.text = "Płacisz %d zł okupu i odzyskujesz wolność wraz z ekwipunkiem." % int(o.ransom)
		return rep
	var days := int(o.days)
	var gold_lost := int(o.gold_lost)
	var items := int(o.items_lost)
	var men := float(o.men_share)
	if choice == "escape":
		if rng.randf() < escape_chance(st.hero):
			rep.escaped = true
			rep.gold_lost = mini(gold, int(gold * float(pc.get("escape_success_gold_share", 0.08))))
			st.gold = gold - int(rep.gold_lost)
			rep.days = 1
			rep.text = "Nocą wymykasz się strażom i dochodzisz do swoich. Tracisz tylko trochę złota."
			return rep
		days += int(pc.get("escape_fail_days", 2))
		rep.text = "Ucieczka się nie udała. Strażnicy zaostrzają dozór. "
	rep.gold_lost = mini(gold, gold_lost)
	st.gold = gold - int(rep.gold_lost)
	var inv: Array = st.hero.get("inventory", [])
	for i in items:
		if inv.is_empty():
			break
		var idx := rng.randi_range(0, inv.size() - 1)
		rep.items_lost.append(inv[idx])
		inv.remove_at(idx)
	if men > 0.0:
		var party: Dictionary = st.get("party", {})
		for uid in party.keys():
			var lost := int(floor(float(party[uid]) * men))
			if lost > 0:
				party[uid] = int(party[uid]) - lost
				rep.men_lost[uid] = lost
				if int(party[uid]) <= 0:
					party.erase(uid)
	rep.days = days
	rep.text += "Po %d dniach odzyskujesz wolność, ale obozowisko jest splądrowane." % days
	return rep


# --- kwestie wypowiadane ---

## Kwestia wodza przy spotkaniu na mapie. Zależy od pamięci, stosunku i cechy.
static func encounter_line(id: String, hostile: bool, rng: RandomNumberGenerator) -> String:
	if not defs().has(id):
		return ""
	var lines: Dictionary = _data().get("lines", {})
	var st := state(id)
	var traits: Array = defs()[id].get("traits", [])
	var t: String = String(traits[0]) if not traits.is_empty() else "default"
	var pool: Array = []
	var place := ""
	var mem: Array = st.memory
	for i in range(mem.size() - 1, -1, -1):
		if String(mem[i].get("place", "")) != "":
			place = place_phrase(String(mem[i].place))
			break
	if place == "":
		place = "w polu"
	if has_memory(id, ["spared", "released_you"]) and int(st.relation) > 0:
		pool = lines.get("grateful", [])
	elif has_memory(id, ["beaten", "handed", "escaped"]) and int(st.relation) < 0:
		if traits.has("honorowy"):
			pool = lines.get("grudge_honorowy", [])
		elif traits.has("ostrozny") or traits.has("wielkoduszny"):
			pool = lines.get("humiliated", [])
		else:
			pool = lines.get("grudge", [])
		if rng.randf() < 0.3:
			pool = lines.get("humiliated", pool)
	elif int(st.relation) >= int(cfg().get("friendly_relation", 25)):
		pool = lines.get("friendly", [])
	else:
		var group: Dictionary = lines.get("hostile" if hostile else "neutral", {})
		pool = group.get(t, group.get("default", []))
	if pool.is_empty():
		return ""
	return String(pool[rng.randi_range(0, pool.size() - 1)]).replace("{place}", place)


static func captive_line(id: String, rng: RandomNumberGenerator) -> String:
	var group: Dictionary = _data().get("lines", {}).get("captive", {})
	var traits: Array = defs().get(id, {}).get("traits", [])
	var pool: Array = group.get(String(traits[0]), group.get("default", [])) if not traits.is_empty() else group.get("default", [])
	return String(pool[rng.randi_range(0, pool.size() - 1)]) if not pool.is_empty() else ""


static func captor_line(id: String, rng: RandomNumberGenerator) -> String:
	var group: Dictionary = _data().get("lines", {}).get("captor", {})
	var traits: Array = defs().get(id, {}).get("traits", [])
	var pool: Array = group.get(String(traits[0]), group.get("default", [])) if not traits.is_empty() else group.get("default", [])
	return String(pool[rng.randi_range(0, pool.size() - 1)]) if not pool.is_empty() else ""


static func relation_text(rel: int) -> String:
	if rel <= -50:
		return "śmiertelny wróg"
	if rel <= -15:
		return "wrogi"
	if rel < 15:
		return "obojętny"
	if rel < 40:
		return "życzliwy"
	return "przyjaciel"


# --- walidacja danych ---

static func validate(data: Dictionary, factions: Dictionary, locations: Dictionary) -> Array:
	var errs := []
	var seen := {}
	var per := {}
	for d in data.get("lords", []):
		var id := String(d.get("id", ""))
		if id == "" or seen.has(id):
			errs.append("lords: brak albo powtórzone id: " + id)
		seen[id] = true
		if not factions.has(String(d.get("faction", ""))):
			errs.append("lords: %s ma nieznaną frakcję" % id)
		if not locations.has(String(d.get("home", ""))):
			errs.append("lords: %s ma nieznany dom" % id)
		for t in d.get("traits", []):
			if not data.get("traits", {}).has(t):
				errs.append("lords: %s ma nieznaną cechę %s" % [id, t])
		per[d.faction] = int(per.get(d.faction, 0)) + 1
	return errs

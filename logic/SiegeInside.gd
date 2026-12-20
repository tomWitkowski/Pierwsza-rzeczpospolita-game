class_name SiegeInside
extends RefCounted
## Oblężenie od środka: gracz siedzi w mieście oblężonym przez armię z mapy (WarSim).
## Trzy działania (data/sieges.json -> "inside"):
##   a) Nocny wypad: bitwa w obozie oblegających, cel: spalić machiny i wrócić do bramy;
##   b) Kontrmina: wróg kopie podkop, gracz przydziela ludzi do przeciwkopu; porażka = wyłom w murze na starcie bitwy;
##   c) List: bohater sam przekrada się przez linie, a po sukcesie nadciąga odsiecz.
## Stan zapisuje GameState.siege_inside: id miejsca -> słownik (patrz default_state()).
## Czysta logika (statyczna); sama bitwa wypadu jest w scenes/battle/SortieCamp.gd.


static func cfg(c := {}) -> Dictionary:
	var d: Dictionary = c if not c.is_empty() else DataDB.sieges
	return d.get("inside", {})


static func default_state() -> Dictionary:
	return { "mine": 0.0, "mine_on": false, "heard": false, "counter": 0.0, "men": 0, "breach": false,
		"sortie_day": -99, "letter_day": -99, "letter": "", "relief_day": -1, "foiled": 0 }


static func text(key: String, c := {}) -> String:
	return String(cfg(c).get("texts", {}).get(key, ""))


## Armia oblegająca to miejsce ({} gdy nikt go nie oblega).
static func besieger(gs, loc_id: String) -> Dictionary:
	return WarSim.besieger_of(gs.map_parties, loc_id)


## Stan oblężenia od środka dla miejsca; tworzy go przy pierwszym wywołaniu.
static func state(gs, loc_id: String) -> Dictionary:
	if not gs.siege_inside.has(loc_id):
		gs.siege_inside[loc_id] = default_state()
	var st: Dictionary = gs.siege_inside[loc_id]
	var d := default_state()
	for k in d:
		if not st.has(k):
			st[k] = d[k]
	return st


## Czy gracz może coś zrobić od środka: miejsce jest oblężone przez armię i ma ludzi.
static func available(gs, loc_id: String) -> bool:
	return not besieger(gs, loc_id).is_empty() and gs.party_size() > 0


## Ile godzin do pory, o której zaczyna się wypad albo wyprawa z listem (0..24).
static func hours_until(hour: float, target: float) -> float:
	var d := fposmod(target - hour, 24.0)
	return d


# --- a) nocny wypad ---

static func sortie_ready(gs, loc_id: String, c := {}) -> String:
	var ic := cfg(c)
	if besieger(gs, loc_id).is_empty():
		return "Nikt nie oblega tego miasta."
	if gs.party_size() < int(ic.get("min_men", 12)):
		return "Za mało ludzi na wypad (trzeba co najmniej %d)." % int(ic.get("min_men", 12))
	var st := state(gs, loc_id)
	if gs.day - int(st.sortie_day) < int(ic.get("sortie", {}).get("cooldown_days", 1)):
		return "Wróg jeszcze nie ochłonął po ostatnim wypadzie."
	return ""


## Ilu wrogów stoi w obozie: część armii (min. 1 sztuka z każdego rodzaju, który jest).
static func camp_units(army_units: Dictionary, share: float) -> Dictionary:
	var out := {}
	for uid in army_units:
		var n := int(army_units[uid])
		if n <= 0:
			continue
		out[uid] = clampi(int(round(n * share)), 1, n)
	return out


## Liczba machin w obozie (z zakresu w danych).
static func engine_count(rng: RandomNumberGenerator, sc: Dictionary) -> int:
	var r: Array = sc.get("engines", [3, 4])
	return rng.randi_range(int(r[0]), int(r[1]))


## Rozmieszczenie machin: n punktów na polu bitwy po stronie wroga (y < 0), rozsuniętych w poprzek.
static func engine_positions(n: int, half_w: float, half_d: float, sc: Dictionary, rng: RandomNumberGenerator) -> Array:
	var yr: Array = sc.get("engine_y", [0.5, 0.75])
	var out: Array = []
	for i in n:
		var fx := (float(i) + 0.5) / float(n)
		var x := lerpf(-half_w * 0.55, half_w * 0.55, fx) + rng.randf_range(-4.0, 4.0)
		var y := -half_d * rng.randf_range(float(yr[0]), float(yr[1]))
		out.append(Vector2(x, y))
	return out


## Kontekst bitwy wypadu (GameState.pending_battle). "" gdy brak armii; start nocą.
static func start_sortie(gs, loc_id: String, rng: RandomNumberGenerator, c := {}) -> bool:
	var ic := cfg(c)
	var sc: Dictionary = ic.get("sortie", {})
	var army := besieger(gs, loc_id)
	if army.is_empty():
		return false
	var st := state(gs, loc_id)
	st.sortie_day = gs.day
	var wait := hours_until(gs.hours, float(sc.get("start_hour", 23.0)))
	if wait > 0.01:
		gs.advance_time(wait)
	var camp := camp_units(army.get("units", {}), float(sc.get("camp_share", 0.45)))
	var n := engine_count(rng, sc)
	var target := mini(int(sc.get("burn_target", 3)), n)
	var nm: String = DataDB.get_location(loc_id).get("name", loc_id)
	gs.pending_battle = { "source": "map", "enemy_id": -1, "enemy_name": "Obóz oblegających pod %s" % nm,
		"enemy_faction": String(army.get("faction", "bandy")), "enemy_units": camp, "terrain": "steppe",
		"weather": { "kind": "clear", "time": "night" }, "surprise": String(sc.get("ctx_surprise", "enemy")),
		"sortie": { "loc_id": loc_id, "army_id": int(army.id), "engines": n, "target": target, "burned": 0, "retreated": false } }
	return true


## Skutki wypadu (woła GameState.finish_battle): opóźnienie oblężenia, straty obozu, sława.
static func after_sortie(gs, result: Dictionary, report: Dictionary, c := {}) -> void:
	var sc_ctx: Dictionary = gs.pending_battle.get("sortie", {})
	var loc_id := String(sc_ctx.get("loc_id", ""))
	var sc: Dictionary = cfg(c).get("sortie", {})
	var burned := int(sc_ctx.get("burned", 0))
	var army := WarSim.find_by_id(gs.map_parties, int(sc_ctx.get("army_id", -1)))
	var lines: Array = []
	if not army.is_empty():
		# straty obozu odejmujemy od armii
		var fallen: Dictionary = result.get("enemy_fallen", result.get("enemy_defeated", {}))
		var left: Dictionary = army.units
		for uid in fallen:
			left[uid] = int(left.get(uid, 0)) - int(round(float(fallen[uid]) * float(sc.get("kill_army_share", 1.0))))
			if int(left[uid]) <= 0:
				left.erase(uid)
		if left.is_empty():
			gs.map_parties.erase(army)
			gs.parties_dirty = true
			lines.append("Obóz rozbity do cna: oblężenie się załamało.")
		elif burned > 0:
			army.siege_left = float(army.get("siege_left", 0.0)) + burned * float(sc.get("delay_per_engine_h", 20))
			lines.append("Spalone machiny: %d. Oblężenie przeciągnie się o %d godz." % [burned, int(burned * float(sc.get("delay_per_engine_h", 20)))])
	if burned > 0:
		gs.fame += burned * int(sc.get("fame_per_engine", 4))
	if bool(result.get("won", false)) and burned >= int(sc_ctx.get("target", 1)):
		lines.append("Wypad się udał! Wasi wracają za mury przed świtem.")
	elif burned == 0:
		lines.append("Machiny ocalały. Wypad na nic.")
	report["siege_text"] = " ".join(lines)
	if burned > 0 and loc_id != "":
		Chronicle.add_log(gs, { "day": gs.day, "id": "sortie_%s_%d" % [loc_id, gs.day], "kind": "war",
			"title": "Nocny wypad z %s" % DataDB.get_location(loc_id).get("name", loc_id),
			"text": "Obrońcy wypadli nocą na obóz oblegających i spalili machiny (%d). Oblężenie opóźnione." % burned })


# --- b) kontrmina ---

## Ile ludzi można posłać do przeciwkopu.
static func max_men(gs, c := {}) -> int:
	return int(floor(gs.party_size() * float(cfg(c).get("mine", {}).get("max_men_share", 0.4))))


static func set_men(gs, loc_id: String, n: int, c := {}) -> int:
	var st := state(gs, loc_id)
	st.men = clampi(n, 0, max_men(gs, c))
	return int(st.men)


## Czy gracz widzi postęp podkopu (słychać go albo są słuchacze).
static func mine_visible(st: Dictionary, c := {}) -> bool:
	if not bool(st.get("mine_on", false)):
		return false
	return int(st.get("men", 0)) > 0 or float(st.get("mine", 0.0)) >= float(cfg(c).get("mine", {}).get("hear_at", 0.55))


## Jeden dzień kontrminy dla jednego miejsca. Zwraca zdarzenia: mine_started, mine_heard, mine_foiled, mine_breach.
static func mine_day(st: Dictionary, men: int, c: Dictionary, rng: RandomNumberGenerator) -> Array:
	var mc: Dictionary = c.get("mine", {})
	var ev: Array = []
	if not bool(st.mine_on):
		if not bool(st.breach) and rng.randf() < float(mc.get("start_chance_per_day", 0.35)):
			st.mine_on = true
			st.mine = 0.0
			st.counter = 0.0
			st.heard = false
			ev.append({ "type": "mine_started" })
		return ev
	var r: Array = mc.get("dig_per_day", [0.16, 0.26])
	st.mine = float(st.mine) + rng.randf_range(float(r[0]), float(r[1]))
	var listening := men > 0
	if listening:
		st.counter = float(st.counter) + men * float(mc.get("counter_per_man", 0.012))
	if not bool(st.heard) and (listening or float(st.mine) >= float(mc.get("hear_at", 0.55))):
		st.heard = true
		ev.append({ "type": "mine_heard" })
	if listening and float(st.counter) >= float(st.mine) and float(st.mine) > 0.15:
		st.mine_on = false
		st.mine = 0.0
		st.counter = 0.0
		st.foiled = int(st.foiled) + 1
		ev.append({ "type": "mine_foiled" })
	elif float(st.mine) >= 1.0:
		st.mine_on = false
		st.mine = 0.0
		st.counter = 0.0
		st.breach = true
		ev.append({ "type": "mine_breach" })
	return ev


## Wyłom z podkopu czeka na początek bitwy obronnej.
static func breach_pending(gs, loc_id: String) -> bool:
	return bool(gs.siege_inside.get(loc_id, {}).get("breach", false))


## Wyłom: która sekcja muru pęka (ta przy pierwszej drabinie; id odcinka), albo -1.
static func breach_wall_id(layout: Dictionary) -> int:
	var walls: Array = layout.get("walls", [])
	var gid := int(layout.get("gate_id", -1))
	for i in [1, 2, 3]:
		if i < walls.size() and int(walls[i].id) != gid and not bool(walls[i].get("gate", false)):
			return int(walls[i].id)
	return -1


## Dodaje do kontekstu bitwy obronnej wyłom (woła SiegeRules.defend).
static func decorate_defence(gs, loc_id: String, ctx: Dictionary) -> void:
	if breach_pending(gs, loc_id) and ctx.has("siege"):
		ctx.siege["breach"] = true


## Po bitwie obronnej stan oblężenia od środka wygasa (wyłom wykorzystany, miasto obronione albo padło).
static func on_defence_end(gs, loc_id: String) -> void:
	gs.siege_inside.erase(loc_id)


# --- c) list ---

## Wrogie oddziały (te same barwy co oblegający) w okolicy miasta: patrole utrudniające przemknięcie.
static func patrols_near(gs, loc_id: String, c := {}) -> int:
	var loc: Dictionary = DataDB.get_location(loc_id)
	var army := besieger(gs, loc_id)
	if loc.is_empty() or army.is_empty():
		return 0
	var radius := float(cfg(c).get("letter", {}).get("patrol_radius", 7.0))
	var center := Vector2(float(loc.x), float(loc.z))
	var n := 0
	for p in gs.map_parties:
		if int(p.get("id", -1)) == int(army.id):
			continue
		if String(p.get("faction", "")) != String(army.get("faction", "")):
			continue
		if Vector2(float(p.x), float(p.z)).distance_to(center) <= radius:
			n += 1
	return n


## Szansa przemknięcia (0..1) wybraną trasą.
static func letter_chance(route_id: String, patrols: int, scout: float, c := {}) -> float:
	var lc: Dictionary = cfg(c).get("letter", {})
	var route: Dictionary = lc.get("routes", {}).get(route_id, {})
	if route.is_empty():
		return 0.0
	var ch := float(route.get("base", 0.3)) + scout * float(lc.get("scout_mult", 1.5)) - patrols * float(lc.get("patrol_penalty", 0.08))
	return clampf(ch, float(lc.get("min_chance", 0.1)), float(lc.get("max_chance", 0.9)))


static func letter_ready(gs, loc_id: String, c := {}) -> String:
	if besieger(gs, loc_id).is_empty():
		return "Nikt nie oblega tego miasta."
	var st := state(gs, loc_id)
	if String(st.letter) == "sent":
		return "List już wysłany. Czekaj na odsiecz."
	if gs.day - int(st.letter_day) < int(cfg(c).get("letter", {}).get("cooldown_days", 3)):
		return "Straże wroga czuwają po twojej ostatniej próbie."
	return ""


## Bohater wymyka się z listem. Zwraca { ok: bool, text: String, chance: float }.
static func send_letter(gs, loc_id: String, route_id: String, rng: RandomNumberGenerator, c := {}) -> Dictionary:
	var lc: Dictionary = cfg(c).get("letter", {})
	var route: Dictionary = lc.get("routes", {}).get(route_id, {})
	var err := letter_ready(gs, loc_id, c)
	if err != "" or route.is_empty():
		return { "ok": false, "text": err, "chance": 0.0, "blocked": true }
	var st := state(gs, loc_id)
	st.letter_day = gs.day
	var ch := letter_chance(route_id, patrols_near(gs, loc_id, c), gs.perk("scout"), c)
	var wait := hours_until(gs.hours, float(lc.get("depart_hour", 23.0)))
	gs.advance_time(wait + float(route.get("hours", 6)))
	var ok := rng.randf() < ch
	var nm: String = DataDB.get_location(loc_id).get("name", loc_id)
	if ok:
		var eta: Array = lc.get("eta_days", [3, 5])
		st.letter = "sent"
		st.relief_day = gs.day + rng.randi_range(int(eta[0]), int(eta[1]))
		gs.fame += int(lc.get("success_fame", 10))
		Chronicle.add_log(gs, { "day": gs.day, "id": "letter_%s_%d" % [loc_id, gs.day], "kind": "war",
			"title": "List z oblężonego %s" % nm,
			"text": "Śmiałek przemknął nocą przez obóz wroga z listem o pomoc. Odsiecz już w drodze." })
		return { "ok": true, "text": text("letter_ok", c), "chance": ch }
	gs.morale = clampi(gs.morale + int(lc.get("fail_morale", -6)), 0, 100)
	gs.fame = maxi(0, gs.fame + int(lc.get("fail_fame", -8)))
	gs.gold = maxi(0, gs.gold - int(lc.get("fail_gold", 60)))
	return { "ok": false, "text": text("letter_fail", c), "chance": ch }


## Armia odsieczy: w pobliżu najbliższego miejsca właściciela, goni oblegających.
static func spawn_relief(gs, loc_id: String, rng: RandomNumberGenerator, c := {}) -> Dictionary:
	var army := besieger(gs, loc_id)
	if army.is_empty():
		return {}
	var lc: Dictionary = cfg(c).get("letter", {})
	var owner: String = gs.location_faction(loc_id)
	var tids: Dictionary = lc.get("relief_templates", {})
	var tid := String(tids.get(owner, tids.get("default", "siege_odsiecz")))
	var t: Dictionary = WarSim.cfg().get("templates", {}).get(tid, DataDB.sieges.get("relief_templates", {}).get(tid, {})).duplicate(true)
	if t.is_empty():
		return {}
	if String(t.get("faction", "")) == "":
		t["faction"] = owner
	var tl: Dictionary = DataDB.get_location(loc_id)
	var origin := WarSim.pick_origin(owner, Vector2(float(tl.x), float(tl.z)), { "locations": DataDB.locations, "owners": gs.location_owner }, loc_id)
	var pos := Vector2(float(tl.x), float(tl.z)) + Vector2(5.0, 3.0)
	if origin != "":
		var ol: Dictionary = DataDB.get_location(origin)
		pos = Vector2(float(ol.x), float(ol.z))
	var a := MapAI.make_party(t, gs.next_party_id, pos, rng)
	gs.next_party_id += 1
	var mult := float(lc.get("relief_mult", 1.0))
	if mult != 1.0:
		for uid in a.units:
			a.units[uid] = maxi(1, int(round(float(a.units[uid]) * mult)))
	a["army"] = true
	a["state"] = "relief"
	a["goal"] = ""
	a["target_army"] = int(army.id)
	a["siege_left"] = 0.0
	a["hold_left"] = float(WarSim.cfg().get("relief_hold_days", 8)) * 24.0
	gs.map_parties.append(a)
	gs.parties_dirty = true
	return a


# --- upływ dni ---

## Dzienna obsługa wszystkich miejsc z oblężeniem od środka (woła GameState._new_day).
## Zwraca teksty dla gracza: [{ text, kind }].
static func on_day(gs, rng: RandomNumberGenerator, c := {}) -> Array:
	var msgs: Array = []
	var ic := cfg(c)
	if ic.is_empty():
		return msgs
	for loc_id in gs.siege_inside.keys():
		var army := besieger(gs, String(loc_id))
		if army.is_empty():
			gs.siege_inside.erase(loc_id)      # oblężenie się skończyło
			continue
		var st := state(gs, String(loc_id))
		var nm: String = DataDB.get_location(String(loc_id)).get("name", String(loc_id))
		# odsiecz po liście
		if String(st.letter) == "sent" and int(st.relief_day) > 0 and gs.day >= int(st.relief_day):
			st.letter = "arrived"
			var rel := spawn_relief(gs, String(loc_id), rng, c)
			if not rel.is_empty():
				msgs.append({ "text": "Odsiecz nadciąga pod %s: %s!" % [nm, String(rel.get("name", "wojsko"))], "kind": "good" })
		var men := mini(int(st.men), max_men(gs, c))
		for e in mine_day(st, men, ic, rng):
			match String(e.type):
				"mine_heard":
					msgs.append({ "text": text("mine_heard", c), "kind": "warn" })
				"mine_foiled":
					var mc: Dictionary = ic.get("mine", {})
					army.siege_left = float(army.get("siege_left", 0.0)) + float(mc.get("foil_delay_h", 30))
					gs.fame += int(mc.get("foil_fame", 12))
					var left: Dictionary = army.units
					for uid in left.keys():
						left[uid] = int(floor(int(left[uid]) * (1.0 - float(mc.get("foil_kills", 0.2)))))
						if int(left[uid]) <= 0:
							left.erase(uid)
					msgs.append({ "text": text("mine_foiled", c), "kind": "good" })
				"mine_breach":
					gs.morale = clampi(gs.morale + int(ic.get("mine", {}).get("breach_morale", -6)), 0, 100)
					msgs.append({ "text": text("mine_breach", c), "kind": "bad" })
					Chronicle.add_log(gs, { "day": gs.day, "id": "mine_%s_%d" % [loc_id, gs.day], "kind": "war",
						"title": "Podkop pod %s" % nm, "text": "Wróg wysadził mur w podkopie. Obrońcy czekają na szturm przez wyłom." })
		if men > 0 and rng.randf() < float(ic.get("mine", {}).get("casualty_chance_per_day", 0.05)):
			var lost := _lose_one(gs)
			if lost != "":
				msgs.append({ "text": "W chodniku przeciwkopu zginął żołnierz.", "kind": "warn" })
	return msgs


static func _lose_one(gs) -> String:
	for uid in gs.party.keys():
		if int(gs.party[uid]) > 0:
			gs.party[uid] = int(gs.party[uid]) - 1
			if int(gs.party[uid]) <= 0:
				gs.party.erase(uid)
			return String(uid)
	return ""

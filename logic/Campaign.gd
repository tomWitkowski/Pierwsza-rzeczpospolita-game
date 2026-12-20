class_name Campaign
extends RefCounted
## Kampania 1648-1651: rozdziały, historyczne bitwy do dołączenia (Żółte Wody, Korsuń, Piławce, Zbaraż,
## Zborów, Beresteczko), łańcuchy zadań od wodzów, wybór strony, zakończenia i finał z Pomiotem.
## Czysta logika na stanie `gs` (GameState albo atrapa) z polami: campaign, day, gold, fame, morale,
## faction_relations, map_parties, next_party_id, parties_dirty, current_location, rng, chronicle_flags,
## chronicle_log, location_owner, infection, nest_down_until. Liczby i teksty w data/campaign.json.
##
## gs.campaign = { side, started, chapters[], flags{}, sites{ id: { winner, day, player, side, won } },
##   chains{ id: { state, step, deadline, party } }, timeline[], rumor_day, rumor_i, finale (dzień startu),
##   ending, pending[] (karty do pokazania) }.
## Karty (pending): { id, kind: chapter|offer|result|ending, kicker, title, text, goal?, choices[] }.


static func cfg() -> Dictionary:
	return _db().campaign


static func c() -> Dictionary:
	return cfg().get("config", {})


static func default_state() -> Dictionary:
	return { "side": "", "started": false, "chapters": [], "flags": {}, "sites": {}, "chains": {},
		"timeline": [], "rumor_day": 0, "rumor_i": 0, "finale": 0, "ending": "", "ending_seen": false, "pending": [] }


## Uzupełnia brakujące klucze (stary zapis, atrapa w teście).
static func ensure(gs) -> Dictionary:
	var st: Dictionary = gs.campaign
	var d := default_state()
	for k in d:
		if not st.has(k):
			st[k] = d[k]
	return st


# ---------------------------------------------------------------- karty

static func _show(gs, card: Dictionary) -> void:
	ensure(gs).pending.append(card)
	var bus = _bus()
	if bus:
		bus.chapter_card_queued.emit()


static func _notify(text: String, kind := "info") -> void:
	var bus = _bus()
	if bus:
		bus.notify.emit(text, kind)


static func _log(gs, id: String, title: String, text: String, kind := "event") -> Dictionary:
	var entry := { "day": int(gs.day), "id": id, "kind": kind, "kicker": "Wieści z kraju", "title": title, "text": text }
	Chronicle.add_log(gs, entry)
	return entry


## Pierwsza karta rozdziału w dniu 1 (woła mapa przy starcie i krok dnia).
static func start(gs) -> void:
	var st := ensure(gs)
	if st.started:
		return
	st.started = true
	var ch: Dictionary = _chapter("ch1")
	if ch.is_empty():
		return
	st.chapters.append("ch1")
	_show(gs, _chapter_card(ch))


static func _chapter(id: String) -> Dictionary:
	for ch in cfg().get("chapters", []):
		if ch.id == id:
			return ch
	return {}


static func _chapter_card(ch: Dictionary) -> Dictionary:
	return { "id": "chapter:" + String(ch.id), "kind": "chapter", "kicker": String(ch.get("kicker", "Rozdział")),
		"title": String(ch.title), "text": String(ch.text), "goal": String(ch.get("goal", "")), "choices": ch.get("choices", []).duplicate(true) }


## Obsługa wyboru gracza na karcie (albo zamknięcia karty bez wyboru: choice_id == "").
static func on_choice(gs, card_id: String, choice_id: String) -> void:
	var st := ensure(gs)
	if card_id == "chapter:ch1" and st.side == "":
		choose_side(gs, choice_id if choice_id != "" else "wlasna")
	elif card_id.begins_with("offer:") and choice_id == "accept":
		accept(gs, card_id.substr(6))
	elif card_id.begins_with("ending:"):
		st.ending_seen = true


static func choose_side(gs, side: String) -> void:
	var st := ensure(gs)
	var def: Dictionary = cfg().get("sides", {}).get(side, {})
	if def.is_empty():
		return
	st.side = side
	var rels: Dictionary = def.get("relations", {})
	for f in rels:
		gs.faction_relations[f] = clampi(int(gs.faction_relations.get(f, 0)) + int(rels[f]), -100, 100)
	_log(gs, "side_" + side, "Przysięga: %s" % def.name, String(def.desc))


## Nazwa strony do tekstów ("korona" -> "Korona", "draw" -> "remis").
static func side_name(side: String) -> String:
	if side == "draw":
		return "remis"
	return String(cfg().get("sides", {}).get(side, {}).get("name", side))


static func side_of(gs) -> String:
	return String(ensure(gs).side)


# ---------------------------------------------------------------- krok dnia

static func on_new_day(gs) -> void:
	if cfg().is_empty():
		return
	var st := ensure(gs)
	start(gs)
	var day := int(gs.day)
	_chapters_step(gs, st, day)
	_timeline_step(gs, st, day)
	_sites_step(gs, st, day)
	_finale_step(gs, st, day)
	_chains_step(gs, st, day)
	_rumor_step(gs, st, day)
	check_ending(gs)


static func _chapters_step(gs, st: Dictionary, day: int) -> void:
	var latest: Dictionary = {}
	for ch in cfg().get("chapters", []):
		if int(ch.day) <= day and not st.chapters.has(ch.id):
			st.chapters.append(ch.id)
			latest = ch
	if not latest.is_empty():
		_show(gs, _chapter_card(latest))
		_log(gs, "chapter_" + String(latest.id), "%s: %s" % [latest.kicker, latest.title], String(latest.goal), "event")


static func current_chapter(gs) -> Dictionary:
	var st := ensure(gs)
	var cur: Dictionary = {}
	for ch in cfg().get("chapters", []):
		if st.chapters.has(ch.id):
			cur = ch
	if int(st.finale) > 0:
		var f: Dictionary = cfg().get("finale", {})
		return { "id": "finale", "kicker": f.get("kicker", ""), "title": f.get("title", ""), "text": f.get("text", ""), "goal": f.get("goal", "") }
	return cur


static func _timeline_step(gs, st: Dictionary, day: int) -> void:
	var stale := int(_chron_cfg().get("stale_days", 30))
	for ev in cfg().get("timeline", []):
		if int(ev.day) > day or st.timeline.has(ev.id):
			continue
		st.timeline.append(ev.id)
		var title := String(ev.title)
		var text := String(ev.text)
		var fx: Dictionary = ev.get("effects", {})
		if ev.has("branch_flag"):
			var v := String(st.flags.get(ev.branch_flag, _default_winner(String(ev.branch_flag))))
			var variants: Dictionary = ev.get("variants", {})
			if variants.has(v):
				title = String(variants[v].get("title", title))
				text = String(variants[v].get("text", text))
				fx = variants[v].get("effects", fx)
		var entry := { "day": int(ev.day), "id": String(ev.id), "kicker": String(ev.get("kicker", "Wieści z kraju")), "title": title, "text": text, "kind": "event" }
		Chronicle.add_log(gs, entry)
		if day - int(ev.day) <= stale:
			if not fx.is_empty():
				Chronicle.apply_effects(gs, { "effects": fx })
			var bus = _bus()
			if bus:
				bus.chronicle_event.emit(entry)


static func _default_winner(site_id: String) -> String:
	return String(cfg().get("battles", {}).get(site_id, {}).get("default_winner", "korona"))


static func _rumor_step(gs, st: Dictionary, day: int) -> void:
	var cf := c()
	var rumors: Array = cfg().get("rumors", [])
	if rumors.is_empty() or day < int(cf.get("rumor_min_day", 60)):
		return
	if day - int(st.rumor_day) < int(cf.get("rumor_every_days", 10)):
		return
	st.rumor_day = day
	var r: Dictionary = rumors[int(st.rumor_i) % rumors.size()]
	st.rumor_i = int(st.rumor_i) + 1
	_log(gs, "rumor_%d" % day, String(r.title), String(r.text))
	_notify("%s: %s" % [r.title, r.text], "info")


# ---------------------------------------------------------------- bitwy historyczne

static func site_def(id: String) -> Dictionary:
	return cfg().get("battles", {}).get(id, {})


static func site_ids() -> Array:
	var ids: Array = cfg().get("battles", {}).keys()
	ids.sort_custom(func(a, b): return int(site_def(a).open_day) < int(site_def(b).open_day))
	return ids


## Pozycja na mapie (jednostki mapy): z miejsca `loc` albo z pól x, z.
static func site_pos(id: String) -> Vector2:
	var d := site_def(id)
	if d.has("loc"):
		var l: Dictionary = _db().get_location(String(d.loc))
		if not l.is_empty():
			return Vector2(float(l.x), float(l.z))
	return Vector2(float(d.get("x", 0.0)), float(d.get("z", 0.0)))


## "future" | "open" | "done" (rozstrzygnięta) | "missed".
static func site_state(gs, id: String) -> String:
	var st := ensure(gs)
	var d := site_def(id)
	if d.is_empty():
		return "future"
	if st.sites.has(id):
		return "done"
	var day := int(gs.day)
	if day < int(d.open_day):
		return "future"
	return "open" if day < int(d.close_day) else "missed"


static func open_sites(gs) -> Array:
	return site_ids().filter(func(id): return site_state(gs, id) == "open")


## Otwarta bitwa w zasięgu pozycji `pos` (jednostki mapy) albo "".
static func site_near(gs, pos: Vector2) -> String:
	var r := float(c().get("site_radius", 1.6))
	for id in open_sites(gs):
		if site_pos(id).distance_to(pos) <= r:
			return id
	return ""


static func _scaled(units: Dictionary, share: float) -> Dictionary:
	var out := {}
	for uid in units:
		out[uid] = maxi(1, int(round(float(units[uid]) * share)))
	return out


static func other_side(side: String) -> String:
	return "kozacy" if side == "korona" else "korona"


## Kontekst bitwy (GameState.pending_battle) po dołączeniu do strony `side`.
static func battle_ctx(gs, id: String, side: String) -> Dictionary:
	var d := site_def(id)
	var cf := c()
	var mine: Dictionary = d.sides[side]
	var theirs: Dictionary = d.sides[other_side(side)]
	var ctx := { "source": "map", "enemy_id": -1, "enemy_name": "%s: %s" % [d.name, theirs.name],
		"enemy_faction": String(theirs.faction), "enemy_units": _scaled(theirs.units, float(cf.get("enemy_share", 0.8))),
		"ally_units": _scaled(mine.units, float(cf.get("ally_share", 0.55))), "terrain": String(d.get("terrain", "steppe")),
		"historical": id, "hist_side": side }
	for lid in theirs.get("lords", []):
		var ld: Dictionary = lord_def(String(lid))
		if not ld.is_empty():
			ctx["enemy_lord"] = ld
			break
	return ctx


## Gracz dołącza do bitwy: stan po stronie `side`; zwraca ctx do ustawienia w GameState.pending_battle.
static func join(gs, id: String, side: String) -> Dictionary:
	var st := ensure(gs)
	var cf := c()
	var fac := String(site_def(id).sides[side].faction)
	gs.fame = int(gs.fame) + int(cf.get("join_fame", 25))
	gs.faction_relations[fac] = clampi(int(gs.faction_relations.get(fac, 0)) + int(cf.get("join_relation", 6)), -100, 100)
	return battle_ctx(gs, id, side)


## Po bitwie (GameState.finish_battle): jeśli to bitwa historyczna, rozstrzyga ją i rozgałęzia kronikę.
static func on_battle_end(gs, pb: Dictionary, won: bool) -> void:
	var id := String(pb.get("historical", ""))
	if id == "":
		return
	var side := String(pb.get("hist_side", "korona"))
	var winner := side if won else other_side(side)
	var cf := c()
	_merit(gs, int(cf.get("win_merit", 15)) if won else int(cf.get("loss_merit", 4)), "bitwa: " + String(site_def(id).name))
	resolve_site(gs, id, winner, true, side, won)


static func resolve_site(gs, id: String, winner: String, by_player: bool, side := "", won := false) -> void:
	var st := ensure(gs)
	if st.sites.has(id):
		return
	var d := site_def(id)
	if d.is_empty():
		return
	st.sites[id] = { "winner": winner, "day": int(gs.day), "player": by_player, "side": side, "won": won }
	var out: Dictionary = d.get("outcomes", {}).get(winner, {})
	if out.is_empty():
		return
	Chronicle.apply_effects(gs, { "effects": out.get("effects", {}) })
	var flags: Dictionary = out.get("flags", {})
	for f in flags:
		st.flags[f] = flags[f]
	var title := String(out.title)
	var text := String(out.text)
	var entry := _log(gs, "battle_" + id, title, text, "war")
	if by_player:
		_show(gs, { "id": "result:" + id, "kind": "result", "kicker": "Bitwa: " + String(d.name), "title": title, "text": text, "choices": [] })
	else:
		_notify("%s: %s" % [d.name, title], "warn")
	var bus = _bus()
	if bus and not by_player:
		bus.chronicle_event.emit(entry)
	_check_battle_steps(gs, id, by_player, won)


static func _sites_step(gs, st: Dictionary, day: int) -> void:
	for id in site_ids():
		var d := site_def(id)
		if st.sites.has(id):
			continue
		if day >= int(d.close_day):
			resolve_site(gs, id, String(d.get("default_winner", "korona")), false)
		elif day == int(d.open_day):
			_log(gs, "open_" + id, "Zbiera się wojsko: %s" % d.name, String(d.intro), "war")
			_notify("Pod miejscem „%s” zbierają się wojska. Możesz dołączyć do bitwy." % d.name, "warn")
			_show(gs, { "id": "site:" + id, "kind": "result", "kicker": "Wielka bitwa", "title": String(d.name), "text": String(d.intro) + "\n\nNa mapie pojawił się znacznik bitwy. Dojedź tam i wybierz stronę.", "choices": [] })


## Znaczniki do narysowania na mapie: bitwy i cele aktywnych zadań.
static func marks(gs) -> Array:
	var out: Array = []
	for id in open_sites(gs):
		out.append({ "kind": "battle", "id": id, "pos": site_pos(id), "label": "⚔ " + String(site_def(id).name) })
	var st := ensure(gs)
	for cid in st.chains:
		var cs: Dictionary = st.chains[cid]
		if cs.state != "active":
			continue
		var step := current_step(gs, cid)
		var loc := ""
		if step.get("type", "") == "visit" or step.get("type", "") == "fight":
			loc = String(step.get("loc", step.get("near", "")))
		elif step.get("type", "") == "battle":
			loc = ""
		if loc != "":
			var l: Dictionary = _db().get_location(loc)
			if not l.is_empty():
				out.append({ "kind": "quest", "id": cid, "pos": Vector2(float(l.x), float(l.z)), "label": "! " + String(cfg().chains[cid].name) })
	return out


# ---------------------------------------------------------------- łańcuchy zadań

static func chain_def(id: String) -> Dictionary:
	return cfg().get("chains", {}).get(id, {})


static func chain_state(gs, id: String) -> Dictionary:
	return ensure(gs).chains.get(id, {})


static func current_step(gs, id: String) -> Dictionary:
	var cs := chain_state(gs, id)
	var steps: Array = chain_def(id).get("steps", [])
	if cs.is_empty() or cs.state != "active" or int(cs.step) >= steps.size():
		return {}
	return steps[int(cs.step)]


static func _flags_ok(st: Dictionary, req: Dictionary) -> bool:
	for f in req:
		var want := String(req[f])
		if want == "any":
			if not st.sites.has(f):
				return false
		elif String(st.flags.get(f, "")) != want:
			return false
	return true


static func chain_available(gs, id: String) -> bool:
	var st := ensure(gs)
	var def := chain_def(id)
	if def.is_empty() or def.get("finale", false):
		return false
	var cs: Dictionary = st.chains.get(id, {})
	if not cs.is_empty() and cs.state != "offered":
		return false
	var day := int(gs.day)
	if day < int(def.start_day) or (int(def.until_day) > 0 and day > int(def.until_day)):
		return false
	if st.side == "" or not def.sides.has(st.side):
		return false
	return _flags_ok(st, def.get("requires", {}))


static func _offer_card(id: String) -> Dictionary:
	var def := chain_def(id)
	var who := lord_name(String(def.giver), String(def.get("giver_name", "")))
	return { "id": "offer:" + id, "kind": "offer", "kicker": "List od: %s" % who, "title": String(def.name), "text": String(def.intro),
		"choices": [ { "id": "accept", "text": "Przyjmuję", "sub": "%d kroków" % def.steps.size() }, { "id": "decline", "text": "Nie teraz", "sub": "oferta zostaje w dziejach" } ] }


static func _chains_step(gs, st: Dictionary, day: int) -> void:
	for id in cfg().get("chains", {}):
		var def := chain_def(id)
		var cs: Dictionary = st.chains.get(id, {})
		if cs.is_empty() and chain_available(gs, id):
			st.chains[id] = { "state": "offered", "step": 0, "deadline": 0, "party": -1 }
			_show(gs, _offer_card(id))
			_notify("Nowe zlecenie od: %s." % lord_name(String(def.giver), String(def.get("giver_name", ""))), "good")
		elif not cs.is_empty() and cs.state == "offered" and int(def.until_day) > 0 and day > int(def.until_day):
			cs.state = "expired"
		elif not cs.is_empty() and cs.state == "active":
			_step_tick(gs, id, cs, day)


static func accept(gs, id: String) -> bool:
	var st := ensure(gs)
	var cs: Dictionary = st.chains.get(id, {})
	if chain_def(id).is_empty():
		return false
	if cs.is_empty():
		cs = { "state": "offered", "step": 0, "deadline": 0, "party": -1 }
		st.chains[id] = cs
	if cs.state != "offered":
		return false
	cs.state = "active"
	cs.step = 0
	_begin_step(gs, id)
	_log(gs, "chain_start_" + id, String(chain_def(id).name), "Przyjąłeś zlecenie od: %s." % lord_name(String(chain_def(id).giver), String(chain_def(id).get("giver_name", ""))), "event")
	return true


static func _begin_step(gs, id: String) -> void:
	var cs := chain_state(gs, id)
	var step := current_step(gs, id)
	if step.is_empty():
		return
	cs.deadline = int(gs.day) + int(step.get("days", c().get("chain_step_days", 40)))
	cs.party = -1
	if step.type == "fight":
		_spawn_step_party(gs, id, cs, step)
	_notify("%s: %s" % [chain_def(id).name, step.text], "info")
	if step.type == "visit" and String(gs.current_location) == String(step.loc):
		complete_step(gs, id)
	elif step.type == "nest" and Infection.nest_down(gs):
		complete_step(gs, id)


static func _spawn_step_party(gs, id: String, cs: Dictionary, step: Dictionary) -> void:
	var t: Dictionary = cfg().get("parties", {}).get(String(step.template), {})
	var l: Dictionary = _db().get_location(String(step.near))
	if t.is_empty() or l.is_empty():
		return
	var ang: float = gs.rng.randf() * TAU
	var pos := Vector2(float(l.x), float(l.z)) + Vector2.from_angle(ang) * 2.2
	var d := MapAI.make_party(t, int(gs.next_party_id), pos, gs.rng)
	d["camp_chain"] = id
	gs.next_party_id += 1
	gs.map_parties.append(d)
	gs.parties_dirty = true
	cs.party = int(d.id)


static func _party_alive(gs, pid: int) -> bool:
	for p in gs.map_parties:
		if int(p.get("id", -1)) == pid:
			return true
	return false


static func _step_tick(gs, id: String, cs: Dictionary, day: int) -> void:
	var step := current_step(gs, id)
	if step.is_empty():
		return
	match String(step.type):
		"wait":
			if day >= int(cs.deadline):
				complete_step(gs, id)
				return
		"fight":
			if int(cs.party) < 0 or not _party_alive(gs, int(cs.party)):
				_spawn_step_party(gs, id, cs, step)
		"nest":
			if Infection.nest_down(gs):
				complete_step(gs, id)
				return
		"visit":
			if String(gs.current_location) == String(step.loc):
				complete_step(gs, id)
				return
	if String(step.type) != "wait" and day > int(cs.deadline):
		fail_chain(gs, id)


static func complete_step(gs, id: String) -> void:
	var cs := chain_state(gs, id)
	if cs.is_empty() or cs.state != "active":
		return
	var step := current_step(gs, id)
	apply_reward(gs, step.get("reward", {}))
	cs.step = int(cs.step) + 1
	if int(cs.step) >= chain_def(id).steps.size():
		finish_chain(gs, id)
	else:
		_begin_step(gs, id)


static func finish_chain(gs, id: String) -> void:
	var cs := chain_state(gs, id)
	var def := chain_def(id)
	cs.state = "done"
	var done: Dictionary = def.get("done", {})
	apply_reward(gs, done.get("reward", {}))
	_log(gs, "chain_done_" + id, String(done.get("title", def.name)), String(done.get("text", "")), "event")
	_show(gs, { "id": "result:" + id, "kind": "result", "kicker": String(def.name), "title": String(done.get("title", "Zadanie wykonane")), "text": String(done.get("text", "")), "choices": [] })
	lord_remember(String(def.giver), "chain_done:" + id, int(gs.day))
	if def.get("finale", false):
		_career_call("promote", [], gs)
	check_ending(gs)


static func fail_chain(gs, id: String) -> void:
	var cs := chain_state(gs, id)
	if cs.is_empty() or cs.state != "active":
		return
	cs.state = "failed"
	var def := chain_def(id)
	var giver_faction := _lord_faction(String(def.giver))
	if giver_faction == "":
		giver_faction = "kozacy" if def.sides[0] == "kozacy" else "rp"
	if giver_faction != "":
		gs.faction_relations[giver_faction] = clampi(int(gs.faction_relations.get(giver_faction, 0)) + int(c().get("fail_relation", -2)), -100, 100)
	for p in gs.map_parties.duplicate():
		if int(p.get("id", -1)) == int(cs.party):
			gs.map_parties.erase(p)
			gs.parties_dirty = true
	_log(gs, "chain_fail_" + id, "Zadanie nie powiodło się: %s" % def.name, String(def.get("fail_text", "Zabrakło czasu i zlecenie przepadło.")), "event")
	_notify("Zlecenie przepadło: %s." % def.name, "bad")


static func apply_reward(gs, r: Dictionary) -> void:
	if r.is_empty():
		return
	gs.gold = int(gs.gold) + int(r.get("gold", 0))
	gs.fame = maxi(0, int(gs.fame) + int(r.get("fame", 0)))
	var rels: Dictionary = r.get("relations", {})
	for f in rels:
		gs.faction_relations[f] = clampi(int(gs.faction_relations.get(f, 0)) + int(rels[f]), -100, 100)
	for f in r.get("flags", {}):
		ensure(gs).flags[f] = r.flags[f]
	if int(r.get("merit", 0)) != 0:
		_merit(gs, int(r.merit), "kampania")


## Gracz wszedł do miejsca.
static func on_location(gs, loc_id: String) -> void:
	var st := ensure(gs)
	for id in st.chains.keys():
		var cs: Dictionary = st.chains[id]
		if cs.state != "active":
			continue
		var step := current_step(gs, id)
		if step.get("type", "") == "visit" and String(step.loc) == loc_id:
			complete_step(gs, id)


## Gracz rozbił oddział z mapy.
static func on_party_beaten(gs, p: Dictionary) -> void:
	var cid := String(p.get("camp_chain", ""))
	if cid == "":
		return
	var cs := chain_state(gs, cid)
	if cs.is_empty() or cs.state != "active":
		return
	var step := current_step(gs, cid)
	if step.get("type", "") == "fight" and int(cs.party) == int(p.get("id", -2)):
		complete_step(gs, cid)


static func on_nest_defeated(gs) -> void:
	var st := ensure(gs)
	for id in st.chains.keys():
		var cs: Dictionary = st.chains[id]
		if cs.state == "active" and current_step(gs, id).get("type", "") == "nest":
			complete_step(gs, id)


static func _check_battle_steps(gs, site_id: String, by_player: bool, won: bool) -> void:
	var st := ensure(gs)
	for id in st.chains.keys():
		var cs: Dictionary = st.chains[id]
		if cs.state != "active":
			continue
		var step := current_step(gs, id)
		if step.get("type", "") != "battle" or String(step.site) != site_id:
			continue
		if by_player and (won or not step.get("need_win", false)):
			complete_step(gs, id)
		else:
			fail_chain(gs, id)


# ---------------------------------------------------------------- finał i zakończenia

static func score(gs) -> Dictionary:
	var out := { "korona": 0, "kozacy": 0 }
	for id in ensure(gs).sites:
		var w := String(gs.campaign.sites[id].winner)
		if out.has(w):
			out[w] += 1
	return out


static func pomiot_places(gs) -> int:
	return Infection.pomiot_places(gs).size()


static func finale_due(gs) -> bool:
	var st := ensure(gs)
	var cf := c()
	if int(st.finale) > 0 or st.ending != "":
		return false
	var day := int(gs.day)
	if day >= int(cf.get("finale_day", 850)):
		return true
	return day >= int(cf.get("finale_min_day", 600)) and pomiot_places(gs) >= int(cf.get("finale_pomiot_places", 6))


static func _finale_step(gs, st: Dictionary, day: int) -> void:
	if finale_due(gs):
		start_finale(gs)
	elif int(st.finale) > 0 and st.ending == "":
		surge_step(gs)


static func start_finale(gs) -> void:
	var st := ensure(gs)
	if int(st.finale) > 0:
		return
	st.finale = int(gs.day)
	var f: Dictionary = cfg().get("finale", {})
	var sg: Dictionary = f.get("surge", {})
	gs.nest_down_until = 0
	for fac in sg.get("relations_boost", {}):
		gs.faction_relations[fac] = clampi(int(gs.faction_relations.get(fac, 0)) + int(sg.relations_boost[fac]), -100, 100)
	for fl in sg.get("flags", {}):
		gs.chronicle_flags[fl] = int(gs.day) + int(sg.flags[fl].get("days", 30))
	_show(gs, { "id": "chapter:finale", "kind": "chapter", "kicker": String(f.get("kicker", "")), "title": String(f.get("title", "")),
		"text": String(f.get("text", "")), "goal": String(f.get("goal", "")), "choices": [] })
	_log(gs, "finale", String(f.get("title", "")), String(f.get("text", "")), "war")
	for i in int(sg.get("initial_armies", 2)):
		_spawn_surge_army(gs, sg)
	# konfederacja: oferta od razu
	var cid := "konfederacja"
	if not chain_def(cid).is_empty() and not st.chains.has(cid):
		st.chains[cid] = { "state": "offered", "step": 0, "deadline": 0, "party": -1 }
		_show(gs, _offer_card(cid))


static func surge_step(gs) -> void:
	var st := ensure(gs)
	var f: Dictionary = cfg().get("finale", {})
	var sg: Dictionary = f.get("surge", {})
	var day := int(gs.day)
	if day > int(st.finale) + int(sg.get("days", 150)):
		return
	var boost := float(sg.get("infection_boost", 0.05))
	for id in Infection.region(gs):
		var lv := float(gs.infection.get(id, 0.0))
		if lv > 0.15 and lv < 1.0:
			gs.infection[id] = minf(1.0, lv + boost)
	if gs.rng.randf() < float(sg.get("daily_chance", 0.2)):
		_spawn_surge_army(gs, sg)


static func _spawn_surge_army(gs, sg: Dictionary) -> bool:
	var armies := 0
	for p in gs.map_parties:
		if WarSim.is_army(p) and p.get("faction", "") == "pomiot":
			armies += 1
	if armies >= int(sg.get("max_armies", 5)):
		return false
	var targets: Array = []
	for t in sg.get("targets", []):
		if not _db().get_location(String(t)).is_empty() and not Infection.is_pomiot_held(gs, String(t)):
			targets.append(String(t))
	var origin: Dictionary = _db().get_location(String(sg.get("origin", "gniazdo")))
	if targets.is_empty():
		# pierwsze cele padły: fala idzie dalej na każdy gród na froncie zarazy
		for id in Infection.region(gs):
			var t: Dictionary = _db().get_location(String(id))
			if not Infection.is_pomiot_held(gs, String(id)) and not Infection.is_nest(String(id)) and String(t.get("type", "")) in ["city", "town", "fort"]:
				targets.append(String(id))
	if targets.is_empty() or origin.is_empty():
		return false
	var goal: String = targets[gs.rng.randi() % targets.size()]
	var a := Infection.make_army(String(sg.get("template", "pomiot_roj")), int(gs.next_party_id), origin, goal, gs.rng)
	if a.is_empty():
		return false
	gs.next_party_id += 1
	gs.map_parties.append(a)
	gs.parties_dirty = true
	return true


static func finale_failed(gs) -> bool:
	var st := ensure(gs)
	if int(st.finale) <= 0:
		return false
	if st.chains.get("konfederacja", {}).get("state", "") == "done":
		return false
	var cf := c()
	return int(gs.day) > int(st.finale) + int(cf.get("finale_deadline_days", 150)) or pomiot_places(gs) >= int(cf.get("upadek_pomiot_places", 14))


## Id zakończenia, które dziś zachodzi, albo "".
static func evaluate_ending(gs) -> String:
	var st := ensure(gs)
	if st.ending != "":
		return String(st.ending)
	var sc := score(gs)
	var list: Array = cfg().get("endings", []).duplicate()
	list.sort_custom(func(a, b): return int(a.priority) < int(b.priority))
	for e in list:
		var w: Dictionary = e.get("when", {})
		if w.has("chain_done") and st.chains.get(String(w.chain_done), {}).get("state", "") != "done":
			continue
		if w.get("fail", false) and not finale_failed(gs):
			continue
		if int(sc.korona) < int(w.get("min_korona_wins", 0)) or int(sc.kozacy) < int(w.get("min_kozacy_wins", 0)):
			continue
		if not w.has("chain_done") and not w.get("fail", false):
			continue
		return String(e.id)
	return ""


static func check_ending(gs) -> void:
	var st := ensure(gs)
	if st.ending != "":
		return
	var id := evaluate_ending(gs)
	if id == "":
		return
	st.ending = id
	var e := ending_def(id)
	_log(gs, "ending_" + id, String(e.title), String(e.text), "war")
	_show(gs, { "id": "ending:" + id, "kind": "ending", "kicker": "Zakończenie", "title": String(e.title), "text": String(e.text),
		"choices": [ { "id": "continue", "text": "Graj dalej", "sub": "wolna gra po zakończeniu" }, { "id": "menu", "text": "Menu główne", "sub": "" } ] })


static func ending_def(id: String) -> Dictionary:
	for e in cfg().get("endings", []):
		if e.id == id:
			return e
	return {}


# ---------------------------------------------------------------- dziennik (zakładka Dzieje)

static func journal(gs) -> Dictionary:
	var st := ensure(gs)
	var chains: Array = []
	for id in cfg().get("chains", {}):
		var cs: Dictionary = st.chains.get(id, {})
		if cs.is_empty():
			continue
		var def := chain_def(id)
		var step := current_step(gs, id)
		var entry := { "id": id, "name": String(def.name), "state": String(cs.state), "giver": lord_name(String(def.giver), String(def.get("giver_name", ""))),
			"step": int(cs.step), "steps": def.steps.size(), "text": String(step.get("text", "")), "deadline": int(cs.deadline) }
		if cs.state == "offered":
			entry["can_accept"] = chain_available(gs, id) or (def.get("finale", false) and int(st.finale) > 0)
		chains.append(entry)
	var sites: Array = []
	for id in site_ids():
		var s := site_state(gs, id)
		if s == "future":
			continue
		var d := site_def(id)
		var e := { "id": id, "name": String(d.name), "state": s, "close_day": int(d.close_day) }
		if st.sites.has(id):
			e["winner"] = String(st.sites[id].winner)
			e["player"] = bool(st.sites[id].player)
		sites.append(e)
	return { "chapter": current_chapter(gs), "side": String(st.side), "chains": chains, "sites": sites, "ending": String(st.ending),
		"score": score(gs), "finale": int(st.finale) }


# ---------------------------------------------------------------- pomocnicze: Career, Lords, DataDB

static func _chron_cfg() -> Dictionary:
	return _db().chronicle


static func _merit(gs, n: int, reason: String) -> void:
	_career_call("add_merit", [n, reason], gs)


## Wywołuje statyczną metodę klasy z logic/<Name>.gd, jeśli plik i metoda istnieją (inny agent może jeszcze ich nie mieć).
## Jeśli metoda przyjmuje o jeden argument więcej, pierwszym jest stan gry.
static func _career_call(method: String, args: Array, gs = null):
	return _opt_call("res://logic/Career.gd", method, args, gs)


static func _opt_call(path: String, method: String, args: Array, gs = null):
	if not ResourceLoader.exists(path):
		return null
	var scr = load(path)
	if scr == null:
		return null
	for m in scr.get_script_method_list():
		if m.name == method:
			var n: int = m.args.size()
			var a := args.duplicate()
			if gs != null and n > 0 and String(m.args[0].name) == "gs":
				a.push_front(gs)
			if a.size() > n:
				a.resize(n)
			return scr.callv(method, a)
	return null


static func lord_def(id: String) -> Dictionary:
	var r = _opt_call("res://logic/Lords.gd", "def", [id])
	return r if r is Dictionary else {}


static func lord_name(id: String, fallback := "") -> String:
	var d := lord_def(id)
	return String(d.get("name", fallback if fallback != "" else id))


static func _lord_faction(id: String) -> String:
	return String(lord_def(id).get("faction", ""))


static func lord_remember(id: String, event: String, day: int) -> void:
	_opt_call("res://logic/Lords.gd", "remember", [id, event, day])


static func _db():
	return (Engine.get_main_loop() as SceneTree).root.get_node("DataDB")


static func _bus():
	return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("EventBus")

class_name SiegeRules
extends RefCounted
## Oblężenia. Część statyczna to czysta logika obozu na mapie (załoga, głód, poddanie,
## odsiecz, łup); instancja pilnuje bitwy pod murami: brama traci wytrzymałość pod ciosami
## i taranem, drabiny to przejścia przez mur (sim.add_crossing), napastnik wygrywa,
## gdy utrzyma plac z chorągwią albo rozbije obrońców. Liczby w data/sieges.json.

const PLAYER := 0
const ENEMY := 1

# --- stan bitwy (instancja) ---
var layout: Dictionary = {}
var siege: Dictionary = {}
var bc: Dictionary = {}               # sieges.json -> battle
var attacker := PLAYER
var defender := ENEMY
var flag_t := 0.0                     # sekundy utrzymania placu przez napastnika
var time := 0.0
var gate: Dictionary = {}             # wpis bramy z layout.walls (wspólny słownik)
var gate_max := 1.0
var gate_broken := false
var reason := ""                      # "flag" | "rout" | "repelled" | "time"
var events: Array = []                # { type: "gate_broken" } (czyści widok)
var _ring := PackedVector2Array()
var _ai_t := 0.0
var _lad_tokens: Array = []           # drabina -> ilu ludzi może teraz wejść
var _plan: Dictionary = {}            # id oddziału napastnika -> { entry, stage }


static func cfg() -> Dictionary:
	return DataDB.sieges


# ---------------------------------------------------------------- mapa: obóz

## Czy da się oblegać to miejsce (wrogie miasto, miasteczko albo twierdza).
static func can_besiege(loc: Dictionary, owner: String, hostile: bool, c := {}) -> bool:
	var s: Dictionary = c if not c.is_empty() else cfg()
	return hostile and owner != "pomiot" and owner != "orkowie" and loc.get("type", "") in s.get("target_types", ["town", "city", "fort"])


## Wpis twierdzy (data/sieges.json -> fortresses) dla miejsca albo {}.
static func fortress(loc_id: String, c := {}) -> Dictionary:
	if loc_id == "":
		return {}
	var s: Dictionary = c if not c.is_empty() else cfg()
	return s.get("fortresses", {}).get(loc_id, {})


## Poziom obrony 0 (zwykłe miejsce) .. 3: z wpisu twierdzy, do menu miasta.
static func defence_level(loc_id: String, c := {}) -> int:
	return int(fortress(loc_id, c).get("level", 0))


static func defence_title(loc_id: String, c := {}) -> String:
	return String(fortress(loc_id, c).get("title", ""))


static func walls_of(loc_type: String, c := {}) -> String:
	var s: Dictionary = c if not c.is_empty() else cfg()
	return String(s.get("garrison", {}).get(loc_type, {}).get("walls", "palisade"))


## Nowy obóz oblężniczy: załoga i jej zapasy wg typu miejsca.
static func start(loc_id: String, loc_type: String, owner: String, day: int, c: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var g: Dictionary = c.get("garrison", {}).get(loc_type, c.get("garrison", {}).get("town", {})).duplicate()
	g.merge(fortress(loc_id, c), true)     # twierdze: własna załoga i zapasy
	var sz: Array = g.get("size", [30, 50])
	var n := rng.randi_range(int(sz[0]), int(sz[1]))
	return { "loc": loc_id, "type": loc_type, "owner": owner, "day": day, "days": 0,
		"garrison": n, "garrison_start": n, "food": float(g.get("food_days", 5)),
		"relief_eta": -1, "relief_tpl": "", "relief_id": -1, "await_choice": false, "assaults": 0 }


## Skład załogi z liczby ludzi (największe reszty, żeby suma się zgadzała).
static func garrison_units(n: int, faction: String, c: Dictionary, loc_id := "") -> Dictionary:
	var gu: Dictionary = c.get("garrison_units", {})
	var w: Dictionary = gu.get(faction, gu.get("default", {}))
	var fw: Dictionary = fortress(loc_id, c).get("units", {}).get(faction, {})
	if not fw.is_empty():
		w = fw
	var total := 0.0
	for k in w:
		total += float(w[k])
	var out := {}
	if total <= 0.0 or n <= 0:
		return out
	var rests: Array = []
	var used := 0
	for k in w:
		var exact := float(n) * float(w[k]) / total
		out[k] = int(floor(exact))
		used += int(out[k])
		rests.append({ "k": k, "r": exact - floor(exact) })
	rests.sort_custom(func(a, b): return a.r > b.r)
	var i := 0
	while used < n and not rests.is_empty():
		out[rests[i % rests.size()].k] += 1
		used += 1
		i += 1
	for k in out.keys():
		if int(out[k]) <= 0:
			out.erase(k)
	return out


static func starving(state: Dictionary) -> bool:
	return float(state.get("food", 0.0)) <= 0.0


## Mnożnik morale obrońców w szturmie (głodna załoga łatwiej pęka).
static func defender_morale_mult(state: Dictionary, c: Dictionary) -> float:
	return float(c.get("camp", {}).get("starving_morale_mult", 0.65)) if starving(state) else 1.0


## Jeden dzień oblężenia. Zmienia state; zwraca zdarzenia:
## { type: "starving" | "losses" (n) | "surrender" | "relief_coming" (eta) | "relief_arrived" }.
static func wait_day(state: Dictionary, c: Dictionary, rng: RandomNumberGenerator) -> Array:
	var cc: Dictionary = c.get("camp", {})
	var ev: Array = []
	state.days = int(state.get("days", 0)) + 1
	var was := starving(state)
	state.food = maxf(0.0, float(state.get("food", 0.0)) - 1.0)
	if starving(state):
		if not was:
			ev.append({ "type": "starving" })
		else:
			var lost := maxi(1, int(round(float(state.garrison) * float(cc.get("starve_loss_per_day", 0.08)))))
			state.garrison = maxi(0, int(state.garrison) - lost)
			ev.append({ "type": "losses", "n": lost })
			var share := float(state.garrison) / maxf(float(state.get("garrison_start", 1)), 1.0)
			if share <= float(cc.get("surrender_share", 0.45)) and rng.randf() < float(cc.get("surrender_chance_per_day", 0.35)):
				ev.append({ "type": "surrender" })
				return ev
	var eta := int(state.get("relief_eta", -1))
	if eta > 0:
		state.relief_eta = eta - 1
		if int(state.relief_eta) == 0:
			ev.append({ "type": "relief_arrived" })
	elif eta < 0 and state.days >= int(cc.get("relief_first_day", 2)) and rng.randf() < float(cc.get("relief_chance_per_day", 0.18)):
		var r: Array = cc.get("relief_eta_days", [2, 4])
		state.relief_eta = rng.randi_range(int(r[0]), int(r[1]))
		var tpls: Dictionary = cc.get("relief_templates", {})
		state.relief_tpl = String(tpls.get(String(state.get("owner", "")), tpls.get("default", "")))
		ev.append({ "type": "relief_coming", "eta": int(state.relief_eta) })
	return ev


## Straty załogi po nieudanym szturmie (polegli odchodzą, część rannych wraca).
static func after_assault(state: Dictionary, enemy_fallen: int, c: Dictionary) -> void:
	var back := float(c.get("camp", {}).get("wounded_garrison_back", 0.3))
	state.garrison = maxi(0, int(state.garrison) - int(round(float(enemy_fallen) * (1.0 - back))))
	state.assaults = int(state.get("assaults", 0)) + 1


static func loot_gold(state: Dictionary, c: Dictionary) -> int:
	var cap: Dictionary = c.get("capture", {})
	return int(cap.get("loot_gold_base", {}).get(String(state.get("type", "town")), 200)) \
		+ int(state.get("garrison_start", 0)) * int(cap.get("loot_gold_per_garrison", 4))


# ---------------------------------------------------------------- bitwa pod murami

## Przygotowuje bitwę: kto atakuje, rozstawienie obrońców za murami, drabiny jako przejścia.
func setup(sim, p_layout: Dictionary, p_siege: Dictionary, c: Dictionary) -> void:
	layout = p_layout
	siege = p_siege
	bc = c.get("battle", {})
	attacker = PLAYER if String(siege.get("attacker", "player")) == "player" else ENEMY
	defender = 1 - attacker
	_ring = layout.get("ring", PackedVector2Array())
	for w in layout.get("walls", []):
		if bool(w.get("gate", false)) and int(w.get("id", -1)) == int(layout.get("gate_id", -2)):
			gate = w
	gate_max = maxf(float(gate.get("hp", 1.0)), 1.0)
	if sim == null:
		return
	if sim.has_method("add_crossing"):
		for p in layout.get("ladders", []):
			sim.add_crossing(p, float(bc.get("ladder_rate_per_s", 0.8)), attacker)
	if defender == ENEMY:
		_place_defenders(sim)
	else:
		_pull_inside(sim)
		_man_walls(sim)
	var mult := defender_morale_mult(siege, c)
	if mult < 1.0:
		for u in sim.units:
			if u.side == defender and not u.is_hero:
				u.morale *= mult


## Załoga wroga za murami: strzelcy przy bramie i drabinach, piechota za bramą, jazda na placu.
func _place_defenders(sim) -> void:
	var flag: Vector2 = layout.flag
	var gm: Vector2 = layout.gate_pos
	var out: Vector2 = layout.gate_out
	var spots_r: Array = [gm - out * 3.0]
	var ln: Array = layout.get("ladder_out", [])
	var lads: Array = layout.get("ladders", [])
	for i in lads.size():
		spots_r.append(lads[i] - ln[i] * _deck_in(sim))
	var spots_i: Array = [gm - out * 9.0]
	for i in lads.size():
		spots_i.append(lads[i] - ln[i] * 8.0)
	var ri := 0
	var ii := 0
	for sq in sim.squads:
		if sq.side != ENEMY or sq.kind == "hero":
			continue
		var p: Vector2
		var face: Vector2 = out
		match sq.kind:
			"ranged":
				p = spots_r[ri % spots_r.size()]
				if ri < spots_r.size() and ri > 0:
					face = ln[ri - 1]
				ri += 1
			"cav":
				p = flag + Vector2(0, -out.y * 4.0)
			_:
				if ii == 0 and not lads.is_empty() and _has_walk(sim):
					p = lads[0] - ln[0] * _deck_in(sim)      # jeden oddział piechoty broni muru
					face = ln[0]
					ii += 1
					sim._place_squad(sq, p, atan2(face.x, face.y))
					sq.order = "hold"
					continue
				p = spots_i[ii % spots_i.size()]
				if ii > 0 and ii < spots_i.size():
					face = ln[ii - 1]
				ii += 1
		sim._place_squad(sq, p, atan2(face.x, face.y))
		sq.order = "hold"


static func _has_walk(sim) -> bool:
	return "terrain" in sim and sim.terrain != null and sim.terrain.walk != null


## Jak głęboko za osią muru ustawić obrońców przy drabinie: środek pomostu albo tuż za murem.
func _deck_in(sim) -> float:
	if not _has_walk(sim):
		return 3.0
	return float(layout.walls[0].get("thick", 1.0)) * 0.5 + sim.terrain.walk.width * 0.5


## Gracz broni: strzelcy zaczynają na murze przy drabinach.
func _man_walls(sim) -> void:
	var lads: Array = layout.get("ladders", [])
	var ln: Array = layout.get("ladder_out", [])
	if lads.is_empty() or not _has_walk(sim):
		return
	var i := 0
	for sq in sim.squads:
		if sq.side != PLAYER or sq.kind != "ranged":
			continue
		var k := i % lads.size()
		sim._place_squad(sq, lads[k] - ln[k] * _deck_in(sim), atan2(ln[k].x, ln[k].y))
		sq.order = "hold"
		i += 1


## Gracz broni: oddziały z domyślnego rozstawienia, które wypadły poza mury, wchodzą do środka.
func _pull_inside(sim) -> void:
	var cen: Vector2 = layout.flag
	for sq in sim.squads:
		if sq.side != PLAYER:
			continue
		var p: Vector2 = sq.pos
		var w := 0.0
		while w < 1.0:
			var half: float = sim._squad_width(sq) * 0.5 if sq.kind != "hero" else 0.0
			var right := Vector2(cos(sq.facing), -sin(sq.facing)) * half
			if is_inside(p + right * 1.1) and is_inside(p - right * 1.1) and is_inside(p):
				break
			w += 0.1
			p = sq.pos.lerp(cen, w)
		if p != sq.pos:
			if sq.kind == "hero":
				sim.hero.pos = p
				sq.pos = p
			else:
				sim._place_squad(sq, p, sq.facing)


func is_inside(p: Vector2) -> bool:
	return _ring.size() >= 3 and Geometry2D.is_point_in_polygon(p, _ring)


func gate_share() -> float:
	return 0.0 if gate_broken else clampf(float(gate.get("hp", 0.0)) / gate_max, 0.0, 1.0)


func flag_share() -> float:
	return clampf(flag_t / maxf(float(bc.get("flag_hold_s", 25)), 0.1), 0.0, 1.0)


## Krok reguł oblężenia (po sim.step). Ustawia sim.result, gdy oblężenie się rozstrzygnie.
func tick(sim, dt: float) -> void:
	if sim.phase != "battle" or sim.result != "":
		return
	time += dt
	_gate_step(sim, dt)
	_ladder_step(sim, dt)
	var a_act := 0
	var d_act := 0
	var a_flag := 0
	var d_flag := 0
	var fr := float(bc.get("flag_radius", 7.0))
	var flag: Vector2 = layout.flag
	for u in sim.units:
		if not u.alive() or u.state == "flee":
			continue
		var near: bool = u.pos.distance_to(flag) <= fr
		if u.side == attacker:
			a_act += 1
			if near:
				a_flag += 1
		else:
			d_act += 1
			if near:
				d_flag += 1
	if a_flag > 0 and d_flag == 0:
		flag_t += dt
	else:
		flag_t = maxf(0.0, flag_t - dt * float(bc.get("flag_decay", 2.0)))
	if flag_t >= float(bc.get("flag_hold_s", 25)):
		_end(sim, attacker, "flag")
	elif d_act == 0:
		_end(sim, attacker, "rout")
	elif a_act == 0:
		_end(sim, defender, "repelled")
	elif time >= float(bc.get("time_limit_s", 600)):
		_end(sim, defender, "time")
	if sim.result == "":
		_ai_t -= dt
		if _ai_t <= 0.0:
			_ai_t = float(bc.get("ai_interval", 1.0))
			if attacker == ENEMY:
				_attacker_ai(sim)
			else:
				_defender_ai(sim)


func _end(sim, winner: int, why: String) -> void:
	reason = why
	sim.result = "win" if winner == PLAYER else "loss"


## Brama: ciosy napastników stojących przed nią, a od kilku ludzi naraz także taran.
## Z terenem (sim.damage_wall) brama pada tak samo jak pod toporami żołnierzy; bez niego
## reguły same zmieniają jej wytrzymałość.
func _gate_step(sim, dt: float) -> void:
	if gate.is_empty() or gate_broken:
		return
	if bool(gate.get("broken", false)):
		_gate_down(sim)
		return
	var gm: Vector2 = layout.gate_pos
	var out: Vector2 = layout.gate_out
	var reach := float(bc.get("gate_reach", 4.5))
	var dps := 0.0
	var n := 0
	for u in sim.units:
		if u.side != attacker or not u.alive() or u.state == "flee" or u.ranged:
			continue
		var rel: Vector2 = u.pos - gm
		if rel.length() <= reach and rel.dot(out) > -0.5:
			dps += u.attack * float(bc.get("gate_dps_per_attack", 0.9))
			n += 1
	if n >= int(bc.get("ram_crew", 6)):
		dps += float(bc.get("ram_dps", 30))
	if dps <= 0.0:
		return
	if sim.has_method("damage_wall") and "walls" in sim and sim.walls.has(gate):
		sim.damage_wall(int(gate.id), dps * dt)
	else:
		gate.hp = float(gate.get("hp", 0.0)) - dps * dt
		if float(gate.hp) <= 0.0:
			gate.hp = 0.0
			gate["broken"] = true
	if bool(gate.get("broken", false)):
		_gate_down(sim)


## Drabiny: kto stoi u stopy drabiny i chce do miasta (cel oddziału w obrębie murów), wchodzi
## na mur i zeskakuje do środka; drabina przepuszcza ladder_rate_per_s ludzi na sekundę.
## Działa niezależnie od przejść terenu (sim.add_crossing), żeby tłok pod murem nie blokował drabiny.
func _ladder_step(sim, dt: float) -> void:
	var lads: Array = layout.get("ladders", [])
	if lads.is_empty():
		return
	var ln: Array = layout.get("ladder_out", [])
	var th := float(layout.walls[0].get("thick", 1.0)) * 0.5
	var grab := float(bc.get("ladder_grab_radius", 3.5))
	var rate := float(bc.get("ladder_rate_per_s", 0.8))
	if _lad_tokens.size() != lads.size():
		_lad_tokens.resize(lads.size())
		_lad_tokens.fill(1.0)
	for i in lads.size():
		_lad_tokens[i] = minf(_lad_tokens[i] + rate * dt, maxf(1.0, rate))
	for u in sim.units:
		if u.side != attacker or not u.alive() or u.state == "flee" or u.mounted:
			continue
		for i in lads.size():
			var d: Vector2 = u.pos - lads[i]
			if d.length() > grab or d.dot(ln[i]) < -th:
				continue
			var inside_wall := absf(d.dot(ln[i])) < th + 0.15
			var wants := u.squad != null and is_inside(u.squad.target_pos)
			if not inside_wall and (not wants or _lad_tokens[i] < 1.0):
				continue
			if not inside_wall:
				_lad_tokens[i] -= 1.0
			var side := Vector2(ln[i].y, -ln[i].x)
			u.pos = lads[i] - ln[i] * (th + u.radius + 0.35) + side * clampf(d.dot(side), -1.0, 1.0)
			u.vel = Vector2.ZERO
			break


func _gate_down(sim) -> void:
	gate_broken = true
	if sim.has_method("break_wall"):
		sim.break_wall(int(gate.id))
	events.append({ "type": "gate_broken" })


## Wróg szturmuje (gracz broni miasta): piechota na drabiny i pod bramę, strzelcy ostrzeliwują mury,
## jazda czeka na wyważenie bramy; kto jest w środku, idzie na plac.
func _attacker_ai(sim) -> void:
	var entries: Array = [{ "pos": layout.gate_pos, "out": layout.gate_out, "gate": true }]
	var lads: Array = layout.get("ladders", [])
	var ln: Array = layout.get("ladder_out", [])
	for i in lads.size():
		entries.append({ "pos": lads[i], "out": ln[i], "gate": false })
	var k := 0
	for sq in sim.squads:
		if sq.side != ENEMY or not sq.is_active():
			continue
		var plan: Dictionary = _plan.get(sq.id, {})
		if plan.is_empty():
			plan = { "entry": k % entries.size(), "stage": "approach" }
			if sq.kind == "cav":
				plan.entry = 0
			_plan[sq.id] = plan
		k += 1
		var e: Dictionary = entries[int(plan.entry)]
		var c: Vector2 = sq.center()
		var inside_n := 0
		var n := 0
		for u in sq.units:
			if u.alive():
				n += 1
				if is_inside(u.pos):
					inside_n += 1
		if sq.kind == "ranged":
			var reach := 0.0
			for u in sq.units:
				reach = maxf(reach, u.reach)
			var spot: Vector2 = e.pos + e.out * clampf(reach * 0.7, 8.0, 30.0)
			if c.distance_to(spot) > 4.0:
				sim.order_move(sq, spot)
			continue
		if inside_n * 2 >= maxi(n, 1):
			plan.stage = "inside"
		match String(plan.stage):
			"approach":
				var hold := float(bc.get("attacker_gap", 26)) * 0.5 if (sq.kind == "cav" and not gate_broken) else 2.5
				var spot: Vector2 = e.pos + e.out * hold
				if c.distance_to(spot) > 3.5:
					sim.order_move(sq, spot)
				elif not e.gate or gate_broken:
					plan.stage = "climb"
				elif sq.kind != "cav":
					sim.order_move(sq, e.pos + e.out * 1.2)   # tłoczą się pod bramą i ją rąbią
			"climb":
				sim.order_move(sq, e.pos - e.out * 8.0)
			"inside":
				sim.order_move(sq, layout.flag)


## Wróg broni murów (gracz szturmuje): trzyma pozycje, a na intruzów w obrębie murów rzuca
## najbliższy wolny oddział piechoty lub jazdy.
func _defender_ai(sim) -> void:
	var intruders: Array = []
	for sq in sim.squads:
		if sq.side == PLAYER and sq.is_active() and is_inside(sq.center()):
			intruders.append(sq)
	for sq in sim.squads:
		if sq.side != ENEMY or not sq.is_active() or sq.kind == "ranged":
			continue
		if intruders.is_empty():
			if sq.order == "attack":
				sim.order_hold(sq)
			continue
		if sq.order == "attack" and sq.target_squad != null and sq.target_squad.is_active():
			continue
		var best = null
		var bd := INF
		for t in intruders:
			var d: float = sq.center().distance_to(t.center())
			if d < bd:
				bd = d
				best = t
		if best != null:
			sim.order_attack(sq, best)


## Tekst paska oblężenia w HUD.
func status_text() -> String:
	var g := "Brama wyważona!" if gate_broken else "Brama: %d%%" % int(round(gate_share() * 100.0))
	var f := "Plac: %d%%" % int(round(flag_share() * 100.0))
	return "%s   ·   %s" % [g, f]


# ---------------------------------------------------------------- mapa: stan gry (gs = GameState)

## Gracz rozbija obóz pod wrogim miastem. Zwraca "" albo powód odmowy.
static func begin(gs, loc_id: String) -> String:
	var loc: Dictionary = DataDB.get_location(loc_id)
	var owner: String = gs.location_faction(loc_id)
	if not can_besiege(loc, owner, gs.is_hostile(owner)):
		return "Tego miejsca nie da się oblegać."
	if gs.party_size() <= 0:
		return "Bez ludzi nie oblegniesz nawet chlewa."
	gs.player_siege = start(loc_id, String(loc.type), owner, gs.day, cfg(), gs.rng)
	gs.sieges[loc_id] = { "army": -1, "day": gs.day, "player": true }
	gs.parties_dirty = true
	Chronicle.add_log(gs, { "day": gs.day, "id": "psiege_%s_%d" % [loc_id, gs.day], "kind": "war",
		"title": "Oblegasz %s" % loc.get("name", loc_id),
		"text": "Twoje chorągwie otoczyły %s. Załoga zamknęła bramy i liczy zapasy." % loc.get("name", loc_id) })
	return ""


static func active(gs) -> bool:
	return not gs.player_siege.is_empty() and not bool(gs.player_siege.get("await_choice", false))


## Dzień pod murami: mija doba, załoga głoduje, może się poddać, może nadejść odsiecz.
## Zwraca zdarzenia z wait_day() (relief_arrived ma dodatkowo "party": nowa armia na mapie).
static func wait(gs) -> Array:
	var st: Dictionary = gs.player_siege
	var c := cfg()
	gs.advance_time(24.0)
	gs.morale = clampi(gs.morale + int(c.get("camp", {}).get("morale_per_day", -1)), 0, 100)
	EventBus.morale_changed.emit(gs.morale)
	var ev := wait_day(st, c, gs.rng)
	for e in ev:
		match String(e.type):
			"surrender":
				capture(gs, String(st.loc), true)
			"relief_arrived":
				e["party"] = spawn_relief(gs)
	return ev


## Odsiecz staje pod obozem: armia właściciela na mapie (walczy się z nią jak z każdym oddziałem).
static func spawn_relief(gs) -> Dictionary:
	var st: Dictionary = gs.player_siege
	var tid := String(st.get("relief_tpl", ""))
	var t: Dictionary = WarSim.cfg().get("templates", {}).get(tid, cfg().get("relief_templates", {}).get(tid, {})).duplicate(true)
	if t.is_empty():
		return {}
	if String(t.get("faction", "")) == "":
		t.faction = String(st.owner)
	var loc: Dictionary = DataDB.get_location(String(st.loc))
	var pos := Vector2(float(loc.x), float(loc.z)) + Vector2(1.2, 0.8)
	var a := MapAI.make_party(t, gs.next_party_id, pos, gs.rng)
	gs.next_party_id += 1
	a["army"] = true
	a["state"] = "hold"
	a["goal"] = ""
	a["siege_left"] = 0.0
	a["hold_left"] = float(WarSim.cfg().get("relief_hold_days", 8)) * 24.0
	a["relief_of"] = String(st.loc)
	gs.map_parties.append(a)
	gs.parties_dirty = true
	st.relief_id = int(a.id)
	return a


## Szturm: kontekst bitwy pod murami z załogą miasta.
static func assault(gs) -> void:
	var st: Dictionary = gs.player_siege
	var loc: Dictionary = DataDB.get_location(String(st.loc))
	var owner := String(st.owner)
	gs.advance_time(float(cfg().get("camp", {}).get("assault_hours", 3)))
	gs.pending_battle = { "source": "map", "enemy_id": -1, "enemy_name": "Załoga: %s" % loc.get("name", ""),
		"enemy_faction": owner, "enemy_units": garrison_units(int(st.garrison), owner, cfg(), String(st.loc)), "terrain": "siege",
		"siege": { "loc_id": String(st.loc), "attacker": "player", "walls": walls_of(String(st.type)), "garrison": int(st.garrison),
			"type": String(st.type), "food": float(st.food) } }


## Obrona przyjaznego miasta oblężonego przez armię z WarSim ("Broń miasta").
static func defend(gs, loc_id: String) -> bool:
	var army: Dictionary = WarSim.besieger_of(gs.map_parties, loc_id)
	if army.is_empty():
		return false
	var loc: Dictionary = DataDB.get_location(loc_id)
	gs.pending_battle = { "source": "map", "enemy_id": int(army.id), "enemy_name": String(army.get("name", "Wróg")),
		"enemy_faction": String(army.get("faction", "bandy")), "enemy_units": army.get("units", {}).duplicate(), "terrain": "siege",
		"siege": { "loc_id": loc_id, "attacker": "enemy", "walls": walls_of(String(loc.get("type", "town"))), "garrison": 0,
			"type": String(loc.get("type", "town")), "food": 1.0 } }
	SiegeInside.decorate_defence(gs, loc_id, gs.pending_battle)   # wyłom z podkopu
	return true


## Wynik bitwy pod murami (woła GameState.finish_battle przed wyczyszczeniem pending_battle).
static func after_battle(gs, result: Dictionary, report: Dictionary) -> void:
	var sc: Dictionary = gs.pending_battle.get("siege", {})
	var loc_id := String(sc.get("loc_id", ""))
	var c := cfg()
	if String(sc.get("attacker", "player")) != "player":
		SiegeInside.on_defence_end(gs, loc_id)
	if String(sc.get("attacker", "player")) == "player":
		var st: Dictionary = gs.player_siege
		if st.is_empty() or String(st.get("loc", "")) != loc_id:
			return
		if bool(result.get("won", false)):
			capture(gs, loc_id, true)
			report["siege_text"] = "Miasto zdobyte! Zdecyduj o losie mieszkańców."
		else:
			var fallen := 0
			var ef: Dictionary = result.get("enemy_fallen", {})
			for uid in ef:
				fallen += int(ef[uid])
			after_assault(st, fallen, c)
			report["siege_text"] = "Szturm odparty. Załoga: %d ludzi." % int(st.garrison)
	elif bool(result.get("won", false)):
		gs.fame += int(c.get("capture", {}).get("defend_fame", 15))
		report["siege_text"] = "Miasto obronione!"
	else:
		var army: Dictionary = WarSim.besieger_of(gs.map_parties, loc_id)
		if not army.is_empty():
			army.siege_left = 0.0
		report["siege_text"] = "Mury padły. Miasto wpadnie w ręce wroga."
	EventBus.notify.emit(String(report.get("siege_text", "")), "good" if bool(result.get("won", false)) else "bad")


## Zmiana właściciela po zdobyciu przez gracza (szturm albo poddanie): wpis kroniki, sygnał.
static func capture(gs, loc_id: String, by_player: bool) -> void:
	var loc: Dictionary = DataDB.get_location(loc_id)
	var to: String = gs.player_faction
	var prev := WarSim.transfer(loc_id, to, gs.location_owner, gs.sieges, gs.map_parties, DataDB.locations)
	gs.recruit_pools.erase(loc_id)
	Infection.on_captured(gs, loc_id, prev, to)
	if by_player and "realm" in gs and not loc_id in gs.realm.conquered:
		gs.realm.conquered.append(loc_id)
	if gs.player_siege.get("loc", "") == loc_id:
		gs.player_siege.await_choice = true
		gs.player_siege["from"] = prev
	gs.fame += int(cfg().get("capture", {}).get("capture_fame", 20))
	gs.parties_dirty = true
	var nm: String = loc.get("name", loc_id)
	var entry := { "day": gs.day, "id": "pcapt_%s_%d" % [loc_id, gs.day], "kind": "war", "kicker": "Wieści z kraju",
		"title": "%s zdobyte" % nm,
		"text": "Twoje chorągwie weszły do %s. Nad bramą powiewa teraz znak: %s." % [nm, DataDB.get_faction(to).get("name", to)] }
	Chronicle.add_log(gs, entry)
	EventBus.chronicle_event.emit(entry)
	EventBus.town_captured.emit(loc_id, by_player)


## Los zdobytego miasta: "loot" (złoto, morale; stosunki z dawnym panem w dół) albo "spare" (sława, stosunki w górę).
## Kończy oblężenie. Zwraca tekst dla gracza.
static func resolve(gs, choice: String) -> String:
	var st: Dictionary = gs.player_siege
	if st.is_empty():
		return ""
	var cap: Dictionary = cfg().get("capture", {})
	var prev := String(st.get("from", st.get("owner", "")))
	var nm: String = DataDB.get_location(String(st.loc)).get("name", "")
	var txt := ""
	if choice == "loot":
		var g := loot_gold(st, cfg())
		gs.gold += g
		gs.morale = clampi(gs.morale + int(cap.get("loot_morale", 8)), 0, 100)
		if prev != "":
			gs.faction_relations[prev] = clampi(gs.relation(prev) + int(cap.get("loot_relation", -15)), -100, 100)
		txt = "Ludzie złupili %s: %d zł do kasy. Mieszkańcy tego nie zapomną." % [nm, g]
		Chronicle.add_log(gs, { "day": gs.day, "id": "loot_%s_%d" % [st.loc, gs.day], "kind": "war", "title": "Łupy z %s" % nm, "text": txt })
	else:
		gs.fame += int(cap.get("spare_fame", 30))
		if prev != "":
			gs.faction_relations[prev] = clampi(gs.relation(prev) + int(cap.get("spare_relation", 4)), -100, 100)
		txt = "Oszczędziłeś %s. Wieść o twojej łasce rozchodzi się po kraju." % nm
		Chronicle.add_log(gs, { "day": gs.day, "id": "spare_%s_%d" % [st.loc, gs.day], "kind": "war", "title": "Łaska dla %s" % nm, "text": txt })
	gs.player_siege = {}
	EventBus.gold_changed.emit(gs.gold)
	EventBus.morale_changed.emit(gs.morale)
	return txt


## Gracz odstępuje od murów.
static func lift(gs) -> void:
	var st: Dictionary = gs.player_siege
	if st.is_empty():
		return
	var loc_id := String(st.get("loc", ""))
	if gs.sieges.has(loc_id) and bool(gs.sieges[loc_id].get("player", false)):
		gs.sieges.erase(loc_id)
	gs.player_siege = {}
	gs.parties_dirty = true

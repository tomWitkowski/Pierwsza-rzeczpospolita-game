extends GutTest
## Oblężenia: plan murów (zamknięty pierścień z bramą), drabiny na murach, plac z chorągwią,
## wytrzymałość bramy, głód załogi, zmiana właściciela po zdobyciu.

var rng := RandomNumberGenerator.new()
var c: Dictionary


func before_each():
	rng.seed = 11
	c = DataDB.sieges


func _layout(attacker := "player", type := "town") -> Dictionary:
	return SiegeLayout.build({ "loc_id": "x", "attacker": attacker, "walls": SiegeRules.walls_of(type, c), "garrison": 40, "type": type }, c, rng)


func test_data_loaded():
	assert_false(c.is_empty(), "data/sieges.json")
	assert_eq(SiegeRules.walls_of("town", c), "palisade")
	assert_eq(SiegeRules.walls_of("city", c), "stone")
	assert_eq(SiegeRules.walls_of("fort", c), "stone")


func test_walls_closed_ring_with_one_gate():
	for att in ["player", "enemy"]:
		for type in ["town", "fort", "city"]:
			var l := _layout(att, type)
			var walls: Array = l.walls
			assert_true(walls.size() >= 10)
			# każdy koniec odcinka styka się z początkiem następnego: pierścień bez dziur
			for i in walls.size():
				var nxt: Dictionary = walls[(i + 1) % walls.size()]
				assert_almost_eq(walls[i].b.distance_to(nxt.a), 0.0, 0.01, "%s/%s odcinek %d" % [att, type, i])
			var gates := walls.filter(func(w): return w.gate)
			assert_eq(gates.size(), 1, "jedna brama")
			assert_eq(int(gates[0].id), int(l.gate_id))
			assert_true(float(gates[0].hp) > 0.0, "brama ma wytrzymałość")
			for w in walls:
				if not w.gate:
					assert_eq(float(w.hp), 0.0, "zwykły mur niezniszczalny")
				assert_eq(String(w.kind), SiegeRules.walls_of(type, c))
			# brama zwrócona do napastnika; środek pola (między wojskami) jest poza murami
			var to_mid: Vector2 = (Vector2.ZERO - l.center).normalized()
			assert_true(l.gate_out.dot(to_mid) > 0.9, "brama od strony napastnika")
			assert_false(Geometry2D.is_point_in_polygon(Vector2.ZERO, l.ring))
			assert_true(Geometry2D.is_point_in_polygon(l.flag, l.ring), "plac w środku")


func test_ladders_on_walls():
	var l := _layout("player", "city")
	assert_eq(l.ladders.size(), int(c.battle.ladders.city))
	for i in l.ladders.size():
		var p: Vector2 = l.ladders[i]
		var best := INF
		var on_gate := false
		for w in l.walls:
			var d: float = Geometry2D.get_closest_point_to_segment(p, w.a, w.b).distance_to(p)
			if d < best:
				best = d
				on_gate = w.gate
		assert_almost_eq(best, 0.0, 0.05, "drabina na murze")
		assert_false(on_gate, "drabina nie na bramie")
		assert_false(Geometry2D.is_point_in_polygon(p + l.ladder_out[i] * 2.0, l.ring), "normalna drabiny na zewnątrz")


func test_houses_inside_and_clear_of_flag():
	var l := _layout("player", "city")
	assert_true(l.houses.size() > 3)
	for h in l.houses:
		assert_true(Geometry2D.is_point_in_polygon(h.pos, l.ring))
		assert_true(h.pos.distance_to(l.flag) > float(c.battle.flag_radius))


func _sim(player: Dictionary, enemy: Dictionary) -> BattleSim:
	var b: Dictionary = DataDB.battle.duplicate(true)
	b.enemy_ai.advance_delay = 1.0e9
	var sim := BattleSim.new()
	sim.setup(player, enemy, DataDB.units, b, rng, 70, true)
	return sim


func test_flag_timer_gives_attacker_win():
	var sim := _sim({ "pancerny": 6 }, { "czeladz": 6 })
	var l := _layout("player", "town")
	var r := SiegeRules.new()
	r.setup(sim, l, { "attacker": "player", "food": 3.0 }, c)
	sim.phase = "battle"
	# obrońcy daleko od placu, jeden z naszych na placu
	for u in sim.units:
		if u.side == 1:
			u.pos = l.flag + Vector2(15, 0)
	sim.hero.pos = l.flag
	var hold := float(c.battle.flag_hold_s)
	var t := 0.0
	while t < hold - 1.0:
		r.tick(sim, 0.5)
		t += 0.5
	assert_eq(sim.result, "", "jeszcze nie")
	assert_true(r.flag_share() > 0.9)
	# obrońca wchodzi na plac: licznik spada
	sim.units.filter(func(u): return u.side == 1)[0].pos = l.flag + Vector2(1, 0)
	r.tick(sim, 1.0)
	assert_true(r.flag_share() < 0.95)
	sim.units.filter(func(u): return u.side == 1)[0].pos = l.flag + Vector2(20, 0)
	for i in 20:
		r.tick(sim, 0.5)
	assert_eq(sim.result, "win")
	assert_eq(r.reason, "flag")


func test_gate_hp_drops_and_breaks():
	var sim := _sim({ "piechota_lanowa": 12 }, { "czeladz": 4 })
	var l := _layout("player", "town")
	var r := SiegeRules.new()
	r.setup(sim, l, { "attacker": "player", "food": 3.0 }, c)
	sim.phase = "battle"
	var gm: Vector2 = l.gate_pos + l.gate_out * 1.5
	var n := 0
	for u in sim.units:
		if u.side == 0 and not u.is_hero:
			u.pos = gm + Vector2(n * 0.4 - 2.0, 0)
			n += 1
		elif u.side == 1:
			u.pos = l.flag + Vector2(4, 0)
	var hp0 := r.gate_share()
	r.tick(sim, 1.0)
	assert_true(r.gate_share() < hp0, "brama traci wytrzymałość")
	for i in 400:
		r.tick(sim, 0.5)
		if r.gate_broken:
			break
	assert_true(r.gate_broken, "brama w końcu pada")
	assert_true(bool(r.gate.get("broken", false)))
	assert_eq(r.gate_share(), 0.0)


func test_rout_and_repel():
	var sim := _sim({ "pancerny": 4 }, { "czeladz": 4 })
	var r := SiegeRules.new()
	r.setup(sim, _layout("player", "town"), { "attacker": "player", "food": 3.0 }, c)
	sim.phase = "battle"
	for u in sim.units:
		if u.side == 1:
			u.state = "flee"
	r.tick(sim, 0.1)
	assert_eq(sim.result, "win")
	assert_eq(r.reason, "rout")
	var sim2 := _sim({ "pancerny": 4 }, { "czeladz": 4 })
	var r2 := SiegeRules.new()
	r2.setup(sim2, _layout("enemy", "town"), { "attacker": "enemy", "food": 1.0 }, c)
	sim2.phase = "battle"
	r2.tick(sim2, float(c.battle.time_limit_s) + 1.0)
	assert_eq(sim2.result, "win", "obrońca (gracz) wytrwał do końca czasu")


func test_defenders_placed_inside():
	var sim := _sim({ "pancerny": 4 }, { "czeladz": 8, "muszkieter": 8, "pancerny": 4 })
	var l := _layout("player", "city")
	var r := SiegeRules.new()
	r.setup(sim, l, { "attacker": "player", "food": 3.0 }, c)
	for sq in sim.enemy_squads():
		assert_true(Geometry2D.is_point_in_polygon(sq.pos, l.ring), "oddział %s za murami" % sq.name)


func test_starvation_and_surrender():
	var st := SiegeRules.start("x", "town", "kozacy", 1, c, rng)
	var n0 := int(st.garrison)
	assert_between(n0, int(c.garrison.town.size[0]), int(c.garrison.town.size[1]))
	var days := int(st.food)
	var surrendered := false
	var starved := false
	for i in 60:
		for e in SiegeRules.wait_day(st, c, rng):
			if e.type == "starving":
				starved = true
				assert_eq(int(st.days), days, "głód po wyczerpaniu zapasów")
			if e.type == "surrender":
				surrendered = true
		if surrendered:
			break
	assert_true(starved)
	assert_true(int(st.garrison) < n0, "głód zabiera ludzi")
	assert_true(surrendered, "w końcu się poddają")
	assert_true(SiegeRules.defender_morale_mult(st, c) < 1.0)


func test_garrison_units_sum():
	for f in ["rp", "kozacy", "tatarzy", "dania", "nieznana"]:
		var gu := SiegeRules.garrison_units(47, f, c)
		var s := 0
		for k in gu:
			s += int(gu[k])
			assert_true(DataDB.units.has(k), k)
		assert_eq(s, 47, f)


func test_capture_changes_owner():
	var owners := {}
	var sieges := { "kiev": { "army": 5, "day": 1 } }
	var parties := [{ "id": 5, "army": true, "state": "siege", "goal": "kiev" }]
	var prev := WarSim.transfer("kiev", "kozacy", owners, sieges, parties, { "kiev": { "faction": "rp" } })
	assert_eq(prev, "rp")
	assert_eq(owners.kiev, "kozacy")
	assert_false(sieges.has("kiev"))
	assert_eq(parties[0].state, "hold")


func test_player_capture_full_flow():
	var gs = GameState
	var saved: Dictionary = gs.to_dict()
	gs.new_game()
	var target := ""
	for id in DataDB.locations:
		var l: Dictionary = DataDB.locations[id]
		if l.type == "town" and l.faction == "kozacy":
			target = id
			break
	gs.faction_relations["kozacy"] = -80
	var got := []
	var cb := func(loc, by_player): got.append([loc, by_player])
	EventBus.town_captured.connect(cb)
	assert_eq(SiegeRules.begin(gs, target), "")
	assert_true(gs.sieges.has(target))
	SiegeRules.assault(gs)
	assert_true(gs.pending_battle.has("siege"))
	assert_eq(gs.pending_battle.siege.attacker, "player")
	var report := {}
	SiegeRules.after_battle(gs, { "won": true }, report)
	EventBus.town_captured.disconnect(cb)
	assert_eq(gs.location_faction(target), gs.player_faction)
	assert_eq(got, [[target, true]])
	assert_true(bool(gs.player_siege.await_choice))
	var g0: int = gs.gold
	SiegeRules.resolve(gs, "loot")
	assert_true(gs.gold > g0)
	assert_true(gs.player_siege.is_empty())
	assert_false(gs.sieges.has(target))
	# zapis/odczyt obozu oblężniczego
	gs.faction_relations["dania"] = -80
	var dtown := ""
	for id in DataDB.locations:
		if DataDB.locations[id].type == "town" and DataDB.locations[id].faction == "dania":
			dtown = id
			break
	assert_eq(SiegeRules.begin(gs, dtown), "")
	var d: Dictionary = gs.to_dict()
	gs.from_dict(JSON.parse_string(JSON.stringify(d)))
	assert_eq(String(gs.player_siege.loc), dtown)
	assert_true(bool(gs.sieges[dtown].get("player", false)))
	gs.pending_battle = {}
	gs.from_dict(saved)

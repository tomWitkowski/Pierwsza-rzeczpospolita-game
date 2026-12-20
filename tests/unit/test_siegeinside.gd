extends GutTest
## Oblężenie od środka: nocny wypad (obóz, machiny), kontrmina, list z prośbą o odsiecz.

var rng := RandomNumberGenerator.new()
var c: Dictionary


func before_each():
	rng.seed = 5
	c = DataDB.sieges


## Miasto "rp" oblężone przez armię kozacką postawioną w GameState.
func _besieged() -> Array:
	var gs = GameState
	var saved: Dictionary = gs.to_dict()
	gs.new_game()
	var loc := ""
	for id in DataDB.locations:
		var l: Dictionary = DataDB.locations[id]
		if l.type == "town" and l.faction == "rp":
			loc = id
			break
	var army := { "id": 9001, "army": true, "state": "siege", "goal": loc, "faction": "kozacy", "name": "Wojsko testowe",
		"x": float(DataDB.locations[loc].x) + 1.0, "z": float(DataDB.locations[loc].z), "siege_left": 100.0,
		"units": { "czern": 40, "molojec": 20 } }
	gs.map_parties.append(army)
	gs.party = { "pikinier": 30, "muszkieter": 20 }
	return [saved, loc, army]


func _done(saved: Dictionary) -> void:
	GameState.pending_battle = {}
	GameState.from_dict(saved)


func test_data_block():
	var ic := SiegeInside.cfg(c)
	assert_false(ic.is_empty())
	assert_true(ic.letter.routes.size() >= 2)
	assert_true(ic.sortie.engines.size() == 2)


func test_camp_units_share():
	var camp := SiegeInside.camp_units({ "czern": 40, "molojec": 1, "x": 0 }, 0.45)
	assert_eq(int(camp.czern), 18)
	assert_eq(int(camp.molojec), 1)
	assert_false(camp.has("x"))


func test_engine_positions_on_enemy_side():
	var pts := SiegeInside.engine_positions(4, 100.0, 70.0, c.inside.sortie, rng)
	assert_eq(pts.size(), 4)
	for p in pts:
		assert_true(p.y < 0.0)
		assert_true(absf(p.x) < 100.0)


func test_burners_hero_and_foes():
	var sc: Dictionary = c.inside.sortie
	assert_eq(SortieCamp.burners(0, true, 0, sc), 5.0)
	assert_eq(SortieCamp.burners(10, false, 4, sc), 4.0)
	assert_eq(SortieCamp.burners(2, false, 9, sc), 0.0)
	assert_eq(SortieCamp.burners(40, false, 0, sc), 14.0)


func test_mine_foiled_with_enough_men():
	var st := SiegeInside.default_state()
	st.mine_on = true
	var foiled := false
	for i in 12:
		for e in SiegeInside.mine_day(st, 40, c.inside, rng):
			if e.type == "mine_foiled":
				foiled = true
		if foiled:
			break
	assert_true(foiled)
	assert_false(bool(st.breach))


func test_mine_breach_without_men():
	var st := SiegeInside.default_state()
	st.mine_on = true
	var breach := false
	for i in 12:
		for e in SiegeInside.mine_day(st, 0, c.inside, rng):
			if e.type == "mine_breach":
				breach = true
		if breach:
			break
	assert_true(breach)
	assert_true(bool(st.breach))
	assert_false(bool(st.mine_on))


func test_mine_visibility():
	var st := SiegeInside.default_state()
	assert_false(SiegeInside.mine_visible(st, c))
	st.mine_on = true
	assert_false(SiegeInside.mine_visible(st, c))
	st.mine = 0.7
	assert_true(SiegeInside.mine_visible(st, c))


func test_letter_chance_clamped_and_patrols():
	var a := SiegeInside.letter_chance("las", 0, 0.0, c)
	var b := SiegeInside.letter_chance("las", 3, 0.0, c)
	assert_true(b < a)
	assert_true(SiegeInside.letter_chance("las", 99, 0.0, c) >= 0.1)
	assert_true(SiegeInside.letter_chance("las", 0, 9.0, c) <= 0.9)
	assert_eq(SiegeInside.letter_chance("nie_ma", 0, 0.0, c), 0.0)


func test_sortie_context_and_after():
	var x := _besieged()
	var gs = GameState
	var loc: String = x[1]
	var army: Dictionary = x[2]
	assert_eq(SiegeInside.sortie_ready(gs, loc, c), "")
	assert_true(SiegeInside.start_sortie(gs, loc, rng, c))
	var pb: Dictionary = gs.pending_battle
	assert_true(pb.has("sortie"))
	assert_eq(String(pb.weather.time), "night")
	assert_eq(String(pb.surprise), "enemy")
	assert_true(int(pb.enemy_units.czern) < 40)
	assert_ne(SiegeInside.sortie_ready(gs, loc, c), "", "odstęp między wypadami")
	pb.sortie["burned"] = 3
	var report := {}
	var siege0 := float(army.siege_left)
	SiegeInside.after_sortie(gs, { "won": true, "enemy_fallen": { "czern": 5 } }, report, c)
	assert_true(float(army.siege_left) > siege0)
	assert_eq(int(army.units.czern), 35)
	assert_true(String(report.siege_text).length() > 0)
	_done(x[0])


func test_send_letter_success_spawns_relief():
	var x := _besieged()
	var gs = GameState
	var loc: String = x[1]
	assert_eq(SiegeInside.letter_ready(gs, loc, c), "")
	var res := { "ok": false }
	for s in 40:
		gs.siege_inside = {}
		rng.seed = s
		res = SiegeInside.send_letter(gs, loc, "las", rng, c)
		if bool(res.ok):
			break
	assert_true(bool(res.ok))
	var st := SiegeInside.state(gs, loc)
	assert_eq(String(st.letter), "sent")
	assert_ne(SiegeInside.letter_ready(gs, loc, c), "")
	gs.day = int(st.relief_day)
	var n0: int = gs.map_parties.size()
	var msgs := SiegeInside.on_day(gs, rng, c)
	assert_eq(gs.map_parties.size(), n0 + 1)
	var rel: Dictionary = gs.map_parties[gs.map_parties.size() - 1]
	assert_eq(String(rel.state), "relief")
	assert_eq(int(rel.target_army), 9001)
	assert_true(msgs.size() >= 1)
	_done(x[0])


func test_breach_goes_into_defence_context():
	var x := _besieged()
	var gs = GameState
	var loc: String = x[1]
	SiegeInside.state(gs, loc).breach = true
	assert_true(SiegeRules.defend(gs, loc))
	assert_true(bool(gs.pending_battle.siege.get("breach", false)))
	var layout := SiegeLayout.build(gs.pending_battle.siege, c, rng)
	var wid := SiegeInside.breach_wall_id(layout)
	assert_true(wid >= 0)
	assert_false(bool(layout.walls[wid].gate))
	# po bitwie stan wygasa
	SiegeRules.after_battle(gs, { "won": true }, {})
	assert_false(gs.siege_inside.has(loc))
	_done(x[0])


func test_save_roundtrip_and_old_save():
	var gs = GameState
	var saved: Dictionary = gs.to_dict()
	gs.siege_inside = { "x": SiegeInside.default_state() }
	var d: Dictionary = gs.to_dict()
	gs.from_dict(JSON.parse_string(JSON.stringify(d)))
	assert_true(gs.siege_inside.has("x"))
	var old := saved.duplicate(true)
	old.erase("siege_inside")
	gs.from_dict(old)
	assert_true(gs.siege_inside.is_empty())
	gs.from_dict(saved)

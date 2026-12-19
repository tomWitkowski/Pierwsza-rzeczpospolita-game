extends GutTest
## Życie na mapie: rywalizacja oddziałów, starcia, łupienie wsi.

var cfg: Dictionary


func before_each():
	GameState.new_game()
	cfg = DataDB.battle.map_parties


func _party(id: int, fac: String, units: Dictionary, x: float, z: float) -> Dictionary:
	return { "id": id, "name": "P%d" % id, "faction": fac, "units": units, "x": x, "z": z,
		"home_x": x, "home_z": z, "mode": "roam", "tx": x, "tz": z }


func test_are_enemies():
	var f := DataDB.factions
	assert_true(MapAI.are_enemies("bandy", "tatarzy", f))
	assert_true(MapAI.are_enemies("moskwa", "bandy", f))
	assert_true(MapAI.are_enemies("tatarzy", "moskwa", f))
	assert_false(MapAI.are_enemies("tatarzy", "kozacy", f))
	assert_false(MapAI.are_enemies("bandy", "bandy", f))


func test_pick_rival():
	var me := _party(1, "tatarzy", { "ordyniec": 6 }, 0, 0)
	var near := _party(2, "bandy", { "rozbojnik": 4 }, 3, 0)
	var far := _party(3, "bandy", { "rozbojnik": 4 }, 30, 0)
	var friend := _party(4, "kozacy", { "czern": 4 }, 1, 0)
	var r := MapAI.pick_rival(me, [me, far, friend, near], cfg, DataDB.factions)
	assert_eq(int(r.get("id", -1)), 2)
	assert_true(MapAI.pick_rival(me, [me, far, friend], cfg, DataDB.factions).is_empty())
	var weak := _party(5, "bandy", { "rozbojnik": 1 }, 0, 0)
	var big := _party(6, "tatarzy", { "ordyniec": 20, "lucznik_konny": 10 }, 2, 0)
	assert_true(MapAI.pick_rival(weak, [weak, big], cfg, DataDB.factions).is_empty())
	assert_eq(int(MapAI.pick_threat(weak, [weak, big], cfg, DataDB.factions).get("id", -1)), 6)


func test_clash_removes_loser():
	var a := _party(1, "tatarzy", { "ordyniec": 20, "lucznik_konny": 10 }, 0, 0)
	var b := _party(2, "bandy", { "rozbojnik": 2 }, 1, 0)
	GameState.map_parties = [a, b]
	var rep := GameState.map_party_clash(a, b)
	assert_eq(rep.winner_name, "P1")
	assert_eq(rep.loser_name, "P2")
	assert_false(GameState.map_parties.has(b))
	assert_true(GameState.map_parties.has(a))


func test_raid_cooldown_and_save():
	assert_false(GameState.is_raided("x"))
	assert_true(GameState.raid_village("x"))
	assert_true(GameState.is_raided("x"))
	assert_false(GameState.raid_village("x"))
	var d := GameState.to_dict()
	GameState.new_game()
	assert_false(GameState.is_raided("x"))
	GameState.from_dict(d)
	assert_true(GameState.is_raided("x"))
	var old := d.duplicate()
	old.erase("raided_until")
	GameState.from_dict(old)
	assert_false(GameState.is_raided("x"))

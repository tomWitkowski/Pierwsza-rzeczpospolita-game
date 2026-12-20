extends GutTest
## Kariera: zaciąg, żołd, awans, wezwania, lenna, zdobycie miasta, zapis.

var rng := RandomNumberGenerator.new()


func before_each():
	GameState.new_game()
	rng.seed = 5
	GameState.party = { "czeladz": 10 }
	GameState.gold = 1000
	GameState.faction_relations["rp"] = 40


func _enlist() -> void:
	assert_eq(Career.enlist(GameState, "rp", ""), "")


func test_data_consistent():
	var r := Career.ranks()
	assert_eq(r.size(), 7)
	for i in range(1, r.size()):
		assert_gt(int(r[i].merit), int(r[i - 1].merit) - 1)
		assert_true(int(r[i].pay) >= int(r[i - 1].pay))


func test_enlist_requirements():
	GameState.faction_relations["rp"] = 0
	assert_ne(Career.enlist_error(GameState, "rp"), "", "za małe zaufanie")
	GameState.faction_relations["rp"] = 40
	GameState.party = { "czeladz": 2 }
	assert_ne(Career.enlist_error(GameState, "rp"), "", "za mały oddział")
	GameState.party = { "czeladz": 10 }
	assert_ne(Career.enlist_error(GameState, "bandy"), "", "bandy nie przyjmują")
	var g := GameState.gold
	_enlist()
	assert_true(Career.in_service(GameState))
	assert_eq(int(GameState.career.rank), 1)
	assert_eq(GameState.gold, g + int(DataDB.career.enlist.signing_bonus))
	assert_ne(Career.enlist_error(GameState, "rp"), "", "już w służbie")


func test_pay_monthly():
	_enlist()
	var g := GameState.gold
	GameState.day += 31
	var msgs := Career.on_new_day(GameState, rng)
	assert_eq(GameState.gold, g + Career.monthly_pay(1))
	assert_gt(msgs.size(), 0)
	Career.on_new_day(GameState, rng)
	assert_eq(GameState.gold, g + Career.monthly_pay(1), "żołd tylko raz na okres")


func test_promotion_thresholds():
	_enlist()
	Career.add_merit(GameState, int(Career.rank_def(2).merit), "test")
	assert_eq(int(GameState.career.rank), 1, "za mało dni służby")
	GameState.career.service_days = int(Career.rank_def(2).min_days)
	assert_true(Career.promotion_ready(GameState))
	Career.add_merit(GameState, 1)
	assert_eq(int(GameState.career.rank), 2)
	assert_gt(GameState.chronicle_log.size(), 0, "wpis w kronice")
	assert_eq(Career.party_bonus(GameState), int(Career.rank_def(2).party_bonus))
	assert_lt(Career.progress(GameState), 0.5)


func test_promote_emits_signal():
	_enlist()
	var got := []
	var cb := func(rank: int, _n: String): got.append(rank)
	EventBus.career_promoted.connect(cb)
	assert_true(Career.promote(GameState, true))
	EventBus.career_promoted.disconnect(cb)
	assert_eq(got, [2])


func test_summons_expire_costs_merit():
	_enlist()
	GameState.career.merit = 100
	GameState.career.next_summons_day = 0
	var s := Career.issue_summons(GameState, rng)
	assert_false(s.is_empty())
	var rel := GameState.relation("rp")
	GameState.day = int(s.deadline) + 1
	Career.on_new_day(GameState, rng)
	assert_true(GameState.career.summons.is_empty())
	assert_lt(int(GameState.career.merit), 100)
	assert_lt(GameState.relation("rp"), rel)


func test_summons_fulfilled_on_arrival():
	_enlist()
	var s := Career.issue_summons(GameState, rng)
	var g := GameState.gold
	var m := Career.check_arrival(GameState, String(s.loc))
	assert_ne(m, "")
	assert_true(GameState.career.summons.is_empty())
	assert_eq(GameState.gold, g + int(s.reward_gold))
	assert_gt(int(GameState.career.merit), 0)


func test_fief_income_and_upgrades():
	_enlist()
	GameState.career.rank = 5
	assert_true(Career.grant_fief(GameState, "pilawce"))
	assert_false(Career.grant_fief(GameState, "pilawce"))
	var base := Career.fief_income(GameState, "pilawce")
	assert_gt(int(base.gold), 0)
	var g := GameState.gold
	GameState.map_parties = []
	GameState.day += 1
	Career.on_new_day(GameState, rng)
	assert_eq(GameState.gold, g + int(base.gold))
	assert_eq(Career.buy_upgrade(GameState, "pilawce", "karczma"), "")
	assert_gt(int(Career.fief_income(GameState, "pilawce").gold), int(base.gold) - 1)
	assert_eq(Career.upgrade_level(GameState, "pilawce", "karczma"), 1)
	assert_lt(Career.raid_chance(GameState, "pilawce"), 0.2)
	Career.buy_upgrade(GameState, "pilawce", "palisada")
	assert_lt(Career.raid_chance(GameState, "pilawce"), float(DataDB.career.fiefs.raid_chance_per_day))


func test_fief_limit_by_rank():
	_enlist()
	assert_eq(Career.max_fiefs(GameState), int(Career.rank_def(1).max_fiefs))
	assert_true(Career.grant_fief(GameState, "pilawce"))
	assert_false(Career.grant_fief(GameState, "konstantynow"), "limit rangi")


func test_grant_on_town_captured():
	_enlist()
	var r := Career.on_town_captured(GameState, "tarnopol", true)
	assert_true(r.fief)
	assert_true(Career.has_fief(GameState, "tarnopol"))
	assert_gt(int(GameState.career.merit), 0)
	assert_false(Career.on_town_captured(GameState, "brody", false).fief)


func test_town_captured_signal_wired():
	if not EventBus.has_signal("town_captured"):
		return    # sygnał town_captured dodaje moduł oblężeń
	_enlist()
	EventBus.emit_signal("town_captured", "tarnopol", true)
	assert_true(Career.has_fief(GameState, "tarnopol"))


func test_raid_on_fief():
	_enlist()
	Career.grant_fief(GameState, "pilawce")
	var l := DataDB.get_location("pilawce")
	GameState.map_parties = [{ "id": 99, "faction": "bandy", "x": float(l.x), "z": float(l.z), "units": { "rozbojnik": 3 } }]
	var hit := false
	for i in 60:
		GameState.day += 1
		Career.on_new_day(GameState, rng)
		if GameState.day < int(GameState.career.fief_data.pilawce.pause_until):
			hit = true
			break
	assert_true(hit, "napad wstrzymuje dochód")


func test_leave_and_treason():
	_enlist()
	Career.grant_fief(GameState, "pilawce")
	var rel := GameState.relation("rp")
	assert_eq(Career.leave(GameState), "")
	assert_false(Career.in_service(GameState))
	assert_eq(int(GameState.career.rank), 0)
	assert_true(GameState.career.fiefs.is_empty())
	assert_lt(GameState.relation("rp"), rel)
	assert_ne(Career.enlist_error(GameState, "rp"), "", "karencja")
	GameState.day += 100
	_enlist()
	Career.treason(GameState)
	assert_false(Career.in_service(GameState))
	assert_gt(int(GameState.career.ban_until), GameState.day + 50)


func test_battle_merit_and_treason():
	_enlist()
	Career.on_battle(GameState, { "won": true, "enemy_defeated": { "czern": 10 } }, "kozacy")
	assert_gt(int(GameState.career.merit), 0)
	Career.on_battle(GameState, { "won": true, "enemy_defeated": {} }, "rp")
	assert_false(Career.in_service(GameState), "walka z własnymi to zdrada")


func test_muster():
	_enlist()
	var units := Career.muster_units(GameState)
	assert_gt(units.size(), 0)
	var uid: String = units[0]
	var left := Career.muster_left(GameState)
	assert_eq(Career.muster(GameState, uid, 2), "")
	assert_eq(Career.muster_left(GameState), left - 2)
	assert_lt(Career.muster_cost(GameState, uid), int(DataDB.get_unit(uid).recruit_cost))


func test_save_round_trip():
	_enlist()
	Career.grant_fief(GameState, "pilawce")
	Career.buy_upgrade(GameState, "pilawce", "mlyn")
	Career.issue_summons(GameState, rng)
	var d: Dictionary = JSON.parse_string(JSON.stringify(GameState.to_dict()))
	GameState.new_game()
	assert_false(Career.in_service(GameState))
	GameState.from_dict(d)
	assert_true(Career.in_service(GameState))
	assert_eq(GameState.career.fiefs, ["pilawce"])
	assert_eq(Career.upgrade_level(GameState, "pilawce", "mlyn"), 1)
	assert_false(GameState.career.summons.is_empty())
	assert_eq(int(GameState.career.rank), 1)


func test_old_save_defaults():
	var d := GameState.to_dict()
	d.erase("career")
	GameState.from_dict(d)
	assert_false(Career.in_service(GameState))
	assert_eq(int(GameState.career.rank), 0)

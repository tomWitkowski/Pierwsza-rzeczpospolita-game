extends GutTest
## Ekonomia: prowiant, żołd, morale, dezercje, werbunek, targ.

var cfg: Dictionary
var rng: RandomNumberGenerator


func before_each():
	cfg = DataDB.economy()
	rng = RandomNumberGenerator.new()
	rng.seed = 42
	GameState.new_game()


func _state(day: int, gold: int, food: int, morale: int, party: Dictionary) -> Dictionary:
	return { "day": day, "gold": gold, "food": food, "morale": morale, "party": party }


func test_food_need_counts_hero():
	assert_eq(Economy.food_need({ "czeladz": 5 }, cfg), 6)


func test_daily_food_consumed():
	var s := _state(2, 100, 50, 70, { "czeladz": 9 })
	Economy.apply_day(s, DataDB.units, cfg, rng)
	assert_eq(s.food, 40)
	assert_eq(s.morale, 70)


func test_hunger_drops_morale():
	var s := _state(2, 100, 0, 70, { "czeladz": 9 })
	var msgs := Economy.apply_day(s, DataDB.units, cfg, rng)
	assert_eq(s.food, 0)
	assert_lt(s.morale, 70)
	assert_eq(msgs[0].kind, "bad")


func test_paydays_every_seven_days():
	assert_false(Economy.is_payday(1, cfg))
	assert_true(Economy.is_payday(8, cfg))
	assert_true(Economy.is_payday(15, cfg))
	assert_false(Economy.is_payday(9, cfg))
	assert_eq(Economy.days_to_payday(1, cfg), 7)
	assert_eq(Economy.days_to_payday(7, cfg), 1)


func test_wages_paid_on_payday():
	var party := { "czeladz": 4, "pacholek": 2 }
	var due := Economy.weekly_wage(party, DataDB.units)
	assert_eq(due, 4 * 3 + 2 * 7)
	var s := _state(8, 100, 100, 70, party)
	Economy.apply_day(s, DataDB.units, cfg, rng)
	assert_eq(s.gold, 100 - due)
	assert_gt(s.morale, 70)


func test_unpaid_wages_hurt_morale():
	var s := _state(8, 10, 100, 70, { "pacholek": 5 })
	Economy.apply_day(s, DataDB.units, cfg, rng)
	assert_eq(s.gold, 0)
	assert_lt(s.morale, 60)


func test_desertion_only_below_threshold():
	var party := { "czeladz": 50 }
	var s := _state(2, 0, 1000, 80, party)
	Economy.apply_day(s, DataDB.units, cfg, rng)
	assert_eq(party.czeladz, 50)
	s.morale = 0
	Economy.apply_day(s, DataDB.units, cfg, rng)
	assert_lt(Economy.party_size(party), 50)


func test_pool_is_deterministic_and_faction_bound():
	var loc := DataDB.get_location("czehryn")
	var units := DataDB.units_of_faction("kozacy")
	var a := Economy.generate_pool(loc, units, 3, cfg)
	var b := Economy.generate_pool(loc, units, 3, cfg)
	assert_eq(a, b)
	for uid in a:
		assert_eq(DataDB.get_unit(uid).faction, "kozacy")
		assert_lt(int(DataDB.get_unit(uid).tier), 3)


func test_village_pool_only_tier1():
	var loc := DataDB.get_location("pilawce")
	for w in 5:
		for uid in Economy.generate_pool(loc, DataDB.units_of_faction("rp"), w, cfg):
			assert_eq(int(DataDB.get_unit(uid).tier), 1)


func test_better_relation_cheaper():
	var u := DataDB.get_unit("molojec")
	assert_lt(Economy.recruit_cost(u, 50, cfg), Economy.recruit_cost(u, -20, cfg))


func test_recruit_spends_gold_and_respects_limit():
	GameState.gold = 100000
	var pool := GameState.recruit_pool("lwow")
	var uid: String = pool.keys()[0]
	var avail: int = pool[uid]
	var before := GameState.party_size()
	assert_eq(GameState.recruit("lwow", uid, 1), "")
	assert_eq(GameState.party_size(), before + 1)
	assert_eq(int(GameState.recruit_pool("lwow").get(uid, 0)), avail - 1)
	GameState.party["czeladz"] = GameState.party_limit()
	assert_ne(GameState.recruit("lwow", uid, 1), "")


func test_recruit_without_gold_fails():
	GameState.gold = 0
	var uid: String = GameState.recruit_pool("lwow").keys()[0]
	assert_eq(GameState.recruit("lwow", uid, 1), "Brak złota.")


func test_pool_refreshes_weekly():
	var w0 := GameState.recruit_pool("kijow").duplicate()
	GameState.day += 7
	var w1 := GameState.recruit_pool("kijow")
	assert_eq(int(GameState.recruit_pools["kijow"].week), 1)
	assert_true(w0 is Dictionary and w1 is Dictionary)


func test_buy_food():
	GameState.gold = 50
	var price := GameState.food_bundle_price("lwow")
	var f0 := GameState.food
	assert_eq(GameState.buy_food("lwow", 2), "")
	assert_eq(GameState.food, f0 + 20)
	assert_eq(GameState.gold, 50 - price * 2)


func test_tavern_round_cooldown():
	GameState.gold = 500
	GameState.morale = 50
	assert_eq(GameState.buy_round("lwow"), "")
	assert_gt(GameState.morale, 50)
	assert_ne(GameState.buy_round("lwow"), "")
	GameState.day += 3
	assert_eq(GameState.buy_round("lwow"), "")


func test_thirty_days_with_army():
	# Kryterium M2: zwerbuj armię i przeżyj 30 dni bez błędów i bez ujemnych wartości.
	GameState.gold = 2000
	for lid in ["lwow", "zbaraz"]:
		for uid in GameState.recruit_pool(lid).keys():
			GameState.recruit(lid, uid, 99)
	assert_gt(GameState.party_size(), 15)
	for d in 30:
		if GameState.days_of_food() < 3:
			GameState.buy_food("lwow", 5)
		GameState.rest_day()
		assert_true(GameState.gold >= 0 and GameState.food >= 0)
		assert_between(GameState.morale, 0, 100)
		for uid in GameState.party:
			assert_gt(int(GameState.party[uid]), 0)
	assert_eq(GameState.day, 31)
	assert_gt(GameState.party_size(), 0)


func test_save_migrates_from_v1():
	var v1 := { "format_version": 1, "state": { "day": 5, "gold": 10, "food": 3.0, "party": {} } }
	var st := SaveFormat.unwrap(v1)
	assert_eq(st.morale, 70)
	GameState.from_dict(st)
	assert_eq(GameState.day, 5)
	assert_eq(GameState.morale, 70)


func test_state_roundtrip_keeps_pools():
	GameState.recruit_pool("kijow")
	var d: Dictionary = JSON.parse_string(JSON.stringify(GameState.to_dict()))
	GameState.recruit_pools = {}
	GameState.from_dict(d)
	assert_true(GameState.recruit_pools.has("kijow"))


func test_guard_pay_scales_and_caps():
	var cfg := DataDB.economy()
	var small := Economy.guard_pay({ "czeladz": 4 }, DataDB.units, "city", cfg)
	assert_eq(small, int(floor(4 * float(cfg.guard_pay_per_tier))))
	var big := Economy.guard_pay({ "czeladz": 500 }, DataDB.units, "village", cfg)
	assert_eq(big, int(cfg.guard_pay_max.village))
	assert_eq(Economy.guard_pay({}, DataDB.units, "town", cfg), 0)


func test_thirty_days_on_start_money():
	# Bez dodatkowego złota: werbunek w Lwowie, potem straż i zakupy jedzenia.
	for uid in GameState.recruit_pool("lwow").keys():
		GameState.recruit("lwow", uid, 99)
	var size := GameState.party_size()
	for d in 30:
		if GameState.days_of_food() < 2:
			GameState.buy_food("lwow", 3)
		GameState.guard_duty("lwow")
	assert_eq(GameState.day, 31)
	assert_gt(GameState.morale, int(DataDB.economy().desertion_morale_threshold))
	assert_eq(GameState.party_size(), size)

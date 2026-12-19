extends GutTest
## Kupiectwo: ceny, presja, regeneracja, pojemność wozów, zysk z trasy, zapis.

var cfg: Dictionary


func before_each():
	cfg = DataDB.goods_cfg
	GameState.new_game()


func _loc(id: String) -> Dictionary:
	return DataDB.get_location(id)


func test_data_loaded():
	assert_eq(cfg.goods.size(), 12)
	assert_gt(Trade.price(cfg, "zboze", _loc("lwow"), 0, 1), 0.0)


func test_buying_raises_selling_lowers_price():
	var l := _loc("lwow")
	var p0 := Trade.price(cfg, "sol", l, 0, 5)
	assert_gt(Trade.price(cfg, "sol", l, 10, 5), p0)
	assert_lt(Trade.price(cfg, "sol", l, -10, 5), p0)


func test_repeated_sale_drops_price():
	var l := _loc("kaffa")
	var first := Trade.sell_total(cfg, "zboze", l, 0, 1, 5, 0, 0.0)
	var after := Trade.sell_total(cfg, "zboze", l, -20, 1, 5, 0, 0.0)
	assert_lt(after, first)
	assert_lt(Trade.sell_total(cfg, "zboze", l, 0, 10, 5, 0, 0.0), first * 10)


func test_spread_buy_above_sell():
	var l := _loc("lwow")
	assert_gt(Trade.buy_total(cfg, "wino", l, 0, 1, 3, 0, 0.0), Trade.sell_total(cfg, "wino", l, 0, 1, 3, 0, 0.0))


func test_recovery_toward_zero():
	var m := { "lwow": { "sol": 20, "wino": -3 } }
	Trade.recover(m, cfg)
	assert_lt(int(m.lwow.sol), 20)
	assert_gt(int(m.lwow.sol), 0)
	assert_eq(int(m.lwow.wino), -2)
	for i in 100:
		Trade.recover(m, cfg)
	assert_true(m.is_empty())


func test_capacity_limit():
	GameState.gold = 100000
	var free := GameState.cargo_free_for("bydlo")
	assert_gt(free, 0)
	assert_eq(GameState.trade_buy("lwow", "bydlo", free + 1), "Brak miejsca na wozach.")
	assert_eq(GameState.trade_buy("lwow", "bydlo", free), "")
	assert_eq(GameState.cargo_free_for("bydlo"), 0)


func test_round_trip_profit_between_producer_and_consumer():
	# jedwab: tanio w Kaffie, drogo w Lwowie? (sprawdzamy przez wszystkie towary: musi istnieć zysk)
	var found := false
	for g in cfg.goods:
		var cheap := Trade.buy_total(cfg, g.id, _loc("kaffa"), 0, 10, 10, 0, 0.0)
		var rich := Trade.sell_total(cfg, g.id, _loc("kijow"), 0, 10, 10, 0, 0.0)
		if rich > cheap:
			found = true
	assert_true(found)
	var silk_buy := Trade.buy_total(cfg, "jedwab", _loc("kaffa"), 0, 10, 10, 0, 0.0)
	var silk_sell := Trade.sell_total(cfg, "jedwab", _loc("lwow"), 0, 10, 10, 0, 0.0)
	assert_gt(silk_sell, silk_buy)
	var grain_buy := Trade.buy_total(cfg, "zboze", _loc("kumejki"), 0, 10, 10, 0, 0.0)
	var grain_sell := Trade.sell_total(cfg, "zboze", _loc("sicz"), 0, 10, 10, 0, 0.0)
	assert_gt(grain_sell, grain_buy)


func test_buy_sell_moves_gold_cargo_and_memory():
	GameState.gold = 1000
	assert_eq(GameState.trade_buy("kumejki", "zboze", 5), "")
	assert_lt(GameState.gold, 1000)
	assert_eq(int(GameState.cargo.zboze), 5)
	assert_eq(GameState.trade_pressure("kumejki", "zboze"), 5)
	assert_eq(GameState.trade_sell("sicz", "zboze", 6), "Nie masz tyle towaru.")
	assert_eq(GameState.trade_sell("sicz", "zboze", 5), "")
	assert_false(GameState.cargo.has("zboze"))
	assert_false(GameState.best_known_sell("zboze", "kumejki").is_empty())


func test_not_enough_gold():
	GameState.gold = 1
	assert_eq(GameState.trade_buy("lwow", "zboze", 1), "Brak złota.")


func test_save_roundtrip_and_old_save():
	GameState.gold = 1000
	GameState.trade_buy("kumejki", "miod", 3)
	var d := GameState.to_dict()
	GameState.new_game()
	GameState.from_dict(JSON.parse_string(JSON.stringify(d)))
	assert_eq(int(GameState.cargo.miod), 3)
	assert_eq(GameState.trade_pressure("kumejki", "miod"), 3)
	assert_false(GameState.price_memory.is_empty())
	d.erase("cargo")
	d.erase("market_pressure")
	d.erase("price_memory")
	GameState.from_dict(d)
	assert_true(GameState.cargo.is_empty())
	assert_true(GameState.market_pressure.is_empty())


func test_no_same_town_arbitrage_even_with_max_discount():
	var l := _loc("lwow")
	assert_gt(Trade.buy_total(cfg, "sol", l, 0, 1, 3, 100, 0.5), Trade.sell_total(cfg, "sol", l, 0, 1, 3, 100, 0.5))

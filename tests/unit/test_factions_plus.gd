extends GutTest
## Nowe oddziały frakcji, silniejsze bandy (min_day) i zdarzenia świata (bunt chłopów itd.).

const NEW_UNITS := ["towarzysz_husarski", "dragon", "rajtar", "piechota_wegierska", "arkebuzer",
	"kozak_zaporoski", "samopalnik", "serdiuk", "bej_tatarski", "nogaj", "pikinier_moskiewski",
	"rejtar_moskiewski", "strzelec_carski", "zbojnik", "banita_konny", "watazka",
	"chlop_buntownik", "przywodca_buntu", "dunski_gwardzista", "dunski_rajtar"]

var rng := RandomNumberGenerator.new()


func before_each():
	GameState.new_game()
	rng.seed = 1648


func _event(id: String) -> Dictionary:
	for e in DataDB.world_events.events:
		if e.id == id:
			return e
	return {}


func _cfg() -> Dictionary:
	return DataDB.world_events.config


func test_new_units_exist_and_validate():
	for id in NEW_UNITS:
		assert_true(DataDB.units.has(id), id)
	assert_eq(DataDB.errors.size(), 0, str(DataDB.errors))
	assert_eq(DataValidator.validate(DataDB.factions, DataDB.units, DataDB.locations, DataDB.balance).size(), 0)
	assert_eq(DataValidator.validate_battle(DataDB.battle, DataDB.units, DataDB.factions).size(), 0)
	assert_eq(WorldEvents.validate(DataDB.world_events, DataDB.units, DataDB.factions).size(), 0)


func test_upgrade_chains_raise_tier():
	for id in NEW_UNITS:
		var u: Dictionary = DataDB.get_unit(id)
		var up := String(u.upgrades_to)
		if up != "":
			assert_true(DataDB.units.has(up), id)
			assert_gt(int(DataDB.get_unit(up).tier), int(u.tier), id)
			assert_eq(DataDB.get_unit(up).faction, u.faction, id)
			assert_gt(int(u.xp_to_upgrade), 0, id)
	assert_eq(DataDB.get_unit("husarz").upgrades_to, "towarzysz_husarski")
	assert_eq(DataDB.get_unit("dragon").upgrades_to, "rajtar")


func test_cities_and_forts_offer_tier3():
	var cfg: Dictionary = DataDB.economy()
	assert_eq(int(cfg.pool.city.max_tier), 3)
	assert_eq(int(cfg.pool.village.max_tier), 1)
	var loc := DataDB.get_location("lwow")
	var seen3 := false
	for w in 60:
		for uid in Economy.generate_pool(loc, DataDB.units_of_faction("rp"), w, cfg):
			if int(DataDB.get_unit(uid).tier) == 3:
				seen3 = true
			assert_lt(int(DataDB.get_unit(uid).tier), 4)
	assert_true(seen3, "w mieście powinien trafić się rekrut 3. poziomu")


func test_template_min_day_respected():
	var tpls: Array = DataDB.battle.map_parties.templates
	var strong := ["Kompania zbójnicka", "Watażka i jego ludzie", "Banici konni"]
	for i in 200:
		assert_false(String(MapAI.pick_template(tpls, rng, 2).name) in strong)
	var seen := {}
	for i in 600:
		seen[MapAI.pick_template(tpls, rng, 40).name] = true
	for n in strong:
		assert_true(seen.has(n), n)


func test_revolt_spawns_near_village():
	GameState.day = 10
	var r := WorldEvents.apply(GameState, _event("bunt_chlopow"), _cfg(), rng, DataDB.locations)
	assert_false(r.is_empty())
	var p: Dictionary = GameState.map_parties.back()
	assert_true(bool(p.revolt))
	assert_true(p.units.has("chlop_buntownik"))
	assert_eq(p.faction, "bandy")
	var v := DataDB.get_location(String(r.loc))
	assert_eq(v.type, "village")
	assert_lt(Vector2(p.x, p.z).distance_to(Vector2(v.x, v.z)), 2.0)
	assert_true(GameState.parties_dirty)
	# drugi bunt naraz nie wybucha
	assert_true(WorldEvents.apply(GameState, _event("bunt_chlopow"), _cfg(), rng, DataDB.locations).is_empty())


func test_revolt_can_march_on_town():
	GameState.day = 10
	var ev := _event("bunt_chlopow").duplicate()
	ev["march_chance"] = 1.0
	ev["max_target_distance"] = 500.0
	var r := WorldEvents.apply(GameState, ev, _cfg(), rng, DataDB.locations)
	var p: Dictionary = GameState.map_parties.back()
	assert_eq(p.state, "march")
	assert_eq(DataDB.get_location(String(p.goal)).type, "town")
	assert_true(r.toast.contains(DataDB.get_location(String(p.goal)).name))


func test_step_day_fires_with_seed():
	GameState.day = 12
	var cfg: Dictionary = DataDB.world_events.duplicate(true)
	cfg.config.chance = 1.0
	var fired := 0
	for d in 40:
		GameState.day = 12 + d * 4
		fired += WorldEvents.step_day(GameState, cfg, rng, DataDB.locations).size()
	assert_gt(fired, 5)
	# cooldown: ten sam rodzaj nie powtarza się przed upływem cooldown_days
	assert_true(GameState.world_state.has("last"))


func test_step_day_respects_start_and_interval():
	var cfg: Dictionary = DataDB.world_events.duplicate(true)
	cfg.config.chance = 1.0
	GameState.day = 1
	assert_eq(WorldEvents.step_day(GameState, cfg, rng, DataDB.locations).size(), 0)
	GameState.day = 20
	assert_eq(WorldEvents.step_day(GameState, cfg, rng, DataDB.locations).size(), 1)
	GameState.day = 21
	assert_eq(WorldEvents.step_day(GameState, cfg, rng, DataDB.locations).size(), 0, "za wcześnie na kolejne losowanie")


func test_fair_cheapens_and_expires():
	GameState.day = 10
	var r := WorldEvents.apply(GameState, _event("jarmark"), _cfg(), rng, DataDB.locations)
	var id := String(r.loc)
	var before := Trade.buy_total(DataDB.goods_cfg, "sol", DataDB.get_location(id), 0, 5, 10, 0, 0.0)
	var cfg := WorldEvents.goods_cfg_for(DataDB.goods_cfg, GameState.world_state, id, 10)
	var after := Trade.buy_total(cfg, "sol", DataDB.get_location(id), 0, 5, 10, 0, 0.0)
	assert_lt(after, before)
	assert_lt(WorldEvents.food_mult(GameState.world_state, id, 10), 1.0)
	var later := WorldEvents.goods_cfg_for(DataDB.goods_cfg, GameState.world_state, id, 40)
	assert_eq(later, DataDB.goods_cfg)
	assert_eq(WorldEvents.food_mult(GameState.world_state, id, 40), 1.0)


func test_cattle_plague_raises_prices():
	GameState.day = 10
	var r := WorldEvents.apply(GameState, _event("zaraza_bydla"), _cfg(), rng, DataDB.locations)
	assert_false(r.is_empty())
	var hit: Array = GameState.world_state.mods.keys()
	assert_gt(hit.size(), 0)
	var id: String = hit[0]
	assert_gt(WorldEvents.food_mult(GameState.world_state, id, 10), 1.0)
	var base := Trade.buy_total(DataDB.goods_cfg, "bydlo", DataDB.get_location(id), 0, 3, 10, 0, 0.0)
	var cfg := WorldEvents.goods_cfg_for(DataDB.goods_cfg, GameState.world_state, id, 10)
	assert_gt(Trade.buy_total(cfg, "bydlo", DataDB.get_location(id), 0, 3, 10, 0, 0.0), base)
	# GameState używa tego samego mnożnika
	GameState.world_state.mods[id].until = 100
	assert_gt(GameState.food_bundle_price(id), 0)


func test_fire_empties_recruit_pool():
	GameState.day = 10
	var r := WorldEvents.apply(GameState, _event("pozar_miasta"), _cfg(), rng, DataDB.locations)
	var id := String(r.loc)
	assert_true(WorldEvents.pool_blocked(GameState.world_state, id, 10))
	assert_true(GameState.recruit_pool(id).is_empty())
	assert_false(WorldEvents.pool_blocked(GameState.world_state, id, 60))


func test_desertion_and_raid_spawn_parties():
	GameState.day = 15
	var n := GameState.map_parties.size()
	var a := WorldEvents.apply(GameState, _event("dezercja_koronna"), _cfg(), rng, DataDB.locations)
	assert_false(a.is_empty())
	assert_eq(GameState.map_parties.back().faction, "bandy")
	var b := WorldEvents.apply(GameState, _event("najazd_czambulu"), _cfg(), rng, DataDB.locations)
	assert_false(b.is_empty())
	assert_eq(GameState.map_parties.back().faction, "tatarzy")
	assert_eq(GameState.map_parties.size(), n + 2)
	assert_true(GameState.is_raided(String(b.loc)))


func test_world_state_save_roundtrip():
	GameState.day = 10
	WorldEvents.apply(GameState, _event("jarmark"), _cfg(), rng, DataDB.locations)
	WorldEvents.apply(GameState, _event("bunt_chlopow"), _cfg(), rng, DataDB.locations)
	GameState.world_state["last"] = { "jarmark": 10 }
	var text := JSON.stringify(SaveFormat.wrap(GameState.to_dict(), 0))
	var mods: Dictionary = GameState.world_state.mods.duplicate(true)
	GameState.new_game()
	assert_true(GameState.world_state.is_empty())
	GameState.from_dict(SaveFormat.unwrap(JSON.parse_string(text)))
	assert_eq(GameState.world_state.mods.keys(), mods.keys())
	var id: String = mods.keys()[0]
	assert_eq(int(GameState.world_state.mods[id].until), int(mods[id].until))
	assert_true(bool(GameState.map_parties.back().revolt))
	# stary zapis bez world_state
	var d := GameState.to_dict()
	d.erase("world_state")
	GameState.from_dict(d)
	assert_true(GameState.world_state.is_empty())

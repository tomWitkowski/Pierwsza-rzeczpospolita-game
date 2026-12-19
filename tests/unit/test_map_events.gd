extends GutTest
## Zdarzenia losowe na mapie: dane, wybór wg warunków i cooldownów, skutki.

var rng := RandomNumberGenerator.new()
var cfg: Dictionary
var events: Array


func before_each():
	rng.seed = 11
	cfg = DataDB.map_events.get("config", {})
	events = DataDB.map_events.get("events", [])


func _ctx(over := {}) -> Dictionary:
	var c := {
		"x": 20.0, "z": 10.0, "hours": 12.0, "day": 10, "now_hours": 500.0,
		"gold": 200, "food": 40, "fame": 10, "party_size": 20, "wounded": 0,
		"near_faction_id": "rp", "near_type_id": "village", "near_distance": 3.0,
		"night": false, "terrain": "forest", "near_river": false,
	}
	c.merge(over, true)
	return c


func _state() -> Dictionary:
	return {
		"gold": 100, "food": 20, "morale": 50, "fame": 5,
		"party": { "czeladz": 6, "pacholek": 4 }, "wounded": {}, "relations": { "rp": 10, "tatarzy": 0 },
		"hero": Hero.new_hero(DataDB.hero), "party_limit": 100, "faction_names": {},
	}


func test_data_validates():
	var errs := MapEvents.validate(DataDB.map_events, DataDB.units, DataDB.factions, DataDB.items)
	assert_eq(errs.size(), 0, "\n".join(errs))
	assert_true(events.size() >= 20)


func test_pick_respects_conditions():
	var ev: Dictionary = MapEvents.pick(events, _ctx({ "near_type_id": "city", "near_faction_id": "moskwa", "day": 1 }), rng, {}, "", cfg)
	for i in 50:
		var e := MapEvents.pick(events, _ctx({ "near_faction_id": "moskwa", "near_type_id": "city", "day": 1, "terrain": "steppe" }), rng, {}, "", cfg)
		if not e.is_empty():
			assert_true(MapEvents.conditions_met(e, _ctx({ "near_faction_id": "moskwa", "near_type_id": "city", "day": 1, "terrain": "steppe" }), cfg))
	assert_true(ev.is_empty() or ev.has("id"))
	# wilki tylko nocą w lesie
	var wolves: Dictionary = events.filter(func(e): return e.id == "wilki_w_nocy")[0]
	assert_false(MapEvents.conditions_met(wolves, _ctx({ "night": false }), cfg))
	assert_true(MapEvents.conditions_met(wolves, _ctx({ "night": true }), cfg))
	assert_false(MapEvents.conditions_met(wolves, _ctx({ "night": true, "terrain": "steppe" }), cfg))
	var storm: Dictionary = events.filter(func(e): return e.id == "burza_na_przeprawie")[0]
	assert_false(MapEvents.conditions_met(storm, _ctx(), cfg))
	assert_true(MapEvents.conditions_met(storm, _ctx({ "near_river": true }), cfg))


func test_cooldown_and_not_twice_in_a_row():
	var ctx := _ctx()
	var seen := {}
	var last := ""
	for i in 30:
		var e := MapEvents.pick(events, ctx, rng, seen, last, cfg)
		if e.is_empty():
			break
		assert_ne(String(e.id), last, "ten sam z rzędu")
		assert_false(seen.has(e.id), "cooldown nie działa: " + String(e.id))
		seen[e.id] = ctx.now_hours
		last = e.id
	# po długim czasie zdarzenia wracają
	ctx.now_hours = 5000.0
	assert_false(MapEvents.pick(events, ctx, rng, seen, "", cfg).is_empty())


func test_apply_stats_and_relation():
	var st := _state()
	var out := { "text": "x", "gold": -30, "food": 5, "morale": 70, "fame": 2, "relation": { "rp": 5 } }
	var rep := MapEvents.apply(out, st, rng, DataDB.units, DataDB.items, DataDB.hero)
	assert_eq(st.gold, 70)
	assert_eq(st.food, 25)
	assert_eq(st.morale, 100, "morale ograniczone do 100")
	assert_eq(st.fame, 7)
	assert_eq(st.relations.rp, 15)
	assert_eq(rep.text, "x")
	var out2 := { "text": "y", "gold": -500 }
	MapEvents.apply(out2, st, rng, DataDB.units, DataDB.items, DataDB.hero)
	assert_eq(st.gold, 0, "złoto nie spada poniżej zera")


func test_apply_men():
	var st := _state()
	MapEvents.apply({ "text": "j", "join": { "czeladz": 3 } }, st, rng, DataDB.units, DataDB.items, DataDB.hero)
	assert_eq(st.party.czeladz, 9)
	st.party_limit = 15
	MapEvents.apply({ "text": "j", "join": { "czeladz": 5 } }, st, rng, DataDB.units, DataDB.items, DataDB.hero)
	assert_eq(Economy.party_size(st.party), 15, "limit oddziału")
	MapEvents.apply({ "text": "w", "wound": 3 }, st, rng, DataDB.units, DataDB.items, DataDB.hero)
	assert_eq(Economy.party_size(st.party), 12)
	var w := 0
	for u in st.wounded:
		w += int(st.wounded[u])
	assert_eq(w, 3)
	MapEvents.apply({ "text": "h", "heal": 2 }, st, rng, DataDB.units, DataDB.items, DataDB.hero)
	assert_eq(Economy.party_size(st.party), 14)
	MapEvents.apply({ "text": "l", "lose": 2 }, st, rng, DataDB.units, DataDB.items, DataDB.hero)
	assert_eq(Economy.party_size(st.party), 12)


func test_apply_xp_item_battle():
	var st := _state()
	var rep := MapEvents.apply({ "text": "i", "hero_xp": 30, "item": "szabla_1", "battle": { "name": "X", "faction": "bandy", "units": { "rozbojnik": [2, 2] } } }, st, rng, DataDB.units, DataDB.items, DataDB.hero)
	assert_true(int(st.hero.xp) >= 30 or int(st.hero.level) > 1)
	assert_true(st.hero.inventory.has("szabla_1"))
	assert_eq(rep.battle.name, "X")


func test_resolve_roll_probability():
	var ch := { "roll": { "chance": 0.6, "win": { "text": "a" }, "lose": { "text": "b" } } }
	var hero := Hero.new_hero(DataDB.hero)
	var wins := 0
	for i in 1000:
		if MapEvents.resolve(ch, hero, rng).success:
			wins += 1
	assert_between(wins, 540, 660)
	var ch2 := { "roll": { "chance": 0.4, "bonus_attr": { "attr": "sila", "per": 0.1 }, "win": { "text": "a" }, "lose": { "text": "b" } } }
	hero.attributes.sila = 3
	assert_almost_eq(MapEvents.success_chance(ch2, hero), 0.7, 0.001)


func test_choice_availability():
	var ch := { "requires": { "gold": 50 } }
	assert_true(MapEvents.choice_available(ch, { "gold": 50, "food": 0 }))
	assert_false(MapEvents.choice_available(ch, { "gold": 49, "food": 0 }))


func test_save_roundtrip():
	GameState.new_game()
	GameState.event_seen = { "kurhan": 123.5 }
	GameState.event_last = "kurhan"
	GameState.event_hours = 2.5
	var d := GameState.to_dict()
	GameState.event_seen = {}
	GameState.from_dict(d)
	assert_eq(GameState.event_seen.kurhan, 123.5)
	assert_eq(GameState.event_last, "kurhan")
	var old := d.duplicate()
	old.erase("event_seen")
	GameState.from_dict(old)
	assert_eq(GameState.event_seen.size(), 0)


func test_river_distance():
	var rivers := [{ "points": PackedVector2Array([Vector2(0, 0), Vector2(10, 0)]) }]
	assert_almost_eq(MapEvents.river_distance(Vector2(5, 2), rivers), 2.0, 0.001)

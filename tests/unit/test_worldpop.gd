extends GutTest
## Więcej oddziałów frakcji na mapie i twierdze z mocniejszą obroną.

func _tpls() -> Array:
	return DataDB.battle.map_parties.templates


func test_templates_cover_all_factions():
	var seen := {}
	for t in _tpls():
		if t.has("spawn_faction"):
			seen[t.spawn_faction] = true
	for f in ["rp", "kozacy", "tatarzy", "moskwa", "prusy", "dania"]:
		assert_true(seen.has(f), "brak szablonu frakcji %s" % f)


func test_templates_valid():
	for t in _tpls():
		assert_true(DataDB.factions.has(t.faction), t.name)
		for uid in t.units:
			assert_true(DataDB.units.has(uid), "%s: %s" % [t.name, uid])
			assert_true(DataDB.units[uid].faction == t.faction or t.faction == "bandy", "%s: obca jednostka %s" % [t.name, uid])
	assert_true(int(DataDB.battle.map_parties.max_parties) <= 40)
	assert_true(int(DataDB.battle.map_parties.initial_parties) <= int(DataDB.battle.map_parties.max_parties))


func test_fortress_overrides_garrison():
	var c: Dictionary = SiegeRules.cfg()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var st := SiegeRules.start("kamieniec", "town", "rp", 1, c, rng)
	assert_true(int(st.garrison) >= 90)
	assert_gt(float(st.food), float(c.garrison.town.food_days))
	var plain := SiegeRules.start("bar", "town", "rp", 1, c, rng)
	assert_true(int(plain.garrison) <= 50)


func test_fortress_garrison_higher_tier():
	var c: Dictionary = SiegeRules.cfg()
	var avg := func(u: Dictionary) -> float:
		var s := 0.0
		var n := 0
		for k in u:
			s += float(DataDB.units[k].tier) * float(u[k])
			n += int(u[k])
		return s / maxf(n, 1)
	var plain: Dictionary = SiegeRules.garrison_units(100, "rp", c)
	var fort: Dictionary = SiegeRules.garrison_units(100, "rp", c, "gdansk")
	assert_gt(float(avg.call(fort)), float(avg.call(plain)))
	var total := 0
	for k in fort:
		total += int(fort[k])
	assert_eq(total, 100)


func test_fortress_layout_has_more_towers_and_hp():
	var c: Dictionary = SiegeRules.cfg()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var base := SiegeLayout.build({ "type": "town", "walls": "stone", "attacker": "player", "loc_id": "bar" }, c, rng)
	var fort := SiegeLayout.build({ "type": "town", "walls": "stone", "attacker": "player", "loc_id": "kamieniec" }, c, rng)
	assert_gt(fort.towers.size(), base.towers.size())
	assert_gt(float(fort.walls[0].thick), float(base.walls[0].thick))
	var hp := func(l: Dictionary) -> float: return float(l.walls[int(l.gate_id)].hp)
	assert_gt(float(hp.call(fort)), float(hp.call(base)))


func test_fortress_ids_exist():
	for id in DataDB.sieges.fortresses:
		if id.begins_with("_"):
			continue
		assert_true(DataDB.locations.has(id), id)
		assert_gt(SiegeRules.defence_level(id), 0)
	assert_eq(SiegeRules.defence_title("bar"), "")

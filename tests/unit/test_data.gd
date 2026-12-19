extends GutTest
## Dane z res://data/ muszą się wczytać i być spójne.


func test_data_loads_without_errors():
	assert_true(DataDB.load_all(), "błędy: %s" % ", ".join(DataDB.errors))


func test_all_factions_present():
	for id in ["rp", "kozacy", "tatarzy", "moskwa", "bandy"]:
		assert_false(DataDB.get_faction(id).is_empty(), "brak frakcji " + id)


func test_every_faction_has_units():
	for id in DataDB.factions:
		assert_gt(DataDB.units_of_faction(id).size(), 0, "frakcja bez jednostek: " + id)


func test_upgrade_lines_from_design():
	assert_eq(DataDB.get_unit("czeladz").upgrades_to, "piechota_lanowa")
	assert_eq(DataDB.get_unit("piechota_lanowa").upgrades_to, "muszkieter")
	assert_eq(DataDB.get_unit("pacholek").upgrades_to, "pancerny")
	assert_eq(DataDB.get_unit("pancerny").upgrades_to, "husarz")
	assert_eq(DataDB.get_unit("czern").upgrades_to, "molojec")
	assert_eq(DataDB.get_unit("ordyniec").upgrades_to, "lucznik_konny")


func test_twelve_to_fifteen_locations():
	assert_between(DataDB.locations.size(), 12, 15)


func test_validator_catches_broken_upgrade():
	var units := DataDB.units.duplicate(true)
	units["a"] = _unit("a", 1, "nieistnieje")
	var errs := DataValidator.validate(DataDB.factions, units, DataDB.locations, DataDB.balance)
	assert_eq(errs.size(), 1)


func test_validator_catches_unknown_faction():
	var units := DataDB.units.duplicate(true)
	units["a"] = _unit("a", 1, "")
	units.a.faction = "wenecja"
	var errs := DataValidator.validate(DataDB.factions, units, DataDB.locations, DataDB.balance)
	assert_eq(errs.size(), 1)


func _unit(id: String, tier: int, up: String) -> Dictionary:
	return { "id": id, "name": id, "faction": "rp", "tier": tier, "hp": 1, "attack": 1,
		"defense": 1, "speed": 1.0, "range": 1.0, "reload": 1.0, "mounted": false,
		"recruit_cost": 1, "weekly_wage": 1, "xp_to_upgrade": 0, "upgrades_to": up }

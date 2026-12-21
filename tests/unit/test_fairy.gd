extends GutTest
## Królestwo Zaklętej Puszczy (basn): frakcja, jednostki, szablony armii, start wojny.

class Gs extends RefCounted:
	var location_owner := {}
	var map_parties := []
	var sieges := {}
	var day := 100
	var next_party_id := 1
	var current_location := ""

const OWN := ["elf_zwiadowca", "elf_lucznik", "krasnolud_topornik", "krasnolud_mlotnik", "krasnolud_kusznik", "jezdziec_jelenia", "rycerz_niedzwiedzia", "smok_basni", "elf_zaklinacz"]
var rng := RandomNumberGenerator.new()


func before_each():
	rng.seed = 7
	DataDB.load_all()


func test_faction_and_units():
	assert_true(DataDB.factions.has("basn"))
	assert_true(int(DataDB.get_faction("basn").player_relation) <= -15)
	assert_true(MapAI.are_enemies("basn", "rp", DataDB.factions))
	for id in OWN:
		assert_true(DataDB.units.has(id), id)
		assert_eq(DataDB.units[id].faction, "basn")
		assert_true(Hints.codex().get("units", {}).has(id), "kodeks " + id)
	assert_true(Hints.codex().get("factions", {}).has("basn"))
	assert_gt(float(DataDB.units.elf_lucznik.accuracy_bonus), 0.0)
	assert_true(MonsterModels.is_monster("smok_basni"))


func test_templates_use_known_units_and_horde_size():
	for key in Fairy.cfg().templates:
		for uid in Fairy.cfg().templates[key].units:
			assert_true(DataDB.units.has(uid), uid)
	for t in Fairy.cfg().war.templates:
		assert_true(Fairy.cfg().templates.has(t.id))
	var big := Fairy.make_army("basn_horda", 1, Vector2.ZERO, "wroclaw", rng)
	assert_gt(MapAI.size_of(big), 100)
	assert_true(Fairy.cfg().war.max_armies > 2)


func test_inactive_before_start_and_template_gating():
	var gs := Gs.new()
	gs.day = 10
	for i in 100:
		assert_true(Fairy.launch(gs, rng).is_empty())
	for i in 30:
		assert_true(Fairy.pick_template(10, rng) in ["basn_zwiad", "basn_zastep"])


func test_launch_targets_polish_town_when_places_exist():
	var held: Array = Fairy.places(Gs.new())
	if held.is_empty():
		assert_true(true)   # brak grodów basn: czeka na agenta geo
		return
	var gs := Gs.new()
	var found := false
	for i in 300:
		var r := Fairy.launch(gs, rng)
		if not r.is_empty():
			found = true
			assert_eq(r.army.faction, "basn")
			break
	assert_true(found)

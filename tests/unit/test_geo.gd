extends GutTest
## Geografia: stałe twierdze orków i roju, nowe miejsca, powrót twierdzy po terminie.

class Gs extends RefCounted:
	var location_owner := {}
	var strongholds := { "down": {}, "lost": {} }
	var map_parties := []
	var recruit_pools := {}
	var sieges := {}
	var infection := {}
	var day := 10


func before_each():
	DataDB.load_all()


func test_strongholds_exist():
	assert_eq(Strongholds.ids_of("orkowie").size(), 5)
	assert_eq(Strongholds.ids_of("pomiot").size(), 4)
	for id in Strongholds.all_ids():
		assert_true(DataDB.locations.has(id), id)
	assert_eq(DataDB.get_location("kamienny_kiel").faction, "orkowie")
	assert_eq(DataDB.get_location("wyleg_zalewu").type, "nest")


func test_defeat_makes_down_then_awake():
	var gs := Gs.new()
	var r := Strongholds.on_defeated(gs, "zgrzytnik")
	assert_true(Strongholds.is_down(gs, "zgrzytnik"))
	assert_gt(int(r.until), gs.day)
	gs.day = int(r.until)
	Strongholds.step_day(gs)
	assert_false(Strongholds.is_down(gs, "zgrzytnik"))


func test_captured_stronghold_returns():
	var gs := Gs.new()
	gs.location_owner["krwawy_zleb"] = "rp"
	Strongholds.step_day(gs)
	assert_true(gs.strongholds.lost.has("krwawy_zleb"))
	gs.day = int(gs.strongholds.lost["krwawy_zleb"])
	var ev := Strongholds.step_day(gs)
	assert_false(gs.location_owner.has("krwawy_zleb"))
	assert_eq(ev.size(), 1)


func test_new_places():
	for id in ["hamburg", "drezno", "zlotolist", "twer", "pskow", "tylza", "ostroda"]:
		assert_true(DataDB.locations.has(id), id)
	assert_eq(DataDB.get_location("zlotolist").faction, "basn")

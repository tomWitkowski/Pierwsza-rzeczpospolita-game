extends GutTest
## Księga (data/codex.json) i jednorazowe podpowiedzi (logic/Hints.gd).

var _backup := {}


func before_each():
	_backup = { "seen": Settings.get_value("hints_seen", []), "on": Settings.get_value("hints_enabled", true) }
	Hints.reset()
	Hints.set_enabled(true)


func after_each():
	Settings.set_value("hints_seen", _backup.seen)
	Settings.set_value("hints_enabled", _backup.on)


func test_codex_covers_units():
	var texts: Dictionary = Hints.codex().get("units", {})
	for id in DataDB.units:
		assert_true(texts.has(id) and String(texts[id]) != "", "brak opisu jednostki " + id)


func test_codex_covers_locations_and_factions():
	var texts: Dictionary = Hints.codex().get("locations", {})
	for id in DataDB.locations:
		assert_true(texts.has(id) and String(texts[id]) != "", "brak opisu miejsca " + id)
	for id in DataDB.factions:
		assert_true(Hints.codex().get("factions", {}).has(id), "brak opisu frakcji " + id)


func test_hints_have_texts():
	for id in Hints.IDS:
		assert_eq(Hints.codex().hints[id].size(), 2, id)


func test_hint_marks_seen_once():
	assert_true(Hints.should_show("map"))
	assert_eq(Hints.take("map").size(), 2)
	assert_true(Hints.is_seen("map"))
	assert_eq(Hints.take("map").size(), 0)


func test_hints_respect_setting():
	Hints.set_enabled(false)
	assert_false(Hints.should_show("town"))
	assert_eq(Hints.take("town").size(), 0)
	assert_false(Hints.is_seen("town"))
	Hints.set_enabled(true)
	Hints.take("town")
	Hints.reset()
	assert_true(Hints.should_show("town"))

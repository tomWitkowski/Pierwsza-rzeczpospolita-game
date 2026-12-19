extends GutTest
## Format zapisu i przenoszenie stanu gry.


func test_wrap_unwrap_roundtrip():
	var state := { "gold": 123 }
	assert_eq(SaveFormat.unwrap(SaveFormat.wrap(state, 0)), state)


func test_newer_format_is_rejected():
	var data := SaveFormat.wrap({ "gold": 1 }, 0)
	data.format_version = SaveFormat.VERSION + 1
	assert_eq(SaveFormat.unwrap(data), {})


func test_garbage_is_rejected():
	assert_eq(SaveFormat.unwrap(null), {})
	assert_eq(SaveFormat.unwrap([1, 2]), {})
	assert_eq(SaveFormat.unwrap({ "foo": 1 }), {})


func test_game_state_survives_json():
	GameState.new_game()
	GameState.gold = 777
	GameState.party["husarz"] = 3
	GameState.party_position = Vector3(1.5, 0, 2.5)
	var text := JSON.stringify(SaveFormat.wrap(GameState.to_dict(), 0))
	GameState.new_game()
	GameState.from_dict(SaveFormat.unwrap(JSON.parse_string(text)))
	assert_eq(GameState.gold, 777)
	assert_eq(GameState.party["husarz"], 3)
	assert_eq(typeof(GameState.party["husarz"]), TYPE_INT)
	assert_almost_eq(GameState.party_position.z, 2.5, 0.001)


func test_save_and_load_slot():
	GameState.new_game()
	GameState.day = 42
	assert_true(SaveSystem.save_game("test_slot"))
	GameState.new_game()
	assert_true(SaveSystem.load_game("test_slot"))
	assert_eq(GameState.day, 42)
	DirAccess.remove_absolute(SaveSystem.slot_path("test_slot"))

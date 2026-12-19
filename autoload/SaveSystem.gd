extends Node
## Zapis i odczyt gry: JSON w user://saves/, 3 sloty + autozapis.
## Format jest wersjonowany; starsze zapisy przechodzą przez SaveFormat.migrate().

const SAVE_DIR := "user://saves/"
const SLOTS: PackedStringArray = ["slot1", "slot2", "slot3"]
const AUTO_SLOT := "auto"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)


func _notification(what: int) -> void:
	# Android: system może zabić aplikację w tle bez ostrzeżenia.
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		autosave()


func autosave() -> void:
	if GameState.in_game:
		save_game(AUTO_SLOT)


func slot_path(slot: String) -> String:
	return SAVE_DIR + slot + ".json"


func has_save(slot: String) -> bool:
	return FileAccess.file_exists(slot_path(slot))


func latest_slot() -> String:
	## Najnowszy istniejący zapis (do przycisku "Kontynuuj") albo "".
	var best := ""
	var best_time := -1
	for slot in Array(SLOTS) + [AUTO_SLOT]:
		if has_save(slot):
			var t := FileAccess.get_modified_time(slot_path(slot))
			if t > best_time:
				best_time = t
				best = slot
	return best


func save_game(slot: String) -> bool:
	var data := SaveFormat.wrap(GameState.to_dict(), Time.get_unix_time_from_system())
	var tmp := slot_path(slot) + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("SaveSystem: nie można zapisać " + tmp)
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	# Zapis przez plik tymczasowy, żeby przerwany zapis nie zniszczył slotu.
	DirAccess.rename_absolute(tmp, slot_path(slot))
	EventBus.game_saved.emit(slot)
	return true


func load_game(slot: String) -> bool:
	if not has_save(slot):
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(slot_path(slot)))
	var state := SaveFormat.unwrap(parsed)
	if state.is_empty():
		push_error("SaveSystem: uszkodzony zapis " + slot)
		return false
	GameState.from_dict(state)
	EventBus.game_loaded.emit(slot)
	return true


## Krótki opis zapisu do listy slotów: { day, gold, men, when } albo {}.
func slot_info(slot: String) -> Dictionary:
	if not has_save(slot):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(slot_path(slot)))
	var state := SaveFormat.unwrap(parsed)
	if state.is_empty():
		return {}
	var men := 0
	for k in state.get("party", {}):
		men += int(state.party[k])
	var t := Time.get_datetime_dict_from_unix_time(int(parsed.get("saved_at", 0)))
	return { "day": int(state.get("day", 1)), "gold": int(state.get("gold", 0)), "men": men,
		"when": "%02d.%02d %02d:%02d" % [t.day, t.month, t.hour, t.minute] }

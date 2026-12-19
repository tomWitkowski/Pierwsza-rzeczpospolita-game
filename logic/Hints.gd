class_name Hints
extends RefCounted
## Jednorazowe podpowiedzi dla nowych graczy. Zobaczone id trzymane w Settings
## (user://settings.cfg), więc nie wracają po wczytaniu gry. Treści w data/codex.json.

const CODEX_PATH := "res://data/codex.json"
const IDS := ["map", "town", "deploy", "battle", "level_up", "quest"]

static var _codex: Dictionary = {}


## Treści Księgi i podpowiedzi (wczytane raz).
static func codex() -> Dictionary:
	if _codex.is_empty():
		var f := FileAccess.open(CODEX_PATH, FileAccess.READ)
		if f != null:
			var d = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_codex = d
	return _codex


static func enabled() -> bool:
	return bool(Settings.get_value("hints_enabled", true))


static func set_enabled(on: bool) -> void:
	Settings.set_value("hints_enabled", on)


static func seen_list() -> Array:
	return Array(Settings.get_value("hints_seen", []))


static func is_seen(id: String) -> bool:
	return seen_list().has(id)


static func mark_seen(id: String) -> void:
	var l := seen_list()
	if not l.has(id):
		l.append(id)
		Settings.set_value("hints_seen", l)


static func reset() -> void:
	Settings.set_value("hints_seen", [])


## Czy podpowiedź ma się teraz pokazać.
static func should_show(id: String) -> bool:
	return enabled() and not is_seen(id) and codex().get("hints", {}).has(id)


## Zwraca [tytuł, treść] i oznacza podpowiedź jako zobaczoną; pusta tablica, gdy nic do pokazania.
static func take(id: String) -> Array:
	if not should_show(id):
		return []
	mark_seen(id)
	return codex().hints[id]

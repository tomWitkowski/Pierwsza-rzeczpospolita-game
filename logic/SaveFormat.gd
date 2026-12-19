class_name SaveFormat
extends RefCounted
## Koperta zapisu z numerem wersji i migracjami. Czysta logika.

const VERSION := 4


static func wrap(state: Dictionary, unix_time: float) -> Dictionary:
	return { "format_version": VERSION, "saved_at": int(unix_time), "state": state }


## Zwraca stan gry w bieżącej wersji formatu albo {} gdy zapis jest nieczytelny.
static func unwrap(data) -> Dictionary:
	if typeof(data) != TYPE_DICTIONARY or not data.has("state"):
		return {}
	var v := int(data.get("format_version", 0))
	if v > VERSION:
		return {}  # zapis z nowszej wersji gry
	var state: Dictionary = data.state
	while v < VERSION:
		state = migrate(v, state)
		v += 1
	return state


static func migrate(from_version: int, state: Dictionary) -> Dictionary:
	match from_version:
		1:
			# v2: morale, pule werbunku, karczma, stan losowości
			state["morale"] = 70
			state["recruit_pools"] = {}
			state["last_tavern_day"] = {}
			state["rng_seed"] = 1648
			return state
		2:
			# v3: ranni, doświadczenie oddziałów, bandy na mapie
			state["wounded"] = {}
			state["unit_xp"] = {}
			state["map_parties"] = []
			state["next_party_id"] = 1
			state["parties_seeded"] = false
			return state
		3:
			# v4: bohater (atrybuty, ekwipunek), towarzysze, zadania
			state["hero"] = {}
			state["companions"] = []
			state["quests"] = []
			state["offers"] = {}
			state["next_quest_id"] = 1
			return state
		_:
			return state

extends Node
## Stan bieżącej rozgrywki. Wszystko, co trafia do zapisu, jest tutaj
## i da się to zserializować przez to_dict() / from_dict().

var day: int = 1
var hours: float = 0.0          # godziny w bieżącym dniu (0..24)
var gold: int = 0
var food: float = 0.0
var fame: int = 0
var player_faction: String = "rp"
var current_location: String = ""
var party_position := Vector3.ZERO
var party: Dictionary = {}      # unit_id -> liczba ludzi
var faction_relations: Dictionary = {}  # faction_id -> -100..100
var in_game: bool = false


func new_game() -> void:
	var start: Dictionary = DataDB.balance.get("start", {})
	day = int(start.get("day", 1))
	hours = float(start.get("hour", 8))
	gold = int(start.get("gold", 0))
	food = float(start.get("food", 0))
	fame = 0
	player_faction = start.get("faction", "rp")
	current_location = start.get("location", "")
	var loc := DataDB.get_location(current_location)
	party_position = Vector3(loc.get("x", 0.0), 0.0, loc.get("z", 0.0))
	party = {}
	for uid in start.get("party", {}):
		party[uid] = int(start.party[uid])
	faction_relations = {}
	for f in DataDB.factions.values():
		faction_relations[f.id] = int(f.get("player_relation", 0))
	in_game = true
	EventBus.new_game_started.emit()


func party_size() -> int:
	var n := 0
	for uid in party:
		n += party[uid]
	return n


func to_dict() -> Dictionary:
	return {
		"day": day,
		"hours": hours,
		"gold": gold,
		"food": food,
		"fame": fame,
		"player_faction": player_faction,
		"current_location": current_location,
		"party_position": [party_position.x, party_position.y, party_position.z],
		"party": party.duplicate(),
		"faction_relations": faction_relations.duplicate(),
	}


func from_dict(d: Dictionary) -> void:
	day = int(d.get("day", 1))
	hours = float(d.get("hours", 0.0))
	gold = int(d.get("gold", 0))
	food = float(d.get("food", 0.0))
	fame = int(d.get("fame", 0))
	player_faction = d.get("player_faction", "rp")
	current_location = d.get("current_location", "")
	var p: Array = d.get("party_position", [0, 0, 0])
	party_position = Vector3(p[0], p[1], p[2])
	party = {}
	var raw_party: Dictionary = d.get("party", {})
	for uid in raw_party:
		party[uid] = int(raw_party[uid])
	faction_relations = {}
	var raw_rel: Dictionary = d.get("faction_relations", {})
	for fid in raw_rel:
		faction_relations[fid] = int(raw_rel[fid])
	in_game = true


## Przesuwa zegar gry; emituje day_passed za każdy pełny dzień.
func advance_time(dh: float) -> void:
	var r := MapClock.advance(day, hours, dh)
	hours = r.hours
	for i in r.days_passed:
		day += 1
		EventBus.day_passed.emit(day)

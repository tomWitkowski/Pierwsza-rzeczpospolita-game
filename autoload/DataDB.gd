extends Node
## Ładuje dane gry z res://data/*.json i daje do nich dostęp tylko do odczytu.

const DATA_DIR := "res://data/"

var factions: Dictionary = {}   # id -> Dictionary
var units: Dictionary = {}      # id -> Dictionary
var locations: Dictionary = {}  # id -> Dictionary
var quest_templates: Dictionary = {}
var quests_cfg: Dictionary = {}
var balance: Dictionary = {}
var map: Dictionary = {}
var tavern: Dictionary = {}
var battle: Dictionary = {}
var hero: Dictionary = {}
var perks: Dictionary = {}
var items: Dictionary = {}       # id -> Dictionary
var items_cfg: Dictionary = {}
var companions: Dictionary = {}  # id -> Dictionary
var companions_cfg: Dictionary = {}
var realm: Dictionary = {}              # data/realm.json (logic/Realm.gd)
var campfire: Dictionary = {}   # ogniska i lojalność towarzyszy (campfire.json)
var map_events: Dictionary = {}  # data/map_events.json: { config, events }
var lords_data: Dictionary = {}  # data/lords.json: wodzowie z imienia (config, traits, lines, lords)
var lords: Dictionary = {}       # id -> Dictionary

var goods_cfg: Dictionary = {}   # kupiectwo: config, goods, rules
var world_events: Dictionary = {}  # data/world_events.json: zdarzenia świata (bunt, jarmark, pożar...)

var career: Dictionary = {}      # data/career.json: rangi, żołd, zasługi, wezwania, lenna
var sieges: Dictionary = {}       # data/sieges.json: oblężenia (załogi, obóz, bitwa pod murami)
var chronicle: Dictionary = {}   # kronika 1648-49 i wojna armii
var campaign: Dictionary = {}    # kampania 1648-51 (data/campaign.json): rozdziały, bitwy historyczne, łańcuchy zadań
var infection_cfg: Dictionary = {}   # Pomiot: zakażenie, wyprawy roju, odbijanie grodów
var bielsko_cfg: Dictionary = {}     # Bielsko-Biała, twierdza górska (data/bielsko.json): werbunek, wypady
var basn_cfg: Dictionary = {}         # Królestwo Zaklętej Puszczy (data/basn.json): armie, szablony, start wojny
var swedes_cfg: Dictionary = {}       # Szwedzi z północnego zachodu (data/swedes.json): armie, desant, teren
var orcs_cfg: Dictionary = {}        # Orkowie z Sudetów (data/orcs.json): wyprawy, załogi, odbijanie

var angels: Dictionary = {}      # data/angels.json: anioły (sanktuarium, zstąpienie w bitwie)
var duels: Dictionary = {}       # data/duels.json: pojedynki honorowe w karczmie

var errors: PackedStringArray = []


func _ready() -> void:
	load_all()


func load_all() -> bool:
	errors.clear()
	factions = _index(_read_json("factions.json").get("factions", []))
	units = _index(_read_json("units.json").get("units", []))
	locations = _index(_read_json("locations.json").get("locations", []))
	quests_cfg = _read_json("quests.json")
	quest_templates = _index(quests_cfg.get("templates", []))
	balance = _read_json("balance.json")
	map = _read_json("map.json")
	tavern = _read_json("tavern.json")
	battle = _read_json("battle.json")
	hero = _read_json("hero.json")
	perks = _read_json("perks.json")
	items_cfg = _read_json("items.json")
	items = _index(items_cfg.get("items", []))
	companions_cfg = _read_json("companions.json")
	campfire = _read_json("campfire.json")
	chronicle = _read_json("chronicle.json")
	campaign = _read_json("campaign.json")
	sieges = _read_json("sieges.json")
	infection_cfg = _read_json("infection.json")
	orcs_cfg = _read_json("orcs.json")
	swedes_cfg = _read_json("swedes.json")
	basn_cfg = _read_json("basn.json")
	bielsko_cfg = _read_json("bielsko.json")
	companions = _index(companions_cfg.get("companions", []))
	lords_data = _read_json("lords.json")
	lords = _index(lords_data.get("lords", []))
	map_events = _read_json("map_events.json")
	goods_cfg = _read_json("goods.json")
	world_events = _read_json("world_events.json")
	career = _read_json("career.json")
	duels = _read_json("duels.json")
	angels = _read_json("angels.json")
	realm = _read_json("realm.json")
	errors.append_array(DataValidator.validate_hero(hero, items, companions, locations))
	errors.append_array(DataValidator.validate_battle(battle, units, factions))
	errors.append_array(MapEvents.validate(map_events, units, factions, items))
	errors.append_array(WorldEvents.validate(world_events, units, factions))
	errors.append_array(Lords.validate(lords_data, factions, locations))
	errors.append_array(DataValidator.validate(factions, units, locations, balance))
	errors.append_array(Duels.validate(duels, units))
	errors.append_array(Angels.validate(angels, units, locations))
	for e in errors:
		push_error("DataDB: " + e)
	return errors.is_empty()


func get_unit(id: String) -> Dictionary:
	return units.get(id, {})


func get_faction(id: String) -> Dictionary:
	return factions.get(id, {})


func get_location(id: String) -> Dictionary:
	return locations.get(id, {})


func map_setting(key: String, default_value = null):
	return balance.get("map", {}).get(key, default_value)


func economy() -> Dictionary:
	return balance.get("economy", {})


func faction_color(id: String) -> Color:
	return Color.from_string(get_faction(id).get("color", "#888888"), Color.GRAY)


func units_of_faction(faction_id: String) -> Array:
	return units.values().filter(func(u): return u.faction == faction_id)


func _read_json(file_name: String) -> Dictionary:
	var path := DATA_DIR + file_name
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		errors.append("nie można odczytać " + path)
		return {}
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("błędny JSON w " + path)
		return {}
	return parsed


static func _index(rows: Array) -> Dictionary:
	var out := {}
	for row in rows:
		out[row.id] = row
	return out

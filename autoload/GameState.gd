extends Node
## Stan bieżącej rozgrywki. Wszystko, co trafia do zapisu, jest tutaj
## i da się to zserializować przez to_dict() / from_dict().
## Reguły ekonomii są w logic/Economy.gd; tu tylko stosujemy je do stanu.

var day: int = 1
var hours: float = 0.0          # godziny w bieżącym dniu (0..24)
var gold: int = 0
var food: int = 0               # racje
var morale: int = 70            # 0..100
var fame: int = 0
var player_faction: String = "rp"
var current_location: String = ""
var party_position := Vector3.ZERO
var party: Dictionary = {}      # unit_id -> liczba ludzi
var faction_relations: Dictionary = {}  # faction_id -> -100..100
var recruit_pools: Dictionary = {}      # location_id -> { week, units: { unit_id: n } }
var last_tavern_day: Dictionary = {}    # location_id -> dzień ostatniej kolejki
var wounded: Dictionary = {}           # unit_id -> ranni w taborze (nie walczą, wracają z czasem)
var unit_xp: Dictionary = {}           # unit_id -> pula doświadczenia do awansu
var map_parties: Array = []            # oddziały na mapie (bandy): słowniki z MapAI.make_party
var next_party_id: int = 1
var parties_seeded: bool = false
var spawn_hours: float = 0.0           # licznik do kolejnej próby pojawienia się bandy
var immune_until: float = 0.0          # do tej godziny gry nikt nas nie zaczepi
var rng := RandomNumberGenerator.new()
var in_game: bool = false

## Bitwa w toku (nie trafia do zapisu): { source, enemy_id, enemy_name, enemy_faction, enemy_units, terrain }
var pending_battle: Dictionary = {}


func new_game() -> void:
	var start: Dictionary = DataDB.balance.get("start", {})
	day = int(start.get("day", 1))
	hours = float(start.get("hour", 8))
	gold = int(start.get("gold", 0))
	food = int(start.get("food", 0))
	morale = int(start.get("morale", 70))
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
	recruit_pools = {}
	last_tavern_day = {}
	wounded = {}
	unit_xp = {}
	map_parties = []
	next_party_id = 1
	parties_seeded = false
	spawn_hours = 0.0
	immune_until = 0.0
	pending_battle = {}
	rng.seed = int(Time.get_unix_time_from_system())
	in_game = true
	EventBus.new_game_started.emit()


# --- odczyty ---

func party_size() -> int:
	return Economy.party_size(party)


func party_limit() -> int:
	return Economy.party_limit(fame, DataDB.economy())


func food_need() -> int:
	return Economy.food_need(party, DataDB.economy())


func days_of_food() -> int:
	return food / maxi(food_need(), 1)


func weekly_wage() -> int:
	return Economy.weekly_wage(party, DataDB.units)


func days_to_payday() -> int:
	return Economy.days_to_payday(day, DataDB.economy())


func relation(faction_id: String) -> int:
	return int(faction_relations.get(faction_id, 0))


# --- czas ---

## Przesuwa zegar gry; za każdy pełny dzień stosuje ekonomię i emituje day_passed.
func advance_time(dh: float) -> void:
	var r := MapClock.advance(day, hours, dh)
	hours = r.hours
	for i in r.days_passed:
		day += 1
		_new_day()
		EventBus.day_passed.emit(day)
	EventBus.time_advanced.emit(dh)


## Bezwzględny czas gry w godzinach.
func now_hours() -> float:
	return (day - 1) * 24.0 + hours


func _new_day() -> void:
	var state := { "day": day, "gold": gold, "food": food, "morale": morale, "party": party }
	var msgs := Economy.apply_day(state, DataDB.units, DataDB.economy(), rng)
	var old_size := party_size()
	var healed := BattleOutcome.heal_wounded(party, wounded, float(DataDB.battle.get("result", {}).get("wounded_heal_chance_per_day", 0.25)), rng)
	if healed > 0:
		msgs.append({ "text": "Ranni wracają do szeregu: %d." % healed, "kind": "good" })
	gold = state.gold
	food = state.food
	morale = state.morale
	for m in msgs:
		EventBus.notify.emit(m.text, m.kind)
	EventBus.gold_changed.emit(gold)
	EventBus.food_changed.emit(food)
	EventBus.morale_changed.emit(morale)
	if party_size() != old_size:
		EventBus.party_changed.emit()


## Odpoczynek w miejscu: mija doba, ludzie odzyskują morale (jeśli jest co jeść).
func rest_day() -> void:
	var fed := food >= food_need()
	advance_time(24.0)
	if fed:
		morale = clampi(morale + int(DataDB.economy().get("morale_rest_per_day", 3)), 0, 100)
		EventBus.morale_changed.emit(morale)


func guard_pay(location_id: String) -> int:
	var loc := DataDB.get_location(location_id)
	return Economy.guard_pay(party, DataDB.units, loc.get("type", ""), DataDB.economy())


## Dzień służby w straży: mija doba, wpada dniówka, ludzie trochę się nudzą.
## Zwraca zarobione złoto.
func guard_duty(location_id: String) -> int:
	var pay := guard_pay(location_id)
	advance_time(24.0)
	gold += pay
	morale = clampi(morale + int(DataDB.economy().get("guard_morale_change", -1)), 0, 100)
	EventBus.gold_changed.emit(gold)
	EventBus.morale_changed.emit(morale)
	return pay


# --- werbunek ---

func recruit_pool(location_id: String) -> Dictionary:
	var cfg := DataDB.economy()
	var week := Economy.week_of(day, cfg)
	var entry: Dictionary = recruit_pools.get(location_id, {})
	if entry.is_empty() or int(entry.get("week", -1)) != week:
		var loc := DataDB.get_location(location_id)
		var units := DataDB.units_of_faction(loc.get("faction", ""))
		entry = { "week": week, "units": Economy.generate_pool(loc, units, week, cfg) }
		recruit_pools[location_id] = entry
	return entry.units


func recruit_cost(location_id: String, unit_id: String) -> int:
	var loc := DataDB.get_location(location_id)
	return Economy.recruit_cost(DataDB.get_unit(unit_id), relation(loc.get("faction", "")), DataDB.economy())


## Zwraca "" gdy się udało, inaczej powód odmowy.
func recruit(location_id: String, unit_id: String, n: int = 1) -> String:
	var loc := DataDB.get_location(location_id)
	if not Economy.can_recruit_from(relation(loc.get("faction", "")), DataDB.economy()):
		return "Tutejsi nie chcą służyć pod twoją chorągwią."
	var pool := recruit_pool(location_id)
	var available := int(pool.get(unit_id, 0))
	n = mini(n, available)
	if n <= 0:
		return "Nikt więcej się nie zgłasza."
	n = mini(n, party_limit() - party_size())
	if n <= 0:
		return "Oddział jest pełny (limit %d)." % party_limit()
	var cost := recruit_cost(location_id, unit_id)
	n = mini(n, gold / maxi(cost, 1))
	if n <= 0:
		return "Brak złota."
	gold -= cost * n
	pool[unit_id] = available - n
	if pool[unit_id] <= 0:
		pool.erase(unit_id)
	party[unit_id] = int(party.get(unit_id, 0)) + n
	EventBus.gold_changed.emit(gold)
	EventBus.party_changed.emit()
	return ""


func dismiss(unit_id: String, n: int = 1) -> void:
	var have := int(party.get(unit_id, 0))
	n = mini(n, have)
	if n <= 0:
		return
	party[unit_id] = have - n
	if party[unit_id] <= 0:
		party.erase(unit_id)
	morale = clampi(morale - int(DataDB.economy().get("dismiss_morale_penalty", 1)), 0, 100)
	EventBus.party_changed.emit()
	EventBus.morale_changed.emit(morale)


# --- targ i karczma ---

func food_bundle_price(location_id: String) -> int:
	return Economy.food_bundle_price(DataDB.get_location(location_id).get("type", "town"), DataDB.economy())


func buy_food(location_id: String, bundles: int) -> String:
	var price := food_bundle_price(location_id)
	bundles = mini(bundles, gold / maxi(price, 1))
	if bundles <= 0:
		return "Brak złota."
	gold -= price * bundles
	food += bundles * int(DataDB.economy().get("food_bundle", 10))
	EventBus.gold_changed.emit(gold)
	EventBus.food_changed.emit(food)
	return ""


func tavern_round_cost() -> int:
	return Economy.tavern_round_cost(party, DataDB.economy())


func can_buy_round(location_id: String) -> bool:
	var cd := int(DataDB.economy().get("tavern_round_cooldown_days", 3))
	return not last_tavern_day.has(location_id) or day - int(last_tavern_day[location_id]) >= cd


func buy_round(location_id: String) -> String:
	if not can_buy_round(location_id):
		return "Ludzie jeszcze nie wytrzeźwieli po ostatniej kolejce."
	var cost := tavern_round_cost()
	if gold < cost:
		return "Brak złota."
	gold -= cost
	last_tavern_day[location_id] = day
	morale = clampi(morale + int(DataDB.economy().get("tavern_round_morale", 8)), 0, 100)
	EventBus.gold_changed.emit(gold)
	EventBus.morale_changed.emit(morale)
	return ""


func random_rumor() -> String:
	var list: Array = DataDB.tavern.get("rumors", [])
	if list.is_empty():
		return ""
	var text: String = list[rng.randi_range(0, list.size() - 1)]
	var locs := DataDB.locations.values()
	var facs := DataDB.factions.values()
	return text.format({
		"loc": locs[rng.randi_range(0, locs.size() - 1)].name,
		"faction": facs[rng.randi_range(0, facs.size() - 1)].name,
	})


# --- bitwy ---

func wounded_count() -> int:
	var n := 0
	for uid in wounded:
		n += int(wounded[uid])
	return n


func find_map_party(id: int) -> Dictionary:
	for p in map_parties:
		if int(p.id) == id:
			return p
	return {}


func start_battle(enemy_id: int, terrain: String) -> void:
	var e := find_map_party(enemy_id)
	pending_battle = { "source": "map", "enemy_id": enemy_id, "enemy_name": e.get("name", "Wróg"),
		"enemy_faction": e.get("faction", "bandy"), "enemy_units": e.get("units", {}).duplicate(), "terrain": terrain }


## Szybkie rozstrzygnięcie starcia z oddziałem z mapy. Zwraca raport jak po bitwie.
func auto_battle(enemy_id: int) -> Dictionary:
	var e := find_map_party(enemy_id)
	var bcfg := DataDB.battle
	var fighters := BattleRules.pick_fighters(party, DataDB.units, int(bcfg.max_per_side))
	var enemy := BattleRules.pick_fighters(e.get("units", {}), DataDB.units, int(bcfg.max_per_side))
	var r := AutoResolve.resolve(fighters, enemy, DataDB.units, true, bcfg, rng)
	pending_battle = { "source": "map", "enemy_id": enemy_id, "enemy_name": e.get("name", "Wróg") }
	return finish_battle(r, fighters)


## Stosuje wynik bitwy (z BattleSim.summary() albo AutoResolve) i aktualizuje bandę na mapie.
func finish_battle(result: Dictionary, participants: Dictionary) -> Dictionary:
	var st := { "party": party, "wounded": wounded, "unit_xp": unit_xp, "gold": gold, "morale": morale, "fame": fame }
	var report := BattleOutcome.apply(st, result, participants, DataDB.units, DataDB.battle.result, rng)
	gold = st.gold
	morale = st.morale
	fame = st.fame
	report["enemy_name"] = pending_battle.get("enemy_name", "")
	var eid := int(pending_battle.get("enemy_id", -1))
	var e := find_map_party(eid)
	if not e.is_empty():
		if result.won:
			map_parties.erase(e)
		else:
			var units_left: Dictionary = e.units
			var fallen: Dictionary = result.get("enemy_fallen", result.get("enemy_defeated", {}))
			for uid in fallen:
				units_left[uid] = int(units_left.get(uid, 0)) - int(fallen[uid])
				if int(units_left[uid]) <= 0:
					units_left.erase(uid)
			if units_left.is_empty():
				map_parties.erase(e)
	immune_until = now_hours() + float(DataDB.battle.map_parties.get("immunity_hours", 6))
	pending_battle = {}
	EventBus.gold_changed.emit(gold)
	EventBus.morale_changed.emit(morale)
	EventBus.party_changed.emit()
	EventBus.battle_finished.emit(report)
	return report


# --- zapis ---

func to_dict() -> Dictionary:
	return {
		"day": day,
		"hours": hours,
		"gold": gold,
		"food": food,
		"morale": morale,
		"fame": fame,
		"player_faction": player_faction,
		"current_location": current_location,
		"party_position": [party_position.x, party_position.y, party_position.z],
		"party": party.duplicate(),
		"faction_relations": faction_relations.duplicate(),
		"recruit_pools": recruit_pools.duplicate(true),
		"last_tavern_day": last_tavern_day.duplicate(),
		"wounded": wounded.duplicate(),
		"unit_xp": unit_xp.duplicate(),
		"map_parties": map_parties.duplicate(true),
		"next_party_id": next_party_id,
		"parties_seeded": parties_seeded,
		"spawn_hours": spawn_hours,
		"immune_until": immune_until,
		"rng_seed": rng.seed,
		"rng_state": str(rng.state),
	}


func from_dict(d: Dictionary) -> void:
	day = int(d.get("day", 1))
	hours = float(d.get("hours", 0.0))
	gold = int(d.get("gold", 0))
	food = int(d.get("food", 0))
	morale = int(d.get("morale", 70))
	fame = int(d.get("fame", 0))
	player_faction = d.get("player_faction", "rp")
	current_location = d.get("current_location", "")
	var p: Array = d.get("party_position", [0, 0, 0])
	party_position = Vector3(p[0], p[1], p[2])
	party = _int_dict(d.get("party", {}))
	faction_relations = _int_dict(d.get("faction_relations", {}))
	recruit_pools = {}
	var pools: Dictionary = d.get("recruit_pools", {})
	for lid in pools:
		recruit_pools[lid] = { "week": int(pools[lid].get("week", -1)), "units": _int_dict(pools[lid].get("units", {})) }
	last_tavern_day = _int_dict(d.get("last_tavern_day", {}))
	wounded = _int_dict(d.get("wounded", {}))
	unit_xp = {}
	var xp: Dictionary = d.get("unit_xp", {})
	for k in xp:
		unit_xp[k] = float(xp[k])
	map_parties = []
	for mp in d.get("map_parties", []):
		var q: Dictionary = mp.duplicate(true)
		q.id = int(q.get("id", 0))
		q.units = _int_dict(q.get("units", {}))
		map_parties.append(q)
	next_party_id = int(d.get("next_party_id", 1))
	parties_seeded = bool(d.get("parties_seeded", false))
	spawn_hours = float(d.get("spawn_hours", 0.0))
	immune_until = float(d.get("immune_until", 0.0))
	pending_battle = {}
	rng.seed = int(d.get("rng_seed", 1648))
	if d.has("rng_state"):
		rng.state = str(d.rng_state).to_int()
	in_game = true


static func _int_dict(raw: Dictionary) -> Dictionary:
	var out := {}
	for k in raw:
		out[k] = int(raw[k])
	return out

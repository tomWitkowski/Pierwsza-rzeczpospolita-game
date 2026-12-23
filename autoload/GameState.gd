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
const MAP_GEO := 2                      # wersja geografii mapy (2 = prawdziwe współrzędne, 0.8)
var current_location: String = ""
var party_position := Vector3.ZERO
var party: Dictionary = {}      # unit_id -> liczba ludzi
var faction_relations: Dictionary = {}  # faction_id -> -100..100
var recruit_pools: Dictionary = {}      # location_id -> { week, units: { unit_id: n } }
var last_tavern_day: Dictionary = {}    # location_id -> dzień ostatniej kolejki
var angel_state: Dictionary = {}       # Angels: { vigil_day, grants } – pielgrzymka do sanktuarium
var duel_last_day: int = -999           # dzień ostatniej zaczepki w karczmie (logic/Duels.gd)
var wounded: Dictionary = {}           # unit_id -> ranni w taborze (nie walczą, wracają z czasem)
var unit_xp: Dictionary = {}           # unit_id -> pula doświadczenia do awansu
var map_parties: Array = []            # oddziały na mapie (bandy): słowniki z MapAI.make_party
var next_party_id: int = 1
var parties_seeded: bool = false
var raided_until: Dictionary = {}     # id wsi -> godzina gry, do której jest złupiona
var spawn_hours: float = 0.0           # licznik do kolejnej próby pojawienia się bandy
var ambush_hidden := false              # Zasadzka: oddział ukryty (wrogowie go nie widzą)
var immune_until: float = 0.0          # do tej godziny gry nikt nas nie zaczepi
var hero: Dictionary = {}              # Hero.new_hero: atrybuty, poziom, ekwipunek, sakwa
var companions: Array = []             # id najętych towarzyszy
var realm: Dictionary = Realm.default_state()   # własne państwo, wasale i rozejmy (logic/Realm.gd)
var quests: Array = []                 # przyjęte zadania (QuestGen)
var offers: Dictionary = {}            # location_id -> { day, list } propozycje zadań w karczmie
var next_quest_id: int = 1
var companion_roles: Dictionary = {}   # id -> "hero" / "inf" / "cav" / "ranged" (kim dowodzi w bitwie)
var detachments: Array = []            # Detachments.make: oddziały wysłane na mapę
var next_det_id: int = 1
var event_hours: float = 0.0           # godziny podróży od ostatniego losowania zdarzenia
var event_seen: Dictionary = {}        # id zdarzenia -> godzina gry ostatniego wystąpienia
var event_last: String = ""            # ostatnie zdarzenie (nie powtarza się z rzędu)
var world_state: Dictionary = {}       # WorldEvents: cooldowny, modyfikatory cen, pożary (zdarzenia świata)
var cargo: Dictionary = {}             # towar -> sztuki w taborze (kupiectwo)
var market_pressure: Dictionary = {}   # location_id -> { towar: presja } (kupno podnosi, sprzedaż obniża)
var price_memory: Dictionary = {}      # towar -> { location_id: { "sell": zł, "day": n } } ostatnio widziane ceny
var rng := RandomNumberGenerator.new()
var in_game: bool = false

# --- kronika i wojna (logic/Chronicle.gd, logic/WarSim.gd) ---
var location_owner: Dictionary = {}    # location_id -> frakcja, która zdobyła miejsce
var chronicle_fired: Array = []        # id wydarzeń, które już się odbyły
var chronicle_log: Array = []          # wpisy kroniki: { day, id, title, text, kind }
var chronicle_flags: Dictionary = {}   # flaga -> do którego dnia trwa (np. panika)
var sieges: Dictionary = {}            # location_id -> { army, day } (player: true = oblega gracz)
var campaign: Dictionary = {}          # kampania 1648-51 (logic/Campaign.gd): strona, bitwy, łańcuchy zadań, zakończenie
var player_siege: Dictionary = {}      # obóz gracza pod wrogim miastem (SiegeRules.start); {} = brak
var siege_inside: Dictionary = {}      # oblężenie od środka (logic/SiegeInside.gd): id miejsca -> stan
var lords: Dictionary = {}             # id wodza -> { alive, captive_of, relation, renown, memory, since, met } (logic/Lords.gd)
var lord_event: Dictionary = {}        # oczekująca rozmowa po bitwie: { type: "prisoner"|"captured", lord_id, place, outcome }
var companion_injury: Dictionary = {}  # id towarzysza -> dzień, w którym wraca do sił
var companion_story: Dictionary = Campfire.default_story()  # lojalność, sceny ogniskowe, zadania osobiste (logic/Campfire.gd)
var parties_dirty: bool = false        # mapa ma dosynchronizować żetony oddziałów

# --- Pomiot (logic/Infection.gd) ---
var infection: Dictionary = {}         # location_id -> poziom zakażenia 0..1
var infection_prev: Dictionary = {}    # location_id -> frakcja, która władała miejscem przed Pomiotem
var infection_shield: Dictionary = {}  # location_id -> dzień, do którego zaraza tam nie wraca
var nest_down_until: int = 0           # do tego dnia gniazdo milczy (po pokonaniu Matki)
var infection_started: bool = false    # początkowe zajęcia (Aalborg, Skagen) już wykonane

# --- Orkowie (logic/Orcs.gd) ---
var basn: Dictionary = Fairy.default_state()      # launched: wysłane armie, started: czy wieść o wojnie poszła, dragons: smoki w wyprawach
var swedes: Dictionary = Swedes.default_state()   # landings: liczba desantów, started: czy wieść o inwazji już poszła
var orcs: Dictionary = Orcs.default_state()   # prev: id -> poprzedni właściciel zajętego miejsca, down_until: dzień

var strongholds: Dictionary = Strongholds.default_state()   # stałe twierdze orków i roju: down (id -> dzień), lost (id -> dzień powrotu)

# --- Bielsko-Biała (logic/Bielsko.gd) ---
var bielsko: Dictionary = Bielsko.default_state()   # cooldown_until, loan_until, loan: wypożyczona załoga, sortie_until

# --- kariera (logic/Career.gd) ---
var career: Dictionary = Career.default_state()   # patron, ranga, zasługi, lenna, wezwanie

## Bitwa w toku (nie trafia do zapisu): { source, enemy_id, enemy_name, enemy_faction, enemy_units, terrain }
var pending_battle: Dictionary = {}


func _ready() -> void:
	# kariera: miasto zdobyte przez gracza (sygnał dodaje moduł oblężeń) i wejście do miejsca (stawiennictwo na wezwanie)
	if EventBus.has_signal("town_captured"):
		EventBus.connect("town_captured", _career_town_captured)
	EventBus.location_entered.connect(_career_location_entered)


func _career_town_captured(loc_id: String, by_player: bool) -> void:
	var r := Career.on_town_captured(self, loc_id, by_player)
	if bool(r.get("fief", false)):
		EventBus.notify.emit("Pan nadaje ci zdobyte miejsce w lenno: %s." % DataDB.get_location(loc_id).get("name", loc_id), "good")
	elif int(r.get("merit", 0)) > 0:
		EventBus.notify.emit("Zdobycie miejsca liczy się do twoich zasług.", "good")


func _career_location_entered(loc_id: String) -> void:
	var m := Career.check_arrival(self, loc_id)
	if m != "":
		EventBus.notify.emit(m, "good")
		EventBus.gold_changed.emit(gold)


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
	duel_last_day = -999
	angel_state = Angels.default_state()
	wounded = {}
	unit_xp = {}
	map_parties = []
	next_party_id = 1
	parties_seeded = false
	infection = {}
	infection_prev = {}
	infection_shield = {}
	nest_down_until = 0
	infection_started = false
	orcs = Orcs.default_state()
	strongholds = Strongholds.default_state()
	swedes = Swedes.default_state()
	basn = Fairy.default_state()
	bielsko = Bielsko.default_state()
	raided_until = {}
	spawn_hours = 0.0
	immune_until = 0.0
	ambush_hidden = false
	pending_battle = {}
	hero = Hero.new_hero(DataDB.hero)
	companions = []
	companion_roles = {}
	detachments = []
	next_det_id = 1
	event_hours = 0.0
	event_seen = {}
	event_last = ""
	world_state = {}
	cargo = {}
	market_pressure = {}
	price_memory = {}
	quests = []
	offers = {}
	next_quest_id = 1
	location_owner = {}
	chronicle_fired = []
	chronicle_log = []
	chronicle_flags = {}
	campaign = Campaign.default_state()
	sieges = {}
	player_siege = {}
	siege_inside = {}
	career = Career.default_state()
	realm = Realm.default_state()
	Realm.sync(self)
	lords = {}
	lord_event = {}
	companion_injury = {}
	companion_story = Campfire.default_story()
	Infection.ensure_start(self)
	rng.seed = int(Time.get_unix_time_from_system())
	in_game = true
	EventBus.new_game_started.emit()


# --- odczyty ---

func party_size() -> int:
	return Economy.party_size(party)


func party_limit() -> int:
	return Economy.party_limit(fame, DataDB.economy()) + Hero.party_limit_bonus(hero, DataDB.hero) + int(Perks.sum(hero, "party", DataDB.perks)) + Career.party_bonus(self)


func food_need() -> int:
	return maxi(1, int(round(Economy.food_need(party, DataDB.economy()) * (1.0 - minf(0.5, perk("food"))))))


func days_of_food() -> int:
	return food / maxi(food_need(), 1)


func weekly_wage() -> int:
	return Economy.weekly_wage(party, DataDB.units) + companion_wages()


func days_to_payday() -> int:
	return Economy.days_to_payday(day, DataDB.economy())


func relation(faction_id: String) -> int:
	return int(faction_relations.get(faction_id, 0))


## Czy oddziały tej strony napadają na gracza.
func is_hostile(faction_id: String) -> bool:
	if faction_id == "bandy" or faction_id == "pomiot" or faction_id == Orcs.FACTION:
		return true
	if faction_id == player_faction or Realm.truce_active(self, faction_id):
		return false
	return relation(faction_id) <= int(DataDB.battle.map_parties.get("hostile_relation", -15))


## Skutki walki ze stroną (nie z bandą): spadek stosunków, a jej wrogowie są wdzięczni.
func _battle_politics(faction_id: String) -> void:
	if faction_id == "" or faction_id == "bandy" or faction_id == "pomiot" or faction_id == Orcs.FACTION:
		return
	if Realm.break_truce(self, faction_id):
		EventBus.notify.emit("Złamałeś rozejm!", "bad")
	var mp: Dictionary = DataDB.battle.map_parties
	# napaść na sojusznika (także na własną Rzeczpospolitą) to zdrada: stosunki lecą mocno w dół
	var pen := int(mp.get("attack_relation_penalty", 6))
	if relation(faction_id) >= 0 or faction_id == player_faction:
		pen = int(mp.get("betray_relation_penalty", 30))
	faction_relations[faction_id] = clampi(relation(faction_id) - pen, -100, 100)
	if relation(faction_id) <= int(mp.get("hostile_relation", -15)):
		EventBus.notify.emit("%s uznaje cię za wroga!" % DataDB.get_faction(faction_id).get("name", faction_id), "bad")
	var rels: Dictionary = DataDB.get_faction(faction_id).get("relations", {})
	for f in rels:
		if f != player_faction and f != "bandy" and f != "pomiot" and f != Orcs.FACTION and int(rels[f]) <= -40:
			faction_relations[f] = clampi(relation(f) + int(mp.get("enemy_of_enemy_bonus", 2)), -100, 100)
	Realm.sync(self)


# --- czas ---

## Przesuwa zegar gry; za każdy pełny dzień stosuje ekonomię i emituje day_passed.
func advance_time(dh: float) -> void:
	var r := MapClock.advance(day, hours, dh)
	hours = r.hours
	for i in r.days_passed:
		day += 1
		_new_day()
		_chronicle_day()
		EventBus.day_passed.emit(day)
	EventBus.time_advanced.emit(dh)


## Bezwzględny czas gry w godzinach.
func now_hours() -> float:
	return (day - 1) * 24.0 + hours


## Kronika na nowy dzień: wydarzenia z kalendarza i wyprawy armii (okno pokazuje WorldMap).
func _chronicle_day() -> void:
	for entry in Chronicle.on_new_day(self):
		EventBus.chronicle_event.emit(entry)
	_infection_day()
	_orcs_day()
	_swedes_day()
	_basn_day()
	_bielsko_day()
	_world_events_day()
	Campaign.on_new_day(self)


## Zdarzenia świata (bunt chłopów, jarmark, pożar...) na nowy dzień: toast i wieść w oknie kroniki.
func _world_events_day() -> void:
	for r in WorldEvents.step_day(self, DataDB.world_events, rng):
		EventBus.notify.emit(String(r.toast), String(r.kind_ui))
		var entry := { "day": day, "id": "%s_%d" % [r.id, day], "kind": "event", "kicker": "Wieści z kraju",
			"title": r.title, "text": r.text }
		Chronicle.add_log(self, entry)
		EventBus.chronicle_event.emit(entry)
		parties_dirty = true


## Pomiot na nowy dzień: zaraza się rozlewa, grody padają, rój rusza na wyprawę.
func _infection_day() -> void:
	for e in Infection.step_day(self):
		if e.type == "fell":
			var nm: String = DataDB.get_location(e.loc).get("name", e.loc)
			var entry := { "day": day, "id": "fell_%s_%d" % [e.loc, day], "kind": "war", "kicker": "Wieści z północy",
				"title": "%s zniknęło pod Pomiotem" % nm,
				"text": "Zaraza z gniazda zalała %s. Mury stoją, ale ludzie w nich już nie są sobą. Od dziś miejsce należy do Pomiotu." % nm }
			Chronicle.add_log(self, entry)
			EventBus.chronicle_event.emit(entry)
			parties_dirty = true
	var a := Infection.launch(self, rng)
	if not a.is_empty():
		next_party_id += 1
		map_parties.append(a)
		parties_dirty = true
		var target: String = DataDB.get_location(String(a.goal)).get("name", "")
		notify_war("%s wypełza i rusza na %s." % [a.name, target], "warn")
		Chronicle.add_log(self, { "day": day, "id": "march_%d" % int(a.id), "kind": "war",
			"title": "%s ruszył na %s" % [a.name, target], "text": "Z północy ciągnie rój. Cel: %s." % target })


## Orkowie na nowy dzień: z Kłowiska i zajętych miejsc rusza kolejna wyprawa.
func _orcs_day() -> void:
	for e in Strongholds.step_day(self):
		var sname: String = DataDB.get_location(String(e.loc)).get("name", "")
		if e.type == "returned":
			notify_war("%s znów w obcych rękach: wróciła tam dawna załoga." % sname, "warn")
			Chronicle.add_log(self, { "day": day, "id": "stronghold_%s_%d" % [e.loc, day], "kind": "war", "title": "%s znów groźne" % sname,
				"text": "Wieści z gór i nizin: w %s zebrała się nowa załoga. Twierdza stoi jak dawniej." % sname })
			parties_dirty = true
	var a := Orcs.launch(self, rng)
	if a.is_empty():
		return
	next_party_id += 1
	map_parties.append(a)
	parties_dirty = true
	var target: String = DataDB.get_location(String(a.goal)).get("name", "")
	notify_war("%s rusza na %s." % [a.name, target], "warn")
	Chronicle.add_log(self, { "day": day, "id": "march_%d" % int(a.id), "kind": "war",
		"title": "%s rusza na %s" % [a.name, target], "text": "Z gór schodzą orkowie. Cel: %s." % target })


## Szwedzi na nowy dzień: od dnia startu z Pomorza albo z morza pod Gdańskiem rusza kolejna armia.
func _swedes_day() -> void:
	var r := Swedes.launch(self, rng)
	if r.is_empty():
		return
	var a: Dictionary = r.army
	next_party_id += 1
	map_parties.append(a)
	parties_dirty = true
	swedes["started"] = true
	var tx: Dictionary = Swedes.cfg().get("texts", {})
	var target: String = DataDB.get_location(String(a.goal)).get("name", "")
	if bool(r.landing):
		swedes["landings"] = int(swedes.get("landings", 0)) + 1
		notify_war(String(tx.get("landing", "%s %s")) % [a.name, target], "bad")
		Chronicle.add_log(self, { "day": day, "id": "swedes_%d" % int(a.id), "kind": "war",
			"title": "Desant szwedzki: %s" % target, "text": String(tx.get("landing_log", "%s")) % target })
	else:
		notify_war(String(tx.get("march", "%s %s")) % [a.name, target], "warn")
		Chronicle.add_log(self, { "day": day, "id": "swedes_%d" % int(a.id), "kind": "war",
			"title": "%s rusza na %s" % [a.name, target], "text": String(tx.get("march_log", "%s")) % target })


## Królestwo Zaklętej Puszczy na nowy dzień: od dnia startu z niemieckich grodów rusza armia na polskie miasto.
func _basn_day() -> void:
	var r := Fairy.launch(self, rng)
	if r.is_empty():
		return
	var a: Dictionary = r.army
	next_party_id += 1
	map_parties.append(a)
	parties_dirty = true
	basn["started"] = true
	basn["launched"] = int(basn.get("launched", 0)) + 1
	var tx: Dictionary = Fairy.cfg().get("texts", {})
	var target: String = DataDB.get_location(String(a.goal)).get("name", "")
	notify_war(String(tx.get("march", "%s %s")) % [a.name, target], "warn")
	if Fairy.has_dragon(a):
		basn["dragons"] = int(basn.get("dragons", 0)) + 1
	Chronicle.add_log(self, { "day": day, "id": "basn_%d" % int(a.id), "kind": "war",
		"title": "%s rusza na %s" % [a.name, target], "text": String(tx.get("march_log", "%s")) % target })


## Bielsko-Biała na nowy dzień: wypożyczona załoga wraca, a z twierdzy rusza wypad na miejsce orków.
func _bielsko_day() -> void:
	if Bielsko.expire_loan(self):
		EventBus.party_changed.emit()
		notify_war(String(Bielsko.cfg().get("texts", {}).get("returned", "")), "info")
	var a := Bielsko.launch(self, rng)
	if a.is_empty():
		return
	next_party_id += 1
	map_parties.append(a)
	parties_dirty = true
	var target: String = DataDB.get_location(String(a.goal)).get("name", "")
	notify_war(String(Bielsko.cfg().get("texts", {}).get("sortie_march", "%s %s")) % [a.name, target], "good")
	Chronicle.add_log(self, { "day": day, "id": "bielsko_%d" % int(a.id), "kind": "war",
		"title": "%s rusza na %s" % [a.name, target], "text": "Górale z Bielska-Białej schodzą z twierdzy na orków. Cel: %s." % target })


## "Wypad z twierdzy": komendant Bielska wypożycza ci załogę. Zwraca "" przy powodzeniu albo powód odmowy.
func bielsko_sortie() -> String:
	var err := Bielsko.sortie_error(self, relation(Bielsko.cfg().get("faction", "rp")))
	if err != "":
		return err
	var r := Bielsko.start_sortie(self, party_limit() - party_size())
	if r.is_empty():
		return "Oddział jest pełny (limit %d)." % party_limit()
	EventBus.party_changed.emit()
	var target: String = DataDB.get_location(String(r.target)).get("name", "")
	notify_war(String(Bielsko.cfg().get("texts", {}).get("loaned", "%d %s")) % [int(r.days), target], "good")
	return ""


## Gracz rozbił załogę stałej twierdzy (orczej w Tatrach albo gniazda roju): milknie na kilka tygodni, potem wraca.
func stronghold_victory(loc_id: String) -> void:
	var nm: String = DataDB.get_location(loc_id).get("name", loc_id)
	var r := Strongholds.on_defeated(self, loc_id)
	fame += int(r.fame)
	var defender: String = Orcs.defender() if r.faction == Orcs.FACTION else String(Infection.cfg().get("defender", "dania"))
	faction_relations[defender] = clampi(relation(defender) + int(r.relation), -100, 100)
	notify_war("Załoga twierdzy %s rozbita! Na jakiś czas zapadła tam cisza." % nm, "good")
	Chronicle.add_log(self, { "day": day, "id": "stronghold_down_%s_%d" % [loc_id, day], "kind": "war", "title": "Padła załoga: %s" % nm,
		"text": "Rozbiłeś załogę w %s. Twierdza stoi pusta, ale prędzej czy później zjawi się tam nowa." % nm })
	parties_dirty = true
	EventBus.party_changed.emit()


## Gracz pokonał załogę zajętego przez orków miejsca (albo wodza w Kłowisku).
func orc_victory(loc_id: String) -> void:
	var nm: String = DataDB.get_location(loc_id).get("name", loc_id)
	if Strongholds.is_stronghold(loc_id):
		stronghold_victory(loc_id)
		return
	if Orcs.is_home(loc_id):
		var r := Orcs.stronghold_defeated(self)
		fame += int(r.fame)
		faction_relations[r.defender] = clampi(relation(r.defender) + int(r.relation), -100, 100)
		notify_war("Wódz orków padł! Kłowisko zamilkło, a orkowie rozpierzchli się po górach.", "good")
		Chronicle.add_log(self, { "day": day, "id": "orc_home_%d" % day, "kind": "war", "title": "Padł wódz z Kłowiska",
			"text": "Rozbiłeś wojsko w Kłowisku i zabiłeś wodza. Orkowie na kilka tygodni znikają w górach." })
	else:
		var r := Orcs.retake(self, loc_id)
		if r.is_empty():
			return
		fame += int(r.fame)
		faction_relations[r.defender] = clampi(relation(r.defender) + int(r.defender_relation), -100, 100)
		var owner_name: String = DataDB.get_faction(r.to).get("name", r.to)
		notify_war("Odbito %s z rąk orków! Wraca pod władzę: %s." % [nm, owner_name], "good")
		Chronicle.add_log(self, { "day": day, "id": "orc_retake_%s_%d" % [loc_id, day], "kind": "war", "title": "Odbito %s" % nm,
			"text": "Rozbiłeś orczą załogę w miejscu %s. Brama znów należy do: %s." % [nm, owner_name] })
	parties_dirty = true
	EventBus.party_changed.emit()


## Gracz pokonał załogę zajętego przez Pomiot miejsca (albo Matkę w gniazdzie).
func infection_victory(loc_id: String) -> void:
	if Orcs.is_held(self, loc_id):
		orc_victory(loc_id)
		return
	if Strongholds.is_stronghold(loc_id):
		stronghold_victory(loc_id)
		return
	var nm: String = DataDB.get_location(loc_id).get("name", loc_id)
	if Infection.is_nest(loc_id):
		var r := Infection.nest_defeated(self)
		Campaign.on_nest_defeated(self)
		fame += int(r.fame)
		faction_relations[r.defender] = clampi(relation(r.defender) + int(r.relation), -100, 100)
		notify_war("Matka Roju padła! Gniazdo zamilkło, a zaraza zaczyna ustępować.", "good")
		Chronicle.add_log(self, { "day": day, "id": "nest_%d" % day, "kind": "war", "title": "Matka Roju zabita",
			"text": "Zniszczyłeś Matkę w gniazdzie. Rój traci rozum i przez dłuższy czas nie wyjdzie z nor." })
	else:
		var r := Infection.retake(self, loc_id)
		if r.is_empty():
			return
		fame += int(r.fame)
		faction_relations[r.defender] = clampi(relation(r.defender) + int(r.defender_relation), -100, 100)
		if r.to != r.defender:
			faction_relations[r.to] = clampi(relation(r.to) + int(r.relation), -100, 100)
		var owner_name: String = DataDB.get_faction(r.to).get("name", r.to)
		notify_war("Odbito gród %s! Wraca pod władzę: %s." % [nm, owner_name], "good")
		Chronicle.add_log(self, { "day": day, "id": "retake_%s_%d" % [loc_id, day], "kind": "war", "title": "Odbito %s" % nm,
			"text": "Rozbiłeś załogę Pomiotu w %s. Zaraza zaczyna się cofać, a miasto wraca do: %s." % [nm, owner_name] })
	parties_dirty = true
	EventBus.party_changed.emit()


## Krok wojny armii o dh godzin (woła mapa po przesunięciu oddziałów).
func war_step(dh: float) -> void:
	for entry in Chronicle.war_step(self, dh):
		EventBus.chronicle_event.emit(entry)
	for m in Realm.think(self):
		EventBus.notify.emit(m.text, m.kind)


func notify_war(text: String, kind: String) -> void:
	EventBus.notify.emit(text, kind)


## Aktualny właściciel miejsca: zdobycz wojenna albo frakcja z danych.
func location_faction(location_id: String) -> String:
	return String(location_owner.get(location_id, DataDB.get_location(location_id).get("faction", "")))


func _new_day() -> void:
	var state := { "day": day, "gold": gold, "food": food, "morale": morale, "party": party }
	var full_need := Economy.food_need(party, DataDB.economy())
	var saved_food := (full_need - food_need()) if food >= full_need else 0
	var msgs := Economy.apply_day(state, DataDB.units, DataDB.economy(), rng)
	state.food += saved_food
	var old_size := party_size()
	Trade.recover(market_pressure, DataDB.goods_cfg)
	var healed := BattleOutcome.heal_wounded(party, wounded, float(DataDB.battle.get("result", {}).get("wounded_heal_chance_per_day", 0.25)) + perk("heal"), rng)
	_pay_companions(msgs)
	_expire_quests(msgs)
	_lords_day(msgs, state)
	_companions_day(msgs)
	msgs.append_array(SiegeInside.on_day(self, rng))
	if healed > 0:
		msgs.append({ "text": "Ranni wracają do szeregu: %d." % healed, "kind": "good" })
	gold = state.gold
	food = state.food
	morale = state.morale
	msgs.append_array(Career.on_new_day(self, rng))
	msgs.append_array(Realm.on_new_day(self, rng))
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


# --- bohater, ekwipunek, towarzysze ---

func hero_battle_stats() -> Dictionary:
	return Hero.battle_stats(hero, DataDB.battle.hero, DataDB.hero, DataDB.items, DataDB.perks)


func battle_companions() -> Array:
	var out := []
	for id in companions:
		if DataDB.companions.has(id) and not is_detached(id) and not companion_injury.has(id):
			var cd: Dictionary = Campfire.apply_boost(DataDB.companions[id], companion_story.boost.get(id, {}))
			cd["role"] = companion_roles.get(id, "hero")
			cd["loyalty"] = Campfire.loyalty(companion_story, id, DataDB.campfire)
			out.append(cd)
	return out


func is_detached(companion_id: String) -> bool:
	for d in detachments:
		if d.companion == companion_id:
			return true
	return false


func cycle_companion_role(id: String) -> String:
	var roles := ["hero", "inf", "cav", "ranged"]
	var r: String = roles[(roles.find(companion_roles.get(id, "hero")) + 1) % roles.size()]
	companion_roles[id] = r
	return r


## Odłącza ludzi pod komendę towarzysza i stawia oddział obok bohatera.
func create_detachment(companion_id: String, units: Dictionary) -> String:
	if not companions.has(companion_id) or is_detached(companion_id):
		return "Ten towarzysz już dowodzi innym oddziałem."
	var taken := Detachments.split(party, units)
	if taken.is_empty():
		return "Wybierz ludzi do oddziału."
	var pos := Vector2(party_position.x + 0.8, party_position.z + 0.8)
	var d := Detachments.make(next_det_id, DataDB.companions[companion_id], taken, pos, player_faction)
	next_det_id += 1
	detachments.append(d)
	EventBus.party_changed.emit()
	return ""


func find_detachment(id: int) -> Dictionary:
	for d in detachments:
		if int(d.id) == id:
			return d
	return {}


func order_detachment(id: int, order: String, target := "") -> void:
	var d := find_detachment(id)
	if d.is_empty():
		return
	d.order = order
	d.target = target


## Oddział dołącza z powrotem do drużyny.
func rejoin_detachment(id: int) -> void:
	var d := find_detachment(id)
	if d.is_empty():
		return
	Detachments.merge(party, d.units)
	detachments.erase(d)
	EventBus.notify.emit("%s wraca pod twoją chorągiew (%d ludzi)." % [d.name, Detachments.size_of(d)], "good")
	EventBus.party_changed.emit()


## Starcie oddziału z bandą (rozstrzygane bez bohatera). Zwraca opis.
func detachment_fight(det_id: int, band_id: int) -> String:
	var d := find_detachment(det_id)
	var e := find_map_party(band_id)
	if d.is_empty() or e.is_empty():
		return ""
	var bcfg := DataDB.battle
	var r := AutoResolve.resolve(d.units, e.units, DataDB.units, false, bcfg, rng)
	for uid in r.player_fallen:
		d.units[uid] = int(d.units.get(uid, 0)) - int(r.player_fallen[uid])
		if int(d.units[uid]) <= 0:
			d.units.erase(uid)
	var cname: String = DataDB.companions.get(d.companion, {}).get("name", "Towarzysz")
	if r.won:
		var tiers := 0
		for uid in e.units:
			tiers += int(DataDB.get_unit(uid).get("tier", 1)) * int(e.units[uid])
		var loot := int(tiers * float(bcfg.result.loot_gold_per_tier) * 0.6)
		gold += loot
		map_parties.erase(e)
		_quest_band_beaten(band_id)
		EventBus.gold_changed.emit(gold)
		if d.units.is_empty():
			detachments.erase(d)
		return "%s rozbił: %s. Łup: %d zł." % [cname, e.name, loot]
	for uid in r.get("enemy_fallen", {}):
		e.units[uid] = int(e.units.get(uid, 0)) - int(r.enemy_fallen[uid])
		if int(e.units[uid]) <= 0:
			e.units.erase(uid)
	if e.units.is_empty():
		map_parties.erase(e)
	detachments.erase(d)
	return "%s przegrał z: %s. Oddział rozbity, on sam ledwie uszedł z życiem." % [cname, e.name]


## Starcie dwóch oddziałów z mapy (bez bohatera). Pokonany znika, zwycięzca ponosi straty.
## Zwraca { winner_name, loser_name, x, z } albo {} gdy któregoś już nie ma.
func map_party_clash(a: Dictionary, b: Dictionary) -> Dictionary:
	if a.is_empty() or b.is_empty() or not map_parties.has(a) or not map_parties.has(b):
		return {}
	var r := AutoResolve.resolve(a.units, b.units, DataDB.units, false, DataDB.battle, rng)
	var win: Dictionary = a if r.won else b
	var lose: Dictionary = b if r.won else a
	var wf: Dictionary = r.player_fallen if r.won else r.enemy_fallen
	for uid in wf:
		win.units[uid] = int(win.units.get(uid, 0)) - int(wf[uid])
		if int(win.units[uid]) <= 0:
			win.units.erase(uid)
	var rep := { "winner_name": win.get("name", "Oddział"), "loser_name": lose.get("name", "Oddział"),
		"x": (float(a.x) + float(b.x)) * 0.5, "z": (float(a.z) + float(b.z)) * 0.5 }
	map_parties.erase(lose)
	if win.units.is_empty():
		map_parties.erase(win)
	# bandę ze zlecenia pokonał ktoś inny: zlecenie nie jest wykonane i po prostu wygaśnie
	return rep


func is_raided(location_id: String) -> bool:
	return float(raided_until.get(location_id, 0.0)) > now_hours()


## Banda łupi wieś (z cooldownem). Zmniejsza pulę rekrutów. Zwraca true, gdy napad się odbył.
func raid_village(location_id: String) -> bool:
	if is_raided(location_id):
		return false
	var mp: Dictionary = DataDB.battle.map_parties
	raided_until[location_id] = now_hours() + float(mp.get("raid_cooldown_hours", 72))
	var pool: Dictionary = recruit_pools.get(location_id, {}).get("units", {})
	var keep := 1.0 - float(mp.get("raid_pool_share", 0.5))
	for uid in pool.keys():
		pool[uid] = int(floor(int(pool[uid]) * keep))
		if int(pool[uid]) <= 0:
			pool.erase(uid)
	return true


func detachment_wages() -> int:
	var w := 0
	for d in detachments:
		w += Economy.weekly_wage(d.units, DataDB.units)
	return w


## Suma premii z umiejętności towarzyszy danego rodzaju (drill/heal/trade/scout).
func perk(kind: String) -> float:
	var v := 0.0
	for id in companions:
		var cd: Dictionary = DataDB.companions.get(id, {})
		if cd.get("perk", "") == kind:
			v += float(cd.get("perk_value", 0.0))
	return v + Perks.sum(hero, kind, DataDB.perks)


func trade_discount() -> float:
	return Hero.trade_discount(hero, DataDB.hero, perk("trade"))


# --- kupiectwo ---

func trade_pressure(location_id: String, good_id: String) -> int:
	return int(market_pressure.get(location_id, {}).get(good_id, 0))


func trade_buy_total(location_id: String, good_id: String, n: int) -> int:
	return Trade.buy_total(WorldEvents.goods_cfg_for(DataDB.goods_cfg, world_state, location_id, day), good_id, DataDB.get_location(location_id), trade_pressure(location_id, good_id),
			n, day, relation(DataDB.get_location(location_id).get("faction", "")), trade_discount(), is_raided(location_id))


func trade_sell_total(location_id: String, good_id: String, n: int) -> int:
	return Trade.sell_total(WorldEvents.goods_cfg_for(DataDB.goods_cfg, world_state, location_id, day), good_id, DataDB.get_location(location_id), trade_pressure(location_id, good_id),
			n, day, relation(DataDB.get_location(location_id).get("faction", "")), trade_discount(), is_raided(location_id))


func cargo_free_for(good_id: String) -> int:
	return Trade.room_for(DataDB.goods_cfg, cargo, party_size() + 1, good_id)


## Kupuje n sztuk towaru; zwraca tekst błędu albo "".
func trade_buy(location_id: String, good_id: String, n: int) -> String:
	if n <= 0:
		return ""
	if cargo_free_for(good_id) < n:
		return "Brak miejsca na wozach."
	var cost := trade_buy_total(location_id, good_id, n)
	if gold < cost:
		return "Brak złota."
	gold -= cost
	cargo[good_id] = int(cargo.get(good_id, 0)) + n
	var m: Dictionary = market_pressure.get_or_add(location_id, {})
	m[good_id] = int(m.get(good_id, 0)) + n
	remember_prices(location_id)
	EventBus.gold_changed.emit(gold)
	return ""


## Sprzedaje n sztuk towaru z wozów; zwraca tekst błędu albo "".
func trade_sell(location_id: String, good_id: String, n: int) -> String:
	if n <= 0:
		return ""
	if int(cargo.get(good_id, 0)) < n:
		return "Nie masz tyle towaru."
	gold += trade_sell_total(location_id, good_id, n)
	cargo[good_id] = int(cargo[good_id]) - n
	if int(cargo[good_id]) <= 0:
		cargo.erase(good_id)
	var m: Dictionary = market_pressure.get_or_add(location_id, {})
	m[good_id] = int(m.get(good_id, 0)) - n
	remember_prices(location_id)
	EventBus.gold_changed.emit(gold)
	return ""


## Zapamiętuje ceny skupu wszystkich towarów w mieście (do podpowiedzi "gdzie drożej").
func remember_prices(location_id: String) -> void:
	for g in DataDB.goods_cfg.get("goods", []):
		var by_loc: Dictionary = price_memory.get_or_add(g.id, {})
		by_loc[location_id] = { "sell": trade_sell_total(location_id, g.id, 1), "day": day }


## Najlepsza znana cena skupu towaru poza podanym miastem: { loc, sell, day } albo {}.
func best_known_sell(good_id: String, except_location: String) -> Dictionary:
	var best := {}
	var max_age := int(DataDB.goods_cfg.get("config", {}).get("price_memory_max_age_days", 60))
	for lid in price_memory.get(good_id, {}):
		var e: Dictionary = price_memory[good_id][lid]
		if lid == except_location or day - int(e.day) > max_age:
			continue
		if best.is_empty() or int(e.sell) > int(best.sell):
			best = { "loc": lid, "sell": int(e.sell), "day": int(e.day) }
	return best


func map_speed_mult() -> float:
	return (1.0 + perk("scout")) * Horses.speed_mult(hero, DataDB.items, float(DataDB.items_cfg.get("horse_loss", {}).get("on_foot_speed_mult", 0.7)))


func companion_wages() -> int:
	var w := detachment_wages()
	for id in companions:
		w += int(DataDB.companions.get(id, {}).get("wage", 0))
	return w


func _pay_companions(msgs: Array) -> void:
	if (companions.is_empty() and detachments.is_empty()) or (day - 1) % int(DataDB.economy().get("wage_interval_days", 7)) != 0:
		return
	var dw := detachment_wages()
	if dw > 0:
		gold = maxi(0, gold - dw)
		msgs.append({ "text": "Żołd dla oddziałów w polu: %d zł." % dw, "kind": "info" })
	for id in companions.duplicate():
		var cd: Dictionary = DataDB.companions.get(id, {})
		var w := int(cd.get("wage", 0))
		if gold >= w:
			gold -= w
		else:
			companions.erase(id)
			msgs.append({ "text": "%s odchodzi: nie dostał żołdu." % cd.get("name", "Towarzysz"), "kind": "bad" })


func learn_perk(id: String) -> bool:
	var ok := Perks.learn(hero, id, DataDB.perks)
	if ok:
		EventBus.party_changed.emit()
	return ok


func raise_attribute(a: String) -> bool:
	var ok := Hero.raise(hero, a, DataDB.hero)
	if ok:
		EventBus.party_changed.emit()
	return ok


func shop_items(location_id: String) -> Array:
	var t: String = DataDB.get_location(location_id).get("type", "village")
	var max_tier := int(DataDB.items_cfg.get("shop_max_tier", {}).get(t, 1))
	var out := []
	for id in DataDB.items:
		if int(DataDB.items[id].tier) <= max_tier:
			out.append(id)
	out.sort_custom(func(a, b): return [DataDB.items[a].slot, int(DataDB.items[a].tier)] < [DataDB.items[b].slot, int(DataDB.items[b].tier)])
	return out


func item_buy_price(id: String) -> int:
	return Hero.buy_price(DataDB.items[id], trade_discount())


func item_sell_price(id: String) -> int:
	return Hero.sell_price(DataDB.items[id], trade_discount(), DataDB.hero)


func owns_item(id: String) -> bool:
	return hero.inventory.has(id) or hero.equipment.values().has(id)


## Kupno i od razu założenie (stary przedmiot trafia do sakwy).
func buy_item(id: String) -> String:
	if not DataDB.items.has(id):
		return "Nie ma takiego towaru."
	var price := item_buy_price(id)
	if gold < price:
		return "Za mało złota."
	gold -= price
	hero.inventory.append(id)
	Hero.equip(hero, id, DataDB.items)
	EventBus.gold_changed.emit(gold)
	return ""


func sell_item(id: String) -> String:
	if not hero.inventory.has(id):
		return "Nie masz tego w sakwie."
	hero.inventory.erase(id)
	gold += item_sell_price(id)
	EventBus.gold_changed.emit(gold)
	return ""


func equip_item(id: String) -> bool:
	return Hero.equip(hero, id, DataDB.items)


func companion_available(location_id: String) -> Array:
	var out := []
	for id in DataDB.companions:
		if DataDB.companions[id].home == location_id and not companions.has(id) and not Realm.is_noble(self, id) and fame >= int(DataDB.companions[id].get("min_fame", 0)):
			out.append(id)
	return out


func hire_companion(id: String) -> String:
	var cd: Dictionary = DataDB.companions.get(id, {})
	if cd.is_empty() or companions.has(id) or Realm.is_noble(self, id):
		return "Ten człowiek nie szuka służby."
	var max_hired := int(DataDB.companions_cfg.get("max_hired", 0))   # 0 = bez limitu
	if max_hired > 0 and companions.size() >= max_hired:
		return "Więcej towarzyszy nie wyżywisz przy własnym stole."
	var price := int(round(float(cd.price) * (1.0 - trade_discount())))
	if gold < price:
		return "Za mało złota."
	gold -= price
	companions.append(id)
	Campfire.on_hired(companion_story, id, cd, DataDB.campfire)
	EventBus.gold_changed.emit(gold)
	EventBus.party_changed.emit()
	return ""


func dismiss_companion(id: String) -> void:
	companions.erase(id)
	EventBus.party_changed.emit()


# --- zadania ---

func tavern_offers(location_id: String) -> Array:
	var week := (day - 1) / 7
	var o: Dictionary = offers.get(location_id, {})
	if int(o.get("week", -1)) != week:
		var list := QuestGen.offers_for(DataDB.get_location(location_id), DataDB.quest_templates.values(), DataDB.locations,
			day, next_quest_id, int(DataDB.quests_cfg.get("offers_per_week", 2)), rng)
		next_quest_id += list.size()
		o = { "week": week, "list": list }
		offers[location_id] = o
	return o.list


func accept_quest(location_id: String, qid: int) -> String:
	if active_quests().size() >= int(DataDB.quests_cfg.get("max_active", 5)):
		return "Masz już dość zobowiązań."
	for q in tavern_offers(location_id):
		if int(q.id) == qid:
			offers[location_id].list.erase(q)
			q.state = "active"
			quests.append(q)
			EventBus.hint_trigger.emit("quest")
			EventBus.party_changed.emit()
			return ""
	return "Tej propozycji już nie ma."


func active_quests() -> Array:
	return quests.filter(func(q): return q.get("state", "") == "active")


func completable_quests(location_id: String) -> Array:
	return active_quests().filter(func(q): return QuestGen.can_complete(q, location_id, party_size()))


func complete_quest(qid: int) -> String:
	for q in active_quests():
		if int(q.id) != qid:
			continue
		if q.type == "recruit_men":
			_hand_over_men(int(q.men))
		q.state = "done"
		quests.erase(q)
		gold += int(q.reward_gold)
		fame += int(q.reward_fame)
		Career.on_quest(self, q)
		var f: String = q.get("faction", "")
		if f != "":
			faction_relations[f] = clampi(relation(f) + int(q.reward_relation), -100, 100)
		EventBus.gold_changed.emit(gold)
		EventBus.party_changed.emit()
		return ""
	return "Nie ma takiego zadania."


## Oddaje N ludzi, zaczynając od najsłabszych.
func _hand_over_men(n: int) -> void:
	var ids := party.keys()
	ids.sort_custom(func(a, b): return int(DataDB.get_unit(a).tier) < int(DataDB.get_unit(b).tier))
	for uid in ids:
		while n > 0 and int(party.get(uid, 0)) > 0:
			party[uid] = int(party[uid]) - 1
			n -= 1
		if int(party.get(uid, 0)) <= 0:
			party.erase(uid)


func _expire_quests(msgs: Array) -> void:
	for q in active_quests():
		if QuestGen.expired(q, day):
			quests.erase(q)
			var f: String = q.get("faction", "")
			if f != "":
				faction_relations[f] = clampi(relation(f) + int(DataDB.quests_cfg.get("fail_relation", -3)), -100, 100)
			if q.type == "destroy_band":
				var band := find_map_party(int(q.get("band_id", -1)))
				if not band.is_empty():
					band.erase("quest")
			msgs.append({ "text": "Termin minął: %s. Zleceniodawca jest niezadowolony." % q.name, "kind": "bad" })


func _quest_band_beaten(band_id: int) -> void:
	for q in active_quests():
		if q.type == "destroy_band" and int(q.get("band_id", -1)) == band_id:
			q["band_done"] = true
			EventBus.notify.emit("Zlecenie wykonane: banda rozbita. Wróć po zapłatę do: " + DataDB.get_location(q.giver).get("name", ""), "good")


# --- werbunek ---

func recruit_pool(location_id: String) -> Dictionary:
	if WorldEvents.pool_blocked(world_state, location_id, day):
		return {}
	var cfg := DataDB.economy()
	var week := Economy.week_of(day, cfg)
	var entry: Dictionary = recruit_pools.get(location_id, {})
	if entry.is_empty() or int(entry.get("week", -1)) != week:
		var loc := DataDB.get_location(location_id)
		var people := location_faction(location_id)
		if people == Realm.ID:
			people = String(loc.get("faction", "rp"))   # we własnym państwie służy lud tej ziemi
		var units := DataDB.units_of_faction(people).filter(func(u): return Infection.recruitable(u) and Bielsko.generic_recruitable(u))
		entry = { "week": week, "units": Economy.generate_pool(loc, units, week, cfg) }
		entry.units.merge(Bielsko.extra_pool(location_id, week), true)
		entry.units.merge(Spells.wizard_pool(location_id, String(loc.get("type", "village")), location_faction(location_id), relation(location_faction(location_id)), week, DataDB.units), true)
		recruit_pools[location_id] = entry
	return entry.units


## Sanktuarium (Angels): stan pielgrzymki w tym miejscu ("" gdy to nie sanktuarium).
func sanctuary_status(location_id: String) -> String:
	return Angels.sanctuary_status(DataDB.angels, angel_state, location_id, fame, relation(location_faction(location_id)), day, party)


## Ofiara na sanktuarium i początek czuwania. Zwraca "" albo powód odmowy.
func sanctuary_donate() -> String:
	var s: Dictionary = DataDB.angels.get("sanctuary", {})
	var cost := int(s.get("donation", 0))
	if gold < cost:
		return "Brakuje złota na ofiarę."
	gold -= cost
	angel_state["vigil_day"] = day
	return ""


## Po czuwaniu anioł dołącza do oddziału (bez limitu miejsc, bez żołdu).
func sanctuary_claim() -> String:
	var location := String(DataDB.angels.get("sanctuary", {}).get("location", ""))
	if sanctuary_status(location) != "ready":
		return String(DataDB.angels.get("texts", {}).get("not_yet", "Jeszcze nie.")) % Angels.vigil_days_left(DataDB.angels, angel_state, day)
	var uid := Angels.unit_id(DataDB.angels)
	party[uid] = int(party.get(uid, 0)) + 1
	angel_state["grants"] = int(angel_state.get("grants", 0)) + 1
	angel_state["vigil_day"] = -1
	return ""


func recruit_cost(location_id: String, unit_id: String) -> int:
	var loc := DataDB.get_location(location_id)
	return int(round(Economy.recruit_cost(DataDB.get_unit(unit_id), relation(location_faction(location_id)), DataDB.economy()) * (1.0 - trade_discount() * 0.5) * (1.0 - minf(0.5, perk("recruit"))) * Chronicle.recruit_mult(chronicle_flags, day)))


## Zwraca "" gdy się udało, inaczej powód odmowy.
func recruit(location_id: String, unit_id: String, n: int = 1) -> String:
	var loc := DataDB.get_location(location_id)
	if not Economy.can_recruit_from(relation(location_faction(location_id)), DataDB.economy()):
		return "Tutejsi nie chcą służyć pod twoją chorągwią."
	if not Infection.recruitable(DataDB.get_unit(unit_id)):
		return "Tych nikt nie najmie."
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
	var loc := DataDB.get_location(location_id)
	var rel := relation(location_faction(location_id))
	# ceny: handel bohatera i stosunki z panami miasta (-100..100 -> +15%..-15%)
	var mult := (1.0 - trade_discount()) * (1.0 - rel * 0.0015)
	mult *= WorldEvents.food_mult(world_state, location_id, day)
	return maxi(1, int(round(Economy.food_bundle_price(loc.get("type", "town"), DataDB.economy()) * mult)))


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


func start_battle(enemy_id: int, terrain: String, surprise := "") -> void:
	var e := find_map_party(enemy_id)
	pending_battle = { "source": "map", "enemy_id": enemy_id, "enemy_name": e.get("name", "Wróg"), 
		"enemy_faction": e.get("faction", "bandy"), "enemy_units": e.get("units", {}).duplicate(), "terrain": terrain, "surprise": surprise }
	if String(e.get("lord_id", "")) != "":
		pending_battle["enemy_lord"] = Lords.def(String(e.lord_id))
		Lords.state(String(e.lord_id)).met = true


## Szybkie rozstrzygnięcie starcia z oddziałem z mapy. Zwraca raport jak po bitwie.
func auto_battle(enemy_id: int) -> Dictionary:
	var e := find_map_party(enemy_id)
	var bcfg := DataDB.battle
	var fighters := BattleRules.pick_fighters(party, DataDB.units, int(bcfg.max_per_side))
	var enemy := BattleRules.pick_fighters(e.get("units", {}), DataDB.units, int(bcfg.max_per_side))
	var r := AutoResolve.resolve(fighters, enemy, DataDB.units, true, bcfg, rng)
	pending_battle = { "source": "map", "enemy_id": enemy_id, "enemy_name": e.get("name", "Wróg"), "enemy_faction": e.get("faction", "bandy") }
	return finish_battle(r, fighters)


## Stosuje wynik bitwy (z BattleSim.summary() albo AutoResolve) i aktualizuje bandę na mapie.
func finish_battle(result: Dictionary, participants: Dictionary) -> Dictionary:
	var st := { "party": party, "wounded": wounded, "unit_xp": unit_xp, "gold": gold, "morale": morale, "fame": fame }
	var rcfg: Dictionary = DataDB.battle.result.duplicate()
	rcfg.xp_per_enemy_tier = float(rcfg.xp_per_enemy_tier) * (1.0 + perk("drill"))
	rcfg.loot_gold_per_tier = float(rcfg.loot_gold_per_tier) * (1.0 + perk("loot"))
	var report := BattleOutcome.apply(st, result, participants, DataDB.units, rcfg, rng)
	report["hero_unhorsed"] = bool(result.get("hero_unhorsed", false))
	var ally_lines := BattleAllies.settle(st, result, report, pending_battle, map_parties, detachments,
			party_size() + 1, float(DataDB.battle.get("allies", {}).get("loot_share", 0.6)))
	if not ally_lines.is_empty():
		report["ally_lines"] = ally_lines
	_hero_after_battle(result, report)
	gold = st.gold
	morale = st.morale
	fame = st.fame
	report["enemy_name"] = pending_battle.get("enemy_name", "")
	_battle_politics(pending_battle.get("enemy_faction", "bandy"))
	Career.on_battle(self, result, String(pending_battle.get("enemy_faction", "bandy")))
	var eid := int(pending_battle.get("enemy_id", -1))
	var e := find_map_party(eid)
	if not e.is_empty():
		_lord_after_battle(e, result, report)
		if result.won:
			Campaign.on_party_beaten(self, e)
			Infection.on_army_beaten(self, e)
			Chronicle.on_army_beaten(self, e)
			map_parties.erase(e)
			if String(e.get("garrison_of", "")) != "":
				infection_victory(String(e.garrison_of))
			_quest_band_beaten(eid)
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
	if pending_battle.has("siege"):
		SiegeRules.after_battle(self, result, report)
	if pending_battle.has("sortie"):
		SiegeInside.after_sortie(self, result, report)
	Campaign.on_battle_end(self, pending_battle, bool(result.won))
	if result.won:
		for r in Campfire.on_win(companion_story, companions, companion_injury, DataDB.companions, DataDB.campfire):
			companion_quest_result(r)
	pending_battle = {}
	EventBus.gold_changed.emit(gold)
	EventBus.morale_changed.emit(morale)
	EventBus.party_changed.emit()
	EventBus.battle_finished.emit(report)
	return report


## Wódz oddziału po bitwie: pokonany trafia do niewoli (rozmowa z jeńcem), a zwycięski może pojmać gracza.
func _lord_after_battle(e: Dictionary, result: Dictionary, report: Dictionary) -> void:
	var lid := String(e.get("lord_id", ""))
	if lid == "" or not Lords.defs().has(lid):
		return
	var place := Lords.nearest_place_id(float(e.get("x", party_position.x)), float(e.get("z", party_position.z)))
	var nm: String = Lords.defs()[lid].name
	if result.won:
		Lords.on_defeated(lid, day, place)
		report["lord_note"] = "Pokonałeś dowódcę: %s." % nm
		if Lords.capturable(lid):
			lord_event = { "type": "prisoner", "lord_id": lid, "place": place }
			report["lord_note"] = "%s trafia do twojej niewoli." % nm
	else:
		Lords.state(lid).met = true
		if Lords.roll_player_capture(lid, rng):
			Lords.remember(lid, "captured_you", day, place)
			var out := Lords.capture_outcome(lid, gold)
			lord_event = { "type": "captured", "lord_id": lid, "place": place, "outcome": out }
			report["lord_note"] = "%s bierze cię do niewoli." % nm
		else:
			report["lord_note"] = "%s pozwala ci uciec z pola." % nm


## Rozmowa z jeńcem: choice = ransom | release | handover | keep. Zwraca opis skutków.
func resolve_prisoner(lord_id: String, choice: String) -> Dictionary:
	var place := String(lord_event.get("place", ""))
	var st := { "gold": gold, "fame": fame, "faction_relations": faction_relations, "player_faction": player_faction }
	var rep := Lords.resolve_prisoner(lord_id, choice, st, day, place)
	gold = int(st.gold)
	fame = int(st.fame)
	if lord_event.get("type", "") == "prisoner" and String(lord_event.get("lord_id", "")) == lord_id:
		lord_event = {}
	EventBus.gold_changed.emit(gold)
	EventBus.party_changed.emit()
	return rep


## Gracz w niewoli: choice = accept | ransom | escape. Czas płynie, oddział budzi się w najbliższym własnym mieście.
func resolve_capture(choice: String) -> Dictionary:
	var o: Dictionary = lord_event.get("outcome", {})
	var lid := String(lord_event.get("lord_id", ""))
	if o.is_empty():
		lord_event = {}
		return {}
	var st := { "gold": gold, "hero": hero, "party": party }
	var rep := Lords.resolve_capture(o, choice, st, rng)
	gold = int(st.gold)
	if String(o.kind) == "released":
		Lords.remember(lid, "released_you", day, String(lord_event.get("place", "")))
	elif int(rep.get("paid", 0)) > 0:
		Lords.remember(lid, "ransom_you", day, String(lord_event.get("place", "")))
	lord_event = {}
	_wake_after_capture()
	var days := int(rep.days)
	if days > 0:
		advance_time(24.0 * days)
	else:
		advance_time(float(Lords.cfg().get("captivity", {}).get("wake_hours", 8)))
	immune_until = now_hours() + float(DataDB.battle.map_parties.get("immunity_hours", 6))
	EventBus.gold_changed.emit(gold)
	EventBus.party_changed.emit()
	return rep


## Przenosi oddział do najbliższego miasta własnej strony.
func _wake_after_capture() -> void:
	var best := ""
	var bd := 1e9
	var here := Vector2(party_position.x, party_position.z)
	for lid in DataDB.locations:
		var l: Dictionary = DataDB.locations[lid]
		if l.get("type", "") == "village" or String(location_owner.get(lid, l.get("faction", ""))) != player_faction:
			continue
		var dd := here.distance_to(Vector2(float(l.x), float(l.z)))
		if dd < bd:
			bd = dd
			best = lid
	if best == "":
		best = String(DataDB.balance.get("start", {}).get("location", "lwow"))
	var loc := DataDB.get_location(best)
	party_position = Vector3(float(loc.get("x", 0.0)), 0.0, float(loc.get("z", 0.0)))
	current_location = ""
	parties_dirty = true


## Codzienne sprawy wodzów: ucieczki i wykupy jeńców, odświeżenie nemezis na mapie.
func _lords_day(msgs: Array, state: Dictionary) -> void:
	if lords.is_empty() and map_parties.is_empty():
		return
	for ev in Lords.daily_step(lords, day, rng):
		var nm: String = Lords.defs().get(ev.id, {}).get("name", "Jeniec")
		match String(ev.kind):
			"escaped":
				msgs.append({ "text": "%s uciekł z twojej niewoli!" % nm, "kind": "warn" })
			"ransomed":
				state.gold = int(state.gold) + int(ev.gold)
				msgs.append({ "text": "Swoi wykupili: %s. Do skarbca wpada %d zł." % [nm, int(ev.gold)], "kind": "good" })
			"freed":
				msgs.append({ "text": "%s wrócił do swoich w wymianie jeńców." % nm, "kind": "info" })
	for p in map_parties:
		if p.has("lord_id"):
			p["nemesis"] = Lords.is_nemesis(String(p.lord_id))


## Towarzysze: powrót z ran i kwestie na szlaku.
func _companions_day(msgs: Array) -> void:
	for id in companion_injury.keys():
		if day >= int(companion_injury[id]):
			companion_injury.erase(id)
			var cd: Dictionary = DataDB.companions.get(id, {})
			if companions.has(id):
				var t := CompanionLife.line(cd, "return", rng)
				msgs.append({ "text": "%s wraca do sił.%s" % [cd.get("name", id), (" «" + t + "»") if t != "" else ""], "kind": "good" })
	_companions_story_day(msgs)
	var remark := CompanionLife.daily_remark(companions, DataDB.companions, companion_injury,
		float(Lords.cfg().get("companions", {}).get("banter_chance_per_day", 0.22)), rng)
	if not remark.is_empty():
		msgs.append({ "text": String(remark.text), "kind": "info" })


## Dzienny krok charakteru towarzyszy: odejścia przy zerowej lojalności i wieczorne sceny przy ognisku.
func _companions_story_day(msgs: Array) -> void:
	var r := Campfire.day_tick(companion_story, companions, companion_injury, DataDB.campfire.get("scenes", []), day, DataDB.campfire, rng)
	for id in r.leave:
		var nm := String(DataDB.companions.get(id, {}).get("name", id))
		companions.erase(id)
		companion_roles.erase(id)
		companion_story.loyalty.erase(id)
		msgs.append({ "text": "%s traci cierpliwość i odchodzi z pocztu." % nm, "kind": "bad" })
		Chronicle.add_log(self, { "day": day, "id": "comp_left_%s_%d" % [id, day], "kind": "personal", "title": "%s odchodzi" % nm,
			"text": "Po długich nieporozumieniach %s opuścił twój poczet." % nm })
	for id in companions:
		var loy := Campfire.loyalty(companion_story, id, DataDB.campfire)
		if loy <= int(DataDB.campfire.get("loyalty_warn_at", 22)) and day % 5 == 0:
			msgs.append({ "text": "%s jest coraz bardziej rozgoryczony. Porozmawiaj z nim przy ognisku." % DataDB.companions.get(id, {}).get("name", id), "kind": "warn" })


## Los towarzysza ranionego w bitwie: czasem dramatyczna scena (ciężka rana albo bohaterska śmierć) z wpisem w kronice.
func _companion_drama(id: String, report: Dictionary, force := "") -> void:
	var cd: Dictionary = DataDB.companions.get(id, {})
	var dr := {}
	if force == "death":
		dr = Campfire.drama_roll(id, cd, { "drama": { "chance_down": 2.0, "death_share": 2.0, "default": DataDB.campfire.get("drama", {}).get("default", {}) } }, true, rng)
	else:
		dr = Campfire.drama_roll(id, cd, DataDB.campfire, false, rng)
	if String(dr.kind) == "":
		return
	if String(dr.kind) == "wound":
		var mult := float(DataDB.campfire.get("drama", {}).get("wound_days_mult", 2.0))
		companion_injury[id] = day + int(round(float(int(companion_injury.get(id, day)) - day) * mult))
		Campfire.shift(companion_story, id, int(DataDB.campfire.get("drama", {}).get("wound_loyalty", 10)), DataDB.campfire)
	if String(dr.kind) == "death":
		companion_story.quest.erase(id)
	var list: Array = report.get("companion_drama", [])
	list.append({ "title": dr.title, "text": dr.text, "kind": dr.kind })
	report["companion_drama"] = list
	Chronicle.add_log(self, { "day": day, "id": "comp_%s_%s_%d" % [dr.kind, id, day], "kind": "personal", "title": String(dr.title), "text": String(dr.text) })


## Zastosowanie nagrody za krok osobistego zadania towarzysza i kolejka karty "quest_done".
func companion_quest_result(r: Dictionary) -> void:
	if r.is_empty():
		return
	var rw: Dictionary = r.get("reward", {})
	gold = maxi(0, gold + int(rw.get("gold", 0)))
	fame += int(rw.get("fame", 0))
	EventBus.gold_changed.emit(gold)
	companion_story.pending.append({ "kind": "quest_done", "id": String(r.get("id", "")), "title": r.title, "done": r.done, "reward": rw, "finished": r.get("finished", false) })
	if r.get("finished", false):
		var nm := String(DataDB.companions.get(r.get("id", ""), {}).get("name", ""))
		Chronicle.add_log(self, { "day": day, "id": "comp_quest_%s" % String(r.get("id", "")), "kind": "personal", "title": "Sprawa %s" % nm, "text": String(r.done) })
	else:
		companion_story.pending.append({ "kind": "quest_start", "id": String(r.get("id", "")) })


## Wejście do miasta: krok "jedź do" zadania osobistego towarzysza.
func companion_visit(loc: String) -> void:
	var r := Campfire.on_visit(companion_story, companions, companion_injury, DataDB.companions, loc, DataDB.campfire)
	companion_quest_result(r)


## Towarzysze, którzy padli w bitwie: rany na kilka dni albo (przy włączonej opcji) śmierć.
func _companions_down(names: Array, report: Dictionary) -> void:
	var r := CompanionLife.apply_down(names, DataDB.companions, day, Lords.cfg(), perk("heal"),
		bool(Settings.get_value("companion_death", false)), rng)
	var inj := []
	for id in r.injured:
		companion_injury[id] = int(r.injured[id])
		inj.append(String(DataDB.companions[id].name))
		_companion_drama(id, report)
	var dead := []
	for id in r.dead:
		companions.erase(id)
		companion_roles.erase(id)
		dead.append(String(DataDB.companions[id].name))
		_companion_drama(id, report, "death")
	if not inj.is_empty():
		report["companions_injured"] = inj
	if not dead.is_empty():
		report["companions_dead"] = dead


## Czyny bohatera (HeroDuelist): seria, kontry i szał dają doświadczenie, a wielka seria sławę.
func _hero_deeds(result: Dictionary, report: Dictionary) -> int:
	var dc: Dictionary = DataDB.battle.get("hero_combat", {}).get("deeds", {})
	var kills := int(result.get("hero_kills", 0))
	var streak := int(result.get("hero_streak", 0))
	var rip := int(result.get("hero_ripostes", 0))
	if dc.is_empty() or kills <= 0:
		return 0
	var xp := streak * int(dc.get("xp_per_streak", 4)) + rip * int(dc.get("xp_per_riposte", 5))
	var parts := ["twoja szabla: %d" % kills]
	if streak >= 2:
		parts.append("najdłuższa seria: %d" % streak)
	if rip > 0:
		parts.append("kontry: %d" % rip)
	report["deeds"] = "Czyny: " + "  ·  ".join(PackedStringArray(parts))
	var title := ""
	for t in dc.get("titles", []):
		if streak >= int(t.streak):
			title = String(t.name)
			fame += int(t.fame)
			report["deeds_title"] = "%s! +%d sławy" % [title, int(t.fame)]
			break
	return xp


func _hero_after_battle(result: Dictionary, report: Dictionary) -> void:
	var tiers := 0
	var max_tier := 1
	for uid in result.get("enemy_defeated", {}):
		var t := int(DataDB.get_unit(uid).get("tier", 1))
		tiers += t * int(result.enemy_defeated[uid])
		max_tier = maxi(max_tier, t)
	if not result.won:
		tiers = int(tiers * 0.3)
	var hxp := tiers * int(DataDB.hero.get("xp_per_enemy_tier", 7)) + int(result.get("hero_kills", 0)) * 3
	hxp += _hero_deeds(result, report)
	report["hero_xp"] = hxp
	var lv := Hero.add_xp(hero, hxp, DataDB.hero)
	if lv > 0:
		report["level_up"] = int(hero.level)
		EventBus.hint_trigger.emit("level_up")
		Perks.on_level_up(hero, lv, DataDB.perks)
		EventBus.notify.emit("Awans! Poziom %d. Rozdaj punkty i wybierz nową umiejętność (karta postaci)." % int(hero.level), "good")
	if result.won:
		var item := Hero.roll_loot(tiers, mini(3, max_tier), DataDB.hero, DataDB.items, rng)
		if item != "":
			hero.inventory.append(item)
			report["item"] = DataDB.items[item].name
	if Horses.roll_loss(bool(result.get("hero_unhorsed", false)), bool(result.won), DataDB.items_cfg.get("horse_loss", {}), rng):
		report["horse_lost"] = Horses.lose(hero, DataDB.items)
		EventBus.notify.emit("Koń przepadł: %s. Kup nowego w zbrojowni." % report.horse_lost, "bad")
	if not result.get("companions_down", []).is_empty():
		report["companions_down"] = result.companions_down
		_companions_down(result.companions_down, report)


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
		"map_geo": MAP_GEO,
		"party": party.duplicate(),
		"faction_relations": faction_relations.duplicate(),
		"recruit_pools": recruit_pools.duplicate(true),
		"last_tavern_day": last_tavern_day.duplicate(),
		"duel_last_day": duel_last_day,
		"angel_state": angel_state.duplicate(),
		"wounded": wounded.duplicate(),
		"unit_xp": unit_xp.duplicate(),
		"map_parties": map_parties.duplicate(true),
		"next_party_id": next_party_id,
		"parties_seeded": parties_seeded,
		"raided_until": raided_until.duplicate(),
		"spawn_hours": spawn_hours,
		"immune_until": immune_until,
		"ambush_hidden": ambush_hidden,
		"hero": hero.duplicate(true),
		"companions": companions.duplicate(),
		"quests": quests.duplicate(true),
		"offers": offers.duplicate(true),
		"next_quest_id": next_quest_id,
		"companion_roles": companion_roles.duplicate(),
		"companion_story": companion_story.duplicate(true),
		"detachments": detachments.duplicate(true),
		"next_det_id": next_det_id,
		"location_owner": location_owner.duplicate(),
		"chronicle_fired": chronicle_fired.duplicate(),
		"chronicle_log": chronicle_log.duplicate(true),
		"chronicle_flags": chronicle_flags.duplicate(),
		"campaign": campaign.duplicate(true),
		"sieges": sieges.duplicate(true),
		"player_siege": player_siege.duplicate(true),
		"siege_inside": siege_inside.duplicate(true),
		"lords": lords.duplicate(true),
		"lord_event": lord_event.duplicate(true),
		"companion_injury": companion_injury.duplicate(),
		"infection": infection.duplicate(),
		"infection_prev": infection_prev.duplicate(),
		"infection_shield": infection_shield.duplicate(),
		"nest_down_until": nest_down_until,
		"infection_started": infection_started,
		"orcs": orcs.duplicate(true),
		"strongholds": strongholds.duplicate(true),
		"swedes": swedes.duplicate(true),
		"basn": basn.duplicate(true),
		"bielsko": bielsko.duplicate(true),
		"event_hours": event_hours,
		"event_seen": event_seen.duplicate(),
		"event_last": event_last,
		"world_state": world_state.duplicate(true),
		"cargo": cargo.duplicate(),
		"market_pressure": market_pressure.duplicate(true),
		"price_memory": price_memory.duplicate(true),
		"career": career.duplicate(true),
		"realm": realm.duplicate(true),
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
	for f in DataDB.factions.values():   # zapis sprzed nowej frakcji (np. Szwecji): stosunki startowe
		if not faction_relations.has(String(f.id)):
			faction_relations[String(f.id)] = int(f.get("player_relation", 0))
	recruit_pools = {}
	var pools: Dictionary = d.get("recruit_pools", {})
	for lid in pools:
		recruit_pools[lid] = { "week": int(pools[lid].get("week", -1)), "units": _int_dict(pools[lid].get("units", {})) }
	last_tavern_day = _int_dict(d.get("last_tavern_day", {}))
	duel_last_day = int(d.get("duel_last_day", -999))
	angel_state = Angels.default_state()
	angel_state.merge(d.get("angel_state", {}), true)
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
	raided_until = {}
	var ru: Dictionary = d.get("raided_until", {})
	for k in ru:
		raided_until[k] = float(ru[k])
	spawn_hours = float(d.get("spawn_hours", 0.0))
	immune_until = float(d.get("immune_until", 0.0))
	ambush_hidden = bool(d.get("ambush_hidden", false))
	pending_battle = {}
	hero = d.get("hero", {}).duplicate(true)
	if hero.is_empty():
		hero = Hero.new_hero(DataDB.hero)
	hero.level = int(hero.get("level", 1))
	hero.xp = int(hero.get("xp", 0))
	hero.points = int(hero.get("points", 0))
	hero.attributes = _int_dict(hero.get("attributes", {}))
	hero.inventory = Array(hero.get("inventory", []))
	hero.perks = Array(hero.get("perks", []))
	hero.perk_points = int(hero.get("perk_points", 0))
	companions = Array(d.get("companions", []))
	quests = []
	for q in d.get("quests", []):
		var qq: Dictionary = q.duplicate(true)
		for k in ["id", "deadline", "reward_gold", "reward_relation", "reward_fame", "men", "band_id"]:
			if qq.has(k):
				qq[k] = int(qq[k])
		quests.append(qq)
	offers = d.get("offers", {}).duplicate(true)
	next_quest_id = int(d.get("next_quest_id", 1))
	companion_roles = d.get("companion_roles", {}).duplicate()
	detachments = []
	for dd in d.get("detachments", []):
		var q: Dictionary = dd.duplicate(true)
		q.id = int(q.get("id", 0))
		q.units = _int_dict(q.get("units", {}))
		detachments.append(q)
	next_det_id = int(d.get("next_det_id", 1))
	location_owner = d.get("location_owner", {}).duplicate()
	chronicle_fired = Array(d.get("chronicle_fired", []))
	chronicle_log = []
	for e in d.get("chronicle_log", []):
		var le: Dictionary = e.duplicate()
		le.day = int(le.get("day", 1))
		chronicle_log.append(le)
	chronicle_flags = _int_dict(d.get("chronicle_flags", {}))
	campaign = Campaign.default_state()
	campaign.merge(Dictionary(d.get("campaign", {})).duplicate(true), true)
	lords = {}
	var lds: Dictionary = d.get("lords", {})
	for k in lds:
		var ls: Dictionary = lds[k].duplicate(true)
		var base: Dictionary = Lords.default_state(String(k))
		for bk in base:
			if not ls.has(bk):
				ls[bk] = base[bk]
		ls.relation = int(ls.relation)
		ls.renown = int(ls.renown)
		ls.since = int(ls.since)
		var mem := []
		for m in ls.memory:
			mem.append({ "kind": String(m.get("kind", "")), "day": int(m.get("day", 0)), "place": String(m.get("place", "")) })
		ls.memory = mem
		lords[k] = ls
	lord_event = d.get("lord_event", {}).duplicate(true)
	companion_injury = _int_dict(d.get("companion_injury", {}))
	companion_story = Campfire.from_dict(d.get("companion_story", {}))
	sieges = {}
	var sg: Dictionary = d.get("sieges", {})
	for k in sg:
		sieges[k] = { "army": int(sg[k].get("army", -1)), "day": int(sg[k].get("day", 0)) }
		if bool(sg[k].get("player", false)):
			sieges[k]["player"] = true
	player_siege = d.get("player_siege", {}).duplicate(true)
	siege_inside = d.get("siege_inside", {}).duplicate(true)
	for k in ["day", "days", "garrison", "garrison_start", "relief_eta", "relief_id", "assaults"]:
		if player_siege.has(k):
			player_siege[k] = int(player_siege[k])
	infection = {}
	var inf: Dictionary = d.get("infection", {})
	for k in inf:
		infection[k] = float(inf[k])
	infection_prev = {}
	var ip: Dictionary = d.get("infection_prev", {})
	for k in ip:
		infection_prev[k] = String(ip[k])
	infection_shield = _int_dict(d.get("infection_shield", {}))
	nest_down_until = int(d.get("nest_down_until", 0))
	infection_started = bool(d.get("infection_started", false))
	orcs = Orcs.default_state()
	var oc: Dictionary = d.get("orcs", {})
	for k in oc.get("prev", {}):
		orcs.prev[String(k)] = String(oc.prev[k])
	orcs["down_until"] = int(oc.get("down_until", 0))
	strongholds = Strongholds.default_state()
	var sh: Dictionary = d.get("strongholds", {})
	strongholds["down"] = _int_dict(sh.get("down", {}))
	strongholds["lost"] = _int_dict(sh.get("lost", {}))
	swedes = Swedes.default_state()
	var sw: Dictionary = d.get("swedes", {})
	swedes["landings"] = int(sw.get("landings", 0))
	swedes["started"] = bool(sw.get("started", false))
	basn = Fairy.default_state()
	var bn: Dictionary = d.get("basn", {})
	basn["launched"] = int(bn.get("launched", 0))
	basn["started"] = bool(bn.get("started", false))
	basn["dragons"] = int(bn.get("dragons", 0))
	bielsko = Bielsko.default_state()
	var bs: Dictionary = d.get("bielsko", {})
	for k in ["cooldown_until", "loan_until", "sortie_until"]:
		bielsko[k] = int(bs.get(k, 0))
	bielsko["loan"] = _int_dict(bs.get("loan", {}))
	event_hours = float(d.get("event_hours", 0.0))
	event_seen = {}
	var es: Dictionary = d.get("event_seen", {})
	for k in es:
		event_seen[k] = float(es[k])
	event_last = String(d.get("event_last", ""))
	world_state = d.get("world_state", {}).duplicate(true)
	cargo = _int_dict(d.get("cargo", {}))
	market_pressure = {}
	var mpr: Dictionary = d.get("market_pressure", {})
	for lid in mpr:
		market_pressure[lid] = _int_dict(mpr[lid])
	price_memory = {}
	var pm: Dictionary = d.get("price_memory", {})
	for gid in pm:
		price_memory[gid] = {}
		for lid in pm[gid]:
			price_memory[gid][lid] = { "sell": int(pm[gid][lid].get("sell", 0)), "day": int(pm[gid][lid].get("day", 0)) }
	career = Career.normalize(d.get("career", {}))
	realm = Realm.normalize(d.get("realm", {}))
	if Realm.founded(self):
		faction_relations[Realm.ID] = 100
	Realm.sync(self)
	rng.seed = int(d.get("rng_seed", 1648))
	if d.has("rng_state"):
		rng.state = str(d.rng_state).to_int()
	if int(d.get("map_geo", 1)) < MAP_GEO:
		_relocate_after_new_map()
	in_game = true


## Zapis sprzed mapy na prawdziwej geografii: współrzędne nie pasują do nowej mapy.
## Oddział staje w ostatnim mieście (albo w punkcie startowym), oddziały na mapie losują się od nowa.
func _relocate_after_new_map() -> void:
	var lid := current_location
	if lid == "" or DataDB.get_location(lid).is_empty():
		lid = String(DataDB.balance.start.get("location", "lwow"))
		current_location = lid
	var loc := DataDB.get_location(lid)
	party_position = Vector3(float(loc.get("x", 0.0)), 0.0, float(loc.get("z", 0.0)))
	map_parties = []
	parties_seeded = false
	sieges = {}
	player_siege = {}
	for dd in detachments:
		dd["x"] = party_position.x
		dd["z"] = party_position.z


static func _int_dict(raw: Dictionary) -> Dictionary:
	var out := {}
	for k in raw:
		out[k] = int(raw[k])
	return out

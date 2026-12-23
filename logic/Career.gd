class_name Career
extends RefCounted
## Kariera: od wolnego najemnika do magnata. Stan siedzi w GameState.career:
##   { patron, faction, rank, service_days, merit, fiefs: [loc_id], fief_data: { loc: {...} },
##     last_pay_day, summons: {}, next_summons_day, ban_until, last_request_day, muster_week, muster_used }
## Czysta logika na `gs` (GameState albo atrapa z polami day, gold, food, fame, party, ...).
## Wszystkie liczby w data/career.json.


static func cfg() -> Dictionary:
	return DataDB.career


static func default_state() -> Dictionary:
	return { "patron": "", "faction": "", "rank": 0, "service_days": 0, "merit": 0, "fiefs": [], "fief_data": {},
		"last_pay_day": 0, "summons": {}, "next_summons_day": 0, "ban_until": 0, "last_request_day": -999,
		"muster_week": -1, "muster_used": 0 }


## Uzupełnia brakujące pola (stare zapisy) i czyści typy po wczytaniu z JSON.
static func normalize(raw: Dictionary) -> Dictionary:
	var d := default_state()
	for k in ["patron", "faction"]:
		d[k] = String(raw.get(k, d[k]))
	for k in ["rank", "service_days", "merit", "last_pay_day", "next_summons_day", "ban_until", "last_request_day", "muster_week", "muster_used"]:
		d[k] = int(raw.get(k, d[k]))
	d["fiefs"] = []
	for f in raw.get("fiefs", []):
		d["fiefs"].append(String(f))
	d["fief_data"] = {}
	var fd: Dictionary = raw.get("fief_data", {})
	for loc in fd:
		var e: Dictionary = fd[loc]
		var ups := {}
		for u in e.get("up", {}):
			ups[u] = int(e.up[u])
		d["fief_data"][loc] = { "up": ups, "recruits": int(e.get("recruits", 0)), "acc": float(e.get("acc", 0.0)),
			"pause_until": int(e.get("pause_until", 0)), "since": int(e.get("since", 0)) }
	for loc in d["fiefs"]:
		if not d["fief_data"].has(loc):
			d["fief_data"][loc] = new_fief(0)
	var sm: Dictionary = raw.get("summons", {})
	d["summons"] = {}
	if not sm.is_empty():
		d["summons"] = { "id": int(sm.get("id", 0)), "kind": String(sm.get("kind", "muster")), "loc": String(sm.get("loc", "")),
			"issued": int(sm.get("issued", 0)), "deadline": int(sm.get("deadline", 0)), "reward_gold": int(sm.get("reward_gold", 0)),
			"text": String(sm.get("text", "")) }
	return d


static func new_fief(day: int) -> Dictionary:
	return { "up": {}, "recruits": 0, "acc": 0.0, "pause_until": 0, "since": day }


# --- rangi ---

static func ranks() -> Array:
	return cfg().get("ranks", [])


static func max_rank() -> int:
	return ranks().size() - 1


static func rank_def(rank: int) -> Dictionary:
	var r := ranks()
	if r.is_empty():
		return {}
	return r[clampi(rank, 0, r.size() - 1)]


static func rank_name(rank: int) -> String:
	return String(rank_def(rank).get("name", "?"))


static func in_service(gs) -> bool:
	return String(gs.career.get("faction", "")) != ""


static func party_bonus(gs) -> int:
	return int(rank_def(int(gs.career.get("rank", 0))).get("party_bonus", 0)) if in_service(gs) else 0


static func monthly_pay(rank: int) -> int:
	return int(rank_def(rank).get("pay", 0))


## Postęp do następnej rangi 0..1 (1 przy randze maksymalnej).
static func progress(gs) -> float:
	var rk := int(gs.career.rank)
	if rk >= max_rank():
		return 1.0
	var lo := int(rank_def(rk).get("merit", 0))
	var hi := int(rank_def(rk + 1).get("merit", 1))
	return clampf(float(int(gs.career.merit) - lo) / maxf(float(hi - lo), 1.0), 0.0, 1.0)


## Czy spełnione warunki awansu: zasługi i dni służby.
static func promotion_ready(gs) -> bool:
	var rk := int(gs.career.rank)
	if not in_service(gs) or rk >= max_rank():
		return false
	var nxt := rank_def(rk + 1)
	return int(gs.career.merit) >= int(nxt.get("merit", 0)) and int(gs.career.service_days) >= int(nxt.get("min_days", 0))


## Awans o jedną rangę, jeśli warunki spełnione (albo force). Zwraca true, gdy awansowano.
static func promote(gs, force := false) -> bool:
	if not in_service(gs) or int(gs.career.rank) >= max_rank():
		return false
	if not force and not promotion_ready(gs):
		return false
	gs.career.rank = int(gs.career.rank) + 1
	var rn := rank_name(int(gs.career.rank))
	var entry := { "day": gs.day, "id": "career_rank_%d_%d" % [int(gs.career.rank), gs.day], "kind": "event",
		"kicker": "Awans", "title": "Nominacja na stopień: %s" % rn,
		"text": "%s mianuje cię na stopień: %s. %s" % [patron_name(gs), rn, String(rank_def(int(gs.career.rank)).get("text", ""))] }
	Chronicle.add_log(gs, entry)
	_lord_call("remember", [String(gs.career.patron), "promoted_player", gs.day])
	EventBus.career_promoted.emit(int(gs.career.rank), rn)
	return true


## Dopisuje zasługi (bitwy, zadania, oblężenia) i awansuje, jeśli się należy.
static func add_merit(gs, n: int, _reason := "") -> void:
	if not in_service(gs):
		return
	gs.career.merit = maxi(0, int(gs.career.merit) + n)
	while promote(gs):
		pass


# --- patron / władcy (data/lords.json bywa jeszcze nieobecna) ---

static func _lords_script() -> Script:
	if ResourceLoader.exists("res://logic/Lords.gd"):
		return load("res://logic/Lords.gd")
	return null


static func _lord_call(method: String, args: Array):
	var s := _lords_script()
	if s != null and s.has_method(method):
		return s.callv(method, args)
	return null


## Pan w danej frakcji: { id, name }. Gdy brak systemu panów, nazwa zastępcza z danych.
static func lord_for(faction: String) -> Dictionary:
	var id = _lord_call("leader_of", [faction])
	if id != null and String(id) != "":
		var d = _lord_call("def", [String(id)])
		if d is Dictionary and not d.is_empty():
			return { "id": String(id), "name": String(d.get("name", id)) }
	return { "id": "", "name": String(cfg().get("fallback_lords", {}).get(faction, DataDB.get_faction(faction).get("name", faction))) }


static func patron_name(gs) -> String:
	var pid := String(gs.career.get("patron", ""))
	if pid != "":
		var d = _lord_call("def", [pid])
		if d is Dictionary and not d.is_empty():
			return String(d.get("name", pid))
	return String(lord_for(String(gs.career.get("faction", ""))).get("name", ""))


# --- zaciąg ---

## Pusty tekst = można wstąpić do służby u frakcji (i pana lord_id).
static func enlist_error(gs, faction: String, lord_id := "") -> String:
	var e: Dictionary = cfg().get("enlist", {})
	if in_service(gs):
		return "Już jesteś w służbie."
	if "realm" in gs and Realm.founded(gs):
		return "Masz własne państwo: nie służysz nikomu."
	if gs.day < int(gs.career.get("ban_until", 0)):
		return "Zamknięto ci drogę do służby jeszcze na %d dni." % (int(gs.career.ban_until) - gs.day)
	if not faction in e.get("factions", []):
		return "Ta strona nie przyjmuje najemników do stałej służby."
	if gs.relation(faction) < int(e.get("min_faction_relation", 10)):
		return "Zbyt małe zaufanie tej strony (potrzeba stosunków: %d)." % int(e.get("min_faction_relation", 10))
	if lord_id != "":
		var lr = _lord_call("relation", [lord_id])
		if lr != null and int(lr) < int(e.get("min_lord_relation", -10)):
			return "Ten pan nie chce cię w swojej chorągwi."
	if gs.party_size() < int(e.get("min_party", 6)):
		return "Potrzebujesz co najmniej %d ludzi w oddziale." % int(e.get("min_party", 6))
	if gs.fame < int(e.get("min_fame", 0)):
		return "Za mała sława (potrzeba: %d)." % int(e.get("min_fame", 0))
	return ""


static func enlist(gs, faction: String, lord_id := "") -> String:
	var err := enlist_error(gs, faction, lord_id)
	if err != "":
		return err
	var e: Dictionary = cfg().get("enlist", {})
	var keep_fiefs: Array = gs.career.get("fiefs", [])
	gs.career.faction = faction
	gs.career.patron = lord_id
	gs.career.rank = int(e.get("start_rank", 1))
	gs.career.service_days = 0
	gs.career.merit = 0
	gs.career.last_pay_day = gs.day
	gs.career.summons = {}
	gs.career.next_summons_day = gs.day + int(cfg().get("summons", {}).get("cooldown_days", 14))
	gs.career.fiefs = keep_fiefs
	gs.gold += int(e.get("signing_bonus", 0))
	_lord_call("remember", [lord_id, "enlisted", gs.day])
	return ""


## Dobrowolne odejście ze służby.
static func leave(gs) -> String:
	if not in_service(gs):
		return "Nie służysz nikomu."
	var l: Dictionary = cfg().get("leave", {})
	var f := String(gs.career.faction)
	gs.faction_relations[f] = clampi(gs.relation(f) + int(l.get("relation", -12)), -100, 100)
	_end_service(gs, l)
	return ""


## Zdrada: walka przeciw własnemu pracodawcy.
static func treason(gs) -> void:
	if not in_service(gs):
		return
	var t: Dictionary = cfg().get("treason", {})
	var f := String(gs.career.faction)
	var pn := patron_name(gs)
	gs.faction_relations[f] = clampi(gs.relation(f) + int(t.get("relation", -45)), -100, 100)
	gs.fame = maxi(0, gs.fame - int(t.get("fame", 15)))
	gs.gold -= mini(gs.gold, int(gs.gold * float(t.get("gold_pct", 0.1))))
	_lord_call("remember", [String(gs.career.patron), "betrayed", gs.day])
	var entry := { "day": gs.day, "id": "career_treason_%d" % gs.day, "kind": "event", "kicker": "Zdrada",
		"title": "Zerwana przysięga", "text": "Podniosłeś rękę na własnego pana, %s. Nominacje i dobra przepadły, a twoje imię wymieniają z pogardą." % pn }
	Chronicle.add_log(gs, entry)
	_end_service(gs, t)


static func _end_service(gs, c: Dictionary) -> void:
	gs.career.merit = int(int(gs.career.merit) * float(c.get("merit_kept", 0.0)))
	gs.career.faction = ""
	gs.career.patron = ""
	gs.career.rank = 0
	gs.career.service_days = 0
	gs.career.summons = {}
	gs.career.ban_until = gs.day + int(c.get("ban_days", 15))
	if bool(c.get("forfeit_fiefs", true)):
		gs.career.fiefs = []
		gs.career.fief_data = {}


# --- zasługi z wydarzeń ---

## Po bitwie z oddziałem frakcji enemy_faction.
static func on_battle(gs, result: Dictionary, enemy_faction: String) -> void:
	if not in_service(gs):
		return
	if enemy_faction == String(gs.career.faction):
		treason(gs)
		return
	var m: Dictionary = cfg().get("merit", {})
	if not is_enemy_of_patron(String(gs.career.faction), enemy_faction):
		return
	if bool(result.get("won", false)):
		var tiers := 0
		for uid in result.get("enemy_defeated", {}):
			tiers += int(DataDB.get_unit(uid).get("tier", 1)) * int(result.enemy_defeated[uid])
		add_merit(gs, int(m.get("battle_win", 12)) + int(tiers * float(m.get("per_enemy_tier", 0.5))), "battle")
	else:
		add_merit(gs, int(m.get("battle_loss", -6)), "defeat")


static func is_enemy_of_patron(patron_faction: String, other: String) -> bool:
	if other == "bandy" or other == "pomiot" or other == "orkowie":
		return true
	var rel := int(DataDB.get_faction(patron_faction).get("relations", {}).get(other, 0))
	return rel < int(cfg().get("merit", {}).get("hostile_relation_below", 0))


static func on_quest(gs, quest: Dictionary) -> void:
	var m: Dictionary = cfg().get("merit", {})
	add_merit(gs, int(m.get("quest_base", 15)) + int(quest.get("reward_fame", 0)) * int(m.get("quest_per_fame", 2)), "quest")


# --- lenna ---

static func max_fiefs(gs) -> int:
	return int(rank_def(int(gs.career.get("rank", 0))).get("max_fiefs", 0)) if in_service(gs) else 0


static func has_fief(gs, loc_id: String) -> bool:
	return loc_id in gs.career.get("fiefs", [])


## Nadaje lenno. Zwraca true, gdy udało się (jest miejsce w limicie rangi i nie jest już lennem).
static func grant_fief(gs, loc_id: String) -> bool:
	if has_fief(gs, loc_id) or DataDB.get_location(loc_id).is_empty():
		return false
	if gs.career.fiefs.size() >= max_fiefs(gs):
		return false
	gs.career.fiefs.append(loc_id)
	gs.career.fief_data[loc_id] = new_fief(gs.day)
	return true


## Miasto zdobyte: lenno dla gracza w służbie (albo premia zasług za zdobycie).
static func on_town_captured(gs, loc_id: String, by_player: bool) -> Dictionary:
	var out := { "merit": 0, "fief": false }
	if not by_player or not in_service(gs):
		return out
	var m: Dictionary = cfg().get("merit", {})
	var t := String(DataDB.get_location(loc_id).get("type", "town"))
	var n := int(m.get("capture_" + t, m.get("capture_town", 60)))
	add_merit(gs, n, "capture")
	out["merit"] = n
	out["fief"] = grant_fief(gs, loc_id)
	return out


static func fief_def(loc_id: String) -> Dictionary:
	var t := String(DataDB.get_location(loc_id).get("type", "village"))
	return cfg().get("fiefs", {}).get("types", {}).get(t, {})


static func upgrade_level(gs, loc_id: String, up: String) -> int:
	return int(gs.career.get("fief_data", {}).get(loc_id, {}).get("up", {}).get(up, 0))


static func _bonus(gs, loc_id: String, effect: String) -> float:
	var s := 0.0
	var ups: Dictionary = cfg().get("fiefs", {}).get("upgrades", {})
	for id in ups:
		if String(ups[id].get("effect", "")) == effect:
			s += float(ups[id].get("per_level", 0.0)) * upgrade_level(gs, loc_id, id)
	return s


## Dzienny dochód lenna: { gold, food, recruits_week }.
static func fief_income(gs, loc_id: String) -> Dictionary:
	var d := fief_def(loc_id)
	return { "gold": int(round(float(d.get("gold", 0)) * (1.0 + _bonus(gs, loc_id, "gold_pct")))),
		"food": int(round(float(d.get("food", 0)) * (1.0 + _bonus(gs, loc_id, "food_pct")))),
		"recruits_week": float(d.get("recruits_per_week", 0)) * (1.0 + _bonus(gs, loc_id, "recruits_pct")) }


static func raid_chance(gs, loc_id: String) -> float:
	var f: Dictionary = cfg().get("fiefs", {})
	return float(f.get("raid_chance_per_day", 0.0)) * maxf(0.1, 1.0 - _bonus(gs, loc_id, "raid_cut"))


## Koszt następnego poziomu ulepszenia, albo -1 przy maksymalnym.
static func upgrade_cost(gs, loc_id: String, up: String) -> int:
	var u: Dictionary = cfg().get("fiefs", {}).get("upgrades", {}).get(up, {})
	var lv := upgrade_level(gs, loc_id, up)
	var levels: Array = u.get("levels", [])
	return int(levels[lv]) if lv < levels.size() else -1


static func buy_upgrade(gs, loc_id: String, up: String) -> String:
	if not has_fief(gs, loc_id):
		return "To miejsce nie jest twoim lennem."
	var c := upgrade_cost(gs, loc_id, up)
	if c < 0:
		return "Ulepszenie ma już najwyższy poziom."
	if gs.gold < c:
		return "Brakuje złota (%d zł)." % c
	gs.gold -= c
	var e: Dictionary = gs.career.fief_data[loc_id]
	e.up[up] = upgrade_level(gs, loc_id, up) + 1
	return ""


## Rekruci, których lenno już zebrało; jednostka najtańsza z najniższego szczebla frakcji pana.
static func fief_recruit_unit(faction: String) -> String:
	var best := ""
	var best_cost := 1 << 30
	var tier := int(cfg().get("fiefs", {}).get("recruit_unit_tier", 1))
	for id in DataDB.units:
		var u: Dictionary = DataDB.units[id]
		if String(u.get("faction", "")) == faction and int(u.get("tier", 1)) == tier and int(u.get("recruit_cost", 9999)) < best_cost:
			best = String(id)
			best_cost = int(u.recruit_cost)
	return best


static func collect_recruits(gs, loc_id: String) -> int:
	if not has_fief(gs, loc_id):
		return 0
	var e: Dictionary = gs.career.fief_data[loc_id]
	var uid := fief_recruit_unit(String(gs.career.faction))
	var n := mini(int(e.recruits), gs.party_limit() - gs.party_size())
	if uid == "" or n <= 0:
		return 0
	gs.party[uid] = int(gs.party.get(uid, 0)) + n
	e.recruits = int(e.recruits) - n
	return n


## Prosi patrona o nadanie wolnej wsi (od rangi starosty). Zwraca "" albo błąd; wynik w gs.career.fiefs.
static func request_fief(gs, rng: RandomNumberGenerator) -> String:
	var f: Dictionary = cfg().get("fiefs", {})
	if not in_service(gs) or int(gs.career.rank) < int(f.get("request_min_rank", 5)):
		return "Na nadania trzeba zasłużyć: dopiero starosta może o nie prosić."
	if gs.career.fiefs.size() >= max_fiefs(gs):
		return "Masz już tyle dóbr, ile pozwala twój stopień."
	if gs.day - int(gs.career.last_request_day) < int(f.get("request_cooldown_days", 20)):
		return "Pan jeszcze nie zapomniał poprzedniej prośby. Spróbuj za kilka dni."
	var pool: Array = []
	for id in DataDB.locations:
		var loc: Dictionary = DataDB.locations[id]
		if String(loc.get("type", "")) in f.get("request_types", []) and WarSim.owner_of(id, gs.location_owner, DataDB.locations) == String(gs.career.faction) and not has_fief(gs, id) and float(gs.infection.get(id, 0.0)) < 0.2:
			pool.append(id)
	if pool.is_empty():
		return "Pan nie ma teraz żadnych wolnych dóbr do nadania."
	gs.career.last_request_day = gs.day
	var pick: String = pool[rng.randi() % pool.size()]
	grant_fief(gs, pick)
	return ""


# --- wezwania ---

static func issue_summons(gs, rng: RandomNumberGenerator) -> Dictionary:
	var sc: Dictionary = cfg().get("summons", {})
	var faction := String(gs.career.faction)
	var loc_id := ""
	var kind := "muster"
	var besieged := WarSim.besieged(gs.map_parties)
	var relief: Array = []
	for id in besieged:
		if WarSim.owner_of(id, gs.location_owner, DataDB.locations) == faction:
			relief.append(id)
	if not relief.is_empty():
		kind = "relief"
		loc_id = relief[rng.randi() % relief.size()]
	else:
		var pool: Array = []
		for id in DataDB.locations:
			var t := String(DataDB.locations[id].get("type", ""))
			if t in ["town", "city", "fort"] and WarSim.owner_of(id, gs.location_owner, DataDB.locations) == faction and id != gs.current_location:
				pool.append(id)
		if pool.is_empty():
			return {}
		pool.sort()
		loc_id = pool[rng.randi() % pool.size()]
	var deadline: int = gs.day + int(sc.get("deadline_days", 10))
	var lname := String(DataDB.get_location(loc_id).get("name", loc_id))
	var text := String(sc.get("texts", {}).get(kind, "")) % ([patron_name(gs), lname, deadline] if kind == "muster" else [lname, patron_name(gs), deadline])
	var s := { "id": gs.day * 10 + rng.randi() % 10, "kind": kind, "loc": loc_id, "issued": gs.day, "deadline": deadline,
		"reward_gold": int(sc.get("reward_gold_per_rank", 90)) * int(gs.career.rank), "text": text }
	gs.career.summons = s
	EventBus.career_summons.emit(s)
	return s


## Stawiennictwo w miejscu zbiórki. Zwraca komunikat albo pusty tekst.
static func check_arrival(gs, loc_id: String) -> String:
	var s: Dictionary = gs.career.get("summons", {})
	if s.is_empty() or String(s.loc) != loc_id or not in_service(gs):
		return ""
	var sc: Dictionary = cfg().get("summons", {})
	if gs.party_size() < int(sc.get("min_party", 6)):
		return ""
	gs.gold += int(s.reward_gold)
	gs.career.summons = {}
	gs.career.next_summons_day = gs.day + int(sc.get("cooldown_days", 14))
	gs.faction_relations[String(gs.career.faction)] = clampi(gs.relation(String(gs.career.faction)) + 3, -100, 100)
	add_merit(gs, int(cfg().get("merit", {}).get("summons_done", 40)), "summons")
	return "Stawiłeś się na wezwanie pana. Żołd za wyprawę: %d zł." % int(s.reward_gold)


static func summons_days_left(gs) -> int:
	var s: Dictionary = gs.career.get("summons", {})
	return maxi(0, int(s.get("deadline", gs.day)) - gs.day) if not s.is_empty() else 0


# --- zaciąg u patrona (rekruci po zniżce) ---

static func muster_units(gs) -> Array:
	var rk := rank_def(int(gs.career.get("rank", 0)))
	var out: Array = []
	for id in DataDB.units:
		var u: Dictionary = DataDB.units[id]
		if String(u.get("faction", "")) == String(gs.career.get("faction", "")) and int(u.get("tier", 1)) <= int(rk.get("unit_tier", 2)):
			out.append(String(id))
	out.sort_custom(func(a, b): return int(DataDB.get_unit(a).tier) < int(DataDB.get_unit(b).tier) or (DataDB.get_unit(a).tier == DataDB.get_unit(b).tier and a < b))
	return out


static func muster_cost(gs, unit_id: String) -> int:
	var disc := float(rank_def(int(gs.career.rank)).get("muster_discount", 0.0))
	return maxi(1, int(round(float(DataDB.get_unit(unit_id).get("recruit_cost", 50)) * (1.0 - disc))))


static func muster_left(gs) -> int:
	var week: int = gs.day / 7
	var used := int(gs.career.muster_used) if int(gs.career.muster_week) == week else 0
	return maxi(0, int(rank_def(int(gs.career.rank)).get("muster_per_week", 0)) - used)


static func muster(gs, unit_id: String, n: int) -> String:
	if not in_service(gs):
		return "Nie służysz nikomu."
	if not unit_id in muster_units(gs):
		return "Twój stopień nie daje dostępu do tych żołnierzy."
	n = mini(n, muster_left(gs))
	n = mini(n, gs.party_limit() - gs.party_size())
	if n <= 0:
		return "Brak miejsca w oddziale albo wyczerpany tygodniowy przydział."
	var cost := muster_cost(gs, unit_id) * n
	if gs.gold < cost:
		return "Brakuje złota (%d zł)." % cost
	gs.gold -= cost
	gs.party[unit_id] = int(gs.party.get(unit_id, 0)) + n
	var week: int = gs.day / 7
	if int(gs.career.muster_week) != week:
		gs.career.muster_week = week
		gs.career.muster_used = 0
	gs.career.muster_used = int(gs.career.muster_used) + n
	return ""


# --- dzień ---

## Jeden dzień kariery: żołd, wezwania, dochód i napady na lenna. Zwraca komunikaty { text, kind }.
static func on_new_day(gs, rng: RandomNumberGenerator) -> Array:
	var msgs: Array = []
	if not in_service(gs):
		return msgs
	gs.career.service_days = int(gs.career.service_days) + 1
	var c := cfg()
	# żołd
	if gs.day - int(gs.career.last_pay_day) >= int(c.get("pay_interval_days", 30)):
		gs.career.last_pay_day = gs.day
		var pay := monthly_pay(int(gs.career.rank))
		if pay > 0:
			gs.gold += pay
			msgs.append({ "text": "Żołd od pana (%s): %d zł." % [rank_name(int(gs.career.rank)), pay], "kind": "good" })
	# wezwania
	var s: Dictionary = gs.career.summons
	if not s.is_empty():
		var arrived := check_arrival(gs, gs.current_location)
		if arrived != "":
			msgs.append({ "text": arrived, "kind": "good" })
		elif gs.day > int(s.deadline):
			var sc: Dictionary = c.get("summons", {})
			gs.career.summons = {}
			gs.career.next_summons_day = gs.day + int(sc.get("cooldown_days", 14))
			var f := String(gs.career.faction)
			gs.faction_relations[f] = clampi(gs.relation(f) + int(sc.get("ignored_relation", -8)), -100, 100)
			_lord_call("remember", [String(gs.career.patron), "ignored_summons", gs.day])
			add_merit(gs, int(c.get("merit", {}).get("summons_ignored", -40)), "ignored")
			msgs.append({ "text": "Nie stawiłeś się na wezwanie pana. Stracone zasługi i łaski.", "kind": "bad" })
	elif gs.day >= int(gs.career.next_summons_day) and int(gs.career.rank) >= int(c.get("summons", {}).get("min_rank", 1)) \
			and rng.randf() < float(c.get("summons", {}).get("chance_per_day", 0.2)):
		var ns := issue_summons(gs, rng)
		if not ns.is_empty():
			msgs.append({ "text": "Wezwanie od pana! Zbiórka: %s, do dnia %d." % [DataDB.get_location(String(ns.loc)).get("name", "?"), int(ns.deadline)], "kind": "warn" })
	# lenna
	for loc in gs.career.fiefs.duplicate():
		var m := _fief_day(gs, loc, rng)
		if m != "":
			msgs.append({ "text": m, "kind": "bad" if "napad" in m.to_lower() or "przepad" in m.to_lower() else "info" })
	return msgs


static func _fief_day(gs, loc: String, rng: RandomNumberGenerator) -> String:
	var fc: Dictionary = cfg().get("fiefs", {})
	var faction := String(gs.career.faction)
	var owner := WarSim.owner_of(loc, gs.location_owner, DataDB.locations)
	if owner != faction and is_enemy_of_patron(faction, owner):
		gs.career.fiefs.erase(loc)
		gs.career.fief_data.erase(loc)
		return "Lenno %s przepadło: zajął je wróg." % DataDB.get_location(loc).get("name", loc)
	var e: Dictionary = gs.career.fief_data[loc]
	var lname := String(DataDB.get_location(loc).get("name", loc))
	# napad
	if _hostile_near(gs, loc, faction, float(fc.get("raid_radius", 6.0))) and rng.randf() < raid_chance(gs, loc):
		e.pause_until = gs.day + int(fc.get("raid_income_pause_days", 7))
		e.recruits = int(int(e.recruits) * (1.0 - float(fc.get("raid_recruit_loss", 0.5))))
		gs.gold = maxi(0, gs.gold - int(fc.get("raid_gold_loss", 40)))
		Chronicle.add_log(gs, { "day": gs.day, "id": "fief_raid_%s_%d" % [loc, gs.day], "kind": "event", "kicker": "Napad na dobra",
			"title": "Napad na %s" % lname, "text": "Zbrojni splądrowali twoje lenno %s. Przez %d dni nie będzie dochodu." % [lname, int(fc.get("raid_income_pause_days", 7))] })
		EventBus.career_fief_raided.emit(loc)
		return "Napad na twoje lenno: %s!" % lname
	if gs.day < int(e.pause_until):
		return ""
	var inc := fief_income(gs, loc)
	gs.gold += int(inc.gold)
	gs.food += int(inc.food)
	var cap := int(fief_def(loc).get("recruit_cap", 16))
	e.acc = float(e.acc) + float(inc.recruits_week) / 7.0
	while float(e.acc) >= 1.0:
		e.acc = float(e.acc) - 1.0
		e.recruits = mini(cap, int(e.recruits) + 1)
	return ""


static func _hostile_near(gs, loc: String, faction: String, radius: float) -> bool:
	var l: Dictionary = DataDB.get_location(loc)
	var p := Vector2(float(l.get("x", 0.0)), float(l.get("z", 0.0)))
	for party in gs.map_parties:
		if is_enemy_of_patron(faction, String(party.get("faction", ""))) and Vector2(float(party.get("x", 0.0)), float(party.get("z", 0.0))).distance_to(p) <= radius:
			return true
	return false


## Łączny dzienny dochód ze wszystkich lenn (do podglądu w UI).
static func total_daily_income(gs) -> Dictionary:
	var g := 0
	var f := 0
	for loc in gs.career.get("fiefs", []):
		if gs.day >= int(gs.career.fief_data.get(loc, {}).get("pause_until", 0)):
			var i := fief_income(gs, loc)
			g += int(i.gold)
			f += int(i.food)
	return { "gold": g, "food": f }

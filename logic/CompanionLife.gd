class_name CompanionLife
extends RefCounted
## Charakter towarzyszy: kwestie na mapie, rozmowy między nimi, rany trwające dni.
## Dane: data/companions.json (lines, banter), konfiguracja: data/lords.json -> config.companions.


## Losowa kwestia towarzysza z puli (idle/win/loss/injured/return); "" gdy brak.
static func line(cd: Dictionary, kind: String, rng: RandomNumberGenerator) -> String:
	var pool: Array = cd.get("lines", {}).get(kind, [])
	if pool.is_empty():
		return ""
	return String(pool[rng.randi_range(0, pool.size() - 1)])


## Rozmowa dwóch towarzyszy (jeśli któryś ma wpis o drugim): dwie linijki. Inaczej "".
static func banter(hired: Array, cdata: Dictionary, injured: Dictionary, rng: RandomNumberGenerator) -> String:
	var ok := hired.filter(func(i): return cdata.has(i) and not injured.has(i))
	if ok.size() < 2:
		return ""
	var order := ok.duplicate()
	# losowa kolejność, żeby nie preferować pierwszego
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = order[i]
		order[i] = order[j]
		order[j] = t
	for a in order:
		var bn: Dictionary = cdata[a].get("banter", {})
		for b in order:
			if a != b and bn.has(b):
				return "\n".join(PackedStringArray(bn[b]))
	return ""


## Dzienna kwestia: rozmowa (jeśli jest) albo pojedyncza kwestia losowego towarzysza. Zwraca { id, text } albo {}.
static func daily_remark(hired: Array, cdata: Dictionary, injured: Dictionary, chance: float, rng: RandomNumberGenerator) -> Dictionary:
	if hired.is_empty() or rng.randf() >= chance:
		return {}
	if hired.size() >= 2 and rng.randf() < 0.4:
		var b := banter(hired, cdata, injured, rng)
		if b != "":
			return { "id": "", "text": b }
	var ok := hired.filter(func(i): return cdata.has(i) and not injured.has(i))
	if ok.is_empty():
		return {}
	var id: String = ok[rng.randi_range(0, ok.size() - 1)]
	var t := line(cdata[id], "idle", rng)
	if t == "":
		return {}
	return { "id": id, "text": "%s: «%s»" % [cdata[id].get("name", id), t] }


## Ile dni leczy się ranny towarzysz (perk "heal" skraca).
static func injury_days(lords_cfg: Dictionary, heal_perk: float, rng: RandomNumberGenerator) -> int:
	var r: Array = lords_cfg.get("companions", {}).get("injury_days", [4, 9])
	var d := float(rng.randi_range(int(r[0]), int(r[1])))
	return maxi(1, int(round(d / (1.0 + heal_perk * float(lords_cfg.get("companions", {}).get("heal_perk_factor", 1.0))))))


## Przetwarza listę poległych w bitwie (imiona). Zwraca { injured: {id: do_dnia}, dead: [id] }.
## Śmierć na stałe tylko gdy permadeath = true (ustawienie "Śmierć towarzyszy").
static func apply_down(down_names: Array, cdata: Dictionary, day: int, lords_cfg: Dictionary, heal_perk: float, permadeath: bool, rng: RandomNumberGenerator) -> Dictionary:
	var injured := {}
	var dead := []
	var death_chance := float(lords_cfg.get("companions", {}).get("death_chance", 0.3))
	for nm in down_names:
		var id := ""
		for cid in cdata:
			if String(cdata[cid].get("name", "")) == String(nm):
				id = cid
		if id == "":
			continue
		if permadeath and rng.randf() < death_chance:
			dead.append(id)
		else:
			injured[id] = day + injury_days(lords_cfg, heal_perk, rng)
	return { "injured": injured, "dead": dead }

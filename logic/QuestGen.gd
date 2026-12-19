class_name QuestGen
extends RefCounted
## Zadania z karczmy, czysta logika. Szablony w data/quests.json.
## Zadanie to słownik:
## { id, type, name, text, giver (miasto), faction, target (miasto) | band_id | men,
##   reward_gold, reward_relation, reward_fame, deadline (dzień), state }


static func make(t: Dictionary, giver: Dictionary, locations: Dictionary, day: int, id: int, rng: RandomNumberGenerator) -> Dictionary:
	var g: Array = t.reward_gold
	var d: Array = t.days
	var q := { "id": id, "type": t.id, "name": t.name, "giver": giver.id, "faction": giver.get("faction", ""),
		"reward_gold": rng.randi_range(int(g[0]), int(g[1])), "reward_relation": int(t.reward_relation),
		"reward_fame": int(t.reward_fame), "deadline": day + rng.randi_range(int(d[0]), int(d[1])), "state": "offer" }
	match t.id:
		"deliver_letter", "escort_merchant":
			var others := []
			var max_d := float(t.get("max_distance", 1.0e9))   # na dużej mapie cele nie mogą leżeć setki mil dalej
			var from := Vector2(float(giver.get("x", 0.0)), float(giver.get("z", 0.0)))
			for lid in locations:
				if lid != giver.id and locations[lid].get("type", "") != "village" \
						and from.distance_to(Vector2(float(locations[lid].x), float(locations[lid].z))) <= max_d:
					others.append(lid)
			if others.is_empty():
				for lid in locations:
					if lid != giver.id and locations[lid].get("type", "") != "village":
						others.append(lid)
			others.sort()
			var target: String = others[rng.randi() % others.size()]
			q["target"] = target
			var tname: String = locations[target].name
			if t.id == "deliver_letter":
				q["text"] = "Zawieź list do %s. Pieczęć musi być nienaruszona." % tname
			else:
				q["text"] = "Kupiec ormiański jedzie z suknem do %s. Dopilnuj, by dojechał cały." % tname
		"destroy_band":
			q["text"] = "Banda łupi okoliczne wsie. Rozbij ją, zanim spali kolejną."
			q["band_id"] = -1
		"recruit_men":
			var m: Array = t.get("men", [5, 10])
			q["men"] = rng.randi_range(int(m[0]), int(m[1]))
			q["text"] = "Starosta potrzebuje %d ludzi do załogi. Przyprowadź ich tutaj." % int(q.men)
	return q


## Propozycje karczmy na dany tydzień (stała liczba, losowe szablony).
static func offers_for(giver: Dictionary, templates: Array, locations: Dictionary, day: int, first_id: int, count: int, rng: RandomNumberGenerator) -> Array:
	var out := []
	var pool := templates.duplicate()
	for i in count:
		if pool.is_empty():
			break
		var t: Dictionary = pool.pop_at(rng.randi() % pool.size())
		out.append(make(t, giver, locations, day, first_id + i, rng))
	return out


## Czy zadanie da się oddać w tym mieście (z danym stanem drużyny).
static func can_complete(q: Dictionary, location_id: String, party_size: int) -> bool:
	if q.get("state", "") != "active":
		return false
	match q.type:
		"deliver_letter", "escort_merchant":
			return q.get("target", "") == location_id
		"recruit_men":
			return q.giver == location_id and party_size >= int(q.men)
		"destroy_band":
			return q.get("band_done", false) and q.giver == location_id
	return false


static func expired(q: Dictionary, day: int) -> bool:
	return q.get("state", "") == "active" and day > int(q.deadline)


static func summary(q: Dictionary, locations: Dictionary) -> String:
	var giver: String = locations.get(q.giver, {}).get("name", "?")
	match q.type:
		"deliver_letter", "escort_merchant":
			return "%s → %s" % [giver, locations.get(q.get("target", ""), {}).get("name", "?")]
		"recruit_men":
			return "%d ludzi dla: %s" % [int(q.men), giver]
		"destroy_band":
			return ("Banda rozbita, wróć do: %s" if q.get("band_done", false) else "Rozbij bandę koło: %s") % giver
	return giver

class_name Detachments
extends RefCounted
## Oddziały podkomendne: część ludzi pod rozkazami towarzysza, wysłana na mapę.
## Czysta logika na słownikach:
## { id, companion, name, faction, units: {uid: n}, x, z, order, target }
## order: "hold" (stoi), "go" (marsz do miasta target, potem stoi tam jako załoga),
##        "hunt" (poluje na najbliższe bandy), "return" (wraca do bohatera).

const ORDER_NAMES := { "hold": "stoi w miejscu", "go": "w marszu", "hunt": "poluje na bandy", "return": "wraca do ciebie" }


static func make(id: int, companion: Dictionary, units: Dictionary, pos: Vector2, faction: String) -> Dictionary:
	return { "id": id, "companion": companion.id, "name": "Oddział: " + String(companion.name).get_slice(" ", 1),
		"faction": faction, "units": units.duplicate(), "x": pos.x, "z": pos.y, "order": "hold", "target": "" }


## Odejmuje ludzi z drużyny; zwraca słownik faktycznie odłączonych.
static func split(party: Dictionary, want: Dictionary) -> Dictionary:
	var out := {}
	for uid in want:
		var n := mini(int(want[uid]), int(party.get(uid, 0)))
		if n <= 0:
			continue
		out[uid] = n
		party[uid] = int(party[uid]) - n
		if int(party[uid]) <= 0:
			party.erase(uid)
	return out


static func merge(party: Dictionary, units: Dictionary) -> void:
	for uid in units:
		party[uid] = int(party.get(uid, 0)) + int(units[uid])


## Cel marszu dla rozkazu. bandits: Array słowników band (x, z).
static func goal(det: Dictionary, player_pos: Vector2, locations: Dictionary, bandits: Array, hunt_radius: float) -> Vector2:
	var here := Vector2(det.x, det.z)
	match det.order:
		"go":
			var loc: Dictionary = locations.get(det.get("target", ""), {})
			return Vector2(loc.x, loc.z) if not loc.is_empty() else here
		"return":
			return player_pos
		"hunt":
			var best := here
			var bd := hunt_radius
			for b in bandits:
				var p := Vector2(b.x, b.z)
				var d := here.distance_to(p)
				if d < bd:
					bd = d
					best = p
			return best
	return here


static func size_of(det: Dictionary) -> int:
	var n := 0
	for uid in det.units:
		n += int(det.units[uid])
	return n


static func status(det: Dictionary, locations: Dictionary) -> String:
	var s: String = ORDER_NAMES.get(det.order, "")
	if det.order == "go":
		s += " do: " + String(locations.get(det.target, {}).get("name", "?"))
	return s

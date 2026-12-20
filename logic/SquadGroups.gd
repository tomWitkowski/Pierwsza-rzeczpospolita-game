class_name SquadGroups
extends RefCounted
## Nazwane grupy oddziałów gracza (np. „Lewe skrzydło", „Jazda"). Członkostwo zapamiętane
## między bitwami: klucz „kind:cav" = każdy oddział tego rodzaju, inaczej nazwa oddziału.

const SETTINGS_KEY := "squad_groups"


static func load_groups() -> Array:
	var saved = Settings.get_value(SETTINGS_KEY, "")
	if saved is Array:
		return normalize(saved)
	return normalize(Deployment.cfg().get("default_groups", []))


static func save_groups(groups: Array) -> void:
	Settings.set_value(SETTINGS_KEY, groups)


static func normalize(raw: Array) -> Array:
	var out := []
	for g in raw:
		if g is Dictionary and String(g.get("name", "")) != "":
			var keys := []
			for k in g.get("keys", []):
				keys.append(String(k))
			out.append({ "name": String(g.name), "keys": keys })
	return out


static func matches(key: String, sq) -> bool:
	if key.begins_with("kind:"):
		return sq.kind == key.substr(5)
	return sq.name == key or (sq.base_name != "" and sq.base_name == key)


## Id oddziałów gracza (żywych, bez bohatera) należących do grupy.
static func ids_for(group: Dictionary, squads: Array) -> Array:
	var ids := []
	for sq in squads:
		if sq.kind == "hero" or sq.count_alive() == 0:
			continue
		for k in group.get("keys", []):
			if matches(String(k), sq):
				ids.append(sq.id)
				break
	return ids


static func next_name(groups: Array) -> String:
	var n := 1
	var names := groups.map(func(g): return g.name)
	while names.has("Grupa %d" % n):
		n += 1
	return "Grupa %d" % n


## Klucze dla wybranych oddziałów: gdy zaznaczono wszystkie oddziały rodzaju, zapisuje rodzaj.
static func keys_for(selected: Array, all_squads: Array) -> Array:
	var keys := []
	var by_kind := {}
	for sq in all_squads:
		if sq.kind != "hero" and sq.count_alive() > 0:
			by_kind[sq.kind] = by_kind.get(sq.kind, []) + [sq]
	var covered := {}
	for kind in by_kind:
		var all_in := true
		for sq in by_kind[kind]:
			if not selected.has(sq):
				all_in = false
		if all_in and by_kind[kind].size() > 0:
			keys.append("kind:" + kind)
			covered[kind] = true
	for sq in selected:
		if not covered.has(sq.kind):
			keys.append(sq.name)
	return keys


static func add(groups: Array, name: String, keys: Array) -> Array:
	var out := groups.duplicate(true)
	if out.size() >= int(Deployment.cfg().get("max_groups", 6)) or keys.is_empty():
		return out
	out.append({ "name": name if name != "" else next_name(out), "keys": keys })
	return out


static func remove(groups: Array, name: String) -> Array:
	return groups.filter(func(g): return g.name != name)


static func toggle_key(groups: Array, name: String, key: String) -> Array:
	var out := groups.duplicate(true)
	for g in out:
		if g.name == name:
			if g.keys.has(key):
				g.keys.erase(key)
			else:
				g.keys.append(key)
	return out


## Czy grupa obejmuje dokładnie ten zestaw id (do podświetlenia karty grupy).
static func same_set(a: Array, b: Array) -> bool:
	if a.size() != b.size() or a.is_empty():
		return false
	for x in a:
		if not b.has(x):
			return false
	return true

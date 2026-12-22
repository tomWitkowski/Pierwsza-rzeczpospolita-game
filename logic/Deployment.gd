class_name Deployment
extends RefCounted
## Domyślne rozstawienie armii: szablon (skrzydło, szereg, szyk) dla każdego rodzaju
## oddziału, zapisany w ustawieniach. Czysta logika; liczby w data/deployment.json.

const SETTINGS_KEY := "deploy_template"
const DATA_PATH := "res://data/deployment.json"

static var _cfg: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		var f := FileAccess.open(DATA_PATH, FileAccess.READ)
		if f != null:
			var d = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_cfg = d
	return _cfg


## Szablon z ustawień uzupełniony wartościami domyślnymi (tolerancja starych/niepełnych danych).
static func template(saved = null) -> Dictionary:
	var c := cfg()
	var def: Dictionary = c.get("default_template", {})
	var out := { "auto": bool(def.get("auto", false)), "slots": {} }
	var def_slots: Dictionary = def.get("slots", {})
	var sv: Dictionary = saved if saved is Dictionary else {}
	var sv_slots: Dictionary = sv.get("slots", {}) if sv.get("slots", {}) is Dictionary else {}
	out.auto = bool(sv.get("auto", out.auto))
	for kind in def_slots:
		var slot: Dictionary = (def_slots[kind] as Dictionary).duplicate()
		var s = sv_slots.get(kind, {})
		if s is Dictionary:
			for k in ["wing", "row", "formation"]:
				if s.has(k):
					slot[k] = String(s[k])
		if not (c.get("wings", []) as Array).has(slot.get("wing", "")):
			slot.wing = String(def_slots[kind].get("wing", "centre"))
		if not (c.get("rows", []) as Array).has(slot.get("row", "")):
			slot.row = String(def_slots[kind].get("row", "front"))
		out.slots[kind] = slot
	return out


static func load_template() -> Dictionary:
	return template(Settings.get_value(SETTINGS_KEY, {}))


## Szablon szybkiego układu (deployment.json presets); pusty, gdy nie ma takiego.
static func preset(id: String) -> Dictionary:
	for p in cfg().get("presets", []):
		if String(p.id) == id:
			return template({ "auto": true, "slots": p.slots })
	return {}


static func preset_text(id: String) -> String:
	for p in cfg().get("presets", []):
		if String(p.id) == id:
			return "%s: %s" % [String(p.name), String(p.text)]
	return ""


static func save_template(t: Dictionary) -> void:
	Settings.set_value(SETTINGS_KEY, t)


## Kopia szablonu z rodzajem oddziału przeniesionym do wskazanego miejsca (skrzydło, szereg).
## Odwód nie ma szeregów, więc dostaje zawsze „front”. Nieznane wartości są ignorowane.
static func set_slot(t: Dictionary, kind: String, wing: String, row: String) -> Dictionary:
	var c := cfg()
	var out := template(t)
	if not out.slots.has(kind) or not (c.get("wings", []) as Array).has(wing) or not (c.get("rows", []) as Array).has(row):
		return out
	out.slots[kind].wing = wing
	out.slots[kind].row = "front" if wing == "reserve" else row
	return out


## Układ do rysowania schematu: klucz „skrzydło|szereg” -> lista rodzajów oddziałów.
static func cells(t: Dictionary) -> Dictionary:
	var out := {}
	var slots: Dictionary = template(t).slots
	for kind in slots:
		var key: String = String(slots[kind].wing) + "|" + String(slots[kind].row)
		if not out.has(key):
			out[key] = []
		out[key].append(kind)
	return out


## Kolejna wartość z listy (cykl); używane przez przyciski ustawień.
static func cycle(list: Array, cur: String) -> String:
	if list.is_empty():
		return cur
	var i := list.find(cur)
	return String(list[(i + 1) % list.size()])


## Plan rozstawienia. squads: [{ id, kind, name, width }]; field: { half_w, front_z, dir }.
## Zwraca { id: { "pos": Vector2, "formation": String } }.
static func plan(t: Dictionary, squads: Array, field: Dictionary) -> Dictionary:
	var c := cfg()
	var half_w := float(field.get("half_w", 55.0))
	var front_z := float(field.get("front_z", 6.0))
	var dir := float(field.get("dir", 1.0))
	var gap := float(c.get("squad_gap", 4.0))
	var margin := float(c.get("edge_margin", 2.0))
	var slots: Dictionary = t.get("slots", {})
	var buckets := {}   # "wing|row" -> [squad...]
	var flank_i := 0
	var out := {}
	for sq in squads:
		var slot: Dictionary = slots.get(sq.name, slots.get(sq.kind, {}))
		var wing := String(slot.get("wing", "centre"))
		var row := String(slot.get("row", "front"))
		if wing == "flanks":
			wing = "right" if flank_i % 2 == 0 else "left"
			flank_i += 1
		var key := wing + "|" + row
		if not buckets.has(key):
			buckets[key] = []
		buckets[key].append(sq)
		out[sq.id] = { "pos": Vector2.ZERO, "formation": String(slot.get("formation", "")) }
	var wing_x: Dictionary = c.get("wing_x", {})
	var row_z: Dictionary = c.get("row_z", {})
	for key in buckets:
		var parts: PackedStringArray = String(key).split("|")
		var list: Array = buckets[key]
		var total := 0.0
		for sq in list:
			total += float(sq.width) + gap
		total -= gap
		var cx := float(wing_x.get(parts[0], 0.0)) * (half_w - margin)
		var z := float(c.get("reserve_z", 15.0)) if parts[0] == "reserve" else float(row_z.get(parts[1], 0.0))
		var lo := -half_w + margin
		var hi := half_w - margin
		var start := cx - total * 0.5
		if total <= hi - lo:
			start = clampf(start, lo, hi - total)
		else:
			start = -total * 0.5
		var x := start
		for sq in list:
			var w := float(sq.width)
			out[sq.id].pos = Vector2(x + w * 0.5, front_z + z * dir)
			x += w + gap
	return out


## Rozstawia oddziały gracza w fazie rozstawienia według szablonu. Zwraca liczbę ustawionych.
static func apply(sim: BattleSim, t: Dictionary) -> int:
	if sim.phase != "deploy":
		return 0
	var list := []
	for sq in sim.player_squads():
		if sq.kind == "hero" or sq.reserve_t >= 0.0 or sq.count_alive() == 0:
			continue
		list.append({ "id": sq.id, "kind": sq.kind, "name": sq.name, "width": sim._squad_width(sq) })
	var field := { "half_w": sim.half_w, "front_z": float(sim.cfg.field.deploy_gap) * 0.5, "dir": 1.0 }
	var pl := plan(t, list, field)
	for id in pl:
		var sq: BattleSim.Squad = sim.squads[id]
		var form := String(pl[id].formation)
		if form != "" and sq.formation != form:
			sim.set_formation(sq, form)
		sim.order_move(sq, pl[id].pos)
	return pl.size()


## Odczyt obecnego rozstawienia jako szablon (przycisk „Zapamiętaj układ").
static func capture(sim: BattleSim, base: Dictionary) -> Dictionary:
	var c := cfg()
	var t := template(base)
	var front_z := float(sim.cfg.field.deploy_gap) * 0.5
	var sums := {}
	for sq in sim.player_squads():
		if sq.kind == "hero" or sq.reserve_t >= 0.0 or sq.count_alive() == 0:
			continue
		if not sums.has(sq.kind):
			sums[sq.kind] = []
		sums[sq.kind].append(sq)
	for kind in sums:
		var list: Array = sums[kind]
		var ax := 0.0
		var az := 0.0
		var spread := 0.0
		for sq in list:
			ax += absf(sq.pos.x)
			az += sq.pos.y
		ax /= list.size()
		az = az / list.size() - front_z
		var cxs := 0.0
		for sq in list:
			cxs += sq.pos.x
		cxs /= list.size()
		var split := float(c.get("capture_wing_split", 0.28)) * sim.half_w
		var wing := "centre"
		if list.size() >= 2 and ax > split and absf(cxs) < split * 0.5:
			wing = "flanks"
		elif cxs < -split:
			wing = "left"
		elif cxs > split:
			wing = "right"
		var row := "back" if az >= float(c.get("capture_back_from", 3.5)) else "front"
		if az >= float(c.get("reserve_z", 15.0)) - 1.5:
			wing = "reserve"
		t.slots[kind] = { "wing": wing, "row": row, "formation": String(t.slots.get(kind, {}).get("formation", "")) }
	return t

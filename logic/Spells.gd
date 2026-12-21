class_name Spells
extends RefCounted
## Czary w bitwie (data/spells.json): czary bohatera (mana, odnowienie, wybór czaru) oraz
## czary czarodziejów-jednostek (każda frakcja ma własnego). Czysta logika bez scen:
## BattleSim trzyma jedną instancję (sim.spells) i woła tick(), cast_wizard() oraz
## statyczne mnożniki speed_mult / dmg_mult. Skutki: obrażenia obszarowe, łańcuch,
## stożek, osłona i leczenie sojuszników oraz stany czasowe (spowolnienie, osłabienie,
## trucizna) trzymane w unit.ab["st"]. Zdarzenie "spell" niesie dane dla SpellFX.

const TYPE_ORDER := ["village", "town", "fort", "city"]

static var data: Dictionary = {}

# --- stan bitwy (instancja) ---
var known: Array = []          # id czarów bohatera
var selected := 0              # indeks wybranego czaru w known
var mana := 0.0
var mana_max := 0.0
var regen := 2.0
var power := 1.0
var cd_mult := 1.0
var cds := {}                  # id czaru -> sekundy do odnowienia
var casts := 0                 # ile czarów rzucił bohater (statystyka/testy)
var _acc := 0.0
var _affected: Array = []
var _rng := RandomNumberGenerator.new()


static func load_data() -> Dictionary:
	if data.is_empty():
		var f := FileAccess.open("res://data/spells.json", FileAccess.READ)
		if f:
			var parsed = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				data = parsed
	return data


static func hero_spell(id: String) -> Dictionary:
	return load_data().get("hero_spells", {}).get(id, {})


static func wizard_spec(uid: String) -> Dictionary:
	return load_data().get("wizards", {}).get("units", {}).get(uid, {})


static func is_wizard(uid: String) -> bool:
	return not wizard_spec(uid).is_empty()


# --- czary bohatera: nauka ---

## Czary znane bohaterowi: nauczone (hero.spells) plus dane umiejętnościami (efekt spell_<id>).
static func known_for(hero: Dictionary, pcfg: Dictionary) -> Array:
	var out: Array = []
	for id in Array(load_data().get("start_spells", [])):
		if hero_spell(String(id)).size() > 0 and not out.has(String(id)):
			out.append(String(id))
	for id in Array(hero.get("spells", [])):
		if hero_spell(String(id)).size() > 0 and not out.has(String(id)):
			out.append(String(id))
	for id in load_data().get("hero_spells", {}):
		if not out.has(id) and Perks.sum(hero, "spell_" + String(id), pcfg) > 0.0:
			out.append(id)
	return out


## Uczy bohatera czaru. false, gdy już go zna albo czaru nie ma.
static func learn(hero: Dictionary, id: String) -> bool:
	if hero_spell(id).is_empty():
		return false
	if not hero.has("spells"):
		hero["spells"] = []
	if hero.spells.has(id):
		return false
	hero.spells.append(id)
	return true


## Czy księga czaru jest dostępna w miejscu danego typu.
static func book_available(id: String, location_type: String) -> bool:
	var b: Dictionary = load_data().get("books", {}).get(id, {})
	if b.is_empty():
		return false
	return TYPE_ORDER.find(location_type) >= TYPE_ORDER.find(String(b.get("min_type", "town")))


# --- czary bohatera: przygotowanie do bitwy ---

func setup_hero(hero: Dictionary, pcfg: Dictionary) -> void:
	var mc: Dictionary = load_data().get("mana", {})
	var lvl := int(hero.get("level", 1))
	known = known_for(hero, pcfg)
	selected = 0
	mana_max = float(mc.get("base", 60.0)) + float(mc.get("per_level", 3.0)) * float(lvl - 1) + Perks.sum(hero, String(mc.get("perk_key", "mana")), pcfg)
	mana = mana_max * float(mc.get("start_frac", 1.0))
	regen = float(mc.get("regen_per_s", 2.0))
	var pw: Dictionary = load_data().get("power", {})
	power = 1.0 + float(pw.get("per_level", 0.05)) * float(lvl - 1) + Perks.sum(hero, String(pw.get("perk_key", "spell_power")), pcfg)
	cd_mult = maxf(0.4, 1.0 - Perks.sum(hero, String(load_data().get("cooldown_perk_key", "spell_cd")), pcfg))
	cds = {}
	casts = 0


func has_spells() -> bool:
	return not known.is_empty()


func selected_id() -> String:
	if known.is_empty():
		return ""
	return String(known[clampi(selected, 0, known.size() - 1)])


func cycle() -> String:
	if known.is_empty():
		return ""
	selected = (selected + 1) % known.size()
	return selected_id()


## Lista do okienka wyboru czaru: tylko znane czary (kolejność stała), każdy z kosztem many,
## odnowieniem 0..1 i gotowością. selected = ostatnio użyty (pierwszy po otwarciu).
func picker_entries() -> Array:
	var out: Array = []
	for i in known.size():
		var id := String(known[i])
		var info := hero_spell(id)
		var err := can_cast(id)
		out.append({ "id": id, "index": i, "name": String(info.get("name", id)), "mana": int(info.get("mana", 0)),
			"cd_k": cooldown_k(id), "cd_s": cooldown_of(id), "ready": err == "", "err": err,
			"color": Color(String(info.get("color", "ffffff"))), "aimed": bool(info.get("aimed", false)),
			"selected": i == clampi(selected, 0, maxi(known.size() - 1, 0)) })
	return out


## Wybiera czar z listy po id (zapamiętuje jako ostatni). false, gdy go nie znasz.
func select_id(id: String) -> bool:
	var i := known.find(id)
	if i < 0:
		return false
	selected = i
	return true


func cooldown_of(id: String) -> float:
	return float(cds.get(id, 0.0))


## Ułamek odnowienia 0..1 (1 = dopiero rzucony).
func cooldown_k(id: String) -> float:
	var cd := float(hero_spell(id).get("cooldown", 1.0)) * cd_mult
	return clampf(cooldown_of(id) / maxf(cd, 0.01), 0.0, 1.0)


## "" gdy można rzucić, inaczej powód (po polsku).
func can_cast(id: String) -> String:
	var ui: Dictionary = load_data().get("ui", {})
	var sp := hero_spell(id)
	if sp.is_empty() or not known.has(id):
		return String(ui.get("unknown", "Nie znasz tego czaru"))
	if cooldown_of(id) > 0.0:
		return String(ui.get("cooldown", "Czar jeszcze nie gotowy"))
	if mana < float(sp.get("mana", 0)):
		return String(ui.get("no_mana", "Za mało many"))
	return ""


## Rzuca czar bohatera w punkt (dla czarów nienamierzanych punkt jest pomijany). "" = udało się.
func cast_hero(sim, id: String, target: Vector2) -> String:
	var err := can_cast(id)
	if err != "":
		return err
	if sim.hero == null or not sim.hero.alive():
		return "Bohater nie może rzucać czarów"
	var sp := hero_spell(id)
	var center := target
	var dir: Vector2 = sim.hero_aim_dir if "hero_aim_dir" in sim else Vector2(0, -1)
	if bool(sp.get("aimed", false)):
		var to: Vector2 = target - sim.hero.pos
		var rng_max := float(sp.get("range", 30.0))
		if to.length() > rng_max:
			return String(load_data().get("ui", {}).get("too_far", "Cel za daleko"))
		dir = to.normalized() if to.length() > 0.01 else dir
	else:
		center = sim.hero.pos
		if sp.get("kind", "") == "cone":
			var to2: Vector2 = target - sim.hero.pos
			if to2.length() > 0.5:
				dir = to2.normalized()
	mana -= float(sp.get("mana", 0))
	cds[id] = float(sp.get("cooldown", 1.0)) * cd_mult
	casts += 1
	apply(sim, sim.hero, sp, id, center, dir, power)
	return ""


# --- czarodzieje-jednostki ---

## Strzał czarodzieja zamiast zwykłego strzału: czar w cel. true = obsłużono.
func cast_wizard(sim, u, t) -> bool:
	var spec := wizard_spec(u.uid)
	if spec.is_empty():
		return false
	u.shot_t = 0.0
	var center: Vector2 = t.pos + Vector2(_rng.randf_range(-0.6, 0.6), _rng.randf_range(-0.6, 0.6))
	var dir: Vector2 = (t.pos - u.pos).normalized()
	apply(sim, u, spec, u.uid, center, dir, 1.0)
	return true


# --- silnik skutków ---

## Wspólny skutek czaru. caster = Unit; sp = opis z danych (bohater albo czarodziej).
func apply(sim, caster, sp: Dictionary, id: String, center: Vector2, dir: Vector2, pw: float) -> Array:
	var kind := String(sp.get("kind", "fireball"))
	var hit: Array = []
	var pts: Array = []
	var radius := float(sp.get("radius", 0.0))
	match kind:
		"fireball", "area":
			for e in _foes(sim, caster):
				var d: float = e.pos.distance_to(center)
				if d <= radius + e.radius:
					hit.append(e)
					_strike(sim, caster, e, sp, pw * lerpf(1.0, 0.55, clampf(d / maxf(radius, 0.1), 0.0, 1.0)))
		"chain":
			var cur: Vector2 = center
			var done := {}
			var jr := float(sp.get("jump_radius", 6.0))
			var k := 1.0
			var first := true
			for j in int(sp.get("jumps", 3)) + 1:
				var best = null
				var bd := INF
				for e in _foes(sim, caster):
					if done.has(e):
						continue
					var d2: float = e.pos.distance_to(cur)
					if d2 < bd and d2 <= (jr * 1.6 if first else jr):
						bd = d2
						best = e
				if best == null:
					break
				first = false
				done[best] = true
				hit.append(best)
				pts.append(best.pos)
				_strike(sim, caster, best, sp, pw * k)
				k *= float(sp.get("falloff", 0.8))
				cur = best.pos
		"cone":
			var cosv := cos(deg_to_rad(float(sp.get("cone_deg", 70.0)) * 0.5))
			var rmax := float(sp.get("range", 18.0))
			for e in _foes(sim, caster):
				var to: Vector2 = e.pos - caster.pos
				var d3 := to.length()
				if d3 <= rmax and d3 > 0.01 and to.normalized().dot(dir) >= cosv:
					hit.append(e)
					_strike(sim, caster, e, sp, pw)
		"shield", "heal":
			for a in sim.units:
				if a.side == caster.side and a.alive() and not a.reserve and a.pos.distance_to(center) <= radius:
					hit.append(a)
					if kind == "heal":
						a.hp = minf(a.max_hp, a.hp + float(sp.get("heal", 30)) * pw)
					else:
						_status(a, sp.get("status", {}), caster)
					a.hit_t = 9.0
	var ev := { "type": "spell", "id": id, "kind": kind, "from": caster.pos, "to": center, "dir": dir, "radius": radius,
		"range": float(sp.get("range", 0.0)), "cone": float(sp.get("cone_deg", 0.0)), "color": Color(String(sp.get("color", "ffffff"))),
		"pts": pts, "caster": caster, "hero": caster.is_hero, "count": hit.size() }
	sim.events.append(ev)
	return hit


func _foes(sim, caster) -> Array:
	var out: Array = []
	for e in sim.units:
		if e.side != caster.side and e.alive() and not e.reserve:
			out.append(e)
	return out


func _strike(sim, caster, e, sp: Dictionary, pw: float) -> void:
	var dmg := float(sp.get("damage", 0.0))
	if dmg > 0.0:
		dmg *= pw * _rng.randf_range(0.9, 1.1) * (1.0 - clampf(float(e.defense) * 0.012, 0.0, 0.4))
		if sp.has("bonus_vs") and String(e.faction) in sp.bonus_vs:
			dmg *= float(sp.get("bonus_mult", 1.5))
	var m := float(sp.get("morale", 0.0))
	if m > 0.0 and not e.is_hero:
		e.morale -= m * pw
	if dmg > 0.0:
		sim._damage(e, dmg, caster, false)
	if e.alive():
		_status(e, sp.get("status", {}), caster)


func _status(t, st: Dictionary, src) -> void:
	if st.is_empty():
		return
	if not t.ab.has("st"):
		t.ab["st"] = {}
	var cur: Dictionary = t.ab.st
	var name := String(st.get("name", "stan"))
	cur[name] = { "left": float(st.get("left", 3.0)), "speed_mult": float(st.get("speed_mult", 1.0)),
		"attack_mult": float(st.get("attack_mult", 1.0)), "taken_mult": float(st.get("taken_mult", 1.0)),
		"dps": float(st.get("dps", 0.0)), "src": src }
	if not _affected.has(t):
		_affected.append(t)


## Co krok symulacji: mana, odnowienia, upływ stanów i trucizna.
func tick(sim, dt: float) -> void:
	for id in cds.keys():
		cds[id] = maxf(0.0, float(cds[id]) - dt)
	if mana_max > 0.0 and mana < mana_max and sim.hero != null and sim.hero.alive():
		mana = minf(mana_max, mana + regen * dt)
	if _affected.is_empty():
		return
	_acc += dt
	var step := float(load_data().get("tick", 0.25))
	if _acc < step:
		return
	var d := _acc
	_acc = 0.0
	var keep: Array = []
	for t in _affected:
		var st: Dictionary = t.ab.get("st", {})
		if st.is_empty() or not t.alive():
			t.ab.erase("st")
			continue
		for name in st.keys():
			var s: Dictionary = st[name]
			if float(s.dps) > 0.0 and t.alive():
				t.hp -= float(s.dps) * d
				t.hit_t = 0.0
				if t.hp <= 0.0:
					t.hp = 0.5
					sim._damage(t, 1.0, s.src, false)
			s.left = float(s.left) - d
			if float(s.left) <= 0.0:
				st.erase(name)
		if st.is_empty() or not t.alive():
			t.ab.erase("st")
		else:
			keep.append(t)
	_affected = keep


# --- mnożniki (statyczne, tanie dla jednostek bez stanów) ---

static func speed_mult(u) -> float:
	if not u.ab.has("st"):
		return 1.0
	var m := 1.0
	for s in u.ab.st.values():
		m *= float(s.speed_mult)
	return m


## Mnożnik obrażeń zadawanych (src) i przyjmowanych (t).
static func dmg_mult(t, src) -> float:
	var m := 1.0
	if src != null and src.ab.has("st"):
		for s in src.ab.st.values():
			m *= float(s.attack_mult)
	if t.ab.has("st"):
		for s in t.ab.st.values():
			m *= float(s.taken_mult)
	return m


static func has_status(u, name: String) -> bool:
	return u.ab.has("st") and u.ab.st.has(name)


# --- rekrutacja i mapa ---

## Dodatkowa pula czarodziejów w mieście (deterministyczna dla tygodnia; rzadka). { unit_id: n }
static func wizard_pool(location_id: String, location_type: String, faction: String, relation: int, week: int, units_db: Dictionary) -> Dictionary:
	var wc: Dictionary = load_data().get("wizards", {})
	var pc: Dictionary = wc.get("pool", {})
	if relation < int(pc.get("min_relation", 10)):
		return {}
	var chance := float(pc.get("chance", {}).get(location_type, 0.0))
	if chance <= 0.0:
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("wizards:" + location_id + ":" + str(week))
	if rng.randf() >= chance:
		return {}
	var cands: Array = []
	for uid in wc.get("units", {}):
		if String(units_db.get(uid, {}).get("faction", "")) == faction:
			cands.append(uid)
	if cands.is_empty():
		return {}
	var cnt: Array = pc.get("count", [1, 1])
	return { cands[rng.randi_range(0, cands.size() - 1)]: rng.randi_range(int(cnt[0]), int(cnt[1])) }


## Czarodzieje w oddziale na mapie (rzadko; im silniejszy oddział, tym chętniej). Modyfikuje d.units.
static func add_map_wizards(d: Dictionary, k: float, day: int, units_db: Dictionary, rng: RandomNumberGenerator) -> void:
	var mc: Dictionary = load_data().get("wizards", {}).get("map", {})
	if mc.is_empty() or day < int(mc.get("min_day", 0)) or d.get("units", {}).is_empty():
		return
	var fac := String(d.get("faction", ""))
	var chance := minf(float(mc.get("chance", 0.08)) + k * float(mc.get("chance_per_k", 0.05)), float(mc.get("max_chance", 0.4)))
	if rng.randf() >= chance:
		return
	var cands: Array = []
	for uid in load_data().get("wizards", {}).get("units", {}):
		if String(units_db.get(uid, {}).get("faction", "")) == fac:
			cands.append(uid)
	if cands.is_empty():
		return
	var cnt: Array = mc.get("count", [1, 1])
	var pick: String = cands[rng.randi_range(0, cands.size() - 1)]
	d.units[pick] = int(d.units.get(pick, 0)) + rng.randi_range(int(cnt[0]), int(cnt[1]))


# --- księgi czarów ---

## Kupno księgi: "" gdy się udało, inaczej powód odmowy. gs = GameState (gold, hero).
static func buy_book(gs, id: String, location_type: String) -> String:
	var b: Dictionary = load_data().get("books", {}).get(id, {})
	if b.is_empty() or not book_available(id, location_type):
		return "Tej księgi tu nie sprzedają."
	if Array(gs.hero.get("spells", [])).has(id):
		return "Już znasz ten czar."
	var price := int(b.get("price", 0))
	if gs.gold < price:
		return "Za mało złota."
	gs.gold -= price
	learn(gs.hero, id)
	return ""

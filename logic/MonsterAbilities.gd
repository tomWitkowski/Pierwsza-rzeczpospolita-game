class_name MonsterAbilities
extends RefCounted
## Zdolności potworów Pomiotu w bitwie, sterowane danymi z data/monster_abilities.json
## (klucz = id jednostki): jad (plwacz), regeneracja i aura (matka), trwoga (potwory
## płoszą ludzi w pobliżu), zakopanie z zasadzką (drążyciel), rój (larwy). Czysta
## logika bez scen; BattleSim woła kilka haków (init_unit, tick, after_shot,
## def_mult, swarm_mult). Zakopany potwór ma state "burrowed" (alive() == false),
## więc nikt go nie wybiera na cel, dopóki się nie wynurzy.

const STEP := 0.25
static var data: Dictionary = {}

var _acc := 0.0
var _any := false
var _poisoned: Array = []
var _raged: Array = []


static func load_data() -> Dictionary:
	if data.is_empty():
		var f := FileAccess.open("res://data/monster_abilities.json", FileAccess.READ)
		if f:
			var parsed = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				data = parsed
	return data


static func cfg_for(uid: String) -> Dictionary:
	return load_data().get("units", {}).get(uid, {})


func init_unit(u) -> void:
	var cf := cfg_for(u.uid)
	if cf.is_empty():
		return
	_any = true
	u.ab = { "cfg": cf, "cd": float(u.id % 5) }
	if cf.has("radius"):
		u.radius = float(cf.radius)
	var bu: Dictionary = cf.get("burrow", {})
	if not bu.is_empty() and (u.id % 5) < int(round(float(bu.get("hidden_fraction", 1.0)) * 5.0)):
		u.state = "burrowed"


## Mnożnik obrony celu dla strzału jadem (część pancerza ignorowana).
func def_mult(u) -> float:
	var v: Dictionary = u.ab.get("cfg", {}).get("venom", {})
	return 1.0 - float(v.get("defense_ignore", 0.0)) if not v.is_empty() else 1.0


## Mnożnik obrażeń od strzałów dla celu (pancerna larwa odbija część).
func ranged_resist_mult(t) -> float:
	if not t.ab.has("cfg"):
		return 1.0
	return 1.0 - float(t.ab.cfg.get("ranged_resist", 0.0))


## Po śmierci potwora: larwa kwasowa pęka i oblewa wrogów wokół.
func on_death(sim, t, _src) -> void:
	if not t.ab.has("cfg"):
		return
	var ac: Dictionary = t.ab.cfg.get("acid_burst", {})
	if ac.is_empty():
		return
	var r2 := float(ac.radius) * float(ac.radius)
	for e in sim.units:
		if e.side != t.side and e.alive() and e.pos.distance_squared_to(t.pos) <= r2:
			var k := clampf(1.0 - float(e.defense) * 0.02 * (1.0 - float(ac.defense_ignore)), 0.3, 1.0)
			e.morale -= float(ac.morale)
			sim._damage(e, float(ac.damage) * k, t, false)
	sim.events.append({ "type": "acid", "unit": t })


func swarm_mult(u) -> float:
	if u.ab.is_empty():
		return 1.0
	return float(u.ab.get("swarm_mult", 1.0)) * float(u.ab.get("rage_mult", 1.0))


## Po strzale: zdarzenie "spit" (zielony pocisk) i zatrucie trafionego celu.
func after_shot(sim, u, t, to: Vector2, hit: bool) -> void:
	var v: Dictionary = u.ab.get("cfg", {}).get("venom", {})
	if v.is_empty():
		return
	sim.events.append({ "type": "spit", "unit": u, "from": u.pos, "to": to, "hit": hit })
	if hit and t.alive():
		if t.ab.has("poison"):
			t.ab.poison.left = float(v.duration)
			t.ab.poison.dps = maxf(float(t.ab.poison.dps), float(v.dps))
		else:
			t.ab["poison"] = { "left": float(v.duration), "dps": float(v.dps), "src": u }
			_poisoned.append(t)


func tick(sim, dt: float) -> void:
	if not _any:
		return
	_acc += dt
	if _acc < STEP:
		return
	var d := _acc
	_acc = 0.0
	for u in sim.units:
		if u.ab.has("emerge_t"):
			u.ab.emerge_t += d
		if u.ab.has("leap_t"):
			u.ab.leap_t += d
	_poison(sim, d)
	var mons := []
	for u in sim.units:
		if u.ab.has("cfg") and u.state != "dead" and u.state != "fled":
			mons.append(u)
	_burrow(sim, mons)
	_regen_aura(sim, mons, d)
	_terror(sim, mons, d)
	_holy(sim, mons, d)
	_swarm(sim, mons)
	_giants_leapers(sim, mons, d)
	_warcry(sim, mons, d)


func _poison(sim, d: float) -> void:
	var keep := []
	for t in _poisoned:
		var p: Dictionary = t.ab.get("poison", {})
		if p.is_empty() or not t.alive():
			t.ab.erase("poison")
			continue
		var dmg := minf(float(p.dps) * d, float(p.left) * float(p.dps))
		p.left -= d
		t.hp -= dmg
		t.hit_t = 0.0
		sim.events.append({ "type": "poison", "unit": t })
		if t.hp <= 0.0:
			t.hp = 0.5
			sim._damage(t, 1.0, p.src, false)
		if p.left > 0.0 and t.alive():
			keep.append(t)
		else:
			t.ab.erase("poison")
	_poisoned = keep


## Okrzyk szamana orków: sojusznicy w pobliżu zyskują na kilka sekund premię do ataku i morale.
func _warcry(sim, mons: Array, d: float) -> void:
	var keep := []
	for u in _raged:
		u.ab["rage_left"] = float(u.ab.get("rage_left", 0.0)) - d
		if u.ab.rage_left <= 0.0 or not u.alive():
			u.ab.erase("rage_mult")
			u.ab.erase("rage_left")
		else:
			keep.append(u)
	_raged = keep
	for m in mons:
		var wc: Dictionary = m.ab.cfg.get("warcry", {})
		if wc.is_empty() or not m.alive():
			continue
		m.ab["wc_cd"] = float(m.ab.get("wc_cd", float(m.id % 4))) - d
		if float(m.ab.wc_cd) > 0.0:
			continue
		m.ab["wc_cd"] = float(wc.interval)
		var r2 := float(wc.radius) * float(wc.radius)
		var n := 0
		for o in sim.units:
			if o.side != m.side or not o.alive() or o.pos.distance_squared_to(m.pos) > r2:
				continue
			if not o.ab.has("rage_mult"):
				_raged.append(o)
			o.ab["rage_mult"] = float(wc.attack_mult)
			o.ab["rage_left"] = float(wc.duration)
			o.morale = minf(o.morale_max, o.morale + float(wc.morale))
			n += 1
		if n > 0:
			sim.events.append({ "type": "warcry", "unit": m })


func _burrow(sim, mons: Array) -> void:
	for u in mons:
		if u.state != "burrowed":
			continue
		var bu: Dictionary = u.ab.cfg.burrow
		var go: bool = sim.time >= float(bu.emerge_time)
		if not go:
			var r2 := float(bu.emerge_radius) * float(bu.emerge_radius)
			for e in sim.units:
				if e.side != u.side and e.alive() and e.pos.distance_squared_to(u.pos) <= r2:
					go = true
					break
		if not go:
			# wszyscy pozostali towarzysze polegli: nie ma po co czekać
			var others := false
			for e in sim.units:
				if e.side == u.side and e.alive():
					others = true
					break
			go = not others
		if go:
			_emerge(sim, u, bu)


func _emerge(sim, u, bu: Dictionary) -> void:
	u.state = "form"
	u.ab["emerge_t"] = 0.0
	sim._grid_valid = false
	var br2 := float(bu.burst_radius) * float(bu.burst_radius)
	for e in sim.units:
		if e.side != u.side and e.alive() and e.pos.distance_squared_to(u.pos) <= br2:
			e.stagger = maxf(e.stagger, float(bu.stagger))
			e.morale -= float(bu.burst_morale)
			sim._damage(e, float(bu.burst_damage), u, false)
	sim.events.append({ "type": "emerge", "unit": u })


func _regen_aura(sim, mons: Array, d: float) -> void:
	var thr := float(sim.cfg.morale.flee_threshold)
	for m in mons:
		if not m.alive():
			continue
		var rg: Dictionary = m.ab.cfg.get("regen", {})
		if not rg.is_empty():
			m.hp = minf(m.max_hp, m.hp + float(rg.hp_per_sec) * d)
		var au: Dictionary = m.ab.cfg.get("aura", {})
		if au.is_empty():
			continue
		var r2 := float(au.radius) * float(au.radius)
		for o in mons:
			if o.side != m.side or o.is_hero or o.pos.distance_squared_to(m.pos) > r2:
				continue
			var floor_m := maxf(float(o.morale_max) * float(au.floor), thr + 5.0)
			o.morale = minf(o.morale_max, o.morale + float(au.morale_per_sec) * d)
			if o.morale < floor_m:
				o.morale = floor_m
			if o.state == "flee":
				o.state = "form"
			if o.squad != null and o.squad.routed:
				o.squad.routed = false


func _terror(sim, mons: Array, d: float) -> void:
	var tcfg: Dictionary = load_data().get("terror", {})
	var radius := float(tcfg.get("radius", 14.0))
	var rate := float(tcfg.get("morale_per_sec", 1.0))
	var cap := float(tcfg.get("max_stack", 3.0))
	var grid := {}
	for h in sim.units:
		if h.alive() and not h.is_hero and h.ab.get("cfg", null) == null:
			var key := Vector2i(floori(h.pos.x / radius), floori(h.pos.y / radius))
			if not grid.has(key):
				grid[key] = []
			grid[key].append(h)
	var fear := {}
	var r2 := radius * radius
	for m in mons:
		var tf := float(m.ab.cfg.get("terror", 0.0))
		if tf <= 0.0 or not m.alive():
			continue
		var cx := floori(m.pos.x / radius)
		var cy := floori(m.pos.y / radius)
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var list = grid.get(Vector2i(cx + dx, cy + dy))
				if list == null:
					continue
				for h in list:
					if h.side != m.side and h.pos.distance_squared_to(m.pos) <= r2:
						fear[h] = fear.get(h, 0.0) + tf
	for h in fear:
		h.morale -= minf(float(fear[h]), cap) * rate * d


## Mnożnik obrażeń anioła wobec wrogów z listy frakcji (Pomiot, orkowie).
func holy_mult(u, t) -> float:
	var h: Dictionary = u.ab.get("cfg", {}).get("holy", {}) if not u.ab.is_empty() else {}
	if h.is_empty() or not (String(t.faction) in h.get("foe_factions", [])):
		return 1.0
	return float(h.get("damage_mult_vs_foes", 1.0))


## Aura aniołów: swoi w promieniu odzyskują morale i powoli zdrowie (i nie uciekną z pola),
## a Pomiot i orkowie w pobliżu tracą odwagę. Anioły są odporne na trwogę (nie ma ich w siatce trwogi).
func _holy(sim, mons: Array, d: float) -> void:
	for m in mons:
		if not m.alive():
			continue
		var h: Dictionary = m.ab.cfg.get("holy", {})
		if h.is_empty():
			continue
		var r2 := float(h.radius) * float(h.radius)
		var foes: Array = h.get("foe_factions", [])
		var thr := float(sim.cfg.morale.flee_threshold)
		for o in sim.units:
			if not o.alive() or o.reserve:
				continue
			if o.pos.distance_squared_to(m.pos) > r2:
				continue
			if o.side == m.side:
				var floor_m := maxf(float(o.morale_max) * float(h.get("ally_floor", 0.3)), thr + 3.0)
				o.morale = minf(o.morale_max, o.morale + float(h.ally_morale_per_sec) * d)
				if o.morale < floor_m:
					o.morale = floor_m
				if o.state == "flee":
					o.state = "form"
				o.hp = minf(o.max_hp, o.hp + float(h.get("ally_hp_per_sec", 0.0)) * d)
			elif String(o.faction) in foes:
				o.morale -= float(h.foe_morale_per_sec) * d


func _swarm(sim, mons: Array) -> void:
	var counts := {}
	for m in mons:
		var sw: Dictionary = m.ab.cfg.get("swarm", {})
		if sw.is_empty() or not m.alive() or m.target == null:
			continue
		counts[m.target] = int(counts.get(m.target, 0)) + 1
	for m in mons:
		var sw: Dictionary = m.ab.cfg.get("swarm", {})
		if sw.is_empty():
			continue
		var n: int = int(counts.get(m.target, 0)) if m.target != null else 0
		if n >= int(sw.min_count):
			m.ab["swarm_mult"] = float(sw.attack_mult)
		else:
			m.ab.erase("swarm_mult")


## Skok skoczka na tyły, deptanie kolosa i pożeranie pożeracza (jedna pętla, bez wyboru
## celów, gdy czas odnowienia jeszcze nie minął).
func _giants_leapers(sim, mons: Array, d: float) -> void:
	for m in mons:
		if not m.alive():
			continue
		var cf: Dictionary = m.ab.cfg
		if cf.has("breath"):
			m.ab["breath_cd"] = float(m.ab.get("breath_cd", 2.0)) - d
			if float(m.ab.breath_cd) <= 0.0 and _breath(sim, m, cf.breath):
				m.ab["breath_cd"] = float(cf.breath.cooldown)
		var key := "leap" if cf.has("leap") else ("stomp" if cf.has("stomp") else ("devour" if cf.has("devour") else ""))
		if key == "":
			continue
		m.ab["cd"] = float(m.ab.get("cd", 0.0)) - d
		if float(m.ab.cd) > 0.0:
			continue
		var fired := false
		match key:
			"leap": fired = _leap(sim, m, cf.leap)
			"stomp": fired = _stomp(sim, m, cf.stomp)
			_: fired = _devour(sim, m, cf.devour)
		m.ab["cd"] = float(cf[key].cooldown) if fired else 0.0


func _leap(sim, m, lp: Dictionary) -> bool:
	if m.target != null and m.target.alive() and m.pos.distance_to(m.target.pos) < float(lp.min_range) * 0.5:
		return false
	var best = null
	var best_d := 1e9
	var lo := float(lp.min_range)
	var hi := float(lp.max_range)
	for e in sim.units:
		if e.side == m.side or not e.alive() or e.is_hero:
			continue
		var dd: float = e.pos.distance_to(m.pos)
		if dd < lo or dd > hi:
			continue
		var score := dd - (hi if (bool(lp.get("prefer_ranged", false)) and e.ranged) else 0.0)
		if score < best_d:
			best_d = score
			best = e
	if best == null:
		return false
	var dir: Vector2 = (m.pos - best.pos).normalized()
	m.ab["leap_from"] = m.pos
	m.ab["leap_t"] = 0.0
	m.pos = best.pos + dir * (m.radius + best.radius + 0.2)
	m.target = best
	best.stagger = maxf(best.stagger, float(lp.stagger))
	best.morale -= float(lp.morale)
	sim._grid_valid = false
	sim._damage(best, float(lp.damage), m, false)
	sim.events.append({ "type": "leap", "unit": m })
	return true


func _stomp(sim, m, st: Dictionary) -> bool:
	var hit: Array = sim._collect(1 - m.side, m.pos, float(st.radius) + m.radius)
	if hit.is_empty():
		return false
	var n := 0
	for e in hit:
		if n >= int(st.max_targets):
			break
		n += 1
		var away: Vector2 = e.pos - m.pos
		away = away.normalized() if away.length() > 0.01 else Vector2.RIGHT
		e.pos += away * float(st.knockback)
		e.stagger = maxf(e.stagger, float(st.stagger))
		e.morale -= float(st.morale)
		sim._damage(e, float(st.damage), m, false)
	m.swing_t = 0.0
	sim._grid_valid = false
	sim.events.append({ "type": "stomp", "unit": m, "hits": n })
	return true


## Zionięcie ogniem (smok): stożek przed pyskiem w stronę najbliższego wroga.
func _breath(sim, m, br: Dictionary) -> bool:
	var reach := float(br.range) + float(m.radius)
	var hit: Array = sim._collect(1 - m.side, m.pos, reach)
	var aim = null
	var bd := INF
	for e in hit:
		var dd: float = e.pos.distance_to(m.pos)
		if e.alive() and dd < bd:
			bd = dd
			aim = e
	if aim == null:
		return false
	var dir: Vector2 = (aim.pos - m.pos).normalized() if bd > 0.01 else Vector2(sin(m.facing), cos(m.facing))
	m.facing = atan2(dir.x, dir.y)
	var half := deg_to_rad(float(br.cone_deg)) * 0.5
	var n := 0
	for e in hit:
		if n >= int(br.max_targets):
			break
		var rel: Vector2 = e.pos - m.pos
		if not e.alive() or absf(dir.angle_to(rel)) > half + 0.6 / maxf(rel.length(), 1.0):
			continue
		n += 1
		e.morale -= float(br.morale)
		e.stagger = maxf(e.stagger, 0.5)
		sim._damage(e, float(br.damage) * (1.0 - 0.4 * rel.length() / reach), m, false)
	sim.events.append({ "type": "breath", "unit": m, "from": m.pos + dir * float(m.radius), "dir": dir, "range": float(br.range), "half": half, "hits": n })
	return true


func _devour(sim, m, dv: Dictionary) -> bool:
	var reach: float = float(dv.reach) + m.radius
	var best = null
	var best_d := 1e9
	for e in sim._collect(1 - m.side, m.pos, reach + 1.0):
		if e.is_hero or e.is_companion:
			continue
		var dd: float = e.pos.distance_to(m.pos) - e.radius
		if dd <= reach and dd < best_d:
			best_d = dd
			best = e
	if best == null:
		return false
	best.hp = 0.5
	sim._damage(best, 1.0, m, false)
	m.hp = minf(m.max_hp, m.hp + float(dv.heal))
	var r2 := float(dv.radius) * float(dv.radius)
	for e in sim.units:
		if e.side != m.side and e.alive() and e.pos.distance_squared_to(m.pos) <= r2:
			e.morale -= float(dv.morale)
	m.swing_t = 0.0
	sim.events.append({ "type": "devour", "unit": m, "victim": best })
	return true

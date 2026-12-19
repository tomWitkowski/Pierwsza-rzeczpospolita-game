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
	u.ab = { "cfg": cf }
	if cf.has("radius"):
		u.radius = float(cf.radius)
	var bu: Dictionary = cf.get("burrow", {})
	if not bu.is_empty() and (u.id % 5) < int(round(float(bu.get("hidden_fraction", 1.0)) * 5.0)):
		u.state = "burrowed"


## Mnożnik obrony celu dla strzału jadem (część pancerza ignorowana).
func def_mult(u) -> float:
	var v: Dictionary = u.ab.get("cfg", {}).get("venom", {})
	return 1.0 - float(v.get("defense_ignore", 0.0)) if not v.is_empty() else 1.0


func swarm_mult(u) -> float:
	return float(u.ab.get("swarm_mult", 1.0)) if not u.ab.is_empty() else 1.0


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
	_poison(sim, d)
	var mons := []
	for u in sim.units:
		if u.ab.has("cfg") and u.state != "dead" and u.state != "fled":
			mons.append(u)
	_burrow(sim, mons)
	_regen_aura(sim, mons, d)
	_terror(sim, mons, d)
	_swarm(sim, mons)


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

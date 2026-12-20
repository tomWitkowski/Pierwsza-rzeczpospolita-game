class_name AllyOrders
extends RefCounted
## Rozkazy dla sojuszniczych chorągwi (BattleAllies) i wspólna szarża husarii z sojuszniczą jazdą.
## Sojusznik słucha z opóźnieniem i z szansą zależną od relacji z jego frakcją (battle.json "ally_orders").
## Czysta logika: kolejka rozkazów tyka razem z symulacją, zastosowanie przez BattleSim (order_*).

var cfg: Dictionary = {}
var pending: Array = []        # { squad, order, t }
var shock_until := 0.0         # czas bitwy, do którego trwa wstrząs po wspólnej szarży
var shocked: Dictionary = {}   # oddziały wroga już wstrząśnięte w tej szarży (Squad -> true)
var charging: Dictionary = {}  # Squad -> true: jazda biorąca udział we wspólnej szarży
var impact_count := 0          # uderzenia od ostatniego odczytu (slow-mo / dźwięk)
var _clock := 0.0


func _init(p_cfg: Dictionary = {}) -> void:
	cfg = p_cfg


## Szansa posłuszeństwa 0..1 dla relacji -100..100 (własne oddziały: relacja 100).
func chance(relation: int, charge := false) -> float:
	var c := float(cfg.get("base_chance", 0.6)) + float(cfg.get("per_relation", 0.004)) * float(relation)
	if charge:
		c += float(cfg.get("charge_bonus", 0.15))
	return clampf(c, float(cfg.get("min_chance", 0.25)), float(cfg.get("max_chance", 1.0)))


## Opóźnienie wykonania rozkazu w sekundach: lepsza relacja = szybciej.
func delay(relation: int, rng: RandomNumberGenerator) -> float:
	var lo := float(cfg.get("delay_min", 1.5))
	var hi := float(cfg.get("delay_max", 5.0))
	var k := clampf(float(relation + 100) / 200.0, 0.0, 1.0)
	return rng.randf_range(lo, lerpf(hi, lo, k * 0.6 + 0.2))


## Relacja sojusznika: kolor/ frakcja z wpisu ctx.allies (own = własny poczet → 100).
static func relation_of(entry: Dictionary, relation_fn: Callable) -> int:
	if bool(entry.get("own", false)):
		return 100
	if not relation_fn.is_valid():
		return 0
	return int(relation_fn.call(String(entry.get("faction", ""))))


## Sojusznicze chorągwie na polu (bez rezerw, żywe, nie w rozsypce).
static func ally_squads(sim: BattleSim) -> Array:
	return sim.squads.filter(func(s): return s.side == BattleSim.PLAYER and s.ally_ai and s.tag >= 0 and s.tag < 900 and s.kind != "hero" \
		and s.reserve_t < 0.0 and not s.routed and s.count_alive() > 0)


## Wydaje rozkaz wszystkim sojusznikom. relations: tag -> relacja. Zwraca { obey, ignore } (liczby).
func issue(sim: BattleSim, order: String, relations: Dictionary, rng: RandomNumberGenerator, only_kind := "", charge := false) -> Dictionary:
	var res := { "obey": 0, "ignore": 0 }
	for sq in ally_squads(sim):
		if only_kind != "" and sq.kind != only_kind:
			continue
		pending = pending.filter(func(p): return p.squad != sq)
		var rel := int(relations.get(sq.tag, 0))
		if rng.randf() <= chance(rel, charge):
			pending.append({ "squad": sq, "order": order, "t": delay(rel, rng) * (0.4 if charge else 1.0) })
			res.obey += 1
		else:
			res.ignore += 1
	return res


## Tyka kolejkę; zwraca rozkazy wykonane w tym kroku.
func tick(sim: BattleSim, dt: float) -> Array:
	_clock += dt
	var done := []
	for p in pending:
		p.t -= dt
		if p.t <= 0.0:
			done.append(p)
	pending = pending.filter(func(p): return p.t > 0.0)
	for p in done:
		apply(sim, p.squad, String(p.order))
	return done


## Natychmiastowe zastosowanie rozkazu do chorągwi.
func apply(sim: BattleSim, sq: BattleSim.Squad, order: String) -> void:
	if sq.count_alive() == 0 or sq.routed:
		return
	match order:
		"hold":
			sq.ally_order = "hold"
			sim.order_hold(sq)
		"advance":
			sq.ally_order = "advance"
			var ec := sim.enemy_center_of(sq.side)
			var dir := (ec - sq.pos)
			var step := minf(dir.length(), float(cfg.get("advance_dist", 22.0)))
			sim.order_move(sq, sq.pos + dir.normalized() * step if dir.length() > 0.1 else sq.pos)
		"charge":
			sq.ally_order = "charge"
			sim.order_charge(sq)
		"follow":
			sq.ally_order = "follow"
			sim.order_follow(sq)
		_:
			sq.ally_order = ""   # wedle uznania: wraca pod AI


## Wspólna szarża: jazda gracza i sojusznicza w promieniu od bohatera. Zwraca liczbę oddziałów w szarży.
func combined_charge(sim: BattleSim, relations: Dictionary, rng: RandomNumberGenerator) -> int:
	if sim.hero == null:
		return 0
	var radius := float(cfg.get("charge_radius", 40.0))
	charging.clear()
	shocked.clear()
	var n := 0
	for sq in sim.player_squads():
		if sq.kind == "cav" and sq.count_alive() > 0 and sq.center().distance_to(sim.hero.pos) <= radius:
			charging[sq] = true
			n += 1
	for sq in ally_squads(sim):
		if sq.kind != "cav" or sq.center().distance_to(sim.hero.pos) > radius:
			continue
		var rel := int(relations.get(sq.tag, 0))
		if rng.randf() <= chance(rel, true):
			charging[sq] = true
			pending = pending.filter(func(p): return p.squad != sq)
			pending.append({ "squad": sq, "order": "charge", "t": delay(rel, rng) * 0.3 })
			n += 1
	shock_until = _clock + float(cfg.get("shock_window_s", 8.0))
	return n


## Husaria w szarży (dźwięk skrzydeł i grzmotu): jednostki z listy wing_units.
func wing_units_in_charge() -> int:
	var wu: Array = cfg.get("wing_units", [])
	var n := 0
	for sq in charging:
		for u in sq.units:
			if u.alive() and wu.has(u.uid):
				n += 1
	return n


## Uderzenie szarżującej jazdy: wstrząs morale wrogiego oddziału (raz na oddział na szarżę).
## Zwraca true, gdy wstrząs wywołano.
func on_events(sim: BattleSim, events: Array) -> bool:
	if _clock > shock_until or charging.is_empty():
		return false
	var fired := false
	for e in events:
		if e.type != "hit" or not bool(e.get("charge", false)):
			continue
		var by = e.get("by")
		var t = e.get("unit")
		if by == null or t == null or by.squad == null or not charging.has(by.squad) or t.squad == null:
			continue
		if shocked.has(t.squad):
			continue
		shocked[t.squad] = true
		var shock := float(cfg.get("impact_morale", 14.0))
		for u in t.squad.units:
			if u.alive() and not u.is_hero:
				u.morale -= shock
		fired = true
		impact_count += 1
	return fired

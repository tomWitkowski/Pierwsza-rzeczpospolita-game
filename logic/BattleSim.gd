class_name BattleSim
extends RefCounted
## Symulacja bitwy na płaszczyźnie (x, z). Bez fizyki i bez scen: scena 3D tylko
## rysuje stan stąd i przekazuje sterowanie bohaterem. Dzięki temu bitwę da się
## testować w GUT i przeliczać szybciej niż w czasie rzeczywistym.
##
## Stany jednostki: formacja (trzyma pozycję / idzie za bohaterem) -> zbliżanie
## -> walka -> ucieczka. Gracz stoi na +z (u dołu ekranu), wróg na -z.

const PLAYER := 0
const ENEMY := 1


class Unit:
	var id := 0
	var side := 0
	var uid := ""
	var name := ""
	var group := "inf"      # inf / cav / ranged / hero
	var hp := 100.0
	var max_hp := 100.0
	var attack := 5.0
	var defense := 2.0
	var speed := 4.0
	var reach := 1.2
	var reload := 1.3
	var mounted := false
	var ranged := false
	var radius := 0.45
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var facing := 0.0        # obrót wokół Y (0 = patrzy na +z)
	var home := Vector2.ZERO
	var slot := Vector2.ZERO
	var target: Unit = null
	var retarget_t := 0.0
	var cooldown := 0.0
	var morale := 60.0
	var morale_max := 60.0
	var state := "form"      # form / move / fight / flee / dead / fled
	var is_leader := false
	var is_hero := false
	var swing_t := 9.0       # sekundy od ostatniego cięcia (do animacji)
	var hit_t := 9.0         # sekundy od otrzymanego trafienia
	var shot_t := 9.0        # sekundy od wystrzału
	var died_t := 0.0
	var kills := 0

	func alive() -> bool:
		return state != "dead" and state != "fled"


var cfg: Dictionary
var c: Dictionary
var rng: RandomNumberGenerator
var units: Array = []
var hero: Unit = null
var obstacles: Array = []           # [{ pos: Vector2, r: float }]
var half_w := 45.0
var half_d := 35.0
var time := 0.0
var result := ""                     # "", "win", "loss"
var events: Array = []               # zdarzenia dla widoku, czyszczone przez widok
var orders := { "inf": "hold", "cav": "hold", "ranged": "hold" }
var fire_at_will := true
var enemy_go := false

var hero_input := Vector2.ZERO       # z joysticka, w układzie świata
var hero_attack_held := false
var hero_charge_t := 0.0
var hero_charge_cd := 0.0
var hero_pistol_cd := 0.0

var participants := [{}, {}]         # ludzie, którzy weszli do bitwy {uid: n}
var _next_id := 0


func setup(player_party: Dictionary, enemy_party: Dictionary, unit_db: Dictionary, battle_cfg: Dictionary,
		p_rng: RandomNumberGenerator, party_morale: int, with_hero := true, p_obstacles: Array = []) -> void:
	cfg = battle_cfg
	c = cfg.combat
	rng = p_rng
	obstacles = p_obstacles
	half_w = float(cfg.field.width) * 0.5
	half_d = float(cfg.field.depth) * 0.5
	var max_n := int(cfg.max_per_side)
	participants[PLAYER] = BattleRules.pick_fighters(player_party, unit_db, max_n)
	participants[ENEMY] = BattleRules.pick_fighters(enemy_party, unit_db, max_n)
	var m: Dictionary = cfg.morale
	var p_morale := float(m.start_base) + party_morale * float(m.start_from_party_morale)
	_deploy(PLAYER, participants[PLAYER], unit_db, p_morale)
	_deploy(ENEMY, participants[ENEMY], unit_db, float(m.enemy_start))
	if with_hero:
		var h: Dictionary = cfg.hero
		hero = _new_unit(PLAYER, "", h, 100.0)
		hero.name = h.get("name", "Ty")
		hero.group = "hero"
		hero.is_hero = true
		hero.pos = Vector2(0, float(cfg.field.deploy_gap) * 0.5 + 5.0)
		hero.home = hero.pos
		hero.facing = PI
		units.append(hero)
	# przywódca wroga: najmocniejszy żołnierz
	var best: Unit = null
	for u in units:
		if u.side == ENEMY and (best == null or u.max_hp * (u.attack + u.defense) > best.max_hp * (best.attack + best.defense)):
			best = u
	if best:
		best.is_leader = true


func _new_unit(side: int, uid: String, u: Dictionary, morale: float) -> Unit:
	var x := Unit.new()
	x.id = _next_id
	_next_id += 1
	x.side = side
	x.uid = uid
	x.name = u.get("name", uid)
	x.max_hp = float(u.hp)
	x.hp = x.max_hp
	x.attack = float(u.attack)
	x.defense = float(u.defense)
	x.speed = float(u.speed)
	x.reach = float(u.range)
	x.reload = float(u.reload)
	x.mounted = bool(u.get("mounted", false))
	x.ranged = BattleRules.is_ranged(u)
	x.group = BattleRules.group_of(u)
	x.radius = float(c.radius_mounted) if x.mounted else float(c.radius_foot)
	x.morale = morale
	x.morale_max = morale
	x.cooldown = rng.randf_range(0.0, x.reload)
	return x


## Szyk: strzelcy w pierwszej linii, piechota za nimi, jazda na skrzydłach.
func _deploy(side: int, fighters: Dictionary, unit_db: Dictionary, morale: float) -> void:
	var by_group := { "ranged": [], "inf": [], "cav": [] }
	var ids := fighters.keys()
	ids.sort()
	for uid in ids:
		var u: Dictionary = unit_db[uid]
		for i in int(fighters[uid]):
			var x := _new_unit(side, uid, u, morale)
			by_group[x.group].append(x)
			units.append(x)
	var dir := 1.0 if side == PLAYER else -1.0
	var front := float(cfg.field.deploy_gap) * 0.5 * dir
	var cs := float(cfg.field.col_spacing)
	var rs := float(cfg.field.row_spacing)
	var row := 0
	for g in ["ranged", "inf"]:
		var list: Array = by_group[g]
		var per_row := 8
		for i in list.size():
			var r := row + i / per_row
			var in_row := mini(per_row, list.size() - (i / per_row) * per_row)
			var col := i % per_row
			list[i].pos = Vector2((col - (in_row - 1) * 0.5) * cs, front + r * rs * dir)
		if not list.is_empty():
			row += ceili(list.size() / float(per_row))
	var cav: Array = by_group.cav
	for i in cav.size():
		var flank := -1.0 if i % 2 == 0 else 1.0
		var k := i / 2
		cav[i].pos = Vector2(flank * (8.0 * cs * 0.5 + 4.0 + (k % 3) * 2.2), front + (k / 3) * rs * 1.3 * dir)
	for x in units:
		if x.side == side:
			x.home = x.pos
			x.facing = PI if side == PLAYER else 0.0
			# miejsce w szyku za bohaterem ("Za mną")
			x.slot = Vector2(x.pos.x * 0.8, (x.pos.y - front) * dir + 3.0 + (2.0 if x.group == "cav" else 0.0))


# --- rozkazy gracza ---

func set_order(group: String, order: String) -> void:
	for g in orders:
		if group == "all" or group == g:
			orders[g] = order
	if order == "hold":
		for u in units:
			if u.side == PLAYER and not u.is_hero and u.alive() and (group == "all" or u.group == group):
				u.home = u.pos


func hero_charge() -> bool:
	if hero == null or not hero.alive() or hero_charge_cd > 0.0:
		return false
	hero_charge_t = float(cfg.hero.charge_duration)
	hero_charge_cd = float(cfg.hero.charge_cooldown)
	return true


func hero_shoot() -> bool:
	if hero == null or not hero.alive() or hero_pistol_cd > 0.0:
		return false
	var h: Dictionary = cfg.hero
	var t := _nearest_enemy(hero, float(h.pistol_range))
	if t == null:
		return false
	hero_pistol_cd = float(h.pistol_reload)
	hero.facing = _yaw(t.pos - hero.pos)
	_fire(hero, t, float(h.pistol_attack), float(h.pistol_range))
	return true


func counts(side: int) -> Vector2i:
	var alive := 0
	var total := 0
	for u in units:
		if u.side == side and not u.is_hero:
			total += 1
			if u.alive():
				alive += 1
	return Vector2i(alive, total)


# --- krok symulacji ---

func step(dt: float) -> void:
	if result != "":
		return
	time += dt
	if not enemy_go and time >= float(cfg.enemy_ai.advance_delay):
		enemy_go = true
	hero_charge_t = maxf(0.0, hero_charge_t - dt)
	hero_charge_cd = maxf(0.0, hero_charge_cd - dt)
	hero_pistol_cd = maxf(0.0, hero_pistol_cd - dt)
	var recover := float(cfg.morale.recover_per_sec) * dt
	for u in units:
		u.swing_t += dt
		u.hit_t += dt
		u.shot_t += dt
		if not u.alive():
			u.died_t += dt
			continue
		u.cooldown -= dt
		# złamani (morale na zerze) się nie podnoszą
		if u.state != "flee" and u.morale > float(cfg.morale.flee_threshold):
			u.morale = minf(u.morale_max, u.morale + recover)
	for u in units:
		if not u.alive():
			continue
		var desired: Vector2
		if u.is_hero:
			desired = _hero_think(u)
		else:
			desired = _think(u, dt)
		_move(u, desired, dt)
	_separate()
	_check_end()


func _hero_think(u: Unit) -> Vector2:
	var h: Dictionary = cfg.hero
	var spd := u.speed * (float(h.charge_speed_mult) if hero_charge_t > 0.0 else 1.0)
	var dir := hero_input.limit_length(1.0)
	if hero_charge_t > 0.0 and dir.length() < 0.2:
		dir = Vector2(sin(u.facing), cos(u.facing))
	if dir.length() > 0.05:
		u.facing = _yaw(dir)
	if (hero_attack_held or hero_charge_t > 0.0) and u.cooldown <= 0.0:
		var t := _nearest_enemy(u, u.reach + u.radius + float(c.radius_mounted) + 0.4)
		if t:
			if dir.length() < 0.05:
				u.facing = _yaw(t.pos - u.pos)
			_melee(u, t)
		elif hero_attack_held:
			u.cooldown = u.reload * 0.5
			u.swing_t = 0.0
	return dir * spd


func _think(u: Unit, dt: float) -> Vector2:
	if u.state == "flee":
		return _flee(u)
	if u.morale <= float(cfg.morale.flee_threshold):
		u.state = "flee"
		u.target = null
		events.append({ "type": "flee", "unit": u })
		return _flee(u)
	var order: String
	if u.side == PLAYER:
		order = orders.get(u.group, "hold")
	else:
		order = "charge" if enemy_go else "hold"
	var can_fire := u.ranged and (u.side == ENEMY or fire_at_will)
	u.retarget_t -= dt
	if u.target == null or not u.target.alive() or u.retarget_t <= 0.0:
		u.retarget_t = float(c.retarget_interval) * rng.randf_range(0.8, 1.2)
		u.target = _pick_target(u, order, can_fire)
	var t := u.target
	if t != null and order == "hold" and not u.ranged and u.home.distance_to(t.pos) > float(c.engage_radius) * 1.4:
		t = null
	# strzelec z wrogiem tuż obok walczy wręcz
	var close := _nearest_enemy(u, float(c.ranged_min_enemy_distance)) if u.ranged else null
	if close:
		t = close
		u.target = close
	if t != null:
		var d := u.pos.distance_to(t.pos)
		if u.ranged and close == null and can_fire:
			if d <= u.reach * 0.9:
				u.state = "fight"
				u.facing = _yaw(t.pos - u.pos)
				if u.cooldown <= 0.0:
					_fire(u, t, u.attack, u.reach)
				return Vector2.ZERO
			if order == "charge":
				u.state = "move"
				return _seek(u, t.pos, u.speed)
			# na "trzymaj"/"za mną" strzelcy nie wychodzą z szyku
		else:
			var reach := _reach(u) + t.radius
			if d <= reach:
				u.state = "fight"
				u.facing = _yaw(t.pos - u.pos)
				if u.cooldown <= 0.0:
					_melee(u, t)
				return Vector2.ZERO
			u.state = "move"
			return _seek(u, t.pos, u.speed)
	# brak celu: formacja
	var anchor := u.home
	if u.side == PLAYER and order == "follow" and hero != null and hero.alive():
		anchor = hero.pos + u.slot
	elif order == "charge" and t == null:
		anchor = u.pos
	var to := anchor - u.pos
	if to.length() < 0.5:
		u.state = "form"
		if u.vel.length() < 0.3:
			u.facing = lerp_angle(u.facing, PI if u.side == PLAYER else 0.0, 0.05)
		return Vector2.ZERO
	u.state = "move"
	return _seek(u, anchor, u.speed * clampf(to.length() / 2.0, 0.35, 1.0))


func _reach(u: Unit) -> float:
	return (float(c.ranged_melee_range) if u.ranged else u.reach) + u.radius


func _pick_target(u: Unit, order: String, can_fire: bool) -> Unit:
	var engage := float(c.engage_radius)
	var best: Unit = null
	var best_score := INF
	for e in units:
		if e.side == u.side or not e.alive():
			continue
		var d := u.pos.distance_to(e.pos)
		if order != "charge":
			# w szyku: tylko wrogowie blisko (strzelcy: w zasięgu)
			var lim := u.reach if (u.ranged and can_fire) else engage
			var ref := u.pos if order == "follow" else u.home
			if ref.distance_to(e.pos) > lim and d > lim:
				continue
		var score := d
		if u.group == "cav":
			if e.ranged:
				score -= float(c.cav_pref_ranged)
			if _is_isolated(e):
				score -= float(c.cav_pref_isolated)
		if e.state == "flee":
			score += 6.0
		if score < best_score:
			best_score = score
			best = e
	return best


func _is_isolated(e: Unit) -> bool:
	var r := float(c.isolation_radius)
	for o in units:
		if o != e and o.side == e.side and o.alive() and o.pos.distance_to(e.pos) < r:
			return false
	return true


func _nearest_enemy(u: Unit, max_d: float) -> Unit:
	var best: Unit = null
	var bd := max_d
	for e in units:
		if e.side != u.side and e.alive():
			var d := u.pos.distance_to(e.pos)
			if d <= bd:
				bd = d
				best = e
	return best


func _flee(u: Unit) -> Vector2:
	var away := Vector2(0, 1.0 if u.side == PLAYER else -1.0)
	var threat := _nearest_enemy(u, 6.0)
	if threat:
		away = (away + (u.pos - threat.pos).normalized()).normalized()
	u.facing = _yaw(away)
	return away * u.speed * 1.05


func _seek(u: Unit, p: Vector2, spd: float) -> Vector2:
	var to := p - u.pos
	if to.length() < 0.001:
		return Vector2.ZERO
	var dir := to.normalized()
	# omijanie przeszkód: odbicie w bok, gdy przeszkoda leży na drodze
	for o in obstacles:
		var oc: Vector2 = o.pos
		var rel := oc - u.pos
		var dist := rel.length()
		var clear: float = o.r + u.radius + 1.2
		if dist < clear + 3.0 and dir.dot(rel) > 0.0:
			var lateral := absf(dir.cross(rel))
			if lateral < clear:
				var side := -1.0 if dir.cross(rel) > 0.0 else 1.0
				dir = (dir + Vector2(-dir.y, dir.x) * side * 1.4).normalized()
	return dir * spd


func _move(u: Unit, desired: Vector2, dt: float) -> void:
	var accel := u.speed * (2.2 if u.mounted else 5.0)
	u.vel = u.vel.move_toward(desired, accel * dt)
	u.pos += u.vel * dt
	if u.vel.length() > 0.4 and u.state != "fight":
		u.facing = lerp_angle(u.facing, _yaw(u.vel), clampf(dt * 10.0, 0.0, 1.0))
	for o in obstacles:
		var rel: Vector2 = u.pos - o.pos
		var minr: float = o.r + u.radius
		if rel.length() < minr:
			u.pos = o.pos + (rel.normalized() if rel.length() > 0.001 else Vector2.RIGHT) * minr
	if u.state == "flee":
		if absf(u.pos.y) > half_d + 3.0 or absf(u.pos.x) > half_w + 3.0:
			u.state = "fled"
			u.target = null
			events.append({ "type": "fled", "unit": u })
	else:
		u.pos.x = clampf(u.pos.x, -half_w, half_w)
		u.pos.y = clampf(u.pos.y, -half_d, half_d)


## Rozsuwa nachodzące na siebie postacie (proste unikanie kolizji, bez fizyki).
func _separate() -> void:
	var n := units.size()
	for i in n:
		var a: Unit = units[i]
		if not a.alive():
			continue
		for j in range(i + 1, n):
			var b: Unit = units[j]
			if not b.alive():
				continue
			var rel := b.pos - a.pos
			var minr := a.radius + b.radius
			var d2 := rel.length_squared()
			if d2 < minr * minr:
				var d := sqrt(d2)
				var nrm := rel / d if d > 0.0001 else Vector2(1, 0)
				var push := (minr - d) * 0.5
				# jeźdźcy w ruchu spychają piechurów mocniej
				var wa := 0.5
				if a.mounted != b.mounted:
					wa = 0.25 if a.mounted else 0.75
				a.pos -= nrm * push * 2.0 * wa
				b.pos += nrm * push * 2.0 * (1.0 - wa)


func _melee(u: Unit, t: Unit) -> void:
	u.cooldown = u.reload * rng.randf_range(0.85, 1.15)
	u.swing_t = 0.0
	var att := u.attack * (float(c.ranged_melee_factor) if u.ranged else 1.0)
	if rng.randf() >= BattleRules.hit_chance(att, t.defense, c):
		events.append({ "type": "miss", "unit": u })
		return
	var charge := 0.0
	if u.mounted:
		charge = BattleRules.charge_bonus(u.vel.length() / maxf(u.speed, 0.1), c)
	if u.is_hero and hero_charge_t > 0.0:
		charge = float(c.charge_bonus_max)
	var rand := rng.randf_range(float(c.damage_rand_min), float(c.damage_rand_max))
	_damage(t, BattleRules.melee_damage(att, t.defense, charge, rand, c), u, charge > 0.0)
	if charge > 0.0:
		u.vel *= float(c.charge_slowdown)


func _fire(u: Unit, t: Unit, attack: float, max_range: float) -> void:
	u.cooldown = u.reload * rng.randf_range(0.9, 1.2) if not u.is_hero else u.cooldown
	u.shot_t = 0.0
	var d := u.pos.distance_to(t.pos)
	var hit := rng.randf() < BattleRules.ranged_accuracy(d, max_range, c)
	var to := t.pos
	if not hit:
		to += Vector2(rng.randf_range(-2.5, 2.5), rng.randf_range(-2.5, 2.5))
	events.append({ "type": "shot", "unit": u, "from": u.pos, "to": to, "hit": hit, "mounted": u.mounted })
	if hit:
		var rand := rng.randf_range(float(c.damage_rand_min), float(c.damage_rand_max))
		_damage(t, BattleRules.ranged_damage(attack, t.defense, rand, c), u, false)


func _damage(t: Unit, dmg: float, src: Unit, charge: bool) -> void:
	t.hp -= dmg
	t.hit_t = 0.0
	t.morale -= float(cfg.morale.hit_taken)
	events.append({ "type": "hit", "unit": t, "damage": dmg, "charge": charge })
	if t.hp > 0.0:
		return
	t.hp = 0.0
	t.state = "dead"
	t.died_t = 0.0
	t.target = null
	src.kills += 1
	events.append({ "type": "death", "unit": t, "by": src })
	var m: Dictionary = cfg.morale
	for o in units:
		if not o.alive() or o.is_hero:
			continue
		if o.side == t.side:
			if t.is_leader or t.is_hero:
				o.morale -= float(m.leader_death)
			elif o.pos.distance_to(t.pos) < float(m.nearby_radius):
				o.morale -= float(m.nearby_death)
		elif o.pos.distance_to(t.pos) < float(m.nearby_radius):
			o.morale = minf(o.morale_max, o.morale + float(m.nearby_death) * 0.3)


func _check_end() -> void:
	var enemy_left := 0
	var player_left := 0
	for u in units:
		if u.alive():
			if u.side == ENEMY:
				enemy_left += 1
			else:
				player_left += 1
	if enemy_left == 0:
		result = "win"
	elif hero != null and not hero.alive():
		result = "loss"
	elif hero == null and player_left == 0:
		result = "loss"


## Wynik w formacie dla BattleOutcome.
func summary() -> Dictionary:
	var player_fallen := {}
	var enemy_fallen := {}
	var enemy_defeated := {}
	var won := result == "win"
	for u in units:
		if u.is_hero:
			continue
		if u.side == PLAYER and u.state == "dead":
			player_fallen[u.uid] = int(player_fallen.get(u.uid, 0)) + 1
		elif u.side == ENEMY:
			if u.state == "dead":
				enemy_fallen[u.uid] = int(enemy_fallen.get(u.uid, 0)) + 1
			if won or u.state == "dead" or u.state == "fled":
				enemy_defeated[u.uid] = int(enemy_defeated.get(u.uid, 0)) + 1
	return { "won": won, "hero_down": hero != null and not hero.alive(), "player_fallen": player_fallen,
		"enemy_fallen": enemy_fallen, "enemy_defeated": enemy_defeated, "time": time,
		"hero_kills": hero.kills if hero else 0 }


static func _yaw(v: Vector2) -> float:
	return atan2(v.x, v.y)

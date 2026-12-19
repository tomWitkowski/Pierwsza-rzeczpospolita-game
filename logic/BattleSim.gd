class_name BattleSim
extends RefCounted
## Symulacja bitwy na płaszczyźnie (x, z), bez fizyki i bez scen. Wojska walczą
## oddziałami (chorągwiami): każdy oddział ma szyk (linia / klin / luźny), rozkaz
## (trzymaj, marsz, atak na oddział, szarża, za mną) i tryb ognia (swobodny /
## salwa / wstrzymaj). Żołnierze trzymają swoje miejsca w szyku, dopóki rozkaz
## nie każe im się wiązać walką. Teren: las (wolniej, osłona przed kulami),
## wzgórza (premia), chaty (przeszkody). Atak z flanki boli bardziej, szarża
## jazdy odrzuca piechotę. Scena 3D tylko rysuje ten stan i podaje sterowanie.
## Gracz stoi na +z (dół ekranu), wróg na -z.

const PLAYER := 0
const ENEMY := 1
const ROMAN := ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII"]
const KIND_NAMES := { "inf": "Piechota", "cav": "Jazda", "ranged": "Strzelcy", "hero": "Poczet" }


class Unit:
	var id := 0
	var side := 0
	var uid := ""
	var name := ""
	var group := "inf"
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
	var facing := 0.0
	var home := Vector2.ZERO
	var target: Unit = null
	var retarget_t := 0.0
	var cooldown := 0.0
	var stagger := 0.0
	var morale := 60.0
	var morale_max := 60.0
	var state := "form"      # form / move / fight / flee / dead / fled
	var squad = null
	var slot := 0
	var zone := ""
	var is_leader := false
	var is_hero := false
	var is_bearer := false
	var is_companion := false
	var swing_t := 9.0
	var hit_t := 9.0
	var shot_t := 9.0
	var died_t := 0.0
	var kills := 0
	var walk := 0.0           # faza kroku do animacji
	var trampled := -1
	var ab := {}              # potwory (MonsterAbilities): zdolności i stan
	var desired := Vector2.ZERO   # ostatnia decyzja ruchu (myślenie rzadsze niż krok)
	var think_wait := 0.0
	var think_dt := 0.0
	var think_n := 0
	var zone_t := -1.0

	func alive() -> bool:
		return state != "dead" and state != "fled" and state != "burrowed"  # potwory: zakopany = poza grą


class Squad:
	var id := 0
	var side := 0
	var kind := "inf"
	var name := ""
	var units: Array = []
	var formation := "line"
	var order := "hold"       # hold / move / attack / charge / follow
	var pos := Vector2.ZERO
	var facing := 0.0
	var target_pos := Vector2.ZERO
	var target_facing := 0.0
	var target_squad = null
	var fire_mode := "free"   # free / volley / hold
	var volley_wait := 0.0
	var routed := false
	var base_name := ""
	var commander = null      # Unit towarzysza, który prowadzi oddział
	var auto := false         # dowódca decyduje sam (tylko z dowódcą)
	var ai_t := 0.0
	var n_alive := 0          # liczba żywych (odświeżana raz na krok)
	var focus = null          # ogólny cel oddziału (daleki wróg), odświeżany co jakiś czas
	var focus_until := -1.0

	func alive_units() -> Array:
		return units.filter(func(u): return u.alive())

	func count_alive() -> int:
		var n := 0
		for u in units:
			if u.alive():
				n += 1
		return n

	func center() -> Vector2:
		var s := Vector2.ZERO
		var n := 0
		for u in units:
			if u.alive():
				s += u.pos
				n += 1
		return s / n if n > 0 else pos

	func morale() -> float:
		var s := 0.0
		var n := 0
		for u in units:
			if u.alive() and not u.is_hero:
				s += u.morale / maxf(u.morale_max, 1.0)
				n += 1
		return s / n if n > 0 else 0.0

	func is_active() -> bool:
		return not routed and count_alive() > 0


var cfg: Dictionary
var c: Dictionary
var rng: RandomNumberGenerator
var units: Array = []
var squads: Array = []
var hero: Unit = null
var hero_squad: Squad = null
var hero_target: Unit = null
var obstacles: Array = []           # [{ pos: Vector2, r: float, kind: "forest"/"hill"/"hut" }]
var half_w := 55.0
var half_d := 40.0
var time := 0.0
var phase := "battle"                # "deploy" albo "battle"
var result := ""
var events: Array = []
var fire_at_will := true            # zgodność ze starszym API
var orders := { "inf": "hold", "cav": "hold", "ranged": "hold" }
var enemy_go := false

var hero_input := Vector2.ZERO
var hero_attack_held := false
var hero_auto_attack := true
var hero_charge_t := 0.0
var hero_charge_cd := 0.0
var hero_pistol_cd := 0.0
var hero_power_cd := 0.0
var _charge_id := 0

var hero_cfg: Dictionary = {}
var hero_weapon := "sabre"
var participants := [{}, {}]
var _next_id := 0
var _reform_t := 0.0
var enemy_faction := ""              # frakcja wroga (taktyka z faction_tactics; "" = domyślna)
var _feign_until := -1.0             # pozorowana ucieczka tatarów trwa do tego czasu
var _feign_turn_until := -1.0        # po niej jazda zawraca i uderza do tego czasu
var _next_feign := -1.0
var _counter := false                # kozacy: kontruderzenie rozpoczęte
var _grid: Array = [{}, {}]          # siatka przestrzenna: strona -> { klucz komórki: [Unit] }
var _cell := 2.0
var _max_r := 0.75
var _perf: Dictionary = {}
var _throttle := false               # duże bitwy: ruch co krok, decyzje rzadziej
var _think_iv := 0.0
var _abil := MonsterAbilities.new()   # potwory (MonsterAbilities)
var _ambush := {}                    # bandy: id oddziału w zasadzce -> true (dopóki nie wyskoczy)


func setup(player_party: Dictionary, enemy_party: Dictionary, unit_db: Dictionary, battle_cfg: Dictionary,
		p_rng: RandomNumberGenerator, party_morale: int, with_hero := true, p_obstacles: Array = [],
		hero_stats: Dictionary = {}, companions: Array = [], enemy_formation := "line") -> void:
	cfg = battle_cfg
	c = cfg.combat
	_perf = cfg.get("perf", {})
	_cell = float(_perf.get("cell", 2.0))
	hero_cfg = cfg.hero.duplicate()
	hero_cfg.merge(hero_stats, true)
	hero_weapon = hero_cfg.get("weapon_kind", "sabre")
	rng = p_rng
	obstacles = p_obstacles
	half_w = float(cfg.field.width) * 0.5
	half_d = float(cfg.field.depth) * 0.5
	var max_n := int(cfg.max_per_side)
	participants[PLAYER] = BattleRules.pick_fighters(player_party, unit_db, max_n)
	participants[ENEMY] = BattleRules.pick_fighters(enemy_party, unit_db, max_n)
	var m: Dictionary = cfg.morale
	var p_morale := float(m.start_base) + party_morale * float(m.start_from_party_morale)
	_make_squads(PLAYER, participants[PLAYER], unit_db, p_morale, "line")
	_make_squads(ENEMY, participants[ENEMY], unit_db, float(m.enemy_start), enemy_formation)
	if with_hero:
		var h: Dictionary = hero_cfg
		hero_squad = Squad.new()
		hero_squad.id = squads.size()
		hero_squad.side = PLAYER
		hero_squad.kind = "hero"
		hero_squad.name = KIND_NAMES.hero
		hero_squad.formation = "wedge"
		hero_squad.order = "follow"
		hero = _new_unit(PLAYER, "", h, 100.0)
		hero.name = h.get("name", "Ty")
		hero.group = "hero"
		hero.is_hero = true
		hero.reach = float(h.range)
		hero_squad.units.append(hero)
		hero.squad = hero_squad
		squads.append(hero_squad)
	for cd in companions:
		_add_companion(cd)
	_deploy()
	var best: Unit = null
	for u in units:
		if u.side == ENEMY and (best == null or u.max_hp * (u.attack + u.defense) > best.max_hp * (best.attack + best.defense)):
			best = u
	if best:
		best.is_leader = true


## Towarzysz jedzie w poczcie bohatera albo dowodzi chorągwią (role: inf/cav/ranged).
func _add_companion(cd: Dictionary) -> void:
	var role: String = cd.get("role", "hero")
	var target: Squad = hero_squad
	for s in squads:
		if s.side == PLAYER and s.kind == role and s.commander == null:
			target = s
			break
	if target == null:
		return
	var cu := _new_unit(PLAYER, cd.get("model", "pancerny"), cd, 90.0)
	cu.name = cd.get("name", "Towarzysz")
	cu.is_companion = true
	cu.group = "hero"
	cu.squad = hero_squad
	if hero_squad:
		hero_squad.units.append(cu)
	if target != hero_squad:
		assign_commander(target, cu)
	elif hero_squad == null:
		cu.squad = null


func player_companions() -> Array:
	return units.filter(func(u): return u.is_companion and u.side == PLAYER and u.alive())


## Towarzysz obejmuje dowództwo oddziału: ludzie mają wyższe morale, jego śmierć
## nimi wstrząsa, a oddział może walczyć samodzielnie. sq == hero_squad: wraca do pocztu.
func assign_commander(sq: Squad, cu: Unit) -> void:
	if cu == null or sq == null:
		return
	var bonus := float(cfg.squad.get("commander_morale", 15))
	var old: Squad = cu.squad
	if old != null:
		old.units.erase(cu)
		if old.commander == cu:
			old.commander = null
			old.auto = false
			for u in old.units:
				u.morale_max -= bonus
				u.morale = minf(u.morale, u.morale_max)
			_rename(old)
	if sq.commander != null and sq.commander != cu and sq.kind != "hero":
		assign_commander(hero_squad, sq.commander)
	cu.squad = sq
	sq.units.append(cu)
	if sq.kind != "hero":
		sq.commander = cu
		cu.group = "cav" if cu.mounted else "inf"
		for u in sq.units:
			u.morale_max += bonus
			u.morale += bonus
	else:
		cu.group = "hero"
	_rename(sq)
	_reindex(sq)
	if phase == "deploy":
		_place_squad(sq, sq.pos, sq.facing)
		if old != null and old.count_alive() > 0:
			_place_squad(old, old.pos, old.facing)


func _rename(sq: Squad) -> void:
	if sq.base_name == "":
		sq.base_name = sq.name
	sq.name = sq.base_name
	if sq.commander != null:
		sq.name += " · " + String(sq.commander.name).get_slice(" ", 1)


## Dzieli oddział na dwa (tylne szeregi tworzą nowy). Zwraca nowy albo null.
func split_squad(sq: Squad) -> Squad:
	if sq.kind == "hero" or sq.routed:
		return null
	var men := sq.units.filter(func(u): return u.alive() and not u.is_companion and not u.is_hero)
	if men.size() < 4:
		return null
	men.sort_custom(func(a, b): return a.slot < b.slot)
	var ns := Squad.new()
	ns.id = squads.size()
	ns.side = sq.side
	ns.kind = sq.kind
	ns.formation = sq.formation
	ns.fire_mode = sq.fire_mode
	var same := 0
	for o in squads:
		if o.side == sq.side and o.kind == sq.kind:
			same += 1
	ns.name = KIND_NAMES[sq.kind] + " " + ROMAN[mini(same, ROMAN.size() - 1)]
	ns.base_name = ns.name
	if sq.base_name == "" or sq.base_name == KIND_NAMES[sq.kind]:
		sq.base_name = KIND_NAMES[sq.kind] + " I"
		_rename(sq)
	var bonus := float(cfg.squad.get("commander_morale", 15)) if sq.commander != null else 0.0
	for i in range(men.size() / 2, men.size()):
		var u: Unit = men[i]
		sq.units.erase(u)
		u.squad = ns
		u.is_bearer = false
		u.morale_max -= bonus
		u.morale = minf(u.morale, u.morale_max)
		ns.units.append(u)
	ns.units[0].is_bearer = true
	var has_bearer := false
	for u in sq.units:
		if u.is_bearer and u.alive():
			has_bearer = true
	if not has_bearer:
		for u in sq.units:
			if u.alive() and not u.is_companion:
				u.is_bearer = true
				break
	squads.append(ns)
	var side_dir := Vector2(cos(sq.facing), -sin(sq.facing))
	var w := _squad_width(sq) * 0.5 + 3.0
	if phase == "deploy":
		_place_squad(sq, sq.pos - side_dir * w * 0.5, sq.facing)
		_place_squad(ns, sq.pos + side_dir * w, sq.facing)
	else:
		_reindex(sq)
		_reindex(ns)
		ns.pos = sq.center() + side_dir * w * 0.5
		ns.facing = sq.facing
		ns.target_facing = sq.facing
		ns.order = "hold"
		ns.target_pos = ns.pos
	return ns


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
	x.walk = rng.randf() * TAU
	units.append(x)
	_abil.init_unit(x)  # potwory
	return x


## Oddziały: jeden na rodzaj (piechota / jazda / strzelcy); duże grupy dzielone na dwa.
func _make_squads(side: int, fighters: Dictionary, unit_db: Dictionary, morale: float, formation: String) -> void:
	var by_group := { "ranged": [], "inf": [], "cav": [] }
	var ids := fighters.keys()
	ids.sort_custom(func(a, b): return int(unit_db[a].tier) > int(unit_db[b].tier) if int(unit_db[a].tier) != int(unit_db[b].tier) else String(a) < String(b))
	for uid in ids:
		for i in int(fighters[uid]):
			by_group[BattleRules.group_of(unit_db[uid])].append(uid)
	for g in ["inf", "ranged", "cav"]:
		var list: Array = by_group[g]
		if list.is_empty():
			continue
		var parts := 2 if list.size() > 12 else 1
		parts = maxi(parts, ceili(list.size() / float(maxi(int(cfg.squad.get("max_size", 40)), 4))))
		var per := ceili(list.size() / float(parts))
		for p in parts:
			var sq := Squad.new()
			sq.id = squads.size()
			sq.side = side
			sq.kind = g
			sq.formation = formation if g != "cav" else ("wedge" if formation == "line" else formation)
			sq.name = KIND_NAMES[g] + (" " + ROMAN[mini(p, ROMAN.size() - 1)] if parts > 1 else "")
			for i in range(p * per, mini((p + 1) * per, list.size())):
				var u := _new_unit(side, list[i], unit_db[list[i]], morale)
				u.squad = sq
				u.slot = sq.units.size()
				sq.units.append(u)
			sq.units[0].is_bearer = true
			squads.append(sq)


## Ustawienie początkowe: strzelcy z przodu, piechota za nimi, jazda na skrzydłach.
func _deploy() -> void:
	for side in [PLAYER, ENEMY]:
		var dir := 1.0 if side == PLAYER else -1.0
		var front := float(cfg.field.deploy_gap) * 0.5 * dir
		var yaw := PI if side == PLAYER else 0.0
		var inf := []
		var ranged := []
		var cav := []
		for sq in squads:
			if sq.side != side or sq.kind == "hero":
				continue
			match sq.kind:
				"inf": inf.append(sq)
				"ranged": ranged.append(sq)
				"cav": cav.append(sq)
		# rząd oddziałów; gdy nie mieści się na szerokość pola, zawija się w kolejne szeregi w głąb
		var max_row := float(cfg.field.width) - 14.0
		var row := func(list: Array, z: float) -> float:
			var lines: Array = [[]]
			var lw := 0.0
			for sq in list:
				var sw := _squad_width(sq) + 4.0
				if lw + sw > max_row and not lines[lines.size() - 1].is_empty():
					lines.append([])
					lw = 0.0
				lines[lines.size() - 1].append(sq)
				lw += sw
			var zz := z
			for ln in lines:
				var w := 0.0
				for sq in ln:
					w += _squad_width(sq) + 4.0
				var x := -w * 0.5
				for sq in ln:
					var sw := _squad_width(sq)
					_place_squad(sq, Vector2(x + sw * 0.5 + 2.0, zz), yaw)
					x += sw + 4.0
				zz += 7.0 * dir
			return zz - 7.0 * dir
		var last: float = row.call(ranged, front)
		row.call(inf, (last + 7.0 * dir) if not ranged.is_empty() else front)
		var flank_x := [22.0, 22.0]
		for i in cav.size():
			var fi := i % 2
			var flank := 1.0 if fi == 0 else -1.0
			var cw := _squad_width(cav[i])
			var x: float = flank_x[fi]
			if i >= 2:
				x += cw * 0.5
			flank_x[fi] = x + cw * 0.5 + 4.0 if i >= 2 else 22.0 + maxf(10.0, cw * 0.5 + 4.0)
			var lim := float(cfg.field.width) * 0.5 - cw * 0.5 - 2.0
			_place_squad(cav[i], Vector2(flank * minf(x, lim), front + 3.0 * dir), yaw)
	if hero:
		_place_squad(hero_squad, Vector2(0, float(cfg.field.deploy_gap) * 0.5 + 15.0), PI)
		hero.pos = hero_squad.pos
		hero.facing = PI


func _squad_width(sq: Squad) -> float:
	var mounted := sq.kind == "cav"
	var sp: Dictionary = cfg.spacing
	var sx := float(sp.cav_x if mounted else sp.foot_x) * float(cfg.formations[sq.formation].spacing)
	var n := sq.count_alive()
	var ranks := int(sp.ranks_cav if mounted else sp.ranks_foot)
	return mini(int(sp.max_cols), ceili(n / float(ranks))) * sx


func _place_squad(sq: Squad, p: Vector2, yaw: float) -> void:
	sq.pos = p
	sq.target_pos = p
	sq.facing = yaw
	sq.target_facing = yaw
	_reindex(sq)
	var n := sq.count_alive()
	for u in sq.units:
		if u.alive() and not u.is_hero:
			u.pos = _slot_world(sq, u.slot, n)
			u.home = u.pos
			u.facing = yaw


func _reindex(sq: Squad) -> void:
	var i := 0
	for u in sq.units:
		if u.alive() and not u.is_hero:
			u.slot = i
			i += 1


## Miejsce w szyku względem środka oddziału (x w poprzek, y w głąb za czołem).
func _slot_offset(sq: Squad, i: int, n: int) -> Vector2:
	var mounted: bool = sq.kind == "cav" or sq.kind == "hero"
	var sp: Dictionary = cfg.spacing
	var mult := float(cfg.formations[sq.formation].spacing)
	var sx := float(sp.cav_x if mounted else sp.foot_x) * mult
	var sy := float(sp.cav_y if mounted else sp.foot_y) * mult
	if sq.kind == "hero":
		# poczet: klin za bohaterem
		var k := i + 1
		return Vector2((-1.0 if k % 2 == 0 else 1.0) * sx * (1 + i / 2) * 0.8, sy * (1 + i / 2) * 0.8)
	if sq.formation == "wedge":
		var r := 0
		var start := 0
		while start + r + 1 <= i:
			start += r + 1
			r += 1
		var col := i - start
		return Vector2((col - r * 0.5) * sx, r * sy * 0.8)
	var ranks := int(sp.ranks_cav if mounted else sp.ranks_foot)
	var cols := clampi(ceili(n / float(ranks)), 1, int(sp.max_cols))
	var row := i / cols
	var in_row := mini(cols, n - row * cols)
	return Vector2(((i % cols) - (in_row - 1) * 0.5) * sx, row * sy)


func _slot_world(sq: Squad, i: int, n: int) -> Vector2:
	var o := _slot_offset(sq, i, n)
	var f := Vector2(sin(sq.facing), cos(sq.facing))
	var r := Vector2(cos(sq.facing), -sin(sq.facing))
	return sq.pos + r * o.x - f * o.y


# --- rozkazy ---

func player_squads() -> Array:
	return squads.filter(func(s): return s.side == PLAYER)


func enemy_squads() -> Array:
	return squads.filter(func(s): return s.side == ENEMY)


func _enemy_center(side: int) -> Vector2:
	var s := Vector2.ZERO
	var n := 0
	for u in units:
		if u.side != side and u.alive():
			s += u.pos
			n += 1
	return s / n if n > 0 else Vector2(0, -half_d if side == PLAYER else half_d)


func order_move(sq: Squad, p: Vector2) -> void:
	if sq.kind == "hero":
		return
	p.x = clampf(p.x, -half_w + 2.0, half_w - 2.0)
	p.y = clampf(p.y, -half_d + 2.0, half_d - 2.0)
	if phase == "deploy":
		var zone_lo := float(cfg.field.deploy_gap) * 0.5 - 4.0
		p.y = clampf(p.y, zone_lo, zone_lo + float(cfg.field.deploy_depth))
		_place_squad(sq, p, PI)
		return
	sq.order = "move"
	sq.target_squad = null
	sq.target_pos = p
	var to_enemy := _enemy_center(sq.side) - p
	sq.target_facing = _yaw(to_enemy) if to_enemy.length() > 0.1 else sq.facing


func order_attack(sq: Squad, target: Squad) -> void:
	if sq.kind == "hero":
		return
	sq.order = "attack"
	sq.target_squad = target


func order_hold(sq: Squad) -> void:
	if sq.kind == "hero":
		return
	sq.order = "hold"
	sq.target_squad = null
	sq.target_pos = sq.center() if phase == "battle" else sq.pos
	sq.pos = sq.target_pos
	sq.target_facing = sq.facing


func order_charge(sq: Squad) -> void:
	if sq.kind == "hero":
		return
	sq.order = "charge"
	sq.target_squad = null


func order_follow(sq: Squad) -> void:
	if sq.kind == "hero" or hero == null:
		return
	sq.order = "follow"
	sq.target_squad = null


func set_formation(sq: Squad, f: String) -> void:
	if sq.kind == "hero" or not cfg.formations.has(f):
		return
	sq.formation = f
	if phase == "deploy":
		_place_squad(sq, sq.pos, sq.facing)


func set_fire(sq: Squad, mode: String) -> void:
	sq.fire_mode = mode
	sq.volley_wait = 0.0


## Starsze API (testy, rozkaz dla grupy rodzajów): "all", "inf", "cav", "ranged".
func set_order(group: String, order: String) -> void:
	for g in orders:
		if group == "all" or group == g:
			orders[g] = order
	for sq in player_squads():
		if sq.kind == "hero" or not (group == "all" or group == sq.kind):
			continue
		match order:
			"charge": order_charge(sq)
			"follow": order_follow(sq)
			_: order_hold(sq)


func start_battle() -> void:
	phase = "battle"
	time = 0.0


# --- bohater ---

func hero_charge() -> bool:
	if hero == null or not hero.alive() or hero_charge_cd > 0.0 or phase != "battle":
		return false
	hero_charge_t = float(hero_cfg.charge_duration)
	hero_charge_cd = float(hero_cfg.charge_cooldown)
	_charge_id += 1
	events.append({ "type": "charge", "unit": hero })
	return true


func hero_shoot() -> bool:
	_build_grid()
	if hero == null or not hero.alive() or hero_pistol_cd > 0.0 or phase != "battle":
		return false
	var h: Dictionary = hero_cfg
	var rng_max := float(h.pistol_range)
	var t := _cone_target(hero, rng_max, deg_to_rad(float(h.cone_deg)))
	if t == null:
		t = _nearest_enemy(hero, rng_max)
	if t == null:
		return false
	hero_pistol_cd = float(h.pistol_reload)
	hero.facing = _yaw(t.pos - hero.pos)
	_fire(hero, t, float(h.pistol_attack), rng_max, false)
	return true


func hero_has_shot_target() -> bool:
	return hero != null and hero.alive() and _nearest_enemy(hero, float(hero_cfg.pistol_range)) != null


## Potężne cięcie: trafia wszystkich wrogów w łuku przed bohaterem.
func hero_power_strike() -> bool:
	if hero == null or not hero.alive() or hero_power_cd > 0.0 or phase != "battle":
		return false
	hero_power_cd = 3.5
	hero.swing_t = 0.0
	hero.cooldown = hero.reload
	# doskok do celu przed bohaterem, jeśli jest kawałek dalej
	var lunge_t := _cone_target(hero, 6.0, deg_to_rad(float(hero_cfg.cone_deg)))
	if lunge_t != null:
		var gap: Vector2 = lunge_t.pos - hero.pos
		hero.facing = _yaw(gap)
		var step := maxf(0.0, gap.length() - (hero.reach + hero.radius))
		hero.pos += gap.normalized() * minf(step, 3.0)
	var reach := hero.reach + hero.radius + float(c.radius_foot) + 0.8
	var cone := deg_to_rad(150.0)
	var f := Vector2(sin(hero.facing), cos(hero.facing))
	var hit := 0
	for e in units:
		if e.side == PLAYER or not e.alive():
			continue
		var rel: Vector2 = e.pos - hero.pos
		if rel.length() <= reach and absf(f.angle_to(rel)) <= cone * 0.5:
			var rand := rng.randf_range(float(c.damage_rand_min), float(c.damage_rand_max))
			_damage(e, BattleRules.melee_damage(hero.attack * 1.7, e.defense, 0.0, rand, c), hero, false)
			e.stagger = 0.5
			hit += 1
	events.append({ "type": "power", "unit": hero, "hits": hit })
	return true


func _cone_target(u: Unit, max_d: float, cone: float) -> Unit:
	var f := Vector2(sin(u.facing), cos(u.facing))
	var best: Unit = null
	var bd := max_d
	for e in _collect(1 - u.side, u.pos, max_d):
		var rel: Vector2 = e.pos - u.pos
		var d := rel.length()
		if d <= bd and absf(f.angle_to(rel)) <= cone * 0.5:
			bd = d
			best = e
	return best


# --- siatka przestrzenna ---

## Buduje siatkę żywych żołnierzy (osobno dla stron). Wołana raz na krok.
func _build_grid() -> void:
	_grid = [{}, {}]
	var inv := 1.0 / _cell
	var mr := 0.4
	var n := 0
	for u in units:
		if u.state == "dead" or u.state == "fled" or u.state == "burrowed":  # potwory: zakopany poza siatką
			continue
		n += 1
		if u.radius > mr:
			mr = u.radius
		var k: int = ((floori(u.pos.x * inv) + 512) << 10) + floori(u.pos.y * inv) + 512
		var g: Dictionary = _grid[u.side & 1]
		var cellv = g.get(k)
		if cellv == null:
			g[k] = [u]
		else:
			cellv.append(u)
	_max_r = mr
	_alive_n = n
	_grid_valid = true


var _alive_n := 0
var _grid_valid := false


## Żywi żołnierze strony `side` w promieniu `radius` od punktu (z siatki).
func _collect(side: int, p: Vector2, radius: float) -> Array:
	var out := []
	if not _grid_valid:
		_build_grid()
	var g: Dictionary = _grid[side & 1]
	if g.is_empty():
		return out
	var inv := 1.0 / _cell
	var cx := floori(p.x * inv)
	var cy := floori(p.y * inv)
	var rc := ceili(radius * inv)
	var r2 := radius * radius
	for dx in range(-rc, rc + 1):
		var kx := (cx + dx + 512) << 10
		for dy in range(-rc, rc + 1):
			var cellv = g.get(kx + cy + dy + 512)
			if cellv == null:
				continue
			for e in cellv:
				if e.state != "dead" and e.state != "fled" and p.distance_squared_to(e.pos) <= r2:
					out.append(e)
	return out


func counts(side: int) -> Vector2i:
	var alive := 0
	var total := 0
	for u in units:
		if u.side == side and not u.is_hero and not u.is_companion:
			total += 1
			if u.alive():
				alive += 1
	return Vector2i(alive, total)


# --- krok symulacji ---

func step(dt: float) -> void:
	if result != "" or phase != "battle":
		return
	time += dt
	if not enemy_go and time >= float(cfg.enemy_ai.advance_delay):
		enemy_go = true
	hero_charge_t = maxf(0.0, hero_charge_t - dt)
	hero_charge_cd = maxf(0.0, hero_charge_cd - dt)
	hero_pistol_cd = maxf(0.0, hero_pistol_cd - dt)
	hero_power_cd = maxf(0.0, hero_power_cd - dt)
	_reform_t -= dt
	if _reform_t <= 0.0:
		_reform_t = 1.0
		for sq in squads:
			_reindex(sq)
	var recover := float(cfg.morale.recover_per_sec) * dt
	var thr := float(cfg.morale.flee_threshold)
	_build_grid()
	for sq in squads:
		sq.n_alive = sq.count_alive()
	_throttle = _alive_n >= int(_perf.get("throttle_min_units", 160))
	_think_iv = float(_perf.get("think_interval", 0.1)) if _throttle else 0.0
	var zone_iv := float(_perf.get("zone_interval", 0.15)) if _throttle else 0.0
	for u in units:
		u.swing_t += dt
		u.hit_t += dt
		u.shot_t += dt
		if not u.alive():
			u.died_t += dt
			continue
		u.cooldown -= dt
		u.zone_t -= dt
		if u.zone_t <= 0.0:
			var first: bool = u.zone_t < -0.5
			u.zone = zone_at(u.pos)
			u.zone_t = zone_iv * (float(u.id % 8 + 1) / 8.0 if first else 1.0)
		if u.state != "flee" and u.morale > thr:
			u.morale = minf(u.morale_max, u.morale + recover)
	_abil.tick(self, dt)  # potwory
	for sq in squads:
		_squad_think(sq, dt)
	for u in units:
		if not u.alive():
			continue
		var desired: Vector2
		if u.is_hero:
			desired = _hero_think(u, dt)
		else:
			# decyzje zapadają rzadziej niż krok (rozłożone w czasie po numerze żołnierza)
			u.think_dt += dt
			u.think_wait -= dt
			if u.stagger > 0.0 and _throttle:
				u.stagger -= u.think_dt
				u.think_dt = 0.0
				u.desired = Vector2.ZERO
			elif u.think_wait > 0.0:
				pass
			else:
				var first_think: bool = u.think_n == 0
				u.desired = _think(u, u.think_dt)
				u.think_dt = 0.0
				u.think_wait = _think_iv * (float((u.id * 7) % 10) / 10.0 if first_think else 1.0)
				u.think_n = 1
			desired = u.desired
		_move(u, desired, dt)
	_separate()
	_check_end()


func zone_at(p: Vector2) -> String:
	for o in obstacles:
		if o.kind == "ford" and p.distance_to(o.pos) < o.r:
			return "ford"
	for o in obstacles:
		if o.kind == "river":
			if not o.has("bb"):
				var bb := Rect2((o.pts as Array)[0], Vector2.ZERO)
				for q in o.pts:
					bb = bb.expand(q)
				o["bb"] = bb.grow(float(o.r))
			if (o.bb as Rect2).has_point(p) and polyline_distance(p, o.pts) < o.r:
				return "river"
		elif o.kind != "hut" and o.kind != "ford" and p.distance_to(o.pos) < o.r:
			return o.kind
	return ""


## Odległość punktu od łamanej (nurt rzeki).
static func polyline_distance(p: Vector2, pts: Array) -> float:
	var best := INF
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


func _squad_think(sq: Squad, dt: float) -> void:
	if not sq.is_active():
		return
	if sq.kind == "hero":
		if hero and hero.alive():
			sq.pos = hero.pos
			sq.facing = hero.facing
		return
	if sq.morale() * 100.0 < float(cfg.squad.rout_morale) + _rout_bonus(sq):
		sq.routed = true
		for u in sq.units:
			if u.alive():
				u.morale = 0.0
		events.append({ "type": "rout", "squad": sq })
		return
	if sq.side == ENEMY or (sq.auto and sq.commander != null and sq.commander.alive()):
		_enemy_ai(sq, dt)
	match sq.order:
		"follow":
			if hero and hero.alive():
				var back := Vector2(sin(hero.facing), cos(hero.facing))
				sq.target_pos = hero.pos - back * (8.0 + _squad_depth(sq))
				sq.target_facing = hero.facing
		"attack":
			if sq.target_squad == null or not sq.target_squad.is_active():
				order_hold(sq)
			else:
				var tc: Vector2 = sq.target_squad.center()
				var d := tc - sq.pos
				sq.target_pos = tc - d.normalized() * 1.5 if d.length() > 2.0 else sq.pos
				sq.target_facing = _yaw(d) if d.length() > 0.5 else sq.facing
		"charge":
			sq.pos = sq.center()
			sq.target_pos = sq.pos
	# marsz środka oddziału z prędkością najwolniejszego
	var to := sq.target_pos - sq.pos
	if sq.order != "charge" and to.length() > 0.2:
		var spd := _squad_speed(sq) * float(cfg.squad.march_speed_mult)
		sq.pos += to.limit_length(spd * dt)
		if to.length() > 3.0:
			sq.facing = rotate_toward(sq.facing, _yaw(to), 1.6 * dt)
		else:
			sq.facing = rotate_toward(sq.facing, sq.target_facing, 1.6 * dt)
	else:
		sq.facing = rotate_toward(sq.facing, sq.target_facing, 1.2 * dt)
	if sq.kind == "ranged" and sq.fire_mode == "volley":
		_volley(sq, dt)


func _squad_depth(sq: Squad) -> float:
	var sp: Dictionary = cfg.spacing
	return float(sp.cav_y if sq.kind == "cav" else sp.foot_y) * 2.0


func _squad_speed(sq: Squad) -> float:
	var s := INF
	for u in sq.units:
		if u.alive():
			s = minf(s, _unit_speed(u))
	return s if s < INF else 3.0


func _unit_speed(u: Unit) -> float:
	var s := u.speed
	if u.squad != null:
		s *= float(cfg.formations[u.squad.formation].speed_mult)
	return s * _terrain_speed(u)


## Mnożnik tempa od terenu pod nogami (las, nurt, bród).
func _terrain_speed(u: Unit) -> float:
	var tm: Dictionary = cfg.terrain_mods
	match u.zone:
		"forest":
			return float(tm.forest_speed_cav) if u.mounted else float(tm.forest_speed_foot)
		"river":
			return float(tm.get("river_speed_cav", 0.45)) if u.mounted else float(tm.get("river_speed_foot", 0.35))
		"ford":
			return float(tm.get("ford_speed", 0.75))
	return 1.0


## Prosta taktyka wroga: piechota idzie na najbliższy oddział, strzelcy zajmują
## pozycję w zasięgu, jazda czeka, aż piechota się zwiąże, i uderza w strzelców
## albo w poczet bohatera.
## Samodzielna taktyka oddziału (wróg zawsze, gracz gdy towarzysz dowodzi sam).
func _enemy_ai(sq: Squad, dt: float) -> void:
	if not enemy_go and sq.side == ENEMY:
		return
	sq.ai_t -= dt
	if sq.ai_t > 0.0:
		return
	sq.ai_t = 1.0
	var targets := squads.filter(func(s): return s.side != sq.side and s.is_active())
	if targets.is_empty():
		return
	var nearest: Squad = null
	var nd := INF
	for t in targets:
		var d: float = sq.center().distance_to(t.center())
		if d < nd:
			nd = d
			nearest = t
	if sq.side == ENEMY and enemy_faction != "" and _faction_ai(sq, targets, nearest, nd):
		return
	match sq.kind:
		"inf":
			if sq.order != "attack" or sq.target_squad == null or not sq.target_squad.is_active():
				order_attack(sq, nearest)
		"ranged":
			var rng_max := 0.0
			for u in sq.units:
				rng_max = maxf(rng_max, u.reach)
			if nd > rng_max * float(cfg.enemy_ai.ranged_stop_share):
				var tc := nearest.center()
				var dir := (sq.center() - tc).normalized()
				order_move(sq, tc + dir * rng_max * float(cfg.enemy_ai.ranged_stop_share) * 0.9)
			elif sq.order != "hold":
				order_hold(sq)
				sq.target_facing = _yaw(nearest.center() - sq.center())
			if nd < 6.0:
				order_attack(sq, nearest)
		"cav":
			if sq.side == ENEMY and time < float(cfg.enemy_ai.cav_wait) and nd > 12.0:
				return
			var prey: Squad = null
			for t in targets:
				if t.kind == "ranged":
					prey = t
			if prey == null and sq.side == ENEMY and hero_squad != null and hero_squad.is_active() and rng.randf() < 0.5:
				prey = hero_squad
			if prey == null:
				prey = nearest
			if sq.order != "attack" or sq.target_squad == null or not sq.target_squad.is_active():
				order_attack(sq, prey)


## Ustawia frakcję wroga: wybiera taktykę, a dla band rozstawia zasadzki w lesie.
func apply_faction(faction: String) -> void:
	enemy_faction = faction
	_ambush.clear()
	var t := _tac()
	if faction == "bandy" and not t.is_empty():
		for sq in enemy_squads():
			if sq.kind != "cav":
				sq.formation = "loose"
				if phase == "deploy":
					_place_squad(sq, sq.pos, sq.facing)
		var forests := obstacles.filter(func(o): return o.kind == "forest" and o.pos.y < 0.0)
		if forests.is_empty():
			return
		var foot := enemy_squads().filter(func(s): return s.kind == "inf")
		var n := int(floor(foot.size() * float(t.get("ambush_share", 0.5)) + 0.5))
		for i in mini(n, foot.size()):
			var sq: Squad = foot[i]
			var best: Dictionary = forests[0]
			for o in forests:
				if o.pos.distance_to(sq.pos) < best.pos.distance_to(sq.pos):
					best = o
			var off := Vector2(rng.randf_range(-0.4, 0.4), rng.randf_range(-0.4, 0.4)) * float(best.r)
			_place_squad(sq, best.pos + off, 0.0)
			_ambush[sq.id] = true


func _tac() -> Dictionary:
	var ft: Dictionary = cfg.get("faction_tactics", {})
	return ft.get(enemy_faction, ft.get("default", {}))


func _rout_bonus(sq: Squad) -> float:
	if sq.side == ENEMY and enemy_faction == "bandy":
		return float(_tac().get("rout_bonus", 0.0))
	return 0.0


static func _is_horse_archer(sq: Squad) -> bool:
	if sq.kind != "ranged":
		return false
	for u in sq.units:
		if u.alive():
			return u.mounted
	return false


static func _max_reach(sq: Squad) -> float:
	var r := 0.0
	for u in sq.units:
		r = maxf(r, u.reach)
	return r


func _clamp_field(p: Vector2) -> Vector2:
	return Vector2(clampf(p.x, -half_w + 3.0, half_w - 3.0), clampf(p.y, -half_d + 3.0, half_d - 3.0))


## Taktyka frakcji dla oddziału wroga. Zwraca true, gdy oddział dostał rozkaz
## (wtedy zwykła taktyka się pomija); false → zachowanie domyślne.
func _faction_ai(sq: Squad, targets: Array, nearest: Squad, nd: float) -> bool:
	var t := _tac()
	if t.is_empty():
		return false
	sq.ai_t = float(t.get("ai_interval", 1.0))
	match enemy_faction:
		"tatarzy": return _ai_tatarzy(sq, targets, nearest, nd, t)
		"kozacy": return _ai_kozacy(sq, nearest, nd, t)
		"moskwa": return _ai_moskwa(sq, nearest, nd, t)
		"bandy": return _ai_bandy(sq, targets, nearest, nd, t)
	return false


func _weakest(targets: Array) -> Squad:
	var best: Squad = null
	var bv := INF
	for s in targets:
		var v: float = s.morale() * 100.0 + s.count_alive() * 2.0 - (30.0 if s.kind == "ranged" else 0.0)
		if v < bv:
			bv = v
			best = s
	return best


func _ai_tatarzy(sq: Squad, targets: Array, nearest: Squad, nd: float, t: Dictionary) -> bool:
	var ctr := sq.center()
	var tc := nearest.center()
	var away := (ctr - tc).normalized() if ctr.distance_to(tc) > 0.1 else Vector2(0, -1)
	var side := Vector2(-away.y, away.x) * (1.0 if sq.id % 2 == 0 else -1.0)
	# pozorowana ucieczka: cała jazda cofa się, potem zawraca
	if _next_feign < 0.0:
		_next_feign = float(t.feign_first)
	if time >= _next_feign and time >= _feign_until and nd < float(t.feign_trigger_dist):
		_feign_until = time + float(t.feign_duration)
		_feign_turn_until = _feign_until + float(t.feign_turn)
		_next_feign = _feign_turn_until + float(t.feign_interval) * rng.randf_range(0.8, 1.3)
	var feigning := time < _feign_until
	if _is_horse_archer(sq) and time >= float(t.commit_time):
		return false
	if _is_horse_archer(sq):
		var rmax := _max_reach(sq)
		var lo := rmax * float(t.kite_min)
		var hi := rmax * float(t.kite_max)
		var cornered := ctr.y <= -half_d + float(t.cornered_margin) or absf(ctr.x) >= half_w - float(t.cornered_margin)
		if nd < lo:
			if cornered and nd < 7.0:
				order_attack(sq, nearest)
				return true
			order_move(sq, _clamp_field(ctr + away * float(t.kite_step) + side * float(t.circle_step) * 0.5))
		elif nd > hi:
			order_move(sq, _clamp_field(tc + away * (lo + hi) * 0.5 + side * float(t.circle_offset)))
		else:
			order_move(sq, _clamp_field(ctr + side * float(t.circle_step)))
		return true
	if sq.kind == "cav":
		if feigning:
			order_move(sq, _clamp_field(Vector2(ctr.x, -half_d + float(t.feign_back_margin))))
			return true
		var prey := _weakest(targets)
		var turning := time < _feign_turn_until
		if turning or time >= float(t.cav_wait) or (prey != null and prey.morale() < float(t.flank_morale)):
			if sq.order != "attack" or sq.target_squad == null or not sq.target_squad.is_active():
				order_attack(sq, prey if prey != null else nearest)
			return true
		order_move(sq, _clamp_field(tc + side * float(t.flank_dist) + away * 6.0))
		return true
	return false


func _ai_kozacy(sq: Squad, nearest: Squad, nd: float, t: Dictionary) -> bool:
	if not _counter and (nd <= float(t.counter_dist) or time >= float(t.counter_timeout)):
		_counter = true
	if _counter:
		return false
	if sq.kind == "ranged":
		if sq.fire_mode != "volley":
			set_fire(sq, "volley")
		if nd > 6.0:
			if sq.order != "hold":
				order_hold(sq)
			sq.target_facing = _yaw(nearest.center() - sq.center())
			return true
		return false
	if sq.order != "hold":
		order_hold(sq)
	sq.target_facing = _yaw(nearest.center() - sq.center())
	return true


func _ai_moskwa(sq: Squad, nearest: Squad, nd: float, t: Dictionary) -> bool:
	var ctr := sq.center()
	var tc := nearest.center()
	var dir := (tc - ctr).normalized()
	if sq.kind == "cav":
		var engaged := time >= float(t.cav_timeout)
		for s in squads:
			if s.side == ENEMY and s.kind == "inf" and s.is_active():
				for p in squads:
					if p.side == PLAYER and p.is_active() and p.kind != "hero" and s.center().distance_to(p.center()) <= float(t.cav_engaged_dist):
						engaged = true
		if engaged:
			return false
		if sq.order != "hold":
			order_hold(sq)
		return true
	if sq.kind == "ranged":
		if sq.fire_mode != "volley":
			set_fire(sq, "volley")
		if nd < 6.0:
			return false
		if nd > _max_reach(sq) * float(cfg.enemy_ai.ranged_stop_share):
			order_move(sq, _clamp_field(ctr + dir * float(t.advance_step)))
		elif sq.order != "hold":
			order_hold(sq)
			sq.target_facing = _yaw(dir)
		return true
	# piechota: równy, powolny marsz w linii; przy zwarciu zwykły atak
	if nd <= float(t.engage_dist):
		return false
	var min_y := INF
	for s in squads:
		if s.side == ENEMY and s.kind != "cav" and s.is_active():
			min_y = minf(min_y, s.center().y)
	if ctr.y - min_y > float(t.line_gap):
		if sq.order != "hold":
			order_hold(sq)
		return true
	order_move(sq, _clamp_field(ctr + dir * float(t.advance_step)))
	return true


func _ai_bandy(sq: Squad, targets: Array, nearest: Squad, nd: float, t: Dictionary) -> bool:
	if _ambush.has(sq.id):
		if nd > float(t.ambush_trigger) and time < float(t.ambush_max_time) and sq.morale() > 0.5:
			if sq.order != "hold":
				order_hold(sq)
			return true
		_ambush.erase(sq.id)
	if sq.kind == "ranged":
		return false
	var prey := _weakest(targets)
	if prey == null:
		prey = nearest
	if sq.order != "attack" or sq.target_squad == null or not sq.target_squad.is_active():
		order_attack(sq, prey)
	return true


func _volley(sq: Squad, dt: float) -> void:
	sq.volley_wait += dt
	var alive := sq.alive_units()
	if alive.is_empty():
		return
	var ready := 0
	for u in alive:
		if u.cooldown <= 0.0 and u.state != "flee":
			ready += 1
	var v: Dictionary = cfg.volley
	if ready < alive.size() * float(v.ready_share) and sq.volley_wait < float(v.max_wait):
		return
	var fired := 0
	var shocked := {}
	for u in alive:
		if u.cooldown > 0.0 or u.state == "flee":
			continue
		var t := _nearest_enemy(u, _range_of(u))
		if t == null:
			continue
		u.facing = _yaw(t.pos - u.pos)
		_fire(u, t, u.attack, _range_of(u), true)
		fired += 1
		if t.squad != null:
			shocked[t.squad] = true
	if fired > 0:
		sq.volley_wait = 0.0
		events.append({ "type": "volley", "squad": sq, "count": fired })
		for tsq in shocked:
			for e in tsq.units:
				if e.alive() and not e.is_hero:
					e.morale -= float(v.morale_shock)


func _range_of(u: Unit) -> float:
	var r := u.reach
	if u.zone == "hill":
		r *= float(cfg.terrain_mods.hill_range)
	return r


func _hero_think(u: Unit, dt: float) -> Vector2:
	var h: Dictionary = hero_cfg
	var spd := u.speed * _terrain_speed(u) * (float(h.charge_speed_mult) if hero_charge_t > 0.0 else 1.0)
	if u.zone == "forest":
		spd *= 0.75
	# krzywa joysticka: mały wychył = stęp, od ~2/3 promienia pełny galop
	var raw := hero_input.limit_length(1.0)
	var mag := clampf((raw.length() - 0.08) / 0.6, 0.0, 1.0)
	var dir := raw.normalized() * mag if raw.length() > 0.001 else Vector2.ZERO
	if hero_charge_t > 0.0 and dir.length() < 0.2:
		dir = Vector2(sin(u.facing), cos(u.facing))
	var cone := deg_to_rad(float(h.cone_deg))
	hero_target = _cone_target(u, float(h.auto_target_range), cone)
	if hero_target == null:
		hero_target = _nearest_enemy(u, u.reach + u.radius + float(c.radius_mounted))
	# pomoc w celowaniu: jadąc w stronę wroga, bohater sam lekko na niego skręca
	var assist := float(h.get("aim_assist", 0.35))
	if hero_target and dir.length() > 0.1 and hero_charge_t <= 0.0:
		var to_t: Vector2 = hero_target.pos - u.pos
		if to_t.length() < float(h.auto_target_range) + 1.0 and dir.normalized().dot(to_t.normalized()) > 0.5:
			dir = dir.normalized().lerp(to_t.normalized(), assist).normalized() * dir.length()
	if dir.length() > 0.05:
		u.facing = rotate_toward(u.facing, _yaw(dir), float(h.get("turn_rate", 10.0)) * dt)
	var reach := u.reach + u.radius + float(c.radius_foot) + 0.3
	if hero_target and u.cooldown <= 0.0 and (hero_auto_attack or hero_attack_held):
		if u.pos.distance_to(hero_target.pos) <= reach + hero_target.radius:
			if dir.length() < 0.05:
				u.facing = _yaw(hero_target.pos - u.pos)
			_melee(u, hero_target)
	elif hero_attack_held and u.cooldown <= 0.0:
		u.cooldown = u.reload * 0.6
		u.swing_t = 0.0
	# szarża: tratowanie wszystkich na drodze
	if hero_charge_t > 0.0:
		for e in units:
			if e.side == PLAYER or not e.alive() or e.trampled == _charge_id:
				continue
			if e.pos.distance_to(u.pos) < u.radius + e.radius + 0.5:
				e.trampled = _charge_id
				var push: Vector2 = (e.pos - u.pos).normalized()
				e.pos += push * float(h.trample_knockback)
				e.stagger = float(cfg.charge_impact.stagger)
				e.morale -= float(cfg.charge_impact.morale)
				_damage(e, float(h.trample_damage) * rng.randf_range(0.8, 1.2), u, true)
				events.append({ "type": "trample", "unit": e })
	return dir * spd


func _think(u: Unit, dt: float) -> Vector2:
	if u.stagger > 0.0:
		u.stagger -= dt
		return Vector2.ZERO
	if u.state == "flee":
		return _flee(u)
	if u.morale <= float(cfg.morale.flee_threshold):
		u.state = "flee"
		u.target = null
		events.append({ "type": "flee", "unit": u })
		return _flee(u)
	var sq: Squad = u.squad
	var n := sq.n_alive - (1 if sq.kind == "hero" and hero and hero.alive() else 0)
	var slot := _slot_world(sq, u.slot, maxi(n, 1))
	var order: String = sq.order
	var fire_ok: bool = u.ranged and sq.fire_mode != "hold" and (u.side == ENEMY or fire_at_will or sq.fire_mode == "volley")
	# wybór celu
	u.retarget_t -= dt
	if u.target == null or not u.target.alive() or u.retarget_t <= 0.0:
		u.retarget_t = float(c.retarget_interval) * rng.randf_range(0.8, 1.2)
		if _throttle and u.think_n == 0:
			u.retarget_t += float(u.id % 10) * 0.05
		u.target = _pick_target(u, order, slot, fire_ok)
	var t: Unit = u.target
	var close := _nearest_enemy(u, float(c.ranged_min_enemy_distance)) if u.ranged else null
	if close:
		t = close
	if t != null:
		var d := u.pos.distance_to(t.pos)
		if u.ranged and close == null:
			var rmax := _range_of(u)
			if d <= rmax * 0.95:
				u.state = "fight"
				u.facing = rotate_toward(u.facing, _yaw(t.pos - u.pos), 6.0 * dt)
				if fire_ok and sq.fire_mode == "free" and u.cooldown <= 0.0:
					_fire(u, t, u.attack, rmax, false)
				return _seek(u, slot, _unit_speed(u) * 0.6) if u.pos.distance_to(slot) > 1.5 and order != "charge" and order != "attack" else Vector2.ZERO
			if order == "charge" or order == "attack":
				u.state = "move"
				return _seek(u, t.pos, _unit_speed(u))
		else:
			var reach := _reach(u) + t.radius
			if d <= reach:
				u.state = "fight"
				u.facing = rotate_toward(u.facing, _yaw(t.pos - u.pos), 8.0 * dt)
				if u.cooldown <= 0.0:
					_melee(u, t)
				return Vector2.ZERO
			u.state = "move"
			return _seek(u, t.pos, _unit_speed(u))
	# w szyku
	var to := slot - u.pos
	if to.length() < 0.35:
		u.state = "form"
		u.facing = rotate_toward(u.facing, sq.facing, 3.0 * dt)
		return Vector2.ZERO
	u.state = "move"
	var spd := _unit_speed(u) * clampf(to.length() / 1.5, 0.3, 1.0)
	# goniąc miejsce w szyku żołnierz może przyspieszyć
	if to.length() > 3.0:
		spd = _unit_speed(u)
	return _seek(u, slot, spd)


func _reach(u: Unit) -> float:
	return (float(c.ranged_melee_range) if u.ranged else u.reach) + u.radius


func _pick_target(u: Unit, order: String, slot: Vector2, fire_ok: bool) -> Unit:
	var sqc: Dictionary = cfg.squad
	var prefer = u.squad.target_squad if order == "attack" else null
	var radius := float(_perf.get("target_radius", 14.0))
	var limited := false
	var lim := 0.0
	if order == "hold":
		lim = _range_of(u) if (u.ranged and fire_ok) else float(sqc.hold_engage_radius)
		radius = lim
		limited = true
	elif order == "move" or order == "follow":
		lim = _range_of(u) if (u.ranged and fire_ok and order == "follow") else float(sqc.self_defense_radius)
		radius = lim
		limited = true
	var slot_d := 0.0
	if order == "hold":
		slot_d = slot.distance_to(u.pos)
	var cands := _collect(1 - u.side, u.pos, radius + slot_d)
	var best: Unit = null
	var best_score := INF
	for e in cands:
		var d := u.pos.distance_to(e.pos)
		if limited and d > lim and (order != "hold" or slot.distance_to(e.pos) > lim):
			continue
		var score := d
		if prefer != null and e.squad == prefer:
			score -= 30.0
		if u.group == "cav":
			if e.ranged:
				score -= float(c.cav_pref_ranged)
			if _is_isolated(e):
				score -= float(c.cav_pref_isolated)
		if e.state == "flee":
			score += 8.0
		if score < best_score:
			best_score = score
			best = e
	if best == null and not limited:
		return _squad_focus(u.squad, prefer)
	return best


## Daleki cel całego oddziału (gdy nikt nie jest w pobliżu): najbliższy żołnierz
## wskazanego oddziału albo najbliższy wróg. Odświeżany co kilka dziesiątych sekundy.
func _squad_focus(sq: Squad, prefer) -> Unit:
	if sq.focus != null and sq.focus.alive() and time < sq.focus_until:
		return sq.focus
	var ctr := sq.pos
	var best: Unit = null
	var bd := INF
	var pool: Array = prefer.units if prefer != null else units
	for e in pool:
		if e.side == sq.side or not e.alive():
			continue
		var d := ctr.distance_squared_to(e.pos)
		if d < bd:
			bd = d
			best = e
	if best == null and prefer != null:
		return _squad_focus_any(sq)
	sq.focus = best
	sq.focus_until = time + float(_perf.get("focus_interval", 0.5))
	return best


func _squad_focus_any(sq: Squad) -> Unit:
	var best: Unit = null
	var bd := INF
	for e in units:
		if e.side != sq.side and e.alive():
			var d := sq.pos.distance_squared_to(e.pos)
			if d < bd:
				bd = d
				best = e
	return best


func _is_isolated(e: Unit) -> bool:
	var r := float(c.isolation_radius)
	for o in _collect(e.side, e.pos, r):
		if o != e:
			return false
	return true


## Najbliższy żywy wróg w promieniu max_d: pierścienie komórek siatki od środka,
## z wcześniejszym wyjściem, gdy dalsze pierścienie nie mogą być bliżej.
func _nearest_enemy(u: Unit, max_d: float) -> Unit:
	if not _grid_valid:
		_build_grid()
	var g: Dictionary = _grid[(1 - u.side) & 1]
	if g.is_empty():
		return null
	var inv := 1.0 / _cell
	var p := u.pos
	var cx := floori(p.x * inv)
	var cy := floori(p.y * inv)
	var rmax := mini(ceili(max_d * inv), ceili((half_w + half_d) * 2.0 * inv) + 2)
	var best: Unit = null
	var bd2 := max_d * max_d
	for ring in rmax + 1:
		if best != null:
			var lo := (ring - 1) * _cell
			if lo > 0.0 and lo * lo > bd2:
				break
		for dx in range(-ring, ring + 1):
			var kx := (cx + dx + 512) << 10
			var step_y := 1 if (absi(dx) == ring or ring == 0) else 2 * ring
			var dy := -ring
			while dy <= ring:
				var cellv = g.get(kx + cy + dy + 512)
				if cellv != null:
					for e in cellv:
						if e.state != "dead" and e.state != "fled":
							var d2 := p.distance_squared_to(e.pos)
							if d2 <= bd2:
								bd2 = d2
								best = e
				dy += step_y
	return best


func _flee(u: Unit) -> Vector2:
	var away := Vector2(0, 1.0 if u.side == PLAYER else -1.0)
	var threat := _nearest_enemy(u, 6.0)
	if threat:
		away = (away + (u.pos - threat.pos).normalized()).normalized()
	u.facing = _yaw(away)
	return away * u.speed * _terrain_speed(u) * 1.05


func _seek(u: Unit, p: Vector2, spd: float) -> Vector2:
	var to := p - u.pos
	if to.length() < 0.001:
		return Vector2.ZERO
	var dir := to.normalized()
	for o in obstacles:
		if o.kind != "hut":
			continue
		var rel: Vector2 = o.pos - u.pos
		var dist := rel.length()
		var clear: float = o.r + u.radius + 1.0
		if dist < clear + 3.0 and dir.dot(rel) > 0.0 and absf(dir.cross(rel)) < clear:
			var side := -1.0 if dir.cross(rel) > 0.0 else 1.0
			dir = (dir + Vector2(-dir.y, dir.x) * side * 1.4).normalized()
	return dir * minf(spd, to.length() * 4.0)


func _move(u: Unit, desired: Vector2, dt: float) -> void:
	var accel := u.speed * (2.5 if u.mounted else 6.0)
	if u.is_hero:
		accel = u.speed * 9.0
	u.vel = u.vel.move_toward(desired, accel * dt)
	u.pos += u.vel * dt
	if u.vel.length() > 0.3:
		u.walk += u.vel.length() * dt * (1.6 if u.mounted else 3.2)
		if u.state != "fight" and not u.is_hero:
			u.facing = rotate_toward(u.facing, _yaw(u.vel), 8.0 * dt)
	for o in obstacles:
		if o.kind != "hut":
			continue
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


## Rozsuwanie postaci (sąsiednie komórki siatki). Bohater przejeżdża przez swoich.
func _separate() -> void:
	_build_grid()
	var inv := 1.0 / _cell
	var rc := ceili((_max_r * 2.0) * inv)
	var g0: Dictionary = _grid[0]
	var g1: Dictionary = _grid[1]
	for a in units:
		if a.state == "dead" or a.state == "fled" or a.state == "burrowed":
			continue
		var cx := floori(a.pos.x * inv)
		var cy := floori(a.pos.y * inv)
		for g in [g0, g1]:
			for dx in range(-rc, rc + 1):
				var kx := (cx + dx + 512) << 10
				for dy in range(-rc, rc + 1):
					var cellv = g.get(kx + cy + dy + 512)
					if cellv == null:
						continue
					for b in cellv:
						if b.id <= a.id or b.state == "dead" or b.state == "fled":
							continue
						var rel: Vector2 = b.pos - a.pos
						var minr: float = a.radius + b.radius
						var d2 := rel.length_squared()
						if d2 >= minr * minr:
							continue
						var d := sqrt(d2)
						var nrm := rel / d if d > 0.0001 else Vector2(1, 0)
						var push: float = minr - d
						var wa := 0.5
						if a.is_hero and a.side == b.side:
							wa = 0.0
						elif b.is_hero and a.side == b.side:
							wa = 1.0
						elif a.mounted != b.mounted:
							wa = 0.25 if a.mounted else 0.75
						a.pos -= nrm * push * wa
						b.pos += nrm * push * (1.0 - wa)


func _melee(u: Unit, t: Unit) -> void:
	u.cooldown = u.reload * rng.randf_range(0.85, 1.15)
	u.swing_t = 0.0
	var att := u.attack * (float(c.ranged_melee_factor) if u.ranged else 1.0) * _abil.swarm_mult(u)  # potwory
	var def_mult := 1.0
	if t.squad != null and t.squad.kind != "hero":
		def_mult = float(cfg.formations[t.squad.formation].def_mult)
	if rng.randf() >= BattleRules.hit_chance(att, t.defense * def_mult, c):
		events.append({ "type": "miss", "unit": u, "target": t })
		return
	var charge := 0.0
	if u.mounted:
		charge = BattleRules.charge_bonus(u.vel.length() / maxf(u.speed, 0.1), c)
		if u.squad != null and u.squad.kind != "hero":
			charge *= float(cfg.formations[u.squad.formation].charge_mult)
		# piechota stojąca w linii łamie impet szarży
		if t.squad != null and t.squad.order == "hold" and not t.mounted:
			charge /= float(cfg.formations[t.squad.formation].hold_vs_charge)
	if u.is_hero and hero_charge_t > 0.0:
		charge = float(c.charge_bonus_max)
	var mult := 1.0
	var flank := _is_flank(u, t)
	if flank:
		mult *= float(cfg.flank.damage_mult)
	if u.zone == "hill" and t.zone != "hill":
		mult *= float(cfg.terrain_mods.hill_damage)
	if t.zone == "river":
		mult *= float(cfg.terrain_mods.get("river_damage_taken", 1.35))
	if u.zone == "river":
		mult *= float(cfg.terrain_mods.get("river_damage_dealt", 0.8))
	var rand := rng.randf_range(float(c.damage_rand_min), float(c.damage_rand_max))
	_damage(t, BattleRules.melee_damage(att, t.defense * def_mult, charge, rand, c) * mult, u, charge > 0.3, flank)
	if charge > 0.3:
		u.vel *= float(c.charge_slowdown)
		if t.alive() and not t.mounted:
			var ci: Dictionary = cfg.charge_impact
			t.pos += (t.pos - u.pos).normalized() * float(ci.knockback)
			t.stagger = float(ci.stagger)
			t.morale -= float(ci.morale)
			events.append({ "type": "impact", "unit": t })


func _is_flank(u: Unit, t: Unit) -> bool:
	var rel := u.pos - t.pos
	if rel.length() < 0.01:
		return false
	var f := Vector2(sin(t.facing), cos(t.facing))
	return absf(f.angle_to(rel)) > deg_to_rad(float(cfg.flank.angle_deg))


func _fire(u: Unit, t: Unit, attack: float, max_range: float, volley: bool) -> void:
	if not u.is_hero:
		u.cooldown = u.reload * rng.randf_range(0.9, 1.15)
	u.shot_t = 0.0
	var d := u.pos.distance_to(t.pos)
	var acc := BattleRules.ranged_accuracy(d, max_range, c)
	if volley:
		acc *= float(cfg.volley.accuracy_mult)
	if t.squad != null and t.squad.kind != "hero":
		acc *= float(cfg.formations[t.squad.formation].ranged_taken)
	if t.zone == "forest":
		acc *= float(cfg.terrain_mods.forest_ranged_taken)
	elif t.zone == "village":
		acc *= float(cfg.terrain_mods.get("village_ranged_taken", 0.65))
	var hit := rng.randf() < acc
	var to := t.pos
	if not hit:
		to += Vector2(rng.randf_range(-2.5, 2.5), rng.randf_range(-2.5, 2.5))
	events.append({ "type": "shot", "unit": u, "from": u.pos, "to": to, "hit": hit, "volley": volley })
	if hit:
		var rand := rng.randf_range(float(c.damage_rand_min), float(c.damage_rand_max))
		_damage(t, BattleRules.ranged_damage(attack, t.defense * _abil.def_mult(u), rand, c), u, false)
	_abil.after_shot(self, u, t, to, hit)  # potwory


func _damage(t: Unit, dmg: float, src: Unit, charge: bool, flank := false) -> void:
	t.hp -= dmg
	t.hit_t = 0.0
	var m: Dictionary = cfg.morale
	t.morale -= float(m.hit_taken) * (float(cfg.flank.morale_mult) if flank else 1.0)
	events.append({ "type": "hit", "unit": t, "damage": dmg, "charge": charge, "by": src, "flank": flank })
	if t.hp > 0.0:
		return
	t.hp = 0.0
	t.state = "dead"
	t.died_t = 0.0
	t.target = null
	src.kills += 1
	events.append({ "type": "death", "unit": t, "by": src })
	_death_morale(t)
	if t.is_companion and t.squad != null and t.squad.commander == t:
		t.squad.commander = null
		t.squad.auto = false
		events.append({ "type": "commander_down", "squad": t.squad, "unit": t })
	if t.is_bearer and t.squad != null:
		# chorągiew przejmuje następny
		for o in t.squad.units:
			if o.alive() and not o.is_hero and not o.is_companion:
				o.is_bearer = true
				break
		t.is_bearer = false
		events.append({ "type": "banner", "squad": t.squad })


## Śmierć żołnierza wstrząsa swoimi (dowódca/bohater: wszystkimi; chorąży: oddziałem;
## inni: pobliskimi) i dodaje otuchy wrogom wokół.
func _death_morale(t: Unit) -> void:
	var m: Dictionary = cfg.morale
	var radius := float(m.nearby_radius)
	var done := {}
	if t.is_leader or t.is_hero:
		for o in units:
			if o.alive() and not o.is_hero and o.side == t.side:
				o.morale -= float(m.leader_death)
				done[o] = true
	elif (t.is_bearer or t.is_companion) and t.squad != null:
		for o in t.squad.units:
			if o.alive() and not o.is_hero and o.side == t.side:
				o.morale -= float(cfg.squad.banner_death_morale)
				done[o] = true
	for side in 2:
		for o in _collect(side, t.pos, radius):
			if o.is_hero or done.has(o):
				continue
			if o.side == t.side:
				o.morale -= float(m.nearby_death)
			else:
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


func summary() -> Dictionary:
	var player_fallen := {}
	var enemy_fallen := {}
	var enemy_defeated := {}
	var companions_down := []
	var won := result == "win"
	for u in units:
		if u.is_hero:
			continue
		if u.is_companion:
			if u.state == "dead":
				companions_down.append(u.name)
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
		"hero_kills": hero.kills if hero else 0, "companions_down": companions_down }


static func _yaw(v: Vector2) -> float:
	return atan2(v.x, v.y)

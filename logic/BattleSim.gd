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
	var perk := {}            # zdolność dowódcy-towarzysza (Campfire.squad_perk), działa na jego oddział
	var perk_on := false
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
	var tag := -1             # sojusznicy/wrogowie z mapy (BattleAllies): indeks oddziału, inaczej -1
	var reserve := false      # jeszcze nie dotarł na pole (posiłki)
	var faction := ""         # frakcja jednostki z data/units.json (anioły rozpoznają Pomiot i orków)
	var splash := 0.0         # promień rażenia pocisku (lekka artyleria, units.json "splash"), 0 = pojedynczy cel
	var splash_mult := 0.5    # ile obrażeń dostają cele obok trafionego
	var shove := Vector2.ZERO # pozostałe odepchnięcie (rozłożone w czasie, HeroDuelist)
	var bump_t := 0.0         # przerwa między potrąceniami przez konia bohatera
	var windup := 0.0         # zamach na bohatera: ile sekund do ciosu
	var kick := Vector2.ZERO  # w którą stronę i jak mocno odrzuca ciało po śmierci (widok)
	var acc_bonus := 0.0      # celność strzału ponad bazę (elfi łucznicy, units.json "accuracy_bonus")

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
	var rally_t := 0.0      # ile sekund rozbity oddział jest już z dala od wroga
	var rallies := 0        # ile razy oddział już się zebrał
	var base_name := ""
	var commander = null      # Unit towarzysza, który prowadzi oddział
	var auto := false         # dowódca decyduje sam (tylko z dowódcą)
	var ai_t := 0.0
	var n_alive := 0          # liczba żywych (odświeżana raz na krok)
	var focus = null          # ogólny cel oddziału (daleki wróg), odświeżany co jakiś czas
	var focus_until := -1.0
	var ally_ai := false      # chorągiew sojusznika z mapy: sama dowodzi (AI), gracz nią nie steruje
	var ally_order := ""      # rozkaz gracza dla sojusznika (AllyOrders): niepusty = AI nie nadpisuje
	var tag := -1
	var label := ""          # np. „Chorągiew pana X”
	var banner_col = null     # własny kolor chorągwi (Color) albo null
	var reserve_t := -1.0     # >= 0: posiłki, zostało tyle sekund do wejścia na pole
	var arrive_pos := Vector2.ZERO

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
var cav_mult := 1.0                 # mnożnik tempa jazdy (pola ciasne: miasto, kanion; ustawia BattleField)
var slope_k := 0.0                  # spowolnienie pod górę (strome stoki; ustawia BattleField)
var walls: Array = []               # mury, płoty, wozy (kontrakt: BattleTerrain), set_walls()
var terrain: BattleTerrain = null   # kubełki murów, przejścia, wysokości (null = płaskie pole bez murów)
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
var hero_weapon_kind := "sabre"     # broń w ręku w słowniku modeli (sabre/lance/pistol/musket/bow)
# walka bohatera z widoku 3D (logic/HeroCombat.gd, battle.json "hero_combat")
var hero_aim_dir := Vector2(0, -1)   # kierunek patrzenia/celowania (ustawia widok w trybie 3D)
var hero_aim_pitch := 0.0            # radiany, + = w górę (strzał łukiem/muszkietem z wyniesieniem)
var hero_assist_spread_mult := 1.0  # strzał z pomocą w celowaniu (namierzony wróg): mniejszy rozrzut
var hero_manual_aim := false         # tryb 3D: bez samoczynnego obracania i celowania
var hc: Dictionary = {}              # battle.json "hero_combat"
var _hc_loadout: Array = []          # bronie bohatera ("lance", "saber", "pistol", "musket", "bow")
var _hc_weapon := "saber"
var _hc_couched := false
var _hc_couch_cd := 0.0
var _hc_spread := 0.0
var _hc_ammo := {}                   # broń palna/łuk -> naboje gotowe
var _hc_reload := {}                 # broń -> sekundy do końca nabijania
var _hc_shot_cd := 0.0
var _hc_swing_cd := 0.0
var _hc_last_swing := 9.0
var _hc_last_hit := false
var _hc_last_side := ""
var hero_combo := 0                  # seria trafionych cięć (HUD może ją pokazać)
var hero_horse_hp := 0.0
var hero_horse_max := 0.0
# pojedynek (battle.json "duel"); faza "duel" zamraża resztę pola
var duel_lord: Dictionary = {}       # ctx.enemy_lord, gdy dowódca wyzwał bohatera
var duel_champion: Unit = null
var duel_result := ""                # "" / "won" / "lost" / "draw" / "declined"
var _duel_prev_phase := "deploy"
var _duel_t := 0.0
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
var duelist: HeroDuelist = null          # zasłona, kontra, seria i szał bohatera (HeroDuelist)
var spells := Spells.new()            # czary bohatera i czarodziejów (Spells)
var surprise := ""                    # Ambush: "player" / "enemy" / "" – kto został zaskoczony
var free_seconds := 0.0              # Ambush: dodatkowe sekundy bez rozkazów dla wroga po starcie
var angel_cfg := {}                  # Angels: data/angels.json (zstąpienie anioła w przegrywanej bitwie)
var angel_squad: Squad = null        # anioł czekający w rezerwie (niewidoczny do chwili zstąpienia)
var angels_descended := 0
var _angel_t := 0.0
var _angel_rng := RandomNumberGenerator.new()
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
	hero_weapon_kind = hero_cfg.get("weapon_kind", "sabre")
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
		_hc_init(hero_stats)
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
	cu.perk = Campfire.squad_perk(cd, int(cd.get("loyalty", 50)), DataDB.campfire)
	cu.group = "hero"
	cu.squad = hero_squad
	if hero_squad:
		hero_squad.units.append(cu)
	if target != hero_squad:
		assign_commander(target, cu)
	elif hero_squad == null:
		cu.squad = null


## Zdolność towarzysza-dowódcy (data/companions.json: squad_perk) dla jego oddziału: mnożniki ataku/obrony/prędkości i morale.
func _squad_perk(sq: Squad, cu: Unit, on: bool) -> void:
	if cu.perk.is_empty() or cu.perk_on == on:
		return
	cu.perk_on = on
	for u in sq.units:
		if u == cu:
			continue
		var f := 1.0 if on else -1.0
		for k in ["attack", "defense", "speed"]:
			var m := float(cu.perk.get(k + "_mult", 1.0))
			if m != 1.0:
				u.set(k, float(u.get(k)) * (m if on else 1.0 / m))
		var mo := float(cu.perk.get("morale", 0.0)) * f
		if mo != 0.0:
			u.morale_max += mo
			u.morale = clampf(u.morale + mo, 0.0, u.morale_max)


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
			_squad_perk(old, cu, false)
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
		_squad_perk(sq, cu, true)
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


## Oddział z mapy dołącza do bitwy (BattleAllies): osobne chorągwie strony `side`.
## `entry`: { units, name, delay, color }. Sojusznicy (PLAYER) walczą sami (AI). delay > 0: posiłki z krawędzi pola.
## Wołać po setup(); układa wszystkich ponownie w fazie rozstawiania.
func add_party(side: int, entry: Dictionary, tag: int, unit_db: Dictionary) -> int:
	var fighters: Dictionary = BattleRules.pick_fighters(entry.get("units", {}), unit_db, int(cfg.max_per_side))
	if fighters.is_empty():
		return 0
	var first := squads.size()
	var m: Dictionary = cfg.morale
	_make_squads(side, fighters, unit_db, float(m.enemy_start) if side == ENEMY else float(m.start_base) + 70.0 * float(m.start_from_party_morale), "line")
	var delay := float(entry.get("delay", 0.0))
	var n := 0
	for i in range(first, squads.size()):
		var sq: Squad = squads[i]
		sq.tag = tag
		sq.ally_ai = side == PLAYER
		sq.label = String(entry.get("name", ""))
		sq.name = (sq.label + " · " if sq.label != "" else "") + sq.name
		if entry.has("color"):
			sq.banner_col = entry.color
		for u in sq.units:
			u.tag = tag
			n += 1
		if delay > 0.0:
			sq.reserve_t = delay
			sq.arrive_pos = Vector2(half_w - 6.0 if (tag % 2) == 0 else -half_w + 6.0, -half_d + 4.0 if side == ENEMY else half_d - 4.0)
			for u in sq.units:
				u.reserve = true
				u.state = "fled"
	_deploy()
	return n


## Przygotowuje anioła w rezerwie strony gracza (Angels.descent_pick decyduje w trakcie bitwy, czy zstąpi).
## Wołać po setup() i _join_allies(), tylko gdy wróg to Pomiot lub orkowie. Zwraca true, gdy anioł czeka.
func prepare_angel_descent(p_cfg: Dictionary, unit_db: Dictionary) -> bool:
	var d: Dictionary = p_cfg.get("descent", {})
	if d.is_empty() or angel_squad != null:
		return false
	var foes := 0
	var foe_f: Array = d.get("foe_factions", [])
	for u in units:
		if u.side == ENEMY and String(u.faction) in foe_f:
			foes += 1
	if foes == 0:
		return false
	angel_cfg = p_cfg
	_angel_rng.seed = rng.randi()
	var uid := String(p_cfg.get("archangel", "archaniol")) if _angel_rng.randf() < float(d.get("archangel_chance", 0.1)) else Angels.unit_id(p_cfg)
	var first := squads.size()
	_make_squads(PLAYER, { uid: 1 }, unit_db, float(cfg.morale.start_base) + 70.0 * float(cfg.morale.start_from_party_morale), "line")
	if squads.size() == first:
		return false
	angel_squad = squads[first]
	angel_squad.ally_ai = true
	angel_squad.tag = 900
	angel_squad.label = "Zastęp anielski"
	angel_squad.reserve_t = 1.0e9
	for u in angel_squad.units:
		u.tag = 900
		u.reserve = true
		u.state = "fled"
	return true


func _angel_tick(dt: float) -> void:
	if angel_squad == null or phase != "battle":
		return
	_angel_t += dt
	var d: Dictionary = angel_cfg.get("descent", {})
	if _angel_t < float(d.get("check_interval_s", 5.0)):
		return
	_angel_t = 0.0
	var live := []
	for u in units:
		if u.alive() and not u.is_hero and not u.reserve:
			live.append({ "side": u.side, "faction": u.faction, "hp": u.hp })
	if Angels.descent_pick(angel_cfg, time, live, angels_descended, _angel_rng.randf(), 1.0) == "":
		return
	_descend_angel()


## Anioł zstępuje na pole: w pobliżu swoich, kilka kroków przed linią wroga.
func _descend_angel() -> void:
	var mine := Vector2.ZERO
	var foe := Vector2.ZERO
	var nm := 0
	var nf := 0
	for u in units:
		if not u.alive() or u.is_hero or u.reserve or u.uid == "":
			continue
		if u.side == PLAYER:
			mine += u.pos
			nm += 1
		else:
			foe += u.pos
			nf += 1
	if nm == 0 or nf == 0:
		return
	mine /= float(nm)
	foe /= float(nf)
	var p := mine + (foe - mine).normalized() * 9.0
	p = Vector2(clampf(p.x, -half_w + 3.0, half_w - 3.0), clampf(p.y, -half_d + 3.0, half_d - 3.0))
	var sq := angel_squad
	angel_squad = null
	sq.reserve_t = -1.0
	for u in sq.units:
		u.reserve = false
		u.state = "form"
		u.morale = u.morale_max
	_place_squad(sq, p, PI)
	angels_descended += 1
	_grid_valid = false
	events.append({ "type": "angel_descend", "unit": sq.units[0], "squad": sq })


## Posiłki wchodzą na pole po upływie czasu (krawędź pola po stronie ich armii).
func _tick_reserves(dt: float) -> void:
	for sq in squads:
		if sq.reserve_t < 0.0:
			continue
		sq.reserve_t -= dt
		if sq.reserve_t > 0.0:
			continue
		sq.reserve_t = -1.0
		var yaw := PI if sq.side == PLAYER else 0.0
		for u in sq.units:
			u.reserve = false
			u.state = "form"
			u.morale = u.morale_max
		_place_squad(sq, sq.arrive_pos, yaw)
		events.append({ "type": "reinforce", "squad": sq })


func _new_unit(side: int, uid: String, u: Dictionary, morale: float) -> Unit:
	var x := Unit.new()
	x.id = _next_id
	_next_id += 1
	x.side = side
	x.uid = uid
	x.name = u.get("name", uid)
	x.faction = String(u.get("faction", ""))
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
	var mb := float(u.get("morale_bonus", 0.0))   # zdyscyplinowane wojska (Szwedzi) mają więcej odwagi
	x.morale = morale + mb
	x.morale_max = morale + mb
	x.splash = float(u.get("splash", 0.0))
	x.splash_mult = float(u.get("splash_mult", 0.5))
	x.acc_bonus = float(u.get("accuracy_bonus", 0.0))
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
			var bearer: Unit = sq.units[0]
			for bu in sq.units:   # anioł nie nosi chorągwi
				if not MonsterAbilities.cfg_for(bu.uid).has("holy"):
					bearer = bu
					break
			bearer.is_bearer = true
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
			if sq.side != side or sq.kind == "hero" or sq.reserve_t >= 0.0:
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
	if terrain != null and terrain.walk != null and sq.kind != "hero" and terrain.walk.height(sq.pos) >= terrain.walk.height_m:
		return terrain.walk.slot(sq.pos, i, n, float(cfg.spacing.foot_x))
	var o := _slot_offset(sq, i, n)
	var f := Vector2(sin(sq.facing), cos(sq.facing))
	var r := Vector2(cos(sq.facing), -sin(sq.facing))
	return sq.pos + r * o.x - f * o.y


# --- rozkazy ---

func player_squads() -> Array:
	return squads.filter(func(s): return s.side == PLAYER and not s.ally_ai)


func enemy_squads() -> Array:
	return squads.filter(func(s): return s.side == ENEMY)


## Środek wrogów dla strony (API dla AllyOrders).
func enemy_center_of(side: int) -> Vector2:
	return _enemy_center(side)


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
	if hero == null or not hero.alive() or hero_charge_cd > 0.0 or not _hero_can_act() or not hero.mounted:
		return false
	hero_charge_t = float(hero_cfg.charge_duration)
	hero_charge_cd = float(hero_cfg.charge_cooldown)
	_charge_id += 1
	events.append({ "type": "charge", "unit": hero })
	return true


func hero_shoot() -> bool:
	_build_grid()
	if hero == null or not hero.alive() or hero_pistol_cd > 0.0 or not _hero_can_act():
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
	_hc_kind = "shot"
	_fire(hero, t, float(h.pistol_attack), rng_max, false)
	_hc_kind = ""
	return true


func hero_has_shot_target() -> bool:
	return hero != null and hero.alive() and _nearest_enemy(hero, float(hero_cfg.pistol_range)) != null


## Potężne cięcie: trafia wszystkich wrogów w łuku przed bohaterem.
func hero_power_strike() -> bool:
	if hero == null or not hero.alive() or hero_power_cd > 0.0 or not _hero_can_act():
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


# --- walka bohatera: kopia, szabla, strzał z celowaniem, koń, pojedynek (logic/HeroCombat.gd) ---

var _hc_kind := ""                   # rodzaj trafienia dla sygnału hero_hit (pusty = z kontekstu)
var _hc_stun := 0.0                  # bohater ogłuszony (np. po upadku z konia)


func _hero_can_act() -> bool:
	return phase == "battle" or phase == "duel"


func _hc_init(hero_stats: Dictionary) -> void:
	hc = cfg.get("hero_combat", {})
	duelist = HeroDuelist.new(hc)
	_hc_loadout = HeroCombat.loadout(hc, hero_weapon_kind, hero_stats, hero.mounted)
	_hc_weapon = "lance" if hero_weapon_kind == "lance" and _hc_loadout.has("lance") else "saber"
	for w in _hc_loadout:
		if HeroCombat.is_ranged(w):
			_hc_ammo[w] = int(_hc_wcfg(w).get("shots", 1))
			_hc_reload[w] = 0.0
	var hs: Dictionary = hc.get("horse", {})
	var horse_on: bool = hero.mounted and bool(hs.get("enabled", true))
	hero_horse_max = float(hs.get("hp", 160.0)) + float(hero_stats.get("horse_hp_bonus", 0.0)) if horse_on else 0.0
	hero_horse_hp = hero_horse_max
	_hc_spread = deg_to_rad(float(_hc_wcfg("pistol").get("spread_still_deg", 1.5)))


func _hc_wcfg(w: String) -> Dictionary:
	return hc.get(w, {})


func _bus() -> Node:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).root.get_node_or_null("EventBus")
	return null


## Broń w ręku: "lance" | "saber" | "pistol" | "musket" | "bow".
func hero_weapon() -> String:
	return _hc_weapon


## Bronie, które bohater jeszcze ma (kopia znika po złamaniu albo utracie konia).
func hero_loadout() -> Array:
	return _hc_loadout.duplicate()


func hero_mounted() -> bool:
	return hero != null and hero.mounted


func hero_lance_couched() -> bool:
	return _hc_couched


## Bieżący rozrzut strzału w radianach (celownik).
func hero_aim_spread() -> float:
	return _hc_spread


func hero_cycle_weapon() -> String:
	if _hc_loadout.is_empty():
		return _hc_weapon
	var i := _hc_loadout.find(_hc_weapon)
	_hc_set_weapon(_hc_loadout[(i + 1) % _hc_loadout.size()])
	return _hc_weapon


## Zmiana broni z zewnątrz (automatyczny wybór ataku). false, gdy bohater jej nie ma.
func hero_set_weapon(w: String) -> bool:
	if not _hc_loadout.has(w):
		return false
	var swing_cd := _hc_swing_cd
	_hc_set_weapon(w)
	_hc_swing_cd = swing_cd      # automatyczna zmiana nie kosztuje czasu dobycia broni
	return true


func _hc_set_weapon(w: String) -> void:
	if w == _hc_weapon or not _hc_loadout.has(w):
		return
	_hc_weapon = w
	_hc_couched = false
	hero_combo = 0
	hero_weapon_kind = HeroCombat.model_kind(w)
	var sw := float(hc.get("weapon_switch_s", 0.5))
	_hc_swing_cd = maxf(_hc_swing_cd, sw)
	_hc_shot_cd = maxf(_hc_shot_cd, sw)
	if hero:
		events.append({ "type": "weapon", "unit": hero, "weapon": w })


## Kopia do ataku (tylko w siodle). W cwale pierwszy wróg na grocie dostaje potężny cios z odrzutem.
func hero_couch_lance(on: bool) -> void:
	if hero == null or not hero.alive():
		return
	if not on:
		_hc_couched = false
		return
	if not hero.mounted or not _hc_loadout.has("lance") or _hc_couch_cd > 0.0:
		return
	if _hc_weapon != "lance":
		_hc_set_weapon("lance")
	_hc_couched = true
	events.append({ "type": "couch", "unit": hero })


## Amunicja broni palnej w ręku (albo pierwszej z zestawu): { weapon, ready, max, reload 0..1 }.
func hero_ammo() -> Dictionary:
	var w := _hc_weapon if HeroCombat.is_ranged(_hc_weapon) else _hc_first_ranged(false)
	if w == "":
		return {}
	var left := float(_hc_reload.get(w, 0.0))
	return { "weapon": w, "ready": int(_hc_ammo.get(w, 0)), "max": int(_hc_wcfg(w).get("shots", 1)),
		"reload": 1.0 - left / maxf(_hc_reload_time(w), 0.01) if left > 0.0 else 1.0 }


func _hc_first_ranged(loaded: bool) -> String:
	for w in _hc_loadout:
		if HeroCombat.is_ranged(w) and (not loaded or int(_hc_ammo.get(w, 0)) > 0):
			return w
	return ""


func _hc_reload_time(w: String) -> float:
	var wc := _hc_wcfg(w)
	var t := float(wc.get("reload", 5.0))
	if w == "pistol":   # pistolety i umiejętności skracają nabijanie
		t *= float(hero_cfg.get("pistol_reload", 7.0)) / maxf(float(cfg.hero.get("pistol_reload", 7.0)), 0.1)
	if hero and hero.mounted:
		t *= float(wc.get("mounted_reload_mult", 1.0))
	return t


## Wyniesienie lufy (radiany) potrzebne, by trafić w punkt świata 3D (x, wysokość, y) –
## widok 3D może z tego ustawić hero_aim_pitch dla punktu pod celownikiem.
func hero_pitch_to(target: Vector3) -> float:
	if hero == null:
		return 0.0
	var h0 := float(hc.get("muzzle_height_mounted" if hero.mounted else "muzzle_height_foot", 2.0))
	var d := maxf(0.5, Vector2(target.x, target.z).distance_to(hero.pos))
	var w := _hc_weapon if HeroCombat.is_ranged(_hc_weapon) else _hc_first_ranged(false)
	var drop := float(_hc_wcfg(w).get("drop_k", 0.0)) if w != "" else 0.0
	return atan2(target.y - h0 + drop * d * d, d)


func _hc_speed_ratio() -> float:
	return hero.vel.length() / maxf(hero.speed, 0.1) if hero else 0.0


## Strzał wzdłuż hero_aim_dir (+ wyniesienie hero_aim_pitch) z bieżącym rozrzutem. Pocisk trafia
## pierwszego żołnierza na linii – także swojego (obrażenia zmniejszone). Bez naboju: false.
func hero_fire_aimed() -> bool:
	if hero == null or not hero.alive() or not _hero_can_act() or _hc_shot_cd > 0.0 or _hc_stun > 0.0:
		return false
	var w := _hc_weapon
	if not HeroCombat.is_ranged(w) or int(_hc_ammo.get(w, 0)) <= 0:
		w = _hc_first_ranged(true)
		if w == "":
			return false
		_hc_set_weapon(w)
		_hc_shot_cd = 0.0      # dobycie pistoletu z olstra i strzał w jednym ruchu
	var wc := _hc_wcfg(w)
	_hc_ammo[w] = int(_hc_ammo[w]) - 1
	if int(_hc_ammo[w]) <= 0:
		_hc_reload[w] = _hc_reload_time(w)
	_hc_shot_cd = float(wc.get("shot_cd", 0.35))
	var dir := hero_aim_dir.normalized() if hero_aim_dir.length() > 0.01 else Vector2(sin(hero.facing), cos(hero.facing))
	dir = dir.rotated((rng.randf() + rng.randf() - 1.0) * _hc_spread * hero_assist_spread_mult)
	var pmax := float(hc.get("pitch_max", 0.6))
	var pitch := clampf(hero_aim_pitch, -pmax, pmax) + (rng.randf() + rng.randf() - 1.0) * _hc_spread * 0.5 * hero_assist_spread_mult
	var h0 := float(hc.get("muzzle_height_mounted" if hero.mounted else "muzzle_height_foot", 2.0))
	var max_r := float(wc.get("range", 30.0))
	if w == "pistol":
		max_r *= float(hero_cfg.get("pistol_range", 15.0)) / maxf(float(cfg.hero.get("pistol_range", 15.0)), 0.1)
	var drop := float(wc.get("drop_k", 0.001))
	var cands := []
	for u in units:
		if u.alive() and u != hero and (phase != "duel" or u == duel_champion):
			cands.append(u)
	var hit := HeroCombat.first_on_line(hero.pos, dir, pitch, h0, drop, max_r, cands, float(hc.get("projectile_pad", 0.2)), hero)
	hero.shot_t = 0.0
	_hc_spread += deg_to_rad(float(wc.get("recoil_deg", 2.0)))
	var end_d: float = float(hit.dist) if not hit.is_empty() else HeroCombat.ground_range(pitch, h0, drop, max_r)
	events.append({ "type": "shot", "unit": hero, "from": hero.pos, "to": hero.pos + dir * end_d, "hit": not hit.is_empty(),
		"volley": false, "aimed": true, "weapon": w })
	if hit.is_empty():
		return true
	var t: Unit = hit.unit
	var att := float(hero_cfg.get("pistol_attack", 24.0)) * float(wc.get("attack_mult", 1.0))
	var rand := rng.randf_range(float(c.damage_rand_min), float(c.damage_rand_max))
	var dmg := BattleRules.ranged_damage(att, t.defense, rand, c) * HeroCombat.shot_falloff(float(hit.dist), max_r, wc)
	if t.side == hero.side:
		dmg *= float(hc.get("friendly_fire_mult", 0.35))
	t.morale -= float(hc.get("hit_morale", 4.0))
	_hc_kind = "shot"
	_damage(t, dmg, hero, false)
	_hc_kind = ""
	return true


## Cięcie szablą w łuku przed bohaterem: "left" | "right" | "thrust". Trafione cięcia w rytmie
## (okno combo_window po poprzednim) budują serię; naprzemienne strony dają premię.
func hero_swing(side: String) -> bool:
	if hero == null or not hero.alive() or not _hero_can_act() or _hc_swing_cd > 0.0 or _hc_stun > 0.0:
		return false
	if not (side in ["left", "right", "thrust"]):
		side = "right"
	if HeroCombat.is_ranged(_hc_weapon):
		_hc_set_weapon("saber")
		_hc_swing_cd = 0.0
	var lance := _hc_weapon == "lance"
	if lance:
		side = "thrust"
		_hc_couched = false
	var sc := _hc_wcfg("saber")
	hero_combo = HeroCombat.next_combo(hero_combo, _hc_last_swing, _hc_last_hit, sc)
	var alternated := side != "thrust" and _hc_last_side in ["left", "right"] and side != _hc_last_side
	var mult := HeroCombat.swing_mult(side, hero_combo, alternated, sc)
	_hc_last_swing = 0.0
	_hc_last_side = side
	if duelist.blocking:
		duelist.set_block(false)
	mult *= duelist.attack_mult()
	var riposte := duelist.riposte_t > 0.0
	_hc_swing_cd = duelist.cooldown_mult() * float(sc.get("cooldown", 0.55)) * clampf(hero.reload / maxf(float(cfg.hero.get("reload", 0.75)), 0.1), 0.6, 1.6)
	hero.swing_t = 0.0
	hero.cooldown = maxf(hero.cooldown, _hc_swing_cd)
	var reach := (float(_hc_wcfg("lance").get("reach", 3.8)) if lance else float(sc.get("reach", 2.5))) + hero.radius
	var facing := _yaw(hero_aim_dir) if hero_manual_aim and hero_aim_dir.length() > 0.01 else hero.facing
	var max_n := int((sc.get("max_targets", {}) as Dictionary).get(side, 2))
	var hits := []
	for e in _collect(1 - hero.side, hero.pos, reach + 2.0):
		if HeroCombat.in_swing_arc(hero.pos, facing, side, e.pos, reach + e.radius, sc):
			hits.append(e)
	var hp := hero.pos
	hits.sort_custom(func(a, b): return a.pos.distance_squared_to(hp) < b.pos.distance_squared_to(hp))
	var landed := 0
	var spd := clampf(_hc_speed_ratio(), 0.0, 1.0)
	for e in hits.slice(0, max_n):
		var hit_p := BattleRules.hit_chance(hero.attack * mult, e.defense, c)
		if not riposte and rng.randf() < (1.0 - hit_p) * float(sc.get("parry_mult", 0.5)):
			events.append({ "type": "miss", "unit": hero, "target": e })
			continue
		var att := hero.attack * mult * (duelist.riposte_mult() if landed == 0 else 1.0) * (1.0 + float(sc.get("speed_bonus", 0.35)) * spd)
		if lance:
			att = hero.attack * float(_hc_wcfg("lance").get("poke_mult", 0.6)) * mult
		var rand := rng.randf_range(float(c.damage_rand_min), float(c.damage_rand_max))
		_hc_kind = "lance" if lance else "saber"
		_damage(e, BattleRules.melee_damage(att, e.defense, 0.0, rand, c), hero, false, _is_flank(hero, e))
		_hc_kind = ""
		e.stagger = maxf(e.stagger, float(sc.get("stagger", 0.45)) * (2.0 if riposte else 1.0))
		if e.alive() and e.radius < 1.2:
			e.shove += (e.pos - hero.pos).normalized() * float(sc.get("push", 0.5)) * (2.0 if riposte else 1.0)
		landed += 1
	_hc_last_hit = landed > 0
	duelist.used_riposte(self, landed > 0)
	if not _hc_last_hit:
		hero_combo = 0
	events.append({ "type": "swing", "unit": hero, "side": side, "hits": landed, "combo": hero_combo })
	return true


## Zegary walki bohatera, nabijanie i rozrzut (wołane co krok, w bitwie i w pojedynku).
func _hc_tick(dt: float) -> void:
	if hero == null:
		return
	_hc_couch_cd = maxf(0.0, _hc_couch_cd - dt)
	_hc_shot_cd = maxf(0.0, _hc_shot_cd - dt)
	_hc_swing_cd = maxf(0.0, _hc_swing_cd - dt)
	_hc_stun = maxf(0.0, _hc_stun - dt)
	_hc_last_swing += dt
	duelist.tick(self, dt)
	for w in _hc_reload:
		if float(_hc_reload[w]) > 0.0:
			_hc_reload[w] = float(_hc_reload[w]) - dt
			if float(_hc_reload[w]) <= 0.0:
				_hc_reload[w] = 0.0
				_hc_ammo[w] = int(_hc_wcfg(w).get("shots", 1))
				events.append({ "type": "reloaded", "unit": hero, "weapon": w })
	var sw := _hc_weapon if HeroCombat.is_ranged(_hc_weapon) else _hc_first_ranged(false)
	if sw != "":
		var tgt := HeroCombat.spread_target(_hc_wcfg(sw), _hc_speed_ratio(), hero.mounted, hc)
		var rate := float(hc.get("spread_grow_per_s", 0.6)) if tgt > _hc_spread else float(hc.get("spread_shrink_per_s", 0.12))
		_hc_spread = move_toward(_hc_spread, tgt, rate * dt)


## Kopia w ataku: pierwszy wróg przed grotem. W cwale – potężny cios, odrzut i postrach wokół.
func _hc_lance_tick(u: Unit) -> void:
	if not _hc_couched or not u.mounted:
		return
	var lc := _hc_wcfg("lance")
	var reach := float(lc.get("reach", 3.8)) + u.radius
	var f := Vector2(sin(u.facing), cos(u.facing))
	var cone := deg_to_rad(float(lc.get("cone_deg", 26.0)))
	var best: Unit = null
	var bd := INF
	for e in _collect(1 - u.side, u.pos, reach + 1.5):
		var rel: Vector2 = e.pos - u.pos
		var d: float = rel.length() - e.radius
		if d <= reach and d < bd and absf(f.angle_to(rel)) <= cone * 0.5:
			bd = d
			best = e
	if best == null:
		return
	var r := HeroCombat.lance_hit(u.attack, _hc_speed_ratio(), lc)
	_hc_couched = false
	_hc_couch_cd = float(lc.get("recouch_s", 1.2))
	u.swing_t = 0.0
	_hc_kind = "lance"
	_damage(best, float(r.damage) * rng.randf_range(0.9, 1.1), u, bool(r.impact))
	_hc_kind = ""
	if bool(r.impact):
		var away: Vector2 = (best.pos - u.pos).normalized()
		best.pos += (f * 0.6 + away * 0.4).normalized() * float(r.knockback)
		best.vel = Vector2.ZERO
		best.stagger = float(r.stagger)
		best.morale -= float(r.morale)
		for o in _collect(best.side, best.pos, float(lc.get("splash_radius", 2.2))):
			if o != best:
				o.morale -= float(lc.get("splash_morale", 10.0))
				o.stagger = maxf(o.stagger, 0.4)
		u.vel *= 0.8
		events.append({ "type": "impact", "unit": best, "lance": true })
	if rng.randf() < HeroCombat.lance_break_chance(lc, best.mounted, bool(r.impact)):
		_hc_loadout.erase("lance")
		_hc_set_weapon("saber")
		events.append({ "type": "lance_broke", "unit": u })
		var bus := _bus()
		if bus:
			bus.hero_lance_broke.emit()


## Obrażenia zadane bohaterowi: część bierze koń; w pojedynku bohater nie ginie (poddaje się).
func _hc_hero_damage(dmg: float) -> float:
	var parts := HeroCombat.split_damage(dmg, hero.mounted, hero_horse_hp, hc)
	if parts.y > 0.0:
		hero_horse_hp -= parts.y
		if hero_horse_hp <= 0.0:
			_hc_unhorse()
	var d := parts.x
	if phase == "duel":
		d = minf(d, maxf(0.0, hero.hp - 1.0))
	var bus := _bus()
	if bus:
		bus.hero_hurt.emit(dmg)
	return d


## Koń pada: bohater walczy pieszo – wolniej, bez kopii i szarży.
func _hc_unhorse() -> void:
	var hs: Dictionary = hc.get("horse", {})
	hero_horse_hp = 0.0
	hero.mounted = false
	hero.speed *= float(hs.get("foot_speed_mult", 0.5))
	hero.defense *= float(hs.get("foot_defense_mult", 0.9))
	hero.radius = float(c.radius_foot)
	hero.vel = Vector2.ZERO
	hero_charge_t = 0.0
	_hc_couched = false
	_hc_loadout.erase("lance")
	if _hc_weapon == "lance":
		_hc_set_weapon("saber")
	_hc_stun = float(hs.get("unhorse_stun", 1.2))
	hero.hp = maxf(1.0, hero.hp - float(hs.get("unhorse_damage", 10.0)))
	events.append({ "type": "unhorsed", "unit": hero })
	var bus := _bus()
	if bus:
		bus.hero_unhorsed.emit()


func _hc_emit_hit(t: Unit, dmg: float, charge: bool) -> void:
	var bus := _bus()
	if bus == null:
		return
	var kind := _hc_kind
	if kind == "":
		kind = "trample" if charge and hero_charge_t > 0.0 else ("lance" if _hc_weapon == "lance" else "saber")
	bus.hero_hit.emit(Vector3(t.pos.x, 1.3 if not t.mounted else 2.0, t.pos.y), dmg, t.hp <= 0.0, kind)


# --- pojedynek ---

## Wołać zaraz po setup (przed zbudowaniem widoku): gdy dowódca wroga wyzywa bohatera,
## tworzy czempiona (ukrytego do czasu pojedynku) i zwraca true – UI pyta: accept_duel()/decline_duel().
func prepare_duel(lord: Dictionary, unit_db: Dictionary, faction := "") -> bool:
	if hero == null or lord.is_empty() or duel_champion != null:
		return false
	var dc: Dictionary = cfg.get("duel", {})
	if not HeroCombat.duel_offered(lord, dc, rng.randf()):
		return false
	var fac := str(lord.get("faction", faction))
	var uids: Dictionary = dc.get("champion_uid", {})
	var uid := str(uids.get(fac, uids.get("default", "")))
	var base: Dictionary = unit_db.get(uid, {})
	if base.is_empty():
		return false
	var st := HeroCombat.champion_stats(base, lord, dc)
	var ch := _new_unit(ENEMY, uid, st, 100.0)
	ch.name = str(st.name)
	ch.is_companion = true      # poza licznikami strat i łupem
	ch.ranged = false
	ch.state = "fled"           # niewidoczny, dopóki nie stanie do pojedynku
	duel_champion = ch
	duel_lord = lord
	return true


## Pojedynek w karczmie (ctx.duel_only): przeciwnik z gotowych statystyk, bez dowódcy i bez wojska.
func prepare_duel_foe(stats: Dictionary, uid: String) -> bool:
	if hero == null or duel_champion != null:
		return false
	var ch := _new_unit(ENEMY, uid, stats, 100.0)
	ch.name = str(stats.get("name", "Szlachcic"))
	ch.is_companion = true      # poza licznikami strat i łupem
	ch.ranged = false
	ch.state = "fled"
	duel_champion = ch
	duel_lord = { "id": "", "name": ch.name }
	return true


func duel_pending() -> bool:
	return duel_champion != null and duel_result == ""


## Pojedynek przed szykami: faza "duel" zamraża resztę pola, walczą tylko bohater i dowódca.
func accept_duel() -> bool:
	if not duel_pending() or hero == null or not hero.alive() or phase == "duel":
		return false
	var gap := float((cfg.get("duel", {}) as Dictionary).get("gap", 30.0))
	_duel_prev_phase = phase
	phase = "duel"
	_duel_t = 0.0
	hero.pos = Vector2(0, gap * 0.5)
	hero.facing = PI
	hero.vel = Vector2.ZERO
	hero_input = Vector2.ZERO
	var ch := duel_champion
	ch.state = "fight"
	ch.hp = ch.max_hp
	ch.pos = Vector2(0, -gap * 0.5)
	ch.facing = 0.0
	ch.vel = Vector2.ZERO
	ch.cooldown = 1.0
	events.append({ "type": "duel_start", "unit": ch })
	var bus := _bus()
	if bus:
		bus.duel_started.emit(ch.name)
	return true


## Odmowa: lekki wstyd po naszej stronie, otucha u wroga.
func decline_duel() -> void:
	if not duel_pending():
		return
	duel_result = "declined"
	_duel_apply_morale(HeroCombat.duel_morale("declined", cfg.get("duel", {})))


func _duel_step(dt: float) -> void:
	var ch := duel_champion
	_duel_t += dt
	hero_charge_t = maxf(0.0, hero_charge_t - dt)
	hero_charge_cd = maxf(0.0, hero_charge_cd - dt)
	hero_pistol_cd = maxf(0.0, hero_pistol_cd - dt)
	hero_power_cd = maxf(0.0, hero_power_cd - dt)
	for u in [hero, ch]:
		u.swing_t += dt
		u.hit_t += dt
		u.shot_t += dt
		u.cooldown -= dt
	_hc_tick(dt)
	_build_grid()
	_move(hero, _hero_think(hero, dt), dt)
	if ch.alive():
		_move(ch, _duel_ai(ch, dt), dt)
	_separate()
	var dc: Dictionary = cfg.get("duel", {})
	var yf := float(dc.get("yield_frac", 0.25))
	var res := ""
	if not ch.alive() or ch.hp <= ch.max_hp * yf:
		res = "won"
	elif not hero.alive() or hero.hp <= hero.max_hp * yf:
		res = "lost"
	elif _duel_t >= float(dc.get("max_time", 90.0)):
		res = "draw"
	if res != "":
		_finish_duel(res)


## Prosty przeciwnik w pojedynku: najeżdża, tnie, krąży wokół bohatera.
func _duel_ai(ch: Unit, dt: float) -> Vector2:
	if ch.stagger > 0.0:
		ch.stagger -= dt
		return Vector2.ZERO
	var to := hero.pos - ch.pos
	var d := to.length()
	if d < 0.01:
		return Vector2.ZERO
	var reach := ch.reach + ch.radius + hero.radius
	ch.facing = rotate_toward(ch.facing, _yaw(to), 6.0 * dt)
	if d <= reach:
		if ch.cooldown <= 0.0:
			_melee(ch, hero)
		return Vector2(-to.y, to.x).normalized() * ch.speed * 0.3
	return to.normalized() * ch.speed * (1.0 if d > 12.0 else 0.8)


func _finish_duel(res: String) -> void:
	duel_result = res
	var ch := duel_champion
	if ch.alive():
		ch.state = "fled"       # wraca do swoich, w bitwie dowodzi z tyłu
	_duel_apply_morale(HeroCombat.duel_morale(res, cfg.get("duel", {})))
	phase = _duel_prev_phase
	if hero.alive() and phase == "deploy":
		_place_squad(hero_squad, Vector2(0, float(cfg.field.deploy_gap) * 0.5 + 15.0), PI)
		hero.pos = hero_squad.pos
		hero.facing = PI
		hero.vel = Vector2.ZERO
	_grid_valid = false
	events.append({ "type": "duel_end", "result": res, "unit": ch })
	var bus := _bus()
	if bus:
		bus.duel_finished.emit(res == "won")


func _duel_apply_morale(m: Dictionary) -> void:
	for u in units:
		if not u.alive() or u.is_hero:
			continue
		var v := float(m.player if u.side == PLAYER else m.enemy)
		u.morale += v
		if v > 0.0:
			u.morale_max = maxf(u.morale_max, u.morale)
		u.morale = maxf(u.morale, 1.0)


## Wynik pojedynku do raportu (lords: zabity/pokonany dowódca).
func duel_summary() -> Dictionary:
	if duel_champion == null:
		return {}
	return { "result": duel_result, "lord_id": str(duel_lord.get("id", "")), "lord_name": duel_champion.name,
		"lord_killed": duel_champion.state == "dead" }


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
		if phase == "duel" and u != hero and u != duel_champion:   # pojedynek: reszta pola zamrożona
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

## Liczniki animacji poległych (upadek, wygaszenie błysku) poza zwykłym krokiem walki.
func _tick_fallen(dt: float, flash: bool) -> void:
	for u in units:
		if flash:
			u.hit_t += dt
		if u.state == "dead":
			u.died_t += dt
			if not flash:
				u.hit_t += dt


func step(dt: float) -> void:
	if result != "" or (phase != "battle" and phase != "duel"):
		# po rozstrzygnięciu (i poza walką) polegli muszą jeszcze upaść, a błysk trafienia zgasnąć
		_tick_fallen(dt, true)
		return
	if phase == "duel" and duel_champion != null and hero != null:
		_duel_step(dt)
		_tick_fallen(dt, false)
		return
	if phase != "battle":
		return
	time += dt
	if not enemy_go and time >= float(cfg.enemy_ai.advance_delay) + free_seconds:
		enemy_go = true
	hero_charge_t = maxf(0.0, hero_charge_t - dt)
	hero_charge_cd = maxf(0.0, hero_charge_cd - dt)
	hero_pistol_cd = maxf(0.0, hero_pistol_cd - dt)
	hero_power_cd = maxf(0.0, hero_power_cd - dt)
	_hc_tick(dt)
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
		u.bump_t -= dt
		if u.shove != Vector2.ZERO:
			var sh: Vector2 = u.shove * minf(1.0, 9.0 * dt)
			u.pos += sh
			u.shove -= sh
			if u.shove.length_squared() < 0.0004:
				u.shove = Vector2.ZERO
		u.zone_t -= dt
		if u.zone_t <= 0.0:
			var first: bool = u.zone_t < -0.5
			u.zone = zone_at(u.pos)
			u.zone_t = zone_iv * (float(u.id % 8 + 1) / 8.0 if first else 1.0)
		if u.state != "flee" and u.morale > thr:
			u.morale = minf(u.morale_max, u.morale + recover)
	_abil.tick(self, dt)  # potwory
	spells.tick(self, dt)  # czary: mana, stany
	if terrain != null:
		terrain.tick(dt)
	_tick_reserves(dt)
	_angel_tick(dt)
	for sq in squads:
		if sq.routed:
			_rally_tick(sq, dt)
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
		if o.kind == "bridge" and absf(p.x - o.pos.x) < float(o.hw) and absf(p.y - o.pos.y) < o.r:
			return "bridge"   # most: suchą nogą, pełnym krokiem
	for o in obstacles:
		if o.kind == "river":
			if not o.has("bb"):
				var bb := Rect2((o.pts as Array)[0], Vector2.ZERO)
				for q in o.pts:
					bb = bb.expand(q)
				o["bb"] = bb.grow(float(o.r))
			if (o.bb as Rect2).has_point(p) and polyline_distance(p, o.pts) < o.r:
				return "river"
		elif o.kind != "hut" and o.kind != "ford" and o.kind != "bridge" and p.distance_to(o.pos) < o.r:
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


## Rozbity oddział, który oddalił się od wroga, może się zebrać i wrócić do walki (battle.json morale.rally).
func _rally_tick(sq: Squad, dt: float) -> void:
	var rc: Dictionary = cfg.morale.get("rally", {})
	if rc.is_empty() or sq.kind == "hero" or sq.rallies >= int(rc.get("max_times", 1)):
		return
	var alive: Array = sq.units.filter(func(u): return u.alive())
	if alive.size() < int(rc.get("min_men", 3)):
		return
	var safe := true
	for u in alive:
		if _nearest_enemy(u, float(rc.get("safe_dist", 14.0))) != null:
			safe = false
			break
	# zbierają się tylko przy swoich: przy bohaterze lub innym niezłamanym oddziale
	var c := Vector2.ZERO
	for u in alive:
		c += u.pos
	c /= float(alive.size())
	var friend := false
	for o in squads:
		if o != sq and o.side == sq.side and o.is_active() and o.pos.distance_to(c) <= float(rc.get("friend_dist", 22.0)):
			friend = true
			break
	if not friend and hero != null and hero.side == sq.side and hero.alive() and hero.pos.distance_to(c) <= float(rc.get("friend_dist", 22.0)):
		friend = true
	sq.rally_t = sq.rally_t + dt if safe and friend else 0.0
	if sq.rally_t < float(rc.get("time_s", 6.0)):
		return
	sq.routed = false
	sq.rally_t = 0.0
	sq.rallies += 1
	for u in alive:
		u.state = "form"
		u.morale = u.morale_max * float(rc.get("morale", 0.5))
	events.append({ "type": "rally", "squad": sq })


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
	if (sq.side == ENEMY or (sq.ally_ai and sq.ally_order == "") or (sq.auto and sq.commander != null and sq.commander.alive())):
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
	return s * _terrain_speed(u) * (Spells.speed_mult(u) if not u.ab.is_empty() else 1.0)


## Mnożnik tempa od terenu pod nogami (las, nurt, bród).
func _terrain_speed(u: Unit) -> float:
	var m := _zone_speed(u)
	if u.mounted and cav_mult < 1.0:
		m *= cav_mult   # ciasne uliczki i wąwozy: jazda traci impet
	if slope_k > 0.0 and terrain != null and terrain.has_heights() and u.vel.length_squared() > 0.25:
		# stromy stok (góry, kaniony): pod górę wolniej
		var dh := terrain.height(u.pos + u.vel.normalized() * 1.5) - terrain.height(u.pos)
		m *= clampf(1.0 - slope_k * maxf(dh, 0.0) / 1.5, float(cfg.get("battle_maps", {}).get("slope_min", 0.45)), 1.0)
	return m


func _zone_speed(u: Unit) -> float:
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
	if not enemy_go and (sq.side == ENEMY or sq.ally_ai):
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
	if terrain != null and _terrain_ai(sq, targets, nearest, nd):
		return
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
			if terrain != null and terrain.any_walls:
				prey = _cav_prey_in_open(sq, targets, prey)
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
	if terrain != null and terrain.has_heights():
		return r * _height_range_mult(u)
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
	if _hc_stun > 0.0:
		return Vector2.ZERO      # ogłuszony po upadku z konia
	if hero_manual_aim:
		return _hc_manual_think(u, dir, spd, dt)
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
		if u.pos.distance_to(hero_target.pos) <= reach + hero_target.radius and _same_level(u, hero_target):
			if dir.length() < 0.05:
				u.facing = _yaw(hero_target.pos - u.pos)
			_melee(u, hero_target)
	elif hero_attack_held and u.cooldown <= 0.0:
		u.cooldown = u.reload * 0.6
		u.swing_t = 0.0
	# szarża: tratowanie wszystkich na drodze
	if hero_charge_t > 0.0:
		for e in units:
			if e.side == PLAYER or not e.alive() or e.trampled == _charge_id or (phase == "duel" and e != duel_champion):
				continue
			if e.pos.distance_to(u.pos) < u.radius + e.radius + 0.5:
				e.trampled = _charge_id
				var push: Vector2 = (e.pos - u.pos).normalized()
				e.pos += push * float(h.trample_knockback)
				e.stagger = float(cfg.charge_impact.stagger)
				e.morale -= float(cfg.charge_impact.morale)
				_damage(e, float(h.trample_damage) * rng.randf_range(0.8, 1.2), u, true)
				events.append({ "type": "trample", "unit": e })
	_hc_lance_tick(u)
	return dir * spd


## Tryb 3D: bohater patrzy tam, gdzie celuje gracz; bez samoczynnych ciosów i celowania
## (cięcia: hero_swing, strzał: hero_fire_aimed, kopia: hero_couch_lance). Szarża dalej tratuje.
func _hc_manual_think(u: Unit, dir: Vector2, spd: float, dt: float) -> Vector2:
	hero_target = null
	if hero_aim_dir.length() > 0.01:
		var tr := float(hc.get("manual_turn_rate", 14.0)) * (float(hc.get("couched_turn_mult", 0.45)) if _hc_couched else 1.0)
		u.facing = rotate_toward(u.facing, _yaw(hero_aim_dir), tr * dt)
	if hero_charge_t > 0.0:
		var h: Dictionary = hero_cfg
		for e in _collect(1 - u.side, u.pos, u.radius + 1.5):
			if e.trampled == _charge_id or e.pos.distance_to(u.pos) >= u.radius + e.radius + 0.5:
				continue
			e.trampled = _charge_id
			e.pos += (e.pos - u.pos).normalized() * float(h.trample_knockback)
			e.stagger = float(cfg.charge_impact.stagger)
			e.morale -= float(cfg.charge_impact.morale)
			_damage(e, float(h.trample_damage) * rng.randf_range(0.8, 1.2), u, true)
			events.append({ "type": "trample", "unit": e })
	else:
		duelist.ride_down(self, u, _hc_speed_ratio(), dt)
	_hc_lance_tick(u)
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
	if t != null and u.mounted and terrain != null and terrain.walk != null and terrain.walk.height(t.pos) > 1.2:
		t = null   # koń po schodach nie wejdzie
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
			if d <= reach and _same_level(u, t):
				u.state = "fight"
				u.facing = rotate_toward(u.facing, _yaw(t.pos - u.pos), 8.0 * dt)
				if u.cooldown <= 0.0:
					_melee(u, t)
				return Vector2.ZERO
			u.state = "move"
			if terrain != null and terrain.any_breakable and _hack_wall(u, t):
				return Vector2.ZERO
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
		# strzelcy po przestawieniu (move) dalej strzelają do wszystkiego w zasięgu
		lim = _range_of(u) if (u.ranged and fire_ok) else float(sqc.self_defense_radius)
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
	if terrain != null and terrain.any_walls:
		var wp := terrain.steer(u.id, u.pos, u.pos + away * 15.0, u.mounted, u.side, time)
		away = (wp - u.pos).normalized() if wp.distance_to(u.pos) > 0.1 else away
	u.facing = _yaw(away)
	return away * u.speed * _terrain_speed(u) * 1.05


func _seek(u: Unit, p: Vector2, spd: float) -> Vector2:
	if terrain != null and terrain.any_walls:
		var wp := terrain.steer(u.id, u.pos, p, u.mounted, u.side, time)
		if wp != p:
			p = wp
			spd = maxf(spd, _unit_speed(u) * 0.8)   # obchodząc mur, nie wlecze się krokiem szyku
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
	var old := u.pos
	u.pos += u.vel * dt
	if terrain != null and terrain.any_walls:
		u.pos = terrain.collide(u.id, u.side, old, u.pos, u.radius, u.mounted, time)
		if terrain.hit_n != Vector2.ZERO and u.vel.dot(terrain.hit_n) < 0.0:
			u.vel = u.vel.slide(terrain.hit_n)   # ślizga się wzdłuż muru
		if terrain.slow < 1.0:
			u.vel = u.vel.limit_length(u.speed * terrain.slow)   # płot, żywopłot, szaniec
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


## Bronią białą nie sięgnie się z ziemi na pomost (i odwrotnie).
func _same_level(u: Unit, t: Unit) -> bool:
	return terrain == null or terrain.walk == null or terrain.walk.same_level(u.pos, t.pos)


func _melee(u: Unit, t: Unit) -> void:
	if not _same_level(u, t):
		return
	if t == hero and hero_manual_aim and duelist != null and u.side != t.side and duelist.wind_up(self, u):
		return     # cios w bohatera ma zamach: gracz zdąży się zasłonić (HeroDuelist)
	u.cooldown = u.reload * rng.randf_range(0.85, 1.15)
	u.swing_t = 0.0
	var att := u.attack * (float(c.ranged_melee_factor) if u.ranged else 1.0) * _abil.swarm_mult(u) * _abil.holy_mult(u, t)  # potwory, anioły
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
	if terrain != null:
		var tm := _terrain_melee(u, t)
		mult *= tm.x
		charge *= tm.y
		def_mult *= tm.z
	elif u.zone == "hill" and t.zone != "hill":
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
	if spells.cast_wizard(self, u, t):
		return     # czarodziej rzuca czar zamiast strzelać
	var d := u.pos.distance_to(t.pos)
	var acc := BattleRules.ranged_accuracy(d, max_range, c)
	if u.acc_bonus > 0.0 and acc > 0.0:
		acc = minf(acc + u.acc_bonus, 0.97)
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
		var tmul := _terrain_ranged(u.pos, t.pos) if terrain != null else 1.0
		_damage(t, BattleRules.ranged_damage(attack, t.defense * _abil.def_mult(u), rand, c) * tmul * _abil.ranged_resist_mult(t), u, false)
		if u.splash > 0.0:
			_splash_hit(u, t, attack, tmul)
	_abil.after_shot(self, u, t, to, hit)  # potwory


## Kula armatnia: obrażenia (mniejsze) także dla żołnierzy obok trafionego, razem z drżeniem morale.
func _splash_hit(u: Unit, t: Unit, attack: float, tmul: float) -> void:
	for o in _collect(t.side, t.pos, u.splash):
		if o == t or not o.alive():
			continue
		var r2 := rng.randf_range(float(c.damage_rand_min), float(c.damage_rand_max))
		_damage(o, BattleRules.ranged_damage(attack, o.defense, r2, c) * tmul * u.splash_mult, u, false)


func _damage(t: Unit, dmg: float, src: Unit, charge: bool, flank := false) -> void:
	if t == hero and hero != null:
		if duelist != null and not src.ranged:
			dmg *= duelist.block_mult(self, src)
		dmg = _hc_hero_damage(dmg)   # koń bierze część ciosu; w pojedynku bohater się poddaje, nie ginie
	if not t.ab.is_empty() or not src.ab.is_empty():
		dmg *= Spells.dmg_mult(t, src)   # stany czarów: osłona, urok, strach
	t.hp -= dmg
	if src == hero and hero != null and t != hero and (t.side != hero.side or _hc_kind == "shot"):
		_hc_emit_hit(t, dmg, charge)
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
	# ciało odlatuje od zabójcy: mocniej po szarży i ciosie bohatera
	if src != t:
		var kd: Vector2 = t.pos - src.pos
		var kp := 0.5 if src.ranged and src != hero else 0.9
		if src == hero:
			kp = 2.6 if charge or _hc_kind == "lance" else 1.5
		elif charge:
			kp = 2.0
		t.kick = (kd.normalized() if kd.length() > 0.01 else Vector2.RIGHT) * kp + src.vel * (0.12 if charge or src == hero else 0.0)
	src.kills += 1
	if src == hero and t.side != hero.side and duelist != null:
		duelist.on_kill(self)
	events.append({ "type": "death", "unit": t, "by": src })
	_abil.on_death(self, t, src)  # potwory
	_death_morale(t)
	if t.is_companion and t.squad != null and t.squad.commander == t:
		_squad_perk(t.squad, t, false)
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
	for sq in squads:
		if sq.reserve_t >= 0.0 and sq.side == ENEMY:
			enemy_left += 1
	if enemy_left == 0:
		result = "win"
	elif player_left == 0:
		result = "loss"     # bohater może paść – bitwa toczy się dalej, póki walczą jego ludzie


func summary() -> Dictionary:
	var player_fallen := {}
	var enemy_fallen := {}
	var enemy_defeated := {}
	var companions_down := []
	var tag_fallen := {}
	var won := result == "win"
	for u in units:
		if u.is_hero:
			continue
		if u.is_companion:
			if u.state == "dead":
				companions_down.append(u.name)
			continue
		if u.tag >= 0:
			# sojusznicy i wrogowie z mapy (BattleAllies): straty osobno, nie liczą się do twojej drużyny
			var tg: Dictionary = tag_fallen.get(u.tag, {})
			if u.state == "dead":
				tg[u.uid] = int(tg.get(u.uid, 0)) + 1
			tag_fallen[u.tag] = tg
			if u.side == ENEMY and not u.reserve and (won or u.state == "dead" or u.state == "fled"):
				enemy_defeated[u.uid] = int(enemy_defeated.get(u.uid, 0)) + 1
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
		"hero_kills": hero.kills if hero else 0, "companions_down": companions_down, "duel": duel_summary(),
		"hero_streak": duelist.best_streak if duelist else 0, "hero_ripostes": duelist.ripostes if duelist else 0, "hero_furies": duelist.furies if duelist else 0,
		"hero_unhorsed": hero != null and hero_horse_max > 0.0 and hero_horse_hp <= 0.0, "tag_fallen": tag_fallen }


static func _yaw(v: Vector2) -> float:
	return atan2(v.x, v.y)


# --- teren: mury, osłony, wzniesienia (BattleTerrain) ---

## Mury, płoty, wozy taboru itd. (kontrakt w BattleTerrain). Wołać zaraz po setup();
## ponowne wołanie podmienia cały zestaw (np. mury miasta przy oblężeniu).
func set_walls(p_walls: Array) -> void:
	walls = p_walls
	_ensure_terrain()
	terrain.set_walls(walls)
	terrain.build_spots(obstacles)


func _ensure_terrain() -> void:
	if terrain == null:
		terrain = BattleTerrain.new(cfg.get("walls", {}), cfg.get("high_ground", {}))


## Rzeźba pola (Callable(Vector2) -> float, zwykle BattleField.height_at): przewaga wzniesień.
func set_heights(fn: Callable) -> void:
	_ensure_terrain()
	terrain.bake_heights(fn, half_w, half_d, float(cfg.get("high_ground", {}).get("grid", 2.0)))
	terrain.build_spots(obstacles)


## Wysokość terenu w punkcie (0, gdy pole płaskie).
func ground_height(p: Vector2) -> float:
	return terrain.height(p) if terrain != null else 0.0


## Przejście przez mur (drabina): żołnierze strony `side` przechodzą tu z szybkością rate_per_s.
func add_crossing(pos: Vector2, rate_per_s: float, side: int) -> void:
	_ensure_terrain()
	terrain.add_crossing(pos, rate_per_s, side)


## Rani bramę/wóz o danym id; true, gdy właśnie padł.
func damage_wall(id: int, dmg: float) -> bool:
	if terrain == null:
		return false
	var i := terrain.index_of(id)
	if i < 0 or not terrain.damage(i, dmg):
		return false
	events.append({ "type": "wall_broken", "wall": walls[i] })
	return true


## Odcinek zniszczony z zewnątrz (taran, reguły oblężenia): przestaje zatrzymywać.
func break_wall(id: int) -> void:
	if terrain == null:
		return
	var i := terrain.index_of(id)
	if i < 0:
		return
	var w: Dictionary = walls[i]
	var emitted: bool = w.get("_ev", false)
	w["broken"] = true
	w["_ev"] = true
	terrain.rebuild()
	if not emitted:
		events.append({ "type": "wall_broken", "wall": w })


func _height_range_mult(u: Unit) -> float:
	var hgc: Dictionary = cfg.get("high_ground", {})
	var up := terrain.height(u.pos) - float(hgc.get("range_base_h", 0.6))
	return 1.0 + clampf(up * float(hgc.get("range_per_m", 0.04)), 0.0, float(hgc.get("range_max", 0.3)))


## Mnożnik obrażeń strzału: wyżej stojący strzelec bije mocniej, mur przy celu osłania.
func _terrain_ranged(from: Vector2, to: Vector2) -> float:
	var m := 1.0
	if terrain.has_heights():
		m *= BattleTerrain.height_bonus(terrain.height(from) - terrain.height(to), cfg.get("high_ground", {}))
	if terrain.any_walls:
		m *= 1.0 - terrain.cover_at(from, to)
	return m


## Teren w walce wręcz: x = obrażenia (wysokość), y = impet szarży (pod górę i przez mur
## słabnie), z = obrona celu (stoi za murem/płotem).
func _terrain_melee(u: Unit, t: Unit) -> Vector3:
	var out := Vector3(1, 1, 1)
	var hgc: Dictionary = cfg.get("high_ground", {})
	if terrain.has_heights():
		var dh := terrain.height(u.pos) - terrain.height(t.pos)
		out.x = BattleTerrain.height_bonus(dh, hgc)
		if dh < -float(hgc.get("uphill_min_dh", 0.5)):
			out.y = maxf(float(hgc.get("uphill_impact_min", 0.4)), 1.0 + dh * float(hgc.get("uphill_impact_per_m", 0.1)))
	if terrain.any_walls:
		var k := terrain.wall_between(u.pos, t.pos)
		if not k.is_empty():
			out.z = float(k.get("melee_def", 1.3))
			out.y *= float(k.get("charge_mult", 0.0))
	return out


## Żołnierz pod wozem/bramą wroga, za którą stoi jego cel, rąbie przeszkodę.
func _hack_wall(u: Unit, t: Unit) -> bool:
	if u.ranged or u.is_hero:
		return false
	var i := terrain.breakable_in_reach(u.pos, t.pos, _reach(u) + 0.5, u.side)
	if i < 0:
		return false
	u.state = "fight"
	var w: Dictionary = walls[i]
	var mid: Vector2 = (w.a + w.b) * 0.5
	u.facing = _yaw(mid - u.pos)
	if u.cooldown <= 0.0:
		u.cooldown = u.reload * rng.randf_range(0.85, 1.15)
		u.swing_t = 0.0
		var dmg := u.attack * float(cfg.get("walls", {}).get("hit_mult", 1.0)) * rng.randf_range(0.8, 1.2)
		if terrain.damage(i, dmg):
			w["_ev"] = true
			events.append({ "type": "wall_broken", "wall": w })
	return true


## Taktyka terenu (wróg i oddziały z samodzielnym dowódcą): obrońcy zostają za murem,
## strzelcy zajmują wzgórza i miejsca za osłoną. true = oddział dostał rozkaz.
func _terrain_ai(sq: Squad, targets: Array, nearest: Squad, nd: float) -> bool:
	var wc: Dictionary = cfg.get("walls", {})
	var ctr := sq.center()
	var tc := nearest.center()
	var dir := tc - ctr
	if sq.kind != "cav" and sq.kind != "hero" and terrain.any_walls and time < float(wc.get("defend_timeout", 80.0)) and dir.length() > 0.1:
		var reach := _max_reach(sq)
		var hd := minf(float(wc.get("hold_dist", 7.0)), dir.length())
		if terrain.cover_line(ctr, ctr + dir.normalized() * hd) >= float(wc.get("hold_min_cover", 0.3)) and (sq.kind != "ranged" or nd <= reach * 1.05):
			if sq.order != "hold":
				order_hold(sq)
			sq.target_facing = _yaw(dir)
			return true
	if sq.kind == "ranged" and not _is_horse_archer(sq) and nd > 8.0 and not terrain.spots.is_empty():
		var rmax := _max_reach(sq) * 0.95
		var rmin := float(wc.get("spot_min_enemy", 10.0))
		var cur = _spot_of.get(sq.id)
		if cur != null and (cur.distance_to(tc) > rmax or cur.distance_to(tc) < rmin):
			cur = null
		if cur == null:
			var s := terrain.best_spot(ctr, tc, rmin, rmax)
			if s.is_empty():
				_spot_of.erase(sq.id)
				return false
			cur = s.pos
			_spot_of[sq.id] = cur
		if ctr.distance_to(cur) > 2.5:
			order_move(sq, cur)
		else:
			if sq.order != "hold":
				order_hold(sq)
			sq.target_facing = _yaw(dir)
		return true
	return false


var _spot_of := {}    # id oddziału strzelców -> zajęte stanowisko (Vector2)


## Jazda nie szarżuje w płoty ani mury: woli cel na otwartym polu.
func _cav_prey_in_open(sq: Squad, targets: Array, prey: Squad) -> Squad:
	var ctr := sq.center()
	if terrain.first_block(ctr, prey.center(), true, true) < 0:
		return prey
	var best: Squad = null
	var bd := INF
	for t in targets:
		var d: float = ctr.distance_to(t.center()) - (15.0 if t.kind == "ranged" else 0.0)
		if d < bd and terrain.first_block(ctr, t.center(), true, true) < 0:
			bd = d
			best = t
	return best if best != null else prey


## Rozkaz z HUD: oddział zajmuje najbliższe wzgórze (true, gdy jest dokąd iść).
func order_take_high_ground(sq: Squad) -> bool:
	if terrain == null or sq.kind == "hero":
		return false
	var best := Vector2.INF
	var bs := -INF
	var ctr := sq.center()
	for s in terrain.spots:
		if float(s.cover) > 0.0:
			continue
		var sc: float = float(s.h) * 4.0 - ctr.distance_to(s.pos)
		if sc > bs:
			bs = sc
			best = s.pos
	if best == Vector2.INF:
		return false
	order_move(sq, best)
	return true


## Rozkaz z HUD: oddział staje za najbliższą osłoną od strony wroga.
func order_take_cover(sq: Squad) -> bool:
	if terrain == null or sq.kind == "hero" or not terrain.any_walls:
		return false
	var ctr := sq.center()
	var ec := _enemy_center(sq.side)
	var best := Vector2.INF
	var bd := INF
	for s in terrain.spots:
		if float(s.cover) <= 0.0 or (s.n as Vector2).dot(ec - s.pos) > 0.0:
			continue
		var d := ctr.distance_to(s.pos)
		if d < bd:
			bd = d
			best = s.pos
	if best == Vector2.INF:
		return false
	order_move(sq, best)
	return true

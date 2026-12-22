class_name HeroDuelist
extends RefCounted
## Szermierka bohatera w widoku zza ramienia (battle.json hero_combat.guard / fury / ride_down):
## - ciosy wręcz wymierzone w bohatera mają zamach: widać je i można zdążyć z zasłoną,
## - zasłona trzymana osłabia cios, zasłona w ostatniej chwili (parowanie) odrzuca wroga
##   i otwiera kontrę: następne cięcie trafia na pewno i dużo mocniej,
## - trafienie wroga na początku zamachu przerywa jego cios,
## - zabici pod rząd budują serię i szał bojowy (mocniejsze, szybsze ciosy, otucha dla swoich).
## Czysta logika, bez sceny; BattleSim trzyma jeden egzemplarz (sim.duelist).

var guard := {}
var fury_cfg := {}
var ride := {}

var blocking := false
var block_t := 9.0          # ile sekund temu podniesiono zasłonę
var block_cd := 0.0
var useful := false         # ta zasłona już coś zatrzymała
var riposte_t := 0.0        # ile sekund zostało na kontrę
var incoming: Array = []    # [{ unit, t, total }] nadchodzące ciosy
var fury := 0.0             # 0..1
var fury_t := 0.0           # > 0: szał trwa
var streak := 0
var streak_t := 0.0
var best_streak := 0
var ripostes := 0
var parries := 0
var furies := 0
var resolving := false      # właśnie rozstrzygany cios po zamachu


func _init(hc: Dictionary) -> void:
	guard = hc.get("guard", {})
	fury_cfg = hc.get("fury", {})
	ride = hc.get("ride_down", {})


func enabled() -> bool:
	return not guard.is_empty()


func set_block(on: bool) -> void:
	if on and not blocking and block_cd <= 0.0:
		blocking = true
		useful = false
		block_t = 0.0
	elif not on and blocking:
		blocking = false
		# pusta zasłona (nic nie zatrzymała) kosztuje dłuższą przerwę: samo klepanie nie wystarczy
		block_cd = float(guard.get("recover_s", 0.2) if useful else guard.get("whiff_recover_s", 0.6))


## Zamach na bohatera zamiast natychmiastowego ciosu. false = zwykły cios.
func wind_up(sim, u) -> bool:
	if resolving or not enabled():
		return false
	for e in incoming:
		if e.unit == u:
			return true
	if incoming.size() >= int(guard.get("max_attackers", 2)):
		u.cooldown = float(guard.get("attacker_gap_s", 0.6))     # reszta czeka na swoją kolej, żeby walkę dało się czytać
		return true
	var t: float = float(guard.get("windup_s", 0.5)) * sim.rng.randf_range(0.9, 1.2)
	incoming.append({ "unit": u, "t": t, "total": t })
	u.windup = t
	u.cooldown = t + u.reload * sim.rng.randf_range(0.85, 1.15)
	sim.events.append({ "type": "windup", "unit": u, "time": t })
	return true


func tick(sim, dt: float) -> void:
	block_t += dt
	block_cd = maxf(0.0, block_cd - dt)
	riposte_t = maxf(0.0, riposte_t - dt)
	if streak > 0:
		streak_t -= dt
		if streak_t <= 0.0:
			streak = 0
	if fury_t > 0.0:
		fury_t = maxf(0.0, fury_t - dt)
		fury = fury_t / maxf(float(fury_cfg.get("duration_s", 8.0)), 0.1)
		if fury_t <= 0.0:
			fury = 0.0
			sim.events.append({ "type": "fury_end", "unit": sim.hero })
	else:
		fury = maxf(0.0, fury - float(fury_cfg.get("decay_per_s", 0.01)) * dt)
	if incoming.is_empty():
		return
	var keep: Array = []
	var due: Array = []
	for e in incoming:
		var u = e.unit
		# zamach można przerwać tylko na początku; cios już spadający zatrzyma dopiero powalenie
		var hard: bool = u.stagger > float(guard.get("commit_break_stagger", 0.9))
		if not u.alive() or u.state == "flee" or hard or (u.stagger > 0.0 and float(e.t) > float(guard.get("commit_s", 0.35))):
			u.windup = 0.0       # przerwany zamach
			continue
		e.t = float(e.t) - dt
		u.windup = maxf(0.0, float(e.t))
		if float(e.t) <= 0.0:
			due.append(u)
		else:
			keep.append(e)
	incoming = keep
	for u in due:
		_resolve(sim, u)


func _resolve(sim, u) -> void:
	var h = sim.hero
	u.windup = 0.0
	if h == null or not h.alive():
		return
	var reach: float = u.reach + u.radius + h.radius + float(guard.get("whiff_margin", 1.0))
	if u.pos.distance_to(h.pos) > reach:
		u.swing_t = 0.1
		return                    # bohater odskoczył albo odjechał
	if blocking and in_guard(h, u.pos):
		if block_t <= float(guard.get("parry_window_s", 0.35)):
			_parry(sim, u)
			return
	resolving = true
	var cd: float = u.cooldown
	sim._melee(u, h)
	u.cooldown = cd               # odnowienie policzono przy zamachu
	u.swing_t = 0.1               # zamach już był: od razu cięcie
	resolving = false


func in_guard(h, from: Vector2) -> bool:
	var f := Vector2(sin(h.facing), cos(h.facing))
	var rel := from - (h.pos as Vector2)
	return rel.length() < 0.01 or absf(f.angle_to(rel)) <= deg_to_rad(float(guard.get("arc_deg", 220.0))) * 0.5


func _parry(sim, u) -> void:
	parries += 1
	useful = true
	u.swing_t = 0.1
	var big: bool = u.radius > float(guard.get("big_radius", 1.2))
	if not big:
		u.stagger = maxf(u.stagger, float(guard.get("parry_stagger", 1.3)))
		u.shove += (u.pos - sim.hero.pos).normalized() * float(guard.get("parry_push", 1.0))
	riposte_t = float(guard.get("riposte_s", 1.6))
	add_fury(sim, float(fury_cfg.get("per_parry", 0.12)))
	sim.events.append({ "type": "parry", "unit": u })


## Ile z ciosu wręcz przechodzi przez trzymaną zasłonę (1 = wszystko).
func block_mult(sim, src) -> float:
	if not blocking or src == null or sim.hero == null or src.pos.distance_to(sim.hero.pos) > 6.0 or not in_guard(sim.hero, src.pos):
		return 1.0
	useful = true
	sim.events.append({ "type": "blocked", "unit": src })
	return float(guard.get("block_mult", 0.3))


## Mnożnik obrażeń bohatera w szale.
func attack_mult() -> float:
	return float(fury_cfg.get("damage_mult", 1.5)) if fury_t > 0.0 else 1.0


## Dodatkowy mnożnik kontry (tylko pierwszy trafiony); zużywa się przy cięciu.
func riposte_mult() -> float:
	return float(guard.get("riposte_mult", 2.2)) if riposte_t > 0.0 else 1.0


func cooldown_mult() -> float:
	return float(fury_cfg.get("cooldown_mult", 0.65)) if fury_t > 0.0 else 1.0


func used_riposte(sim, hit: bool) -> void:
	if riposte_t <= 0.0:
		return
	riposte_t = 0.0
	if hit:
		ripostes += 1
		sim.events.append({ "type": "riposte", "unit": sim.hero })


func add_fury(sim, v: float) -> void:
	if fury_cfg.is_empty() or fury_t > 0.0:
		return
	fury = minf(1.0, fury + v)
	if fury >= 1.0:
		_start_fury(sim)


func _start_fury(sim) -> void:
	furies += 1
	fury_t = float(fury_cfg.get("duration_s", 8.0))
	var h = sim.hero
	h.hp = minf(h.max_hp, h.hp + h.max_hp * float(fury_cfg.get("heal_frac", 0.2)))
	cheer(sim, float(fury_cfg.get("friend_morale", 12.0)), float(fury_cfg.get("enemy_morale", 6.0)))
	sim.events.append({ "type": "fury", "unit": h })


## Otucha swoich i strach wrogów wokół bohatera.
func cheer(sim, plus: float, minus: float) -> void:
	var h = sim.hero
	var r2 := pow(float(fury_cfg.get("cheer_radius", 20.0)), 2.0)
	for o in sim.units:
		if not o.alive() or o.is_hero or o.pos.distance_squared_to(h.pos) > r2:
			continue
		if o.side == h.side:
			o.morale = minf(o.morale_max, o.morale + plus)
		else:
			o.morale -= minus


## Bohater zabił wroga: seria, szał i odrobina zdrowia.
func on_kill(sim) -> void:
	streak += 1
	streak_t = float(fury_cfg.get("streak_s", 7.0))
	best_streak = maxi(best_streak, streak)
	var h = sim.hero
	if h != null and h.alive():
		h.hp = minf(h.max_hp, h.hp + float(fury_cfg.get("kill_heal", 5.0)))
	add_fury(sim, float(fury_cfg.get("per_kill", 0.16)))
	var steps: Dictionary = fury_cfg.get("streaks", {})
	if steps.has(str(streak)):
		cheer(sim, float(fury_cfg.get("streak_morale", 5.0)), float(fury_cfg.get("streak_fear", 3.0)))
		sim.events.append({ "type": "streak", "unit": h, "count": streak, "text": String(steps[str(streak)]) })


## Przejazd koniem w pędzie przez piechotę (bez szarży): powala i rani, a koń trochę zwalnia.
func ride_down(sim, u, speed_ratio: float, dt: float) -> void:
	if ride.is_empty() or not u.mounted or speed_ratio < float(ride.get("min_speed_ratio", 0.7)):
		return
	for e in sim._collect(1 - u.side, u.pos, u.radius + 1.6):
		if e.mounted or e.bump_t > 0.0 or e.radius > 1.0:
			continue
		if e.pos.distance_to(u.pos) > u.radius + e.radius + 0.35:
			continue
		e.bump_t = float(ride.get("cooldown_s", 2.0))
		var away: Vector2 = (e.pos - u.pos).normalized()
		var f := Vector2(sin(u.facing), cos(u.facing))
		if f.dot(away) < 0.0:
			continue               # kto z tyłu, tego koń nie potrąci
		e.shove += (away + f * 0.8).normalized() * float(ride.get("push", 1.8))
		e.stagger = maxf(e.stagger, float(ride.get("stagger", 1.1)))
		sim._hc_kind = "trample"
		sim._damage(e, float(ride.get("damage", 14.0)) * sim.rng.randf_range(0.8, 1.2), u, true)
		sim._hc_kind = ""
		u.vel *= float(ride.get("slow", 0.9))
		sim.events.append({ "type": "trample", "unit": e })

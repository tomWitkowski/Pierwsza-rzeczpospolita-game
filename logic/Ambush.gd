class_name Ambush
extends RefCounted
## Zasadzka i zaskoczenie (data/battle.json "ambush"). Czysta logika: czy można się ukryć,
## kiedy wróg wpada w zasadzkę, kiedy wróg zaskakuje gracza nocą i jak zaskoczenie
## zmienia ustawienie w bitwie (apply). Tryby: "player" = zaskoczony gracz, "enemy" = zaskoczony wróg.

const NONE := ""
const PLAYER_SURPRISED := "player"
const ENEMY_SURPRISED := "enemy"


static func cfg(battle: Dictionary) -> Dictionary:
	return battle.get("ambush", {})


## Czy w tym typie terenu (pole bitwy: forest/steppe/village) można się ukryć.
static func can_hide(terrain: String, c: Dictionary) -> bool:
	return Array(c.get("terrains", ["forest"])).has(terrain)


## Czy godzina (0-24) przypada na noc.
static func is_night(hour: float, c: Dictionary) -> bool:
	var from := float(c.get("night_from", 21))
	var to := float(c.get("night_to", 5))
	if from <= to:
		return hour >= from and hour < to
	return hour >= from or hour < to


## Czy ukryty oddział wroga w odległości dist wpada w zasadzkę (roll 0..1: losowanie dostrzeżenia).
## Zwraca "ambush" (zasadzka udana), "spotted" (wróg dostrzegł nas, zwykłe spotkanie) albo "".
static func spring(dist: float, roll: float, c: Dictionary) -> String:
	if dist >= float(c.get("trigger_radius", 2.4)):
		return ""
	return "spotted" if roll < float(c.get("spot_chance", 0.12)) else "ambush"


## Szansa nocnej zasadzki wroga na jedno sprawdzenie; perk zwiadu (GameState.perk("scout")) ją obniża.
static func night_chance(hour: float, scout: float, c: Dictionary) -> float:
	if not is_night(hour, c):
		return 0.0
	var red := minf(maxf(scout, 0.0) * float(c.get("scout_reduction", 4.0)), float(c.get("scout_max_reduction", 0.8)))
	return float(c.get("night_chance", 0.18)) * (1.0 - red)


## Ile godzin podróży mija między kolejnymi losowaniami nocnej zasadzki.
static func night_interval(c: Dictionary) -> float:
	return float(c.get("night_check_hours", 3.0))


## Napis na baner startowy bitwy.
static func banner(mode: String) -> Array:
	match mode:
		ENEMY_SURPRISED:
			return ["Wróg wpadł w zasadzkę!", "Jego szyk jest rozbity, a ludzie wystraszeni. Uderz pierwszy!"]
		PLAYER_SURPRISED:
			return ["Zasadzka na was!", "Wróg wyskoczył z mroku i zachodzi was ze wszystkich stron. Opanujcie szyk!"]
	return []


## Zmienia ustawienie bitwy po rozstawieniu (BattleSim po setup + apply_faction, faza "deploy").
## "enemy": wróg w rozsypce, bliżej, z karą do morale i bez rozkazów przez free_seconds.
## "player": gracz w rozsypce, wróg bliżej i na tyłach (otoczenie), od razu rusza do ataku.
static func apply(sim: BattleSim, mode: String, c: Dictionary) -> void:
	if mode != ENEMY_SURPRISED and mode != PLAYER_SURPRISED:
		return
	var s: Dictionary = c.get("surprise", {})
	var victim := BattleSim.ENEMY if mode == ENEMY_SURPRISED else BattleSim.PLAYER
	var penalty := float(s.get("morale_penalty", 22))
	sim.surprise = mode
	for sq in sim.squads:
		if sq.side != victim:
			continue
		if sq.kind != "hero":
			sq.formation = "loose"
		for u in sq.units:
			u.morale = maxf(5.0, u.morale - penalty)
		if sq.kind != "hero":
			sim._place_squad(sq, sq.pos, sq.facing)
	if mode == ENEMY_SURPRISED:
		var shift := float(s.get("gap_shift", 24.0))
		for sq in sim.enemy_squads():
			sim._place_squad(sq, sq.pos + Vector2(0.0, shift), sq.facing)
		sim.free_seconds = float(s.get("free_seconds", 7.0))
		return
	# gracz zaskoczony: wróg zaraz przy nas, jazda (a bez niej co drugi oddział) zachodzi od tyłu
	var shift2 := float(s.get("gap_shift", 24.0)) * 0.5
	var rear: Array = []
	var others: Array = []
	for sq in sim.enemy_squads():
		(rear if sq.kind == "cav" else others).append(sq)
	if rear.is_empty():
		for i in others.size():
			if i % 2 == 1:
				rear.append(others[i])
	var hz := sim.hero.pos.y if sim.hero != null else 40.0
	var k := 0
	for sq in sim.enemy_squads():
		if rear.has(sq):
			var side := 1.0 if k % 2 == 0 else -1.0
			k += 1
			var p := Vector2(side * float(s.get("encircle_x", 26.0)), minf(hz + float(s.get("encircle_z", 14.0)), sim.half_d - 8.0))
			sim._place_squad(sq, p, PI)
		else:
			sim._place_squad(sq, sq.pos + Vector2(0.0, shift2), sq.facing)
	sim.enemy_go = true

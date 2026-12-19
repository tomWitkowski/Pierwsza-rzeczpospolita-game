class_name AutoResolve
extends RefCounted
## Szybkie rozstrzygnięcie bitwy bez sceny 3D. Każdy żołnierz ma swoje HP;
## w rundach (po kilka sekund walki) zadaje obrażenia według tych samych wzorów
## co bitwa 3D (BattleRules). Strona, której zostanie mniej niż
## rout_strength_share siły, ucieka. Bohater liczy się jak mocny żołnierz;
## jego upadek oznacza porażkę.

const ROUND_SECONDS := 3.0


static func resolve(player: Dictionary, enemy: Dictionary, units: Dictionary, with_hero: bool,
		bcfg: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var c: Dictionary = bcfg.combat
	var a: Dictionary = bcfg.auto_resolve
	var sides := [_soldiers(player, units, c), _soldiers(enemy, units, c)]
	if with_hero:
		var h: Dictionary = bcfg.hero
		sides[0].append({ "uid": "", "hero": true, "hp": float(h.hp), "max": float(h.hp), "att": float(h.attack),
			"def": float(h.defense), "reload": float(h.reload), "ranged": false, "range": float(h.range) })
	var start_hp := [_total_hp(sides[0]), _total_hp(sides[1])]
	var hero_down := false
	var winner := -1
	for r in int(a.max_rounds):
		var dmg := [[], []]
		for s in 2:
			var foes: Array = sides[1 - s].filter(func(x): return x.hp > 0.0)
			if foes.is_empty():
				break
			var cum := _cumulative(foes, float(a.hero_target_weight))
			for x in sides[s]:
				if x.hp <= 0.0:
					continue
				var t: Dictionary = _pick_cum(foes, cum, rng)
				var rand := rng.randf_range(float(a.round_damage_rand_min), float(a.round_damage_rand_max))
				var per_hit: float
				var p: float
				if x.ranged:
					p = (float(c.ranged_acc_near) + float(c.ranged_acc_far)) * 0.5
					per_hit = BattleRules.ranged_damage(x.att, t.def, 1.0, c)
				else:
					p = BattleRules.hit_chance(x.att, t.def, c)
					per_hit = BattleRules.melee_damage(x.att, t.def, 0.0, 1.0, c)
				dmg[s].append([t, p * per_hit / maxf(x.reload, 0.3) * ROUND_SECONDS * rand])
		for s in 2:
			for d in dmg[s]:
				d[0].hp -= d[1]
		for x in sides[0]:
			if x.get("hero", false) and x.hp <= 0.0:
				hero_down = true
		if hero_down:
			winner = 1
			break
		var share := [_total_hp(sides[0]) / maxf(start_hp[0], 1.0), _total_hp(sides[1]) / maxf(start_hp[1], 1.0)]
		var rout := float(a.rout_strength_share)
		if share[1] <= rout or share[0] <= rout:
			winner = 0 if share[1] / maxf(share[0], 0.001) < 1.0 else 1
			break
	if winner < 0:
		var share0 := _total_hp(sides[0]) / maxf(start_hp[0], 1.0)
		var share1 := _total_hp(sides[1]) / maxf(start_hp[1], 1.0)
		winner = 0 if share0 >= share1 else 1
	return {
		"won": winner == 0,
		"hero_down": hero_down,
		"player_fallen": _fallen(sides[0]),
		"enemy_fallen": _fallen(sides[1]),
		# przegrani, którzy nie padli, uciekają z pola
		"enemy_defeated": _count(sides[1]) if winner == 0 else _fallen(sides[1]),
	}


## Skumulowane wagi celów (bohater przyciąga więcej ataków) do losowania w O(log n).
static func _cumulative(foes: Array, hero_w: float) -> Array:
	var cum := []
	var total := 0.0
	for f in foes:
		total += hero_w if f.get("hero", false) else 1.0
		cum.append(total)
	return cum


static func _pick_cum(foes: Array, cum: Array, rng: RandomNumberGenerator) -> Dictionary:
	var r: float = rng.randf() * cum[cum.size() - 1]
	var lo := 0
	var hi := cum.size() - 1
	while lo < hi:
		var mid := (lo + hi) / 2
		if cum[mid] >= r:
			hi = mid
		else:
			lo = mid + 1
	return foes[lo]


static func _soldiers(party: Dictionary, units: Dictionary, c: Dictionary) -> Array:
	var out := []
	for uid in party:
		var u: Dictionary = units.get(uid, {})
		var ranged := BattleRules.is_ranged(u)
		for i in int(party[uid]):
			out.append({ "uid": uid, "hp": float(u.hp), "max": float(u.hp), "att": float(u.attack),
				"def": float(u.defense), "reload": float(u.reload), "ranged": ranged, "range": float(u.range) })
	return out


static func _total_hp(list: Array) -> float:
	var s := 0.0
	for x in list:
		s += maxf(x.hp, 0.0)
	return s


static func _fallen(list: Array) -> Dictionary:
	var out := {}
	for x in list:
		if x.hp <= 0.0 and x.uid != "":
			out[x.uid] = int(out.get(x.uid, 0)) + 1
	return out


static func _count(list: Array) -> Dictionary:
	var out := {}
	for x in list:
		if x.uid != "":
			out[x.uid] = int(out.get(x.uid, 0)) + 1
	return out

class_name BattleOutcome
extends RefCounted
## Przeniesienie wyniku bitwy na stan gry: polegli i ranni, łupy, doświadczenie
## i awanse, sława, kara za porażkę. Czysta logika na słowniku stanu
## { party, wounded, unit_xp, gold, morale, fame }.


## result: { won, player_fallen: {uid:n}, enemy_defeated: {uid:n} }
## participants: ludzie gracza, którzy walczyli {uid:n}
static func apply(state: Dictionary, result: Dictionary, participants: Dictionary, units: Dictionary,
		rcfg: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var report := { "won": result.won, "dead": {}, "wounded": {}, "loot": 0, "xp": 0, "fame": 0,
		"promotions": [], "gold_lost": 0, "enemy_defeated": result.get("enemy_defeated", {}) }
	var party: Dictionary = state.party
	var wounded: Dictionary = state.wounded
	var fallen: Dictionary = result.get("player_fallen", {})
	for uid in fallen:
		var n := mini(int(fallen[uid]), int(party.get(uid, 0)))
		for i in n:
			var bucket: Dictionary = report.wounded if rng.randf() < float(rcfg.wounded_share) else report.dead
			bucket[uid] = int(bucket.get(uid, 0)) + 1
		_remove(party, uid, n)
	for uid in report.wounded:
		wounded[uid] = int(wounded.get(uid, 0)) + int(report.wounded[uid])

	if result.won:
		var tiers := 0
		var defeated: Dictionary = result.get("enemy_defeated", {})
		for uid in defeated:
			tiers += int(units.get(uid, {}).get("tier", 1)) * int(defeated[uid])
		var loot := int(round(tiers * float(rcfg.loot_gold_per_tier) * rng.randf_range(float(rcfg.loot_rand_min), float(rcfg.loot_rand_max))))
		report.loot = loot
		state.gold = int(state.gold) + loot
		report.fame = int(round(tiers * float(rcfg.fame_per_enemy_tier)))
		state.fame = int(state.fame) + report.fame
		state.morale = clampi(int(state.morale) + int(rcfg.victory_morale_gain), 0, 100)
		report.xp = tiers * int(rcfg.xp_per_enemy_tier)
		report.promotions = _grant_xp(party, state.unit_xp, participants, fallen, report.xp, units)
	else:
		report.gold_lost = int(floor(int(state.gold) * float(rcfg.defeat_gold_loss_share)))
		state.gold = int(state.gold) - report.gold_lost
		state.morale = clampi(int(state.morale) - int(rcfg.defeat_morale_loss), 0, 100)
	return report


## Doświadczenie dzielone po równo na ocalałych uczestników; pula XP typu
## jednostki awansuje po jednym człowieku, gdy przekroczy xp_to_upgrade.
static func _grant_xp(party: Dictionary, unit_xp: Dictionary, participants: Dictionary, fallen: Dictionary,
		xp: int, units: Dictionary) -> Array:
	var survivors := {}
	var total := 0
	for uid in participants:
		var n := int(participants[uid]) - int(fallen.get(uid, 0))
		if n > 0:
			survivors[uid] = n
			total += n
	var promos := []
	if total == 0 or xp <= 0:
		return promos
	var per_man := float(xp) / total
	for uid in survivors:
		unit_xp[uid] = float(unit_xp.get(uid, 0.0)) + per_man * survivors[uid]
		var u: Dictionary = units.get(uid, {})
		var need := int(u.get("xp_to_upgrade", 0))
		var to: String = u.get("upgrades_to", "")
		if need <= 0 or to == "" or not units.has(to):
			continue
		while float(unit_xp[uid]) >= need and int(party.get(uid, 0)) > 0:
			unit_xp[uid] = float(unit_xp[uid]) - need
			_remove(party, uid, 1)
			party[to] = int(party.get(to, 0)) + 1
			promos.append({ "from": uid, "to": to })
	return promos


## Ranni wracają do szeregu: każdy z szansą `chance` dziennie. Zwraca ilu wróciło.
static func heal_wounded(party: Dictionary, wounded: Dictionary, chance: float, rng: RandomNumberGenerator) -> int:
	var back := 0
	for uid in wounded.keys():
		var n := 0
		for i in int(wounded[uid]):
			if rng.randf() < chance:
				n += 1
		if n > 0:
			_remove(wounded, uid, n)
			party[uid] = int(party.get(uid, 0)) + n
			back += n
	return back


static func _remove(d: Dictionary, uid: String, n: int) -> void:
	d[uid] = int(d.get(uid, 0)) - n
	if int(d[uid]) <= 0:
		d.erase(uid)

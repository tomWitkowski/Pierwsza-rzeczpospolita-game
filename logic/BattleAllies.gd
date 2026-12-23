class_name BattleAllies
extends RefCounted
## Sojusznicy i dodatkowi wrogowie w bitwie z mapy: pobliskie oddziały dołączają do którejś ze stron.
## Czysta logika na słownikach (oddziały z GameState.map_parties i GameState.detachments).
## Wpis: { ref, source: "party"|"detachment", name, label, faction, units, delay, own, color, side }
## delay > 0: oddział nadciąga jako posiłki po tylu sekundach. Konfiguracja: battle.json "allies".


## Szuka oddziałów dołączających do bitwy.
## enemy: oddział wroga (x, z, id, faction); player_pos: pozycja gracza na mapie;
## friend_fn(faction) -> bool, foe_fn(faction) -> bool; colors: faction -> "#rrggbb" (opcjonalnie).
## Zwraca { "allies": [wpisy], "foes": [wpisy] }.
static func collect(enemy: Dictionary, player_pos: Vector2, map_parties: Array, detachments: Array, cfg: Dictionary,
		friend_fn: Callable, foe_fn: Callable, lord_names: Dictionary = {}, colors: Dictionary = {}) -> Dictionary:
	var out := { "allies": [], "foes": [] }
	if cfg.is_empty():
		return out
	var join_r := float(cfg.get("join_radius", 5.0))
	var reinf_r := float(cfg.get("reinforce_radius", 10.0))
	var delay := float(cfg.get("reinforce_delay_s", 25.0))
	var max_n := int(cfg.get("max_joined", 3))
	var efac := String(enemy.get("faction", ""))
	var epos := Vector2(float(enemy.get("x", player_pos.x)), float(enemy.get("z", player_pos.y)))
	var allies := []
	var foes := []
	for d in detachments:
		if int(d.get("id", -1)) < 0 or d.get("units", {}).is_empty():
			continue
		var dist := player_pos.distance_to(Vector2(float(d.x), float(d.z)))
		if dist <= reinf_r:
			allies.append(_entry(d, "detachment", true, dist, join_r, reinf_r, delay, "Poczet: " + String(d.get("name", "oddział")).trim_prefix("Oddział: "), colors, 0))
	for p in map_parties:
		if int(p.get("id", -1)) == int(enemy.get("id", -2)) or p.has("garrison_of") or p.get("units", {}).is_empty():
			continue
		var fac := String(p.get("faction", "bandy"))
		var pp := Vector2(float(p.x), float(p.z))
		var label := String(p.get("name", "Oddział"))
		var lid := String(p.get("lord_id", ""))
		if p.has("vassal"):
			pass     # nazwa chorągwi już mówi, czyja jest
		elif lid != "" and lord_names.has(lid):
			label = "Chorągiew pana " + String(lord_names[lid])
		elif fac != "bandy" and fac != "pomiot":
			label = "Chorągiew: " + label
		var with_us: bool = p.has("vassal") or p.has("escort_until")
		var is_friend: bool = fac != "bandy" and fac != "pomiot" and fac != efac and (with_us or friend_fn.call(fac))
		if is_friend:
			var da := player_pos.distance_to(pp)
			if da <= reinf_r:
				allies.append(_entry(p, "party", with_us, da, join_r, reinf_r, delay, label, colors, 0))
		elif foe_fn.call(fac) or (fac == efac and fac != "bandy" and fac != "pomiot"):
			var de := epos.distance_to(pp)
			if de <= reinf_r:
				foes.append(_entry(p, "party", false, de, join_r, reinf_r, delay, label, colors, 1))
	allies.sort_custom(func(a, b): return float(a.dist) < float(b.dist))
	foes.sort_custom(func(a, b): return float(a.dist) < float(b.dist))
	out.allies = allies.slice(0, max_n)
	out.foes = foes.slice(0, max_n)
	for i in out.allies.size():
		out.allies[i]["tag"] = i
	for i in out.foes.size():
		out.foes[i]["tag"] = out.allies.size() + i
	return out


static func _entry(p: Dictionary, source: String, own: bool, dist: float, join_r: float, reinf_r: float, delay: float,
		label: String, colors: Dictionary, side: int) -> Dictionary:
	var dl := 0.0
	if dist > join_r:
		# im dalej, tym później (od 1× do 2× podstawowego opóźnienia)
		dl = delay * (1.0 + clampf((dist - join_r) / maxf(reinf_r - join_r, 0.01), 0.0, 1.0))
	var fac := String(p.get("faction", "bandy"))
	return { "ref": int(p.get("id", -1)), "source": source, "name": label, "label": label, "faction": fac,
		"units": p.get("units", {}).duplicate(), "delay": dl, "own": own, "side": side, "dist": dist,
		"color": String(colors.get(fac, "")) }


static func size_of(entry: Dictionary) -> int:
	var n := 0
	for uid in entry.get("units", {}):
		n += int(entry.units[uid])
	return n


## Opis do okna spotkania: "Chorągiew X (12), …" albo "".
static func describe(entries: Array) -> String:
	var parts := []
	for e in entries:
		var s := "%s (%d)" % [e.get("label", e.get("name", "")), size_of(e)]
		if float(e.get("delay", 0.0)) > 0.0:
			s += " – później"
		parts.append(s)
	return ", ".join(parts)


## Udział gracza w łupach i sławie: 1.0 bez sojuszników, mniej, gdy obcy sojusznicy walczą obok.
## own_men: ludzie gracza (z bohaterem); allies: wpisy; loot_share: wartość przy samych sojusznikach (ułamek).
static func loot_factor(own_men: int, allies: Array, loot_share: float) -> float:
	var a := 0
	for e in allies:
		if not bool(e.get("own", false)):
			a += size_of(e)
	if a <= 0:
		return 1.0
	var f := float(a) / float(a + maxi(own_men, 1))
	return lerpf(1.0, clampf(loot_share, 0.0, 1.0), f)


## Stosuje skutki bitwy: straty sojuszników i dodatkowych wrogów wracają do oddziałów na mapie,
## a łup i sława gracza maleją o udział sojuszników. st: { gold, fame } (jak w BattleOutcome.apply).
## Zwraca linie do raportu (Array[String]).
static func settle(st: Dictionary, result: Dictionary, report: Dictionary, ctx: Dictionary, map_parties: Array,
		detachments: Array, own_men: int, loot_share: float) -> Array:
	var lines := []
	var entries: Array = ctx.get("allies", [])
	if entries.is_empty():
		return lines
	var fallen: Dictionary = result.get("tag_fallen", {})
	var won := bool(result.get("won", false))
	var allied := entries.filter(func(e): return int(e.side) == 0)
	for e in entries:
		var tg: Dictionary = fallen.get(int(e.tag), fallen.get(str(e.tag), {}))
		var target := _find(e, map_parties, detachments)
		var lost := 0
		for uid in tg:
			lost += int(tg[uid])
		if int(e.side) == 0:
			lines.append("%s: %s." % [e.label, "straty %d" % lost if lost > 0 else "bez strat"])
		if target.is_empty():
			continue
		if int(e.side) == 1 and won:
			_remove_party(target, map_parties, detachments)
			continue
		var u: Dictionary = target.units
		for uid in tg:
			u[uid] = int(u.get(uid, 0)) - int(tg[uid])
			if int(u[uid]) <= 0:
				u.erase(uid)
		if u.is_empty():
			_remove_party(target, map_parties, detachments)
	if won:
		var f := loot_factor(own_men, allied, loot_share)
		if f < 0.999:
			var loot := int(report.get("loot", 0))
			var fame := int(report.get("fame", 0))
			var nl := int(round(loot * f))
			var nf := int(round(fame * f))
			st.gold = int(st.gold) - (loot - nl)
			st.fame = int(st.fame) - (fame - nf)
			report["loot"] = nl
			report["fame"] = nf
			lines.append("Sojusznicy zabierają część łupów i sławy (twój udział: %d%%)." % int(round(f * 100.0)))
	return lines


static func _find(e: Dictionary, map_parties: Array, detachments: Array) -> Dictionary:
	var list: Array = detachments if String(e.get("source", "")) == "detachment" else map_parties
	for p in list:
		if int(p.get("id", -1)) == int(e.get("ref", -2)):
			return p
	return {}


static func _remove_party(p: Dictionary, map_parties: Array, detachments: Array) -> void:
	map_parties.erase(p)
	detachments.erase(p)

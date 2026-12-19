class_name Trade
extends RefCounted
## Kupiectwo: czysta logika cen towarów. Cena zależy od regionu (tanio tam, gdzie
## produkują, drogo tam, gdzie potrzebują), od "presji" (ile jednostek gracz netto
## kupił w danym mieście; sprzedaż ją obniża, z czasem wraca do zera), sezonu,
## stosunków i upustu. Stan to tylko słownik { towar: presja } na miasto.


static func good(goods_cfg: Dictionary, good_id: String) -> Dictionary:
	for g in goods_cfg.get("goods", []):
		if g.id == good_id:
			return g
	return {}


## Mnożnik regionalny: 'cheap' mnoży przez cheap_mult, 'dear' przez dear_mult.
static func region_mult(goods_cfg: Dictionary, good_id: String, loc: Dictionary) -> float:
	var cfg: Dictionary = goods_cfg.get("config", {})
	var m := 1.0
	for r in goods_cfg.get("rules", []):
		var ok := true
		if r.has("type") and r.type != loc.get("type", ""):
			ok = false
		if r.has("faction") and r.faction != loc.get("faction", ""):
			ok = false
		if r.has("ids") and not (r.ids as Array).has(loc.get("id", "")):
			ok = false
		if not ok:
			continue
		if (r.get("cheap", []) as Array).has(good_id):
			m *= float(cfg.get("cheap_mult", 0.6))
		if (r.get("dear", []) as Array).has(good_id):
			m *= float(cfg.get("dear_mult", 1.5))
	return m


## Cena środkowa jednej sztuki (bez marży kupca) przy danej presji.
static func price(goods_cfg: Dictionary, good_id: String, loc: Dictionary, pressure: float, day: int, raided := false) -> float:
	var cfg: Dictionary = goods_cfg.get("config", {})
	var g := good(goods_cfg, good_id)
	if g.is_empty():
		return 0.0
	var p := float(g.price) * region_mult(goods_cfg, good_id, loc)
	var press := clampf(1.0 + float(cfg.get("pressure_slope", 0.02)) * pressure,
			float(cfg.get("min_mult", 0.35)), float(cfg.get("max_mult", 3.0)))
	p *= press
	# powolne wahania sezonowe, inne dla każdej pary towar-miasto
	var phase := float(hash(good_id + str(loc.get("id", ""))) % 628) / 100.0
	var period := maxf(1.0, float(cfg.get("season_period_days", 23)))
	p *= 1.0 + float(cfg.get("season_amplitude", 0.05)) * sin(TAU * float(day) / period + phase)
	if raided:
		p *= float(cfg.get("raid_price_mult", 1.3))
	return maxf(1.0, p)


## Mnożnik kupca: dobre stosunki i upust z handlu poprawiają ceny po twojej stronie.
static func edge(goods_cfg: Dictionary, relation: int, discount: float) -> float:
	var cfg: Dictionary = goods_cfg.get("config", {})
	# poprawa nie może przekroczyć marży kupca, by nie dało się zarabiać w jednym mieście
	return clampf(float(relation) * float(cfg.get("relation_effect", 0.0006)) + discount, -0.05, float(cfg.get("edge_max", 0.07)))


## Łączny koszt kupna n sztuk (każda następna jest odrobinę droższa).
static func buy_total(goods_cfg: Dictionary, good_id: String, loc: Dictionary, pressure: int, n: int, day: int, relation: int, discount: float, raided := false) -> int:
	var spread := float(goods_cfg.config.get("spread", 0.06))
	var e := edge(goods_cfg, relation, discount)
	var total := 0.0
	for i in n:
		total += ceilf(price(goods_cfg, good_id, loc, pressure + i, day, raided) * (1.0 + spread) * (1.0 - e))
	return int(total)


## Łączny przychód ze sprzedaży n sztuk (każda następna odrobinę taniej).
static func sell_total(goods_cfg: Dictionary, good_id: String, loc: Dictionary, pressure: int, n: int, day: int, relation: int, discount: float, raided := false) -> int:
	var spread := float(goods_cfg.config.get("spread", 0.06))
	var e := edge(goods_cfg, relation, discount)
	var total := 0.0
	for i in n:
		total += floorf(price(goods_cfg, good_id, loc, pressure - i, day, raided) * (1.0 - spread) * (1.0 + e))
	return int(total)


static func capacity(goods_cfg: Dictionary, men: int) -> int:
	var cfg: Dictionary = goods_cfg.get("config", {})
	return int(float(cfg.get("capacity_base", 40)) + float(cfg.get("capacity_per_man", 2.0)) * men)


static func cargo_weight(goods_cfg: Dictionary, cargo: Dictionary) -> int:
	var w := 0
	for id in cargo:
		w += int(good(goods_cfg, id).get("weight", 1)) * int(cargo[id])
	return w


## Ile sztuk towaru jeszcze się zmieści.
static func room_for(goods_cfg: Dictionary, cargo: Dictionary, men: int, good_id: String) -> int:
	var free := capacity(goods_cfg, men) - cargo_weight(goods_cfg, cargo)
	return maxi(0, free / maxi(1, int(good(goods_cfg, good_id).get("weight", 1))))


## Dzienny powrót presji do zera (w stronę równowagi, minimum jeden krok).
static func recover(market: Dictionary, goods_cfg: Dictionary) -> void:
	var cfg: Dictionary = goods_cfg.get("config", {})
	var rate := float(cfg.get("recover_per_day", 0.12))
	var step := int(cfg.get("recover_min_step", 1))
	for lid in market.keys():
		var m: Dictionary = market[lid]
		for gid in m.keys():
			var p := int(m[gid])
			var d := maxi(step, int(ceil(absf(p) * rate)))
			p = p - signi(p) * mini(abs(p), d)
			if p == 0:
				m.erase(gid)
			else:
				m[gid] = p
		if m.is_empty():
			market.erase(lid)

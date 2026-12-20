class_name Horses
extends RefCounted
## Konie jako ekwipunek: mnożnik szybkości (mapa i galop), kolor maści, utrata konia po bitwie.
## Dane w data/items.json (miejsce "horse", pola speed_mult, charge, stamina, coat; horse_loss).


static func mount(hero: Dictionary, items: Dictionary) -> Dictionary:
	return Hero.equipped(hero, "horse", items)


## Mnożnik szybkości marszu na mapie i w galopie (1.0 bez konia: pieszo wolniej).
static func speed_mult(hero: Dictionary, items: Dictionary, on_foot_mult := 0.7) -> float:
	var m := mount(hero, items)
	if m.is_empty():
		return on_foot_mult
	return float(m.get("speed_mult", 1.0))


static func coat(hero: Dictionary, items: Dictionary, fallback := Color("e8e4dc")) -> Color:
	var m := mount(hero, items)
	if m.is_empty() or not m.has("coat"):
		return fallback
	return Color(String(m.coat))


## Czy przegrany bohater zrzucony z konia traci wierzchowca. Wygrana: koń odnaleziony.
static func roll_loss(unhorsed: bool, won: bool, cfg: Dictionary, rng: RandomNumberGenerator) -> bool:
	if not unhorsed or (won and bool(cfg.get("recover_on_win", true))):
		return false
	return rng.randf() < float(cfg.get("chance_lost", 0.6))


## Zdejmuje konia z bohatera; zwraca jego nazwę albo "".
static func lose(hero: Dictionary, items: Dictionary) -> String:
	var m := mount(hero, items)
	if m.is_empty():
		return ""
	hero.equipment["horse"] = ""
	return String(m.name)


static func stat_text(it: Dictionary) -> String:
	var parts := []
	if float(it.get("speed_mult", 1.0)) != 1.0:
		parts.append("tempo %+d%%" % int(round((float(it.speed_mult) - 1.0) * 100)))
	if float(it.get("charge", 0)) != 0.0:
		parts.append("szarża +%d" % int(it.charge))
	if float(it.get("stamina", 1.0)) != 1.0:
		parts.append("wytrzymałość %.1f" % float(it.stamina))
	return ", ".join(parts)

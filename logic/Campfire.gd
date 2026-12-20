class_name Campfire
extends RefCounted
## Towarzysze z charakterem: lojalność, sceny przy ognisku, kłótnie, osobiste zadania,
## dramatyczne rany i śmierć. Czysta logika na słowniku `story` (zapis w GameState.companion_story).
## Dane: data/campfire.json (sceny, progi) oraz data/companions.json (recruit, quest, drama, squad_perk).
##
## story = { loyalty: {id: int}, seen: [id sceny], quest: {id: {step, prog}}, boost: {id: {stat: wartość}},
##           pending: [ {kind, ...} ], last_scene_day: int }


static func default_story() -> Dictionary:
	return { "loyalty": {}, "seen": [], "quest": {}, "boost": {}, "pending": [], "last_scene_day": -99 }


## Wczytuje zapis (brakujące klucze dostają wartości domyślne; liczby po JSON wracają jako float).
static func from_dict(d: Dictionary) -> Dictionary:
	var s := default_story()
	for k in d.get("loyalty", {}):
		s.loyalty[k] = int(d.loyalty[k])
	s.seen = Array(d.get("seen", []))
	for k in d.get("quest", {}):
		var q: Dictionary = d.quest[k]
		s.quest[k] = { "step": int(q.get("step", 0)), "prog": int(q.get("prog", 0)) }
	for k in d.get("boost", {}):
		var b := {}
		for st in d.boost[k]:
			b[st] = float(d.boost[k][st])
		s.boost[k] = b
	s.pending = Array(d.get("pending", [])).duplicate(true)
	s.last_scene_day = int(d.get("last_scene_day", -99))
	return s


# --- lojalność ---

static func loyalty(story: Dictionary, id: String, cfg: Dictionary) -> int:
	return int(story.get("loyalty", {}).get(id, int(cfg.get("loyalty_start", 50))))


static func shift(story: Dictionary, id: String, delta: int, cfg: Dictionary) -> int:
	var v := clampi(loyalty(story, id, cfg) + delta, 0, int(cfg.get("loyalty_max", 100)))
	story.loyalty[id] = v
	return v


## Mnożnik specjalnej zdolności w bitwie zależny od lojalności (wierni walczą lepiej).
static func perk_scale(loy: int, cfg: Dictionary) -> float:
	var f := 1.0 + float(loy - int(cfg.get("loyalty_start", 50))) * float(cfg.get("perk_scale_per_loyalty", 0.006))
	return clampf(f, float(cfg.get("perk_scale_min", 0.7)), float(cfg.get("perk_scale_max", 1.3)))


## Nazwa poziomu lojalności do pokazania graczowi.
static func loyalty_label(loy: int) -> String:
	if loy >= 80:
		return "oddany"
	if loy >= 60:
		return "wierny"
	if loy >= 35:
		return "lojalny"
	if loy >= 20:
		return "chłodny"
	return "na krawędzi odejścia"


## Towarzysze, którzy odchodzą, bo lojalność spadła poniżej progu.
static func leavers(story: Dictionary, hired: Array, cfg: Dictionary) -> Array:
	var out := []
	for id in hired:
		if story.get("loyalty", {}).has(id) and loyalty(story, id, cfg) <= int(cfg.get("loyalty_leave_at", 8)):
			out.append(id)
	return out


# --- zatrudnienie i scena rekrutacji ---

## Ustawia lojalność startową i kolejkuje scenę rekrutacji (jeśli towarzysz ma blok "recruit").
static func on_hired(story: Dictionary, id: String, cd: Dictionary, cfg: Dictionary) -> void:
	story.loyalty[id] = int(cfg.get("loyalty_start", 50))
	if cd.has("recruit"):
		story.pending.append({ "kind": "recruit", "id": id })
	elif cd.has("quest") and not story.quest.has(id):
		story.quest[id] = { "step": 0, "prog": 0 }
		story.pending.append({ "kind": "quest_start", "id": id })


## Wybór w scenie rekrutacji: zmienia lojalność i uruchamia zadanie osobiste.
static func apply_recruit_choice(story: Dictionary, id: String, cd: Dictionary, idx: int, cfg: Dictionary) -> Dictionary:
	var chs: Array = cd.get("recruit", {}).get("choices", [])
	var ch: Dictionary = chs[clampi(idx, 0, maxi(0, chs.size() - 1))] if not chs.is_empty() else {}
	shift(story, id, int(ch.get("loyalty", 0)), cfg)
	if cd.has("quest") and not story.quest.has(id):
		story.quest[id] = { "step": 0, "prog": 0 }
		story.pending.append({ "kind": "quest_start", "id": id })
	return { "text": String(ch.get("result", "")), "gold": int(ch.get("gold", 0)) }


# --- sceny przy ognisku ---

static func eligible(scene: Dictionary, hired: Array, injured: Dictionary, story: Dictionary, cfg: Dictionary) -> bool:
	if scene.get("once", false) and story.get("seen", []).has(scene.id):
		return false
	var who: Array = scene.get("who", [])
	if who.is_empty():
		return false
	for id in who:
		if not hired.has(id) or injured.has(id):
			return false
	var l := loyalty(story, String(who[0]), cfg)
	if scene.has("min_loyalty") and l < int(scene.min_loyalty):
		return false
	if scene.has("max_loyalty") and l > int(scene.max_loyalty):
		return false
	return true


## Wybiera scenę na dzisiejszy wieczór (albo {}). Kłótnie mają pierwszeństwo, gdy warunki spełnione.
static func pick_scene(scenes: Array, hired: Array, injured: Dictionary, story: Dictionary, day: int, cfg: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	if day - int(story.get("last_scene_day", -99)) < int(cfg.get("scene_min_gap_days", 2)):
		return {}
	if rng.randf() >= float(cfg.get("scene_chance_per_day", 0.28)):
		return {}
	var quarrels := []
	var normal := []
	for sc in scenes:
		if eligible(sc, hired, injured, story, cfg):
			(quarrels if sc.get("quarrel", false) else normal).append(sc)
	var pool := quarrels if (not quarrels.is_empty() and rng.randf() < 0.5) else (normal if not normal.is_empty() else quarrels)
	if pool.is_empty():
		return {}
	return pool[rng.randi_range(0, pool.size() - 1)]


## Stosuje wybór w scenie. Zwraca { text, gold, morale, leave: [id], changes: {id: delta} }.
static func apply_choice(story: Dictionary, scene: Dictionary, idx: int, cfg: Dictionary) -> Dictionary:
	var chs: Array = scene.get("choices", [])
	var out := { "text": "", "gold": 0, "morale": 0, "leave": [], "changes": {} }
	if chs.is_empty():
		return out
	var ch: Dictionary = chs[clampi(idx, 0, chs.size() - 1)]
	for id in ch.get("loyalty", {}):
		var before := loyalty(story, id, cfg)
		var after := shift(story, id, int(ch.loyalty[id]), cfg)
		out.changes[id] = after - before
	out.text = String(ch.get("result", ""))
	out.gold = int(ch.get("gold", 0))
	out.morale = int(ch.get("morale", 0))
	var lb: Dictionary = ch.get("leave_if_below", {})
	for id in lb:
		if loyalty(story, id, cfg) <= int(lb[id]):
			out.leave.append(id)
	if scene.get("once", false) and not story.seen.has(scene.id):
		story.seen.append(scene.id)
	return out


## Dzienny krok: zwraca { leave: [id] }; może dołożyć scenę do kolejki.
static func day_tick(story: Dictionary, hired: Array, injured: Dictionary, scenes: Array, day: int, cfg: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var out := { "leave": leavers(story, hired, cfg) }
	if not story.pending.is_empty():
		return out
	var sc := pick_scene(scenes, hired, injured, story, day, cfg, rng)
	if not sc.is_empty():
		story.pending.append({ "kind": "camp", "scene": sc.id })
		story.last_scene_day = day
	return out


static func scene_by_id(scenes: Array, id: String) -> Dictionary:
	for sc in scenes:
		if sc.id == id:
			return sc
	return {}


# --- zadania osobiste ---

## Bieżący krok zadania towarzysza ({} gdy brak albo ukończone).
static func quest_step(story: Dictionary, id: String, cd: Dictionary) -> Dictionary:
	var steps: Array = cd.get("quest", [])
	var q: Dictionary = story.get("quest", {}).get(id, {})
	if q.is_empty():
		return {}
	var i := int(q.get("step", 0))
	if i >= steps.size():
		return {}
	return steps[i]


static func quest_done(story: Dictionary, id: String, cd: Dictionary) -> bool:
	var q: Dictionary = story.get("quest", {}).get(id, {})
	return not q.is_empty() and int(q.get("step", 0)) >= cd.get("quest", []).size()


## Domyka bieżący krok, przechodzi do następnego. Zwraca { title, done, reward, finished }.
static func complete_step(story: Dictionary, id: String, cd: Dictionary, cfg: Dictionary) -> Dictionary:
	var st := quest_step(story, id, cd)
	if st.is_empty():
		return {}
	var q: Dictionary = story.quest[id]
	q["step"] = int(q.step) + 1
	q["prog"] = 0
	var rw: Dictionary = st.get("reward", {})
	if rw.has("loyalty"):
		shift(story, id, int(rw.loyalty), cfg)
	if rw.has("boost"):
		var b: Dictionary = story.boost.get(id, {})
		for k in rw.boost:
			b[k] = float(b.get(k, 0.0)) + float(rw.boost[k])
		story.boost[id] = b
	return { "title": String(st.get("title", "")), "done": String(st.get("done", "")), "reward": rw,
		"finished": int(q.step) >= cd.get("quest", []).size() }


## Wejście do miasta: czy bieżący krok "visit" tego towarzysza jest spełniony? Zwraca wynik complete_step albo {}.
static func on_visit(story: Dictionary, hired: Array, injured: Dictionary, cdata: Dictionary, loc: String, cfg: Dictionary) -> Dictionary:
	for id in hired:
		if injured.has(id) or not cdata.has(id):
			continue
		var st := quest_step(story, id, cdata[id])
		if st.get("kind", "") == "visit" and String(st.get("loc", "")) == loc:
			var r := complete_step(story, id, cdata[id], cfg)
			r["id"] = id
			return r
	return {}


## Wygrana bitwa: zwiększa postęp kroków "win". Zwraca listę wyników complete_step (z "id").
static func on_win(story: Dictionary, hired: Array, injured: Dictionary, cdata: Dictionary, cfg: Dictionary) -> Array:
	var out := []
	for id in hired:
		if injured.has(id) or not cdata.has(id):
			continue
		var st := quest_step(story, id, cdata[id])
		if st.get("kind", "") != "win":
			continue
		var q: Dictionary = story.quest[id]
		q["prog"] = int(q.get("prog", 0)) + 1
		if int(q.prog) >= int(st.get("count", 1)):
			var r := complete_step(story, id, cdata[id], cfg)
			r["id"] = id
			out.append(r)
	return out


## Krótki opis bieżącego celu (do karty postaci); "" gdy brak.
static func quest_line(story: Dictionary, id: String, cd: Dictionary, locations: Dictionary) -> String:
	var st := quest_step(story, id, cd)
	if st.is_empty():
		return "Osobista sprawa zakończona." if quest_done(story, id, cd) else ""
	if st.kind == "visit":
		return "%s: jedź do %s." % [st.get("title", ""), locations.get(st.get("loc", ""), {}).get("name", "?")]
	var q: Dictionary = story.get("quest", {}).get(id, {})
	return "%s: wygraj bitwy (%d/%d)." % [st.get("title", ""), int(q.get("prog", 0)), int(st.get("count", 1))]


# --- bitwa: specjalna zdolność dowódcy ---

## Zdolność oddziału, gdy towarzysz nim dowodzi, skalowana lojalnością. Pusty słownik, gdy brak.
## Klucze: attack_mult, defense_mult, speed_mult, morale (dodatek do morale oddziału).
static func squad_perk(cd: Dictionary, loy: int, cfg: Dictionary) -> Dictionary:
	var p: Dictionary = cd.get("squad_perk", {})
	if p.is_empty():
		return {}
	var f := perk_scale(loy, cfg)
	var out := { "name": String(p.get("name", "")) }
	for k in ["attack_mult", "defense_mult", "speed_mult"]:
		if p.has(k):
			out[k] = 1.0 + (float(p[k]) - 1.0) * f
	if p.has("morale"):
		out["morale"] = float(p.morale) * f
	return out


## Dodaje do statystyk towarzysza premie z ukończonych zadań osobistych.
static func apply_boost(cd: Dictionary, boost: Dictionary) -> Dictionary:
	var out := cd.duplicate()
	for k in boost:
		if out.has(k):
			out[k] = float(out[k]) + float(boost[k])
	return out


# --- dramat po bitwie ---

## Los poległego towarzysza: { kind: "death"/"wound"/"", title, text }. Rzadkie (cfg.drama.chance_down).
## Śmierć możliwa tylko przy włączonej opcji permadeath; bez niej scena to ciężka rana.
static func drama_roll(id: String, cd: Dictionary, cfg: Dictionary, permadeath: bool, rng: RandomNumberGenerator) -> Dictionary:
	var dr: Dictionary = cfg.get("drama", {})
	if rng.randf() >= float(dr.get("chance_down", 0.14)):
		return { "kind": "" }
	var own: Dictionary = cd.get("drama", {})
	var def: Dictionary = dr.get("default", {})
	var nm := String(cd.get("name", id))
	var die := permadeath and rng.randf() < float(dr.get("death_share", 0.5))
	if die:
		return { "kind": "death", "title": String(own.get("death_title", def.get("death_title", "Poległ towarzysz"))),
			"text": String(own.get("death", String(def.get("death", "%s poległ.")) % nm)) }
	return { "kind": "wound", "title": String(own.get("wound_title", def.get("wound_title", "Ciężka rana"))),
		"text": String(own.get("wound", String(def.get("wound", "%s jest ciężko ranny.")) % nm)) }

extends SceneTree
## Pomiar kosztu kroku symulacji: 250 na 250, 60 s czasu bitwy przy 30 Hz, bez grafiki.
## godot --headless --path . -s tools/bench_sim.gd [-- liczba_na_strone]
## Wypisuje średni i p95 czas kroku (ms) oraz maksimum.

const IDS_P := ["czeladz", "piechota_lanowa", "muszkieter", "pacholek", "pancerny", "husarz"]
const IDS_E := ["czern", "molojec", "kozak_rejestrowy", "jezdziec_kozacki", "ordyniec", "lucznik_konny", "rozbojnik", "hajdamaka"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var per_side := int(args[0]) if args.size() > 0 else 250
	root.get_node("DataDB").load_all()
	var db = root.get_node("DataDB")
	var cfg: Dictionary = db.battle.duplicate(true)
	cfg.max_per_side = maxi(int(cfg.max_per_side), per_side)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var sim := BattleSim.new()
	sim.setup(_army(IDS_P, per_side), _army(IDS_E, per_side), db.units, cfg, rng, 70, true, _obstacles())
	sim.hero.hp = 1e9   # bohater nie ginie, żeby pomiar trwał całe 60 s
	sim.hero.max_hp = 1e9
	sim.start_battle()
	var samples: Array = []
	var dt := 1.0 / 30.0
	var n := int(60.0 / dt)
	var t0 := Time.get_ticks_usec()
	for i in n:
		sim.hero_input = Vector2(0, -1) if i % 120 < 60 else Vector2(1, 0)
		var a := Time.get_ticks_usec()
		sim.step(dt)
		samples.append((Time.get_ticks_usec() - a) / 1000.0)
		sim.events.clear()
		if sim.result != "":
			break
	samples.sort()
	var sum := 0.0
	for s in samples:
		sum += s
	var p95: float = samples[int(samples.size() * 0.95)]
	var cnt := sim.counts(0)
	var cnt2 := sim.counts(1)
	print("BENCH units=%d squads=%d steps=%d result='%s' alive=%d/%d vs %d/%d" % [sim.units.size(), sim.squads.size(), samples.size(), sim.result, cnt.x, cnt.y, cnt2.x, cnt2.y])
	print("BENCH avg=%.2f ms  p95=%.2f ms  max=%.2f ms  total=%.1f s" % [sum / samples.size(), p95, samples[samples.size() - 1], (Time.get_ticks_usec() - t0) / 1e6])
	quit()


func _army(ids: Array, total: int) -> Dictionary:
	var out := {}
	var left := total
	for i in ids.size():
		var n := left if i == ids.size() - 1 else int(total / float(ids.size()))
		out[ids[i]] = n
		left -= n
	return out


func _obstacles() -> Array:
	var pts := []
	var x := -95.0
	while x <= 95.0:
		pts.append(Vector2(x, sin(x * 0.06) * 2.5))
		x += 3.0
	return [
		{ "pos": Vector2(0, 0), "r": 2.6, "kind": "river", "pts": pts },
		{ "pos": Vector2(0, 0), "r": 5.0, "kind": "ford" },
		{ "pos": Vector2(-30, -15), "r": 9.0, "kind": "forest" },
		{ "pos": Vector2(25, 18), "r": 8.0, "kind": "hill" },
		{ "pos": Vector2(10, -8), "r": 1.5, "kind": "hut" },
		{ "pos": Vector2(-12, 12), "r": 1.5, "kind": "hut" },
	]

extends SceneTree
## Ile znaczy bohater w bitwie: ten sam bot bez zasłony, z leniwą zasłoną i z dobrym parowaniem.
## godot --headless --path . -s tools/hero_balance.gd [-- bez|leniwie|dobrze]

func _initialize() -> void:
	root.get_node("DataDB").load_all()
	_run.call_deferred()


func _run() -> void:
	var db = root.get_node("DataDB")
	var a := OS.get_cmdline_user_args()      # opcjonalnie: tryb
	for foe in ["kozak_zaporoski"]:
		if db.get_unit(foe).is_empty():
			continue
		for mode in (Array(a) if a.size() > 0 else ["bez", "leniwie", "dobrze"]):
			var win := 0
			var down := 0
			var kills := 0
			var streak := 0
			var par := 0
			var t := 0.0
			var n := 5
			for sd in n:
				var sim = load("res://logic/BattleSim.gd").new()   # bez typu: autoloady muszą być gotowe wcześniej
				var rng := RandomNumberGenerator.new()
				rng.seed = 100 + sd
				sim.setup({ "pancerny": 6, "piechota_lanowa": 10 }, { foe: 24 }, db.units, db.battle, rng, 70, true)
				sim.start_battle()
				sim.set_order("all", "charge")
				sim.hero_manual_aim = true
				while sim.result == "" and sim.time < 180.0:
					_bot(sim, mode)
					sim.step(0.05)
					sim.events.clear()
				var r: Dictionary = sim.summary()
				win += int(r.won)
				down += int(r.hero_down)
				kills += int(r.hero_kills)
				streak += int(r.hero_streak)
				par += sim.duelist.parries
				t += sim.time
			print("%s %s: wygrane %d/%d, bohater padł %d, zabici %.1f, seria %.1f, parowania %.1f, czas %.0f s" % [foe, mode, win, n, down, float(kills) / n, float(streak) / n, float(par) / n, t / n])
	quit()


func _bot(sim, mode: String) -> void:
	var h = sim.hero
	if h == null or not h.alive():
		return
	var best = null
	var bd := INF
	for u in sim.units:
		if u.side == 1 and u.alive() and u.state != "flee":
			var d: float = u.pos.distance_to(h.pos)
			if d < bd:
				bd = d
				best = u
	if best == null:
		return
	var to: Vector2 = best.pos - h.pos
	sim.hero_aim_dir = to.normalized()
	sim.hero_input = to.normalized() if bd > 2.2 else Vector2.ZERO
	var du = sim.duelist
	var soon := 9.0
	for i in du.incoming:
		soon = minf(soon, float(i.t))
	var lim := 0.0 if mode == "bez" else (0.5 if mode == "leniwie" else 0.2)
	if soon < lim and du.riposte_t <= 0.0:
		du.set_block(true)
		return
	du.set_block(false)
	if bd < 3.4:
		sim.hero_swing("left" if randi() % 2 == 0 else "right")

extends SceneTree
## Szybka symulacja inwazji orków bez sceny: przewija dni, sam przesuwa armie do celów i woła krok wojny.
## godot --headless --path . -s tools/sim_orcs.gd -- [dni] [ziarno]

func _initialize() -> void:
	var db = root.get_node("DataDB")
	db.load_all()
	var gs = root.get_node("GameState")
	gs.new_game()
	var args := OS.get_cmdline_user_args()
	var days: int = int(args[0]) if args.size() > 0 else 90
	gs.rng.seed = int(args[1]) if args.size() > 1 else 7
	var speed: float = float(db.battle.map_parties.speed_units_per_hour) * float(db.chronicle.war.get("speed_mult", 0.55))
	var Orcs_ = load("res://logic/Orcs.gd")
	var milestones := [30, 45, 60, 75, 90, 120]
	var hours := 0
	while gs.day < days:
		gs.advance_time(1.0)
		hours += 1
		for a in gs.map_parties:
			if a.get("army", false) and a.get("state", "") == "march":
				var goal: Dictionary = db.get_location(String(a.goal))
				var to := Vector2(float(goal.x), float(goal.z)) - Vector2(float(a.x), float(a.z))
				var step := minf(speed, to.length())
				if to.length() > 0.01:
					var mv := to.normalized() * step
					a.x = float(a.x) + mv.x
					a.z = float(a.z) + mv.y
		gs.war_step(1.0)
		if hours % 24 == 0 and milestones.has(gs.day):
			var held: Array = Orcs_.conquered(gs)
			print("dzień %d: miejsca zdobyte przez orków: %d %s | armie orków: %d" % [gs.day, held.size(), held, Orcs_.armies_of(gs)])
	var cap: Array = []
	for id in db.locations:
		if gs.location_faction(id) == "orkowie":
			cap.append(id)
	print("KONIEC dzień %d: miejsca orków łącznie: %s" % [gs.day, cap])
	quit(0)

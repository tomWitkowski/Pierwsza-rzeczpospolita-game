extends SceneTree
## Pomiar wydajności rysowania postaci: ok. 500 żołnierzy obu stron w BattleView,
## bez pełnej symulacji (pozycje ruszane prostym losowym marszem).
## Wypisuje średni czas klatki, czas BattleView.update (CPU), liczbę narysowanych
## instancji bliskich i dalekich oraz szacunek trójkątów dla dwóch kamer:
## "nisko" (jak za bohaterem) i "góra" (widok dowódcy, wszyscy w kadrze).
## godot --path . --rendering-driver opengl3 -s tools/bench_units.gd -- [liczba_jednostek] [klatki]
## Pod xvfb (render programowy) liczą się wartości względne (stare vs nowe modele).

const COLORS := [[Color("b8202e"), Color("f0ece0")], [Color("2c5aa0"), Color("e0c030")]]

var view: BattleView
var cam: Camera3D
var sim: BattleSim
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var n: int = int(args[0]) if args.size() > 0 else 500
	var frames: int = int(args[1]) if args.size() > 1 else 90
	root.theme = UiTheme.shared()
	root.get_node("DataDB").load_all()
	var db = root.get_node("DataDB")
	rng.seed = 7
	var cfg: Dictionary = db.battle.duplicate(true)
	cfg.max_per_side = n / 2
	var half := n / 2
	var mine := { "husarz": int(half * 0.1), "pancerny": int(half * 0.14), "pacholek": int(half * 0.1),
		"piechota_lanowa": int(half * 0.28), "muszkieter": int(half * 0.28), "czeladz": int(half * 0.1) }
	var theirs := { "jezdziec_kozacki": int(half * 0.16), "czern": int(half * 0.24), "molojec": int(half * 0.2),
		"kozak_rejestrowy": int(half * 0.2), "ordyniec": int(half * 0.1), "lucznik_konny": int(half * 0.1) }
	sim = BattleSim.new()
	sim.setup(mine, theirs, db.units, cfg, rng, 70, true)
	sim.phase = "battle"
	# rozrzuć wszystkich po polu: dwie fale naprzeciw siebie
	for u in sim.units:
		u.pos = Vector2(rng.randf_range(-sim.half_w * 0.8, sim.half_w * 0.8), rng.randf_range(-sim.half_d * 0.8, sim.half_d * 0.8))
		u.facing = rng.randf() * TAU
		u.state = "move"
	view = BattleView.new()
	root.add_child(view)
	cam = Camera3D.new()
	cam.fov = 50.0
	cam.far = 500.0
	root.add_child(cam)
	cam.current = true
	view.camera = cam
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(30), 0)
	root.add_child(sun)
	view.build(sim, COLORS)
	print("jednostek: %d" % sim.units.size())
	_run.call_deferred(frames)


func _tris_estimate() -> Vector2i:
	var tn := 0
	var tf := 0
	if not ("drawn_near" in view):
		# stary widok: siatki ciał i broni, wszystko zawsze rysowane
		for key in view._groups:
			var g: Dictionary = view._groups[key]
			tn += UnitLod.triangles(g.mesh) * g.units.size()
		return Vector2i(tn, 0)
	for key in view._groups:
		var g: Dictionary = view._groups[key]
		if not g.has("far_mesh"):
			continue
		tn += UnitLod.triangles(g.mesh) * (g.mm.visible_instance_count)
		tf += UnitLod.triangles(g.far_mesh) * (g.mm_far.visible_instance_count)
	return Vector2i(tn, tf)


func _step(dt: float) -> void:
	for u in sim.units:
		if u.state != "move":
			continue
		var dir := Vector2(sin(u.facing), cos(u.facing))
		u.vel = dir * u.speed * 0.7
		u.pos += u.vel * dt
		u.walk += dt * 7.0
		if absf(u.pos.x) > sim.half_w * 0.9 or absf(u.pos.y) > sim.half_d * 0.9:
			u.facing += PI
		if rng.randf() < 0.01:
			u.facing += rng.randf_range(-1.0, 1.0)
		if rng.randf() < 0.002:
			u.swing_t = 0.0
		u.swing_t += dt
		u.hit_t += dt
		u.shot_t += dt


func _scenario(label: String, pos: Vector3, look: Vector3, frames: int) -> void:
	cam.position = pos
	cam.look_at(look, Vector3.UP)
	for i in 10:
		_step(1.0 / 30.0)
		view.update(1.0 / 30.0)
		await process_frame
	var t_total := 0.0
	var t_update := 0.0
	var near := 0
	var far := 0
	var tris := Vector2i.ZERO
	for i in frames:
		_step(1.0 / 30.0)
		var t0 := Time.get_ticks_usec()
		view.update(1.0 / 30.0)
		t_update += float(Time.get_ticks_usec() - t0)
		if "drawn_near" in view:
			near += view.drawn_near
			far += view.drawn_far
		tris += _tris_estimate()
		var f0 := Time.get_ticks_usec()
		await process_frame
		t_total += float(Time.get_ticks_usec() - f0)
	var drawn := "bliskich %.0f, dalekich %.0f" % [near / float(frames), far / float(frames)] if "drawn_near" in view else "wszystkie %d (stary widok)" % sim.units.size()
	print("[%s] update %.2f ms, klatka (render+update) %.1f ms, narysowane: %s, trójkąty ~%d tys. (blisko %d tys. + daleko %d tys.)" % [
		label, t_update / frames / 1000.0, t_total / frames / 1000.0, drawn,
		(tris.x + tris.y) / frames / 1000, tris.x / frames / 1000, tris.y / frames / 1000])


func _run(frames: int) -> void:
	await process_frame
	var c := Vector3(0, 0, 10)
	await _scenario("nisko, w tłumie", c + Vector3(0, 6, 14), c + Vector3(0, 1, -4), frames)
	await _scenario("nisko, z boku", Vector3(-50, 7, 0), Vector3(0, 1, 0), frames)
	await _scenario("góra, wszyscy w kadrze", Vector3(0, 95, 60), Vector3(0, 0, 0), frames)
	if "drawn_near" in view:
		print("trójkąty: siatka bliska/daleka mają średnio %d / %d na jednostkę" % [
			_avg_tris(false), _avg_tris(true)])
	quit()


func _avg_tris(far: bool) -> int:
	var sum := 0
	var cnt := 0
	for key in view._groups:
		var g: Dictionary = view._groups[key]
		if not g.has("far_mesh"):
			continue
		sum += UnitLod.triangles(g.far_mesh if far else g.mesh) * g.units.size()
		cnt += g.units.size()
	return sum / maxi(cnt, 1)

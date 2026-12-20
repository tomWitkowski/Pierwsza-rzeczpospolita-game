extends SceneTree
## Zrzuty z bliska (2-6 m, kąt trzeciej osoby): bohater (chody, bronie, animacje)
## i jednostki wszystkich frakcji w siatce bliskiej, plus pomiar trójkątów.
## godot --path . --rendering-driver opengl3 -s tools/smoke_closeup.gd -- katalog_zrzutów

var out := ""
var cam: Camera3D
var hero: HeroModel


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else ""
	root.get_node("DataDB").load_all()
	cam = Camera3D.new()
	cam.fov = 55.0
	cam.current = true
	root.add_child(cam)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-42, 35, 0)
	l.light_color = Color("fff0d4")
	l.shadow_enabled = true
	root.add_child(l)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("a8c4e0")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.58, 0.6, 0.62)
	we.environment = env
	root.add_child(we)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("7c9a58")
	ground.material_override = gm
	root.add_child(ground)
	_run.call_deferred()


func _shot(name: String, frames := 4) -> void:
	for i in frames:
		await process_frame
	if out != "":
		root.get_texture().get_image().save_png(out.path_join(name + ".png"))


func _look(from: Vector3, at: Vector3) -> void:
	cam.position = from
	cam.look_at(at)


func _hero_at(pos: Vector3, yaw: float) -> void:
	hero.position = pos
	hero.rotation.y = yaw


func _run() -> void:
	hero = HeroModel.new()
	root.add_child(hero)
	await process_frame
	# --- bohater ---
	hero.set_weapon("sabre")
	hero.advance(0.01)
	_look(Vector3(-2.6, 2.4, -4.2), Vector3(0, 1.5, 0))
	await _shot("h_idle_back")
	_look(Vector3(3.6, 1.8, 4.0), Vector3(0, 1.5, 0))
	await _shot("h_idle_front")
	hero.set_speed(1.0)
	for i in 14:
		hero.advance(0.05)
	_look(Vector3(-3.0, 2.2, -2.6), Vector3(0, 1.4, 0.6))
	await _shot("h_gallop")
	hero.set_speed(0.4)
	for i in 12:
		hero.advance(0.05)
	_look(Vector3(4.0, 1.6, 0.5), Vector3(0, 1.5, 0))
	await _shot("h_trot_side")
	hero.set_speed(0.0)
	hero.set_weapon("lance")
	hero.play("couch")
	hero.advance(0.5)
	_look(Vector3(-4.5, 2.0, -1.0), Vector3(0, 1.6, 1.0))
	await _shot("h_lance_couch")
	hero.play("")
	hero.set_weapon("sabre")
	hero.play("swing_left")
	hero.advance(0.22)
	_look(Vector3(-2.8, 2.5, -3.4), Vector3(0, 1.6, 0))
	await _shot("h_swing_wind")
	hero.advance(0.14)
	await _shot("h_swing_cut")
	hero.set_weapon("musket")
	hero.play("shoot")
	hero.advance(0.09)
	_look(Vector3(3.0, 2.4, -3.0), Vector3(0, 1.6, 0.8))
	await _shot("h_musket")
	hero.set_weapon("pistol")
	hero.play("")
	hero.advance(0.1)
	await _shot("h_pistol")
	hero.set_weapon("bow")
	hero.advance(0.1)
	await _shot("h_bow")
	hero.set_weapon("sabre")
	hero.play("fall")
	hero.advance(1.2)
	_look(Vector3(-4.0, 2.4, -3.5), Vector3(0.5, 0.8, 0))
	await _shot("h_fall")
	hero.reset()
	hero.play("")
	hero.set_mounted(false)
	hero.advance(0.1)
	_look(Vector3(-2.2, 1.7, -3.0), Vector3(0, 1.1, 0))
	await _shot("h_foot")
	hero.queue_free()
	await process_frame
	# --- jednostki ---
	var db = root.get_node("DataDB")
	var groups := {
		"rp": ["husarz", "pancerny", "piechota_lanowa", "muszkieter"],
		"kozacy": ["kozak_rejestrowy", "jezdziec_kozacki", "czern", "molojec"],
		"tatarzy": ["ordyniec", "lucznik_konny", "mirza", "nogaj"],
		"inni": ["strzelec", "bojar_konny", "rozbojnik", "czeladz"],
	}
	var cols := {
		"rp": [Color("b8202e"), Color("f0ece0")], "kozacy": [Color("2c5aa0"), Color("e0c030")],
		"tatarzy": [Color("5a7a3a"), Color("c8a46a")], "inni": [Color("6a4a30"), Color("8a8a60")],
	}
	var tris := {}
	var nodes: Array = []
	for g in groups:
		for n in nodes:
			n.queue_free()
		nodes.clear()
		var ids: Array = groups[g]
		for i in ids.size():
			var uid: String = ids[i]
			var mounted := bool(db.units.get(uid, {}).get("mounted", false))
			var cc: Array = cols[g]
			for lod in 2:
				var mesh := UnitModels.body(uid, mounted, cc[0], cc[1], i % 2, lod)
				tris["%s/%d" % [uid, lod]] = UnitLod.triangles(mesh)
				if lod == 1:
					continue
				var m := MultiMesh.new()
				m.transform_format = MultiMesh.TRANSFORM_3D
				m.use_custom_data = true
				m.use_colors = true
				m.mesh = mesh
				m.instance_count = 1
				var wk: String = UnitModels.look(uid)[1]
				var ang := 0.35
				if wk == "musket" or wk == "bow":
					ang = 0.0
				elif wk == "lance":
					ang = 0.06
				m.set_instance_custom_data(0, UnitLod.custom(0.8, 0.0, 0.0, ang, 0.0, i % 7, 1.0, false))
				m.set_instance_color(0, Color.WHITE)
				m.set_instance_transform(0, Transform3D(Basis(Vector3.UP, 0.5 - i * 0.2), Vector3(i * 2.6 - 3.9, 0, 0)))
				var mi := MultiMeshInstance3D.new()
				mi.multimesh = m
				mi.material_override = UnitModels.material()
				root.add_child(mi)
				nodes.append(mi)
		_look(Vector3(-0.5, 2.6, 6.8), Vector3(-0.5, 1.2, 0))
		await _shot("u_%s" % g)
		_look(Vector3(-4.6, 1.9, 3.4), Vector3(-3.9, 1.5, 0))
		await _shot("u_%s_a" % g)
		_look(Vector3(3.0, 1.9, 3.6), Vector3(2.4, 1.5, 0))
		await _shot("u_%s_b" % g)
	var keys := tris.keys()
	keys.sort()
	for k in keys:
		print("TRIS %s %d" % [k, tris[k]])
	quit()

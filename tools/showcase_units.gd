extends SceneTree
## Zrzut ekranu: szereg wszystkich ludzkich jednostek (siatka bliska, z tyłu daleka).
## godot --path . -s tools/showcase_units.gd -- /ścieżka/zrzut.png [bliska|daleka|dwa] [od] [ile]
## Bez "od"/"ile" rysuje wszystkich w kilku rzędach; z nimi jeden rząd z bliska.

var out := "showcase_units.png"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var mode: String = args[1] if args.size() > 1 else "dwa"
	var first: int = int(args[2]) if args.size() > 2 else -1
	var count: int = int(args[3]) if args.size() > 3 else 6
	var close := first >= 0
	root.get_node("DataDB").load_all()
	var db = root.get_node("DataDB")
	var ids := []
	for uid in db.units:
		if not MonsterModels.is_monster(uid):
			ids.append(uid)
	if close:
		ids = ids.slice(first, first + count)
	var cam := Camera3D.new()
	root.add_child(cam)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-48, 30, 0)
	l.light_color = Color("ffeccc")
	root.add_child(l)
	var per_row := count if close else 8
	var rows := ceili(float(ids.size()) / per_row)
	for i in ids.size():
		var uid: String = ids[i]
		var mounted: bool = bool(db.units[uid].get("mounted", false))
		var col := [Color("b8202e"), Color("f0ece0")] if i % 2 == 0 else [Color("2c5aa0"), Color("e0c030")]
		var row := i / per_row
		var x := (i % per_row) * (3.4 if not close else 3.4)
		for lod in 2:
			if (lod == 0 and mode == "daleka") or (lod == 1 and mode == "bliska"):
				continue
			var mesh := UnitModels.body(uid, mounted, col[0], col[1], 0, lod)
			var m := MultiMesh.new()
			m.transform_format = MultiMesh.TRANSFORM_3D
			m.use_custom_data = true
			m.use_colors = true
			m.mesh = mesh
			m.instance_count = 1
			var wk: String = UnitModels.look(uid)[1]
			var ang := 0.35
			if wk == "musket":
				ang = 0.0
			elif wk == "lance":
				ang = 0.06
			elif wk == "bow":
				ang = 0.0
			if OS.has_environment("SHOW_ANG"):
				ang = float(OS.get_environment("SHOW_ANG"))
			m.set_instance_custom_data(0, UnitLod.custom(0.8, 0.0, 0.0, ang, 0.0, i % 7, 1.0, lod == 1))
			m.set_instance_color(0, Color.WHITE)
			var z := -row * 6.0 - (3.0 if lod == 1 and mode == "dwa" else 0.0)
			m.set_instance_transform(0, Transform3D(Basis(Vector3.UP, 0.55), Vector3(x + (1.2 if lod == 1 and mode == "dwa" else 0.0), 0, z)))
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = m
			mi.material_override = UnitModels.material()
			root.add_child(mi)
			print("%s lod%d: %d trójkątów" % [uid, lod, UnitLod.triangles(mesh)])
	var cx := 11.0
	if close:
		var mid := (minf(count, ids.size()) - 1) * 1.7
		cam.fov = 34.0
		cam.position = Vector3(mid, 2.6, 4.2 + count * 1.4)
		cam.look_at(Vector3(mid, 1.3, 0))
	else:
		cam.fov = 55.0
		cam.position = Vector3(cx, 5.5, 9.0)
		cam.look_at(Vector3(cx, 1.2, -rows * 3.0))
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("8fae6a")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.62, 0.62, 0.62)
	root.add_child(env)
	for i in 8:
		await process_frame
	root.get_texture().get_image().save_png(out)
	quit()

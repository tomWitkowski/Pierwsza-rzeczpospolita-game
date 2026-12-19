extends SceneTree
## Pomiar czasu budowy pola terenu i siatek nawigacyjnych mapy strategicznej.
## godot --headless --path . -s tools/bench_geo.gd


func _initialize() -> void:
	root.get_node("DataDB").load_all()
	var db = root.get_node("DataDB")
	var t0 := Time.get_ticks_msec()
	var geo := MapGeo.new(db.map)
	var roads := Roads.new(db.map, db.locations)
	var t1 := Time.get_ticks_msec()
	var field := TerrainField.new(geo, db.locations.values())
	var t2 := Time.get_ticks_msec()
	var mesh := field.build_mesh()
	var t3 := Time.get_ticks_msec()
	var near_road := func(x, z): return roads.is_near(Vector2(x, z), 1.0)
	var nav_a := NavMeshBuilder.build(geo, 2.0, func(x, z): return not near_road.call(x, z))
	var nav_b := NavMeshBuilder.build(geo, 2.0, near_road)
	var t4 := Time.get_ticks_msec()
	print("geo+roads: %d ms | TerrainField: %d ms | mesh: %d ms (%d wierzchołków) | navmesh x2: %d ms" % [t1 - t0, t2 - t1, t3 - t2, field.nx * field.nz, t4 - t3])
	print("maska %dx%d | poligony nav: ziemia %d + drogi %d = %d" % [field.mask.get_width(), field.mask.get_height(),
		nav_a.get_polygon_count(), nav_b.get_polygon_count(), nav_a.get_polygon_count() + nav_b.get_polygon_count()])
	var forest := 0
	var scenery := TerrainBuilder.build(field, db.map, [] as Array[Vector2])
	var t5 := Time.get_ticks_msec()
	for n in scenery.get_children():
		if n is MultiMeshInstance3D:
			forest += n.multimesh.instance_count
	print("lasy+scena: %d ms, drzew: %d" % [t5 - t4, forest])
	quit()

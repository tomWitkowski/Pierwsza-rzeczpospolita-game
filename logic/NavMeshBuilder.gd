class_name NavMeshBuilder
extends RefCounted
## Buduje siatkę nawigacyjną z kwadratów na lądzie (morze jest nieprzechodnie).
## Sąsiednie kwadraty współdzielą wierzchołki, więc tworzą spójną siatkę.
## Komórka 2x2 daje ok. 1800 wielokątów na pierwotnej mapie, ok. 7400 na całej Rzeczypospolitej
## (sprawdzone: A* serwera nawigacji znajduje ścieżki przez całą mapę, od Skagen po Siewsk).


## filter: Callable(x, z) -> bool; pusty = wszystkie komórki lądu (np. tylko drogi).
static func build(geo: MapGeo, cell: float = 2.0, filter := Callable()) -> NavigationMesh:
	var nm := NavigationMesh.new()
	nm.cell_size = 0.25
	nm.agent_radius = 0.0
	var verts := PackedVector3Array()
	var index := {}  # Vector2i -> indeks wierzchołka
	var nx := int(ceil((geo.max_x - geo.min_x) / cell))
	var nz := int(ceil((geo.max_z - geo.min_z) / cell))
	var polys: Array[PackedInt32Array] = []
	for iz in nz:
		for ix in nx:
			var cx := geo.min_x + (ix + 0.5) * cell
			var cz := geo.min_z + (iz + 0.5) * cell
			if not geo.is_land(cx, cz):
				continue
			if filter.is_valid() and not filter.call(cx, cz):
				continue
			# kolejność zgodna z ruchem wskazówek zegara patrząc z góry (oś Y w górę)
			var corners := [Vector2i(ix, iz), Vector2i(ix + 1, iz), Vector2i(ix + 1, iz + 1), Vector2i(ix, iz + 1)]
			var poly := PackedInt32Array()
			for c in corners:
				if not index.has(c):
					index[c] = verts.size()
					verts.append(Vector3(geo.min_x + c.x * cell, 0.0, geo.min_z + c.y * cell))
				poly.append(index[c])
			polys.append(poly)
	nm.vertices = verts
	for p in polys:
		nm.add_polygon(p)
	return nm

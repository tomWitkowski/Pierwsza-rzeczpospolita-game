class_name MeshBuilder
extends RefCounted
## Skleja wiele prymitywów (box, walec, stożek, kula, pryzmat) w jedną siatkę
## z kolorami wierzchołków: jeden obiekt = jedno wywołanie rysowania.

var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()

static var _material: StandardMaterial3D


static func vertex_color_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.roughness = 0.85
	return _material


func add(mesh: PrimitiveMesh, color: Color, xform: Transform3D) -> MeshBuilder:
	var arrays := mesh.get_mesh_arrays()
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var idx = arrays[Mesh.ARRAY_INDEX]
	var base := _verts.size()
	var nb := xform.basis.inverse().transposed()
	for i in v.size():
		_verts.append(xform * v[i])
		_normals.append((nb * n[i]).normalized())
		_colors.append(color)
	if idx is PackedInt32Array and idx.size() > 0:
		for i in idx:
			_indices.append(base + i)
	else:
		for i in v.size():
			_indices.append(base + i)
	return self


func box(size: Vector3, color: Color, pos: Vector3, rot_y := 0.0) -> MeshBuilder:
	var m := BoxMesh.new()
	m.size = size
	return add(m, color, Transform3D(Basis(Vector3.UP, rot_y), pos))


func cylinder(radius: float, height: float, color: Color, pos: Vector3, top := -1.0, seg := 8) -> MeshBuilder:
	var m := CylinderMesh.new()
	m.bottom_radius = radius
	m.top_radius = radius if top < 0.0 else top
	m.height = height
	m.radial_segments = seg
	m.rings = 1
	m.cap_top = top != 0.0
	return add(m, color, Transform3D(Basis.IDENTITY, pos))


func cone(radius: float, height: float, color: Color, pos: Vector3, seg := 8) -> MeshBuilder:
	return cylinder(radius, height, color, pos, 0.0, seg)


func sphere(radius: float, color: Color, pos: Vector3, seg := 8, squash := 1.0) -> MeshBuilder:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = seg
	m.rings = maxi(3, seg / 2)
	return add(m, color, Transform3D(Basis.from_scale(Vector3(1, squash, 1)), pos))


func prism(size: Vector3, color: Color, pos: Vector3, rot_y := 0.0) -> MeshBuilder:
	var m := PrismMesh.new()
	m.size = size
	return add(m, color, Transform3D(Basis(Vector3.UP, rot_y), pos))


func is_empty() -> bool:
	return _verts.is_empty()


func commit() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, vertex_color_material())
	return mesh


func instance() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

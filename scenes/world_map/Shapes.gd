class_name Shapes
extends RefCounted
## Pomocnicze bryły z prymitywów (low-poly) z prostym materiałem w kolorze.

static var _materials := {}


static func material(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.9
		_materials[key] = m
	return _materials[key]


static func box(size: Vector3, color: Color, pos: Vector3) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _inst(mesh, color, pos)


static func cylinder(radius: float, height: float, color: Color, pos: Vector3, top_radius := -1.0, segments := 8) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top_radius < 0.0 else top_radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	return _inst(mesh, color, pos)


static func roof(size: Vector3, color: Color, pos: Vector3) -> MeshInstance3D:
	var mesh := PrismMesh.new()
	mesh.size = size
	return _inst(mesh, color, pos)


static func _inst(mesh: Mesh, color: Color, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material(color)
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

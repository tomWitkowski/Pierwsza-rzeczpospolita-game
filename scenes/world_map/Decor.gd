class_name Decor
extends RefCounted
## Wspólne elementy dekoracyjne: chorągiew na wietrze, miękki cień, pierścień celu.

static var _banner_shader: Shader
static var _blob_material: ShaderMaterial
static var _ring_material: ShaderMaterial


## Chorągiew (płat w płaszczyźnie XY, od drzewca w +X). Kolory: górny i dolny pas.
static func banner(width: float, height: float, top: Color, bottom: Color, notch := 0.22) -> MeshInstance3D:
	if _banner_shader == null:
		_banner_shader = load("res://shaders/banner.gdshader")
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(width, height)
	mesh.orientation = PlaneMesh.FACE_Z
	mesh.subdivide_width = 8
	mesh.subdivide_depth = 2
	var mat := ShaderMaterial.new()
	mat.shader = _banner_shader
	mat.set_shader_parameter("top_color", top)
	mat.set_shader_parameter("bottom_color", bottom)
	mat.set_shader_parameter("notch", notch)
	mat.set_shader_parameter("wave", height * 0.35)
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func blob_shadow(radius: float) -> MeshInstance3D:
	if _blob_material == null:
		_blob_material = ShaderMaterial.new()
		_blob_material.shader = load("res://shaders/blob_shadow.gdshader")
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(radius * 2.0, radius * 2.0)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _blob_material
	mi.position.y = 0.06
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func target_ring(radius: float) -> MeshInstance3D:
	if _ring_material == null:
		_ring_material = ShaderMaterial.new()
		_ring_material.shader = load("res://shaders/target_ring.gdshader")
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(radius * 2.0, radius * 2.0)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _ring_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

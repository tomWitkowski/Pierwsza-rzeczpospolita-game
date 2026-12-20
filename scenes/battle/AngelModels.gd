class_name AngelModels
extends RefCounted
## Siatki i poza aniołów (Anioł Stróż, Archanioł) w bitwie. Niskopoligonowe, z prymitywów:
## biała szata ze złotym obszyciem, wielkie pierzaste skrzydła z płaskich pryzmatów, aureola
## i płonący miecz (blask w shaderze shaders/angel.gdshader). Anioł unosi się nad ziemią,
## a skrzydła machają. Jedna siatka na jednostkę (jak potwory, bez przełączania LOD),
## więc nie ma zjawiska „wskakiwania” szczegółów. Początek układu: ziemia, przód = +Z.
## Znaczniki części w alfie koloru wierzchołka (round(alfa * 20)): 20 ciało, 19 blask, 15 skrzydło.

const IDS := ["aniol_straznik", "archaniol"]
const SCALE := { "aniol_straznik": 1.0, "archaniol": 1.75 }
const BAR_HEIGHT := { "aniol_straznik": 3.9, "archaniol": 6.4 }
const SHADOW := { "aniol_straznik": 1.7, "archaniol": 3.0 }

const T_BODY := 20
const T_GLOW := 19
const T_WING := 15

const WHITE := Color("f4f1e8")
const CREAM := Color("e3dcc4")
const GOLD := Color("e0b43c")
const SKIN := Color("f0cfae")
const HAIR := Color("e8c25a")
const FLAME := Color("ffb44a")
const HALO := Color("fff0a0")

static var _cache := {}
static var _materials := {}


static func is_angel(uid: String) -> bool:
	return uid in IDS


static func scale_of(uid: String) -> float:
	return float(SCALE.get(uid, 1.0))


static func bar_height(uid: String, default: float) -> float:
	return float(BAR_HEIGHT.get(uid, default))


static func shadow_size(uid: String, default: float) -> float:
	return float(SHADOW.get(uid, default))


static func material(uid: String) -> ShaderMaterial:
	if _materials.has(uid):
		return _materials[uid]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/angel.gdshader")
	m.set_shader_parameter("hover", 0.45 if uid == "aniol_straznik" else 0.3)
	_materials[uid] = m
	return m


## INSTANCE_CUSTOM: x faza kroku, y amplituda (< 0 = poległy), z błysk, w ziarno.
static func custom(u) -> Color:
	var amp := -1.0
	if u.alive():
		amp = clampf(u.vel.length() / maxf(u.speed, 0.1), 0.0, 1.0) * 0.6
	var flash := clampf(1.0 - u.hit_t / 0.15, 0.0, 1.0)
	return Color(u.walk, amp, flash, float(u.id % 8) / 8.0)


## Transformacja anioła: skala, pochylenie przy ciosie i trafieniu, upadek po śmierci.
static func pose(u, ground: Vector3) -> Transform3D:
	var sc := scale_of(u.uid)
	var basis := Basis(Vector3.UP, u.facing)
	if u.state == "dead":
		var e := ease(clampf(float(u.died_t) / 0.9, 0.0, 1.0), 0.6)
		var side := 1.0 if int(u.id) % 2 == 0 else -1.0
		var roll := Basis(Vector3.FORWARD, side * 1.45 * e)
		return Transform3D((basis * roll).scaled(Vector3.ONE * sc), ground + Vector3(0, 0.25 * e, 0))
	var pitch := 0.0
	if u.swing_t < 0.5:
		pitch += 0.32 * sin(clampf(u.swing_t / 0.5, 0.0, 1.0) * PI)
	if u.stagger > 0.0:
		pitch -= 0.15
	if u.hit_t < 0.18:
		pitch -= 0.1 * (1.0 - u.hit_t / 0.18)
	basis = basis * Basis(Vector3.RIGHT, pitch)
	return Transform3D(basis.scaled(Vector3.ONE * sc), ground)


static func body(uid: String, _mounted := false, _main := Color.WHITE, _second := Color.WHITE, _variant := 0) -> ArrayMesh:
	if _cache.has(uid):
		return _cache[uid]
	var b := MeshBuilder.new()
	_build(b, uid == "archaniol")
	var mesh := b.commit()
	_cache[uid] = mesh
	return mesh


static func tri_count(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		var idx = mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
		n += idx.size() / 3 if idx != null else 0
	return n


static func _t(col: Color, tag: int) -> Color:
	return Color(col.r, col.g, col.b, float(tag) / 20.0)


static func _yb(dir: Vector3) -> Basis:
	var d := dir.normalized()
	if d.dot(Vector3.UP) < -0.9999:
		return Basis(Vector3.RIGHT, PI)
	return Basis(Quaternion(Vector3.UP, d))


static func _limb(b: MeshBuilder, a: Vector3, c: Vector3, r0: float, r1: float, col: Color, tag: int, seg := 6) -> void:
	var m := CylinderMesh.new()
	m.bottom_radius = r0
	m.top_radius = r1
	m.height = a.distance_to(c)
	m.radial_segments = seg
	m.rings = 1
	m.cap_bottom = false
	m.cap_top = r1 > 0.0
	b.add(m, _t(col, tag), Transform3D(_yb(c - a), (a + c) * 0.5))


static func _ball(b: MeshBuilder, pos: Vector3, sc: Vector3, col: Color, tag: int, seg := 8) -> void:
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = seg
	m.rings = maxi(3, seg / 2)
	b.add(m, _t(col, tag), Transform3D(Basis.from_scale(sc), pos))


## Płaskie pióro: pryzmat od korzenia w kierunku dir (płaszczyzna skrzydła = XY).
static func _feather(b: MeshBuilder, root: Vector3, dir: Vector3, length: float, width: float, col: Color) -> void:
	var m := PrismMesh.new()
	m.size = Vector3(width, length, 0.035)
	b.add(m, _t(col, T_WING), Transform3D(_yb(dir), root + dir.normalized() * length * 0.5))


static func _build(b: MeshBuilder, _big: bool) -> void:
	# szata: rozszerzająca się ku dołowi, złote obszycie
	var skirt := CylinderMesh.new()
	skirt.bottom_radius = 0.58
	skirt.top_radius = 0.3
	skirt.height = 1.0
	skirt.radial_segments = 8
	skirt.rings = 1
	skirt.cap_top = false
	skirt.cap_bottom = false
	b.add(skirt, _t(WHITE, T_BODY), Transform3D(Basis.IDENTITY, Vector3(0, 0.95, 0)))
	b.cylinder(0.6, 0.1, _t(GOLD, T_BODY), Vector3(0, 0.5, 0), 0.6, 8)
	# tors, pas i szarfa
	_limb(b, Vector3(0, 1.4, 0), Vector3(0, 2.0, 0), 0.31, 0.37, WHITE, T_BODY, 8)
	b.cylinder(0.33, 0.1, _t(GOLD, T_BODY), Vector3(0, 1.43, 0), 0.33, 8)
	b.box(Vector3(0.1, 0.78, 0.04), _t(GOLD, T_BODY), Vector3(0.02, 1.72, 0.34), 0.0)
	# naramienniki i ręce
	for s in [-1.0, 1.0]:
		_ball(b, Vector3(s * 0.42, 1.95, 0), Vector3(0.17, 0.14, 0.17), GOLD, T_BODY, 6)
	# prawa ręka z mieczem uniesionym do przodu, lewa rozłożona
	_limb(b, Vector3(0.42, 1.92, 0), Vector3(0.5, 1.55, 0.5), 0.09, 0.07, SKIN, T_BODY, 5)
	_limb(b, Vector3(-0.42, 1.92, 0), Vector3(-0.62, 1.55, 0.42), 0.09, 0.07, SKIN, T_BODY, 5)
	_ball(b, Vector3(-0.62, 1.55, 0.44), Vector3(0.1, 0.1, 0.1), SKIN, T_BODY, 5)
	_ball(b, Vector3(-0.64, 1.78, 0.46), Vector3(0.12, 0.12, 0.12), HALO, T_GLOW, 6)
	# głowa, włosy, aureola
	_limb(b, Vector3(0, 1.95, 0), Vector3(0, 2.15, 0), 0.1, 0.09, SKIN, T_BODY, 5)
	_ball(b, Vector3(0, 2.3, 0), Vector3(0.19, 0.22, 0.2), SKIN, T_BODY, 8)
	_ball(b, Vector3(0, 2.36, -0.05), Vector3(0.22, 0.2, 0.22), HAIR, T_BODY, 8)
	_ball(b, Vector3(0, 2.1, -0.13), Vector3(0.18, 0.2, 0.1), HAIR, T_BODY, 6)
	var halo := TorusMesh.new()
	halo.inner_radius = 0.2
	halo.outer_radius = 0.32
	halo.rings = 10
	halo.ring_segments = 4
	b.add(halo, _t(HALO, T_GLOW), Transform3D(Basis.IDENTITY, Vector3(0, 2.72, -0.03)))
	# miecz: jelec, głownia, płomień
	var hand := Vector3(0.5, 1.55, 0.52)
	b.box(Vector3(0.34, 0.06, 0.06), _t(GOLD, T_BODY), hand + Vector3(0, 0.16, 0.04), 0.0)
	_limb(b, hand + Vector3(0, 0.14, 0.04), hand + Vector3(0.0, 1.55, 0.3), 0.07, 0.0, FLAME.lightened(0.35), T_GLOW, 4)
	for i in 3:
		var y := 0.5 + 0.35 * i
		var side := 1.0 if i % 2 == 0 else -1.0
		_limb(b, hand + Vector3(side * 0.04, y, 0.08 + y * 0.16), hand + Vector3(side * 0.18, y + 0.42, 0.14 + y * 0.16), 0.06, 0.0, FLAME, T_GLOW, 4)
	# skrzydła: dwie warstwy piór rozchodzących się szerokim wachlarzem
	for s in [-1.0, 1.0]:
		var root := Vector3(s * 0.26, 1.9, -0.18)
		for i in 8:
			var a := lerpf(0.85, -0.6, float(i) / 7.0)
			var dir := Vector3(s * cos(a), sin(a), -0.3)
			var len := 2.3 - 0.09 * float(i) * (1.0 if i > 2 else 0.4)
			_feather(b, root, dir, len, 0.62, WHITE if i % 2 == 0 else CREAM)
		for i in 6:
			var a2 := lerpf(0.75, -0.45, float(i) / 5.0)
			var dir2 := Vector3(s * cos(a2), sin(a2), -0.2)
			_feather(b, root + Vector3(0, 0, 0.04), dir2, 1.25, 0.56, WHITE)
		# złote okrywy u nasady
		_ball(b, root + Vector3(s * 0.28, 0.12, 0), Vector3(0.34, 0.24, 0.07), GOLD, T_WING, 6)

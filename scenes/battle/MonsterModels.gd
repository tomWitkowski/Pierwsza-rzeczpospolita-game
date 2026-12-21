class_name MonsterModels
extends RefCounted
## Siatki i poza potworów Pomiotu w bitwie (larwa, zębacz, plwacz, mackowiec,
## drążyciel, matka). Budowane z prymitywów jak ludzie (UnitModels), ale z innym
## shaderem (shaders/monster.gdshader): falowanie ciała, kołysanie macek, pulsujący
## blask worków jadowych. Początek układu: ziemia pod ciałem, przód = +Z.
## Znaczniki części w alfie koloru wierzchołka (round(alfa * 20)):
## 20 ciało, 19 blask (worek, końcówki macek), 18 oczy, 17 pancerz (sztywny),
## 16 wiertło (obraca się), 1..9 macka (numer segmentu od korzenia do końca).

const IDS := ["larwa", "zebacz", "plwacz", "mackowiec", "drazyciel", "matka", "larwa_kwasna", "larwa_skoczek", "larwa_pancerna", "pozeracz", "kolos", "smok_basni"]
## Małe larwy (skalowane w pozie, by były czytelne z kamery).
const SMALL := ["larwa", "larwa_kwasna", "larwa_skoczek", "larwa_pancerna"]

const MAIN := Color("6b3a7a")
const SECOND := Color("9bd13a")
const BONE := Color("e2dcc0")
const GULLET := Color("2a0a1c")
const PALE := Color("d8cfa8")

const T_BODY := 20
const T_GLOW := 19
const T_EYE := 18
const T_ARMOR := 17
const T_DRILL := 16

## Parametry shadera dla każdego potwora: k = liczba fal na metr (rad/m),
## amp = wychylenie boczne w metrach, head_z = z głowy, len = długość ciała,
## drill_y = wysokość osi wiertła.
const PARAMS := {
	"larwa": { "k": 7.0, "amp": 0.11, "lift": 0.03, "head_z": 0.45, "len": 0.9, "sway": 0.6, "glow": Color("b6f04a") },
	"zebacz": { "k": 2.6, "amp": 0.2, "lift": 0.07, "head_z": 1.2, "len": 3.0, "sway": 0.8, "glow": Color("b6f04a") },
	"plwacz": { "k": 3.0, "amp": 0.16, "lift": 0.06, "head_z": 0.5, "len": 2.2, "sway": 0.8, "glow": Color("7dff3c") },
	"mackowiec": { "k": 1.5, "amp": 0.5, "lift": 0.16, "head_z": 2.3, "len": 5.6, "sway": 1.3, "glow": Color("9bff4a") },
	"drazyciel": { "k": 3.0, "amp": 0.07, "lift": 0.05, "head_z": 1.0, "len": 3.0, "sway": 0.5, "glow": Color("ff9a3c") },
	"matka": { "k": 1.0, "amp": 0.2, "lift": 0.1, "head_z": 2.4, "len": 7.0, "sway": 1.6, "glow": Color("8dff50") },
	"larwa_kwasna": { "k": 7.0, "amp": 0.1, "lift": 0.03, "head_z": 0.45, "len": 0.9, "sway": 0.6, "glow": Color("d6ff2a") },
	"larwa_skoczek": { "k": 7.0, "amp": 0.06, "lift": 0.03, "head_z": 0.45, "len": 0.9, "sway": 0.6, "glow": Color("b6f04a") },
	"larwa_pancerna": { "k": 7.0, "amp": 0.04, "lift": 0.02, "head_z": 0.45, "len": 0.9, "sway": 0.4, "glow": Color("b6f04a") },
	"pozeracz": { "k": 1.3, "amp": 0.3, "lift": 0.12, "head_z": 3.4, "len": 9.0, "sway": 1.2, "glow": Color("ffb03c") },
	"smok_basni": { "k": 0.8, "amp": 0.1, "lift": 0.05, "head_z": 6.0, "len": 12.0, "sway": 1.2, "glow": Color("ff8a2a") },
	"kolos": { "k": 0.7, "amp": 0.35, "lift": 0.15, "head_z": 7.0, "len": 16.0, "sway": 1.8, "glow": Color("8dff50") },
}

## Wysokość paska HP nad potworem i skala cienia (względem postaci piesze go).
const BAR_HEIGHT := { "larwa": 0.8, "zebacz": 3.3, "plwacz": 2.7, "mackowiec": 3.4, "drazyciel": 2.4, "matka": 7.4, "larwa_kwasna": 0.8, "larwa_skoczek": 0.9, "larwa_pancerna": 0.8, "pozeracz": 6.2, "kolos": 15.5, "smok_basni": 9.0 }
const SHADOW := { "larwa": 0.8, "zebacz": 2.0, "plwacz": 1.6, "mackowiec": 3.4, "drazyciel": 2.6, "matka": 6.0, "larwa_kwasna": 0.8, "larwa_skoczek": 0.8, "larwa_pancerna": 0.9, "pozeracz": 5.0, "kolos": 11.0, "smok_basni": 8.0 }
## Jak głęboko pod ziemią siedzi zakopany potwór (m).
const BURY_DEPTH := 2.4

static var _cache := {}
static var _materials := {}


static func is_monster(uid: String) -> bool:
	return uid in IDS


## Materiał (shader monster.gdshader) z parametrami danego potwora.
static func material(uid: String) -> ShaderMaterial:
	if _materials.has(uid):
		return _materials[uid]
	var p: Dictionary = PARAMS.get(uid, PARAMS.zebacz)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/monster.gdshader")
	m.set_shader_parameter("wave_k", p.k)
	m.set_shader_parameter("wave_amp", p.amp)
	m.set_shader_parameter("wave_lift", p.lift)
	m.set_shader_parameter("head_z", p.head_z)
	m.set_shader_parameter("body_len", p.len)
	m.set_shader_parameter("sway", p.sway)
	m.set_shader_parameter("glow_color", p.glow)
	m.set_shader_parameter("drill_y", 0.75)
	_materials[uid] = m
	return m


static func bar_height(uid: String, default: float) -> float:
	return float(BAR_HEIGHT.get(uid, default))


static func shadow_size(uid: String, default: float) -> float:
	return float(SHADOW.get(uid, default))


## INSTANCE_CUSTOM: x faza kroku, y amplituda (< 0 = martwy), z błysk, w ziarno.
static func custom(u) -> Color:
	var amp := -1.0
	if u.alive():
		amp = clampf(u.vel.length() / maxf(u.speed, 0.1), 0.0, 1.0) * 0.6
	var flash := clampf(1.0 - u.hit_t / 0.15, 0.0, 1.0)
	return Color(u.walk, amp, flash, float(u.id % 8) / 8.0)


## Transformacja potwora: padnięcie (zapada się płasko), zakopanie, wynurzenie,
## rzut do przodu przy ataku, odchylenie przy plwaniu i po trafieniu.
static func pose(u, ground: Vector3) -> Transform3D:
	var basis := Basis(Vector3.UP, u.facing)
	var pos := ground
	if u.state == "dead":
		var k := clampf(float(u.died_t) / 0.8, 0.0, 1.0)
		var e := ease(k, 0.6)
		var side := 1.0 if int(u.id) % 2 == 0 else -1.0
		var roll := Basis(Vector3.FORWARD, side * 0.3 * e)
		var squash := Basis.from_scale(Vector3(1.0 + 0.18 * e, lerpf(1.0, 0.16, e), 1.0 + 0.06 * e))
		pos.y -= 0.04 * e
		return Transform3D(basis * roll * squash, pos)
	if u.state == "burrowed":
		pos.y -= BURY_DEPTH
		return Transform3D(basis, pos)
	var leap_k := 1.0
	if u.ab.has("leap_t") and float(u.ab.leap_t) < 0.55:
		# skok: ciało leci łukiem od miejsca startu do celu
		leap_k = float(u.ab.leap_t) / 0.55
		var lf: Vector2 = u.ab.leap_from
		pos += Vector3(lf.x - u.pos.x, 0.0, lf.y - u.pos.y) * (1.0 - leap_k)
		pos.y += sin(leap_k * PI) * 3.0
	var emerge: float = float(u.ab.get("emerge_t", 9.0))
	if emerge < 0.7:
		pos.y -= BURY_DEPTH * pow(1.0 - emerge / 0.7, 2.0)
		basis = basis * Basis(Vector3.RIGHT, (1.0 - emerge / 0.7) * 0.5)
	var fwd := Vector2(sin(u.facing), cos(u.facing))
	var pitch := 0.0
	if u.swing_t < 0.45:
		var k: float = u.swing_t / 0.45
		var s: float = sin(k * PI)
		var lunge := 0.9 if u.uid == "mackowiec" else (1.4 if u.uid == "matka" else (2.4 if u.uid == "kolos" else (1.6 if u.uid == "pozeracz" else 0.55)))
		pos += Vector3(fwd.x, 0, fwd.y) * s * lunge
		pitch += s * (0.2 if u.uid == "drazyciel" else 0.38)
	if u.shot_t < 0.5:
		# plwacz odchyla się do tyłu, potem pluje do przodu
		var k: float = u.shot_t / 0.5
		pitch += -0.45 * sin(minf(k * 2.0, 1.0) * PI * 0.5) + (0.7 * sin((k - 0.5) * PI) if k > 0.5 else 0.0)
	if u.stagger > 0.0:
		pitch -= 0.25
	if u.hit_t < 0.18:
		pitch -= 0.15 * (1.0 - u.hit_t / 0.18)
	basis = basis * Basis(Vector3.RIGHT, pitch)
	if u.uid in SMALL:
		basis = basis.scaled(Vector3.ONE * 1.4)  # drobne larwy muszą być czytelne z kamery
	return Transform3D(basis, pos)


# --- budowa siatek ---

static func body(uid: String, _mounted := false, _main := Color.WHITE, _second := Color.WHITE, _variant := 0) -> ArrayMesh:
	if _cache.has(uid):
		return _cache[uid]
	var b := MeshBuilder.new()
	match uid:
		"larwa": _larwa(b)
		"zebacz": _zebacz(b)
		"plwacz": _plwacz(b)
		"mackowiec": _mackowiec(b)
		"drazyciel": _drazyciel(b)
		"matka": _matka(b)
		"larwa_kwasna": _larwa_kwasna(b)
		"larwa_skoczek": _larwa_skoczek(b)
		"larwa_pancerna": _larwa_pancerna(b)
		"pozeracz": _pozeracz(b)
		"kolos": _kolos(b)
		"smok_basni": _smok(b)
		_: _zebacz(b)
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


## Elipsoida o półosiach sc w punkcie pos.
static func _ell(b: MeshBuilder, pos: Vector3, sc: Vector3, col: Color, tag: int, seg := 8, basis := Basis.IDENTITY) -> void:
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = seg
	m.rings = maxi(3, seg / 2)
	b.add(m, _t(col, tag), Transform3D(basis * Basis.from_scale(sc), pos))


## Ścięty stożek od punktu a (promień r0) do c (promień r1).
static func _limb(b: MeshBuilder, a: Vector3, c: Vector3, r0: float, r1: float, col: Color, tag: int, seg := 5, caps := false) -> void:
	var m := CylinderMesh.new()
	m.bottom_radius = r0
	m.top_radius = r1
	m.height = a.distance_to(c)
	m.radial_segments = seg
	m.rings = 1
	m.cap_bottom = caps
	m.cap_top = caps and r1 > 0.0
	b.add(m, _t(col, tag), Transform3D(_yb(c - a), (a + c) * 0.5))


static func _cone(b: MeshBuilder, base: Vector3, dir: Vector3, r: float, length: float, col: Color, tag := T_BODY, seg := 4) -> void:
	_limb(b, base, base + dir.normalized() * length, r, 0.0, col, tag, 3, false)


## Segmentowane ciało: elipsoidy wzdłuż łamanej, pasy naprzemiennie jaśniejsze.
static func _chain(b: MeshBuilder, pts: Array, radii: Array, col: Color, band: Color, tag := T_BODY, seg := 8, stretch := 1.25) -> void:
	for i in pts.size():
		var p: Vector3 = pts[i]
		var prev: Vector3 = pts[maxi(i - 1, 0)]
		var nxt: Vector3 = pts[mini(i + 1, pts.size() - 1)]
		var tan := (nxt - prev).normalized()
		var rot := Basis.looking_at(-tan, Vector3.UP)
		var r: float = radii[i]
		_ell(b, p, Vector3(r, r * 0.94, r * stretch), col if i % 2 == 0 else band, tag, seg, rot)


## Macka: łuk z segmentów (znacznik 1..9 rośnie ku końcowi), końcówka świeci.
static func _tentacle(b: MeshBuilder, root: Vector3, dir: Vector3, curl_axis: Vector3, n: int, seg_len: float, r0: float, r1: float, curl: float, col: Color, tip := Color("9bd13a"), seg := 3) -> void:
	var p := root
	var d := dir.normalized()
	for i in n:
		var k0 := float(i) / n
		var k1 := float(i + 1) / n
		var q := p + d * seg_len
		var tg := clampi(1 + int(k0 * 8.0), 1, 9)
		if i == n - 1:
			_limb(b, p, q, lerpf(r0, r1, k0) * 1.2, r1, tip, T_GLOW, seg, false)
		else:
			_limb(b, p, q, lerpf(r0, r1, k0), lerpf(r0, r1, k1), col.lerp(tip, k0 * 0.35), tg, seg, false)
		p = q
		d = d.rotated(curl_axis, curl)


## Paszcza: ciemne gardło, jarzący środek, wargi i dwa pierścienie zębów.
static func _maw(b: MeshBuilder, center: Vector3, dir: Vector3, radius: float, teeth: int, tooth_len: float, lip: Color) -> void:
	var d := dir.normalized()
	var up := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var u := d.cross(up).normalized()
	var v := d.cross(u).normalized()
	var m := CylinderMesh.new()
	m.top_radius = radius * 0.95
	m.bottom_radius = radius * 0.95
	m.height = radius * 0.2
	m.radial_segments = 10
	m.rings = 1
	b.add(m, _t(GULLET, T_BODY), Transform3D(_yb(d), center))
	_ell(b, center + d * radius * 0.12, Vector3(radius * 0.5, radius * 0.5, radius * 0.3), SECOND, T_GLOW, 6, _yb(d))
	var tor := TorusMesh.new()
	tor.inner_radius = radius * 0.86
	tor.outer_radius = radius * 1.16
	tor.rings = 10
	tor.ring_segments = 4
	b.add(tor, _t(lip, T_BODY), Transform3D(_yb(d), center))
	for i in teeth:
		var a := TAU * i / teeth
		var radial := u * cos(a) + v * sin(a)
		var tdir := (d - radial * 0.5).normalized()
		_cone(b, center + radial * radius * 0.98, tdir, radius * 0.17, tooth_len, BONE, T_BODY, 4)
	for i in maxi(teeth / 2, 3):
		var a := TAU * (i + 0.5) / maxi(teeth / 2, 3)
		var radial := u * cos(a) + v * sin(a)
		var tdir := (d - radial * 0.9).normalized()
		_cone(b, center + radial * radius * 0.6, tdir, radius * 0.13, tooth_len * 0.7, BONE.darkened(0.1), T_BODY, 4)


static func _eyes(b: MeshBuilder, center: Vector3, dir: Vector3, spread: float, size: float, n := 2) -> void:
	var d := dir.normalized()
	var u := d.cross(Vector3.UP).normalized()
	for i in n:
		var off := (float(i) - (n - 1) * 0.5) * spread
		var p := center + u * off + Vector3(0, absf(off) * -0.15, 0)
		_ell(b, p, Vector3.ONE * size, Color("e8ff3a"), T_EYE, 5)


static func _larwa(b: MeshBuilder) -> void:
	var pts := []
	var radii := [0.08, 0.115, 0.145, 0.16, 0.16, 0.15, 0.16]
	for i in 7:
		pts.append(Vector3(0, 0.15 + 0.01 * i, -0.42 + 0.14 * i))
	_chain(b, pts, radii, PALE, Color("b9a2cc"), T_BODY, 6, 1.2)
	var hp: Vector3 = pts[6]
	_ell(b, hp + Vector3(0, 0.0, 0.05), Vector3(0.15, 0.14, 0.17), MAIN.lightened(0.15), T_BODY, 6)
	_eyes(b, hp + Vector3(0, 0.08, 0.17), Vector3.BACK, 0.13, 0.034)
	for s in [-1.0, 1.0]:
		_cone(b, hp + Vector3(s * 0.06, -0.04, 0.17), Vector3(s * 0.45, 0, 1), 0.035, 0.15, BONE, T_BODY, 3)
	for i in 3:
		var p: Vector3 = pts[1 + i * 2]
		_ell(b, p + Vector3(0, radii[1 + i * 2] * 0.85, 0), Vector3.ONE * 0.045, SECOND, T_GLOW, 4)


static func _zebacz(b: MeshBuilder) -> void:
	var pts := [Vector3(0, 0.3, -1.5), Vector3(0, 0.42, -1.15), Vector3(0, 0.68, -0.8), Vector3(0, 1.05, -0.5),
		Vector3(0, 1.45, -0.22), Vector3(0, 1.82, 0.1), Vector3(0, 2.05, 0.5)]
	var radii := [0.3, 0.46, 0.6, 0.68, 0.68, 0.64, 0.68]
	_chain(b, pts, radii, MAIN, MAIN.lightened(0.16), T_BODY, 6, 1.3)
	# jasny brzuch (żółtawo-zielone pasy)
	for i in range(1, 6):
		var p: Vector3 = pts[i]
		_ell(b, p + Vector3(0, -radii[i] * 0.35, radii[i] * 0.55), Vector3(radii[i] * 0.55, radii[i] * 0.4, radii[i] * 0.4), Color("c6c27a"), T_BODY, 5)
	var head: Vector3 = pts[6]
	var dir := Vector3(0, -0.28, 1)
	_maw(b, head + dir.normalized() * 0.58, dir, 0.52, 12, 0.34, Color("a8567a"))
	_eyes(b, head + Vector3(0, 0.5, 0.35), Vector3.BACK, 0.62, 0.075)
	# grzbietowe kolce
	for i in range(1, 6):
		var p: Vector3 = pts[i]
		_cone(b, p + Vector3(0, radii[i] * 0.85, -0.1), Vector3(0, 1, -0.45), 0.075, 0.34, BONE.darkened(0.15), T_BODY, 4)
	for s in [-1.0, 1.0]:
		_ell(b, pts[3] + Vector3(s * 0.62, 0.0, 0.05), Vector3(0.12, 0.28, 0.12), SECOND, T_GLOW, 5)


static func _plwacz(b: MeshBuilder) -> void:
	var pts := [Vector3(0, 0.25, -1.1), Vector3(0, 0.38, -0.78), Vector3(0, 0.62, -0.5), Vector3(0, 0.95, -0.28),
		Vector3(0, 1.28, -0.08), Vector3(0, 1.52, 0.25)]
	var radii := [0.22, 0.32, 0.4, 0.42, 0.4, 0.4]
	var col := Color("5a4a78")
	_chain(b, pts, radii, col, col.lightened(0.14), T_BODY, 6, 1.25)
	# nabrzmiały worek z jadem na grzbiecie, świecący i pulsujący
	var sac := Vector3(0, 1.35, -0.66)
	_ell(b, sac, Vector3(0.58, 0.55, 0.62), SECOND, T_GLOW, 10)
	for a in 5:
		var ang := TAU * a / 5.0
		_ell(b, sac + Vector3(cos(ang) * 0.5, 0.18 + 0.1 * (a % 2), sin(ang) * 0.52), Vector3.ONE * 0.15, Color("d6ff6a"), T_GLOW, 5)
	var head: Vector3 = pts[5]
	# lejkowata paszcza do pluia, wzniesiona
	var mdir := Vector3(0, 0.12, 1)
	_limb(b, head + Vector3(0, 0.0, 0.3), head + Vector3(0, 0.06, 0.78), 0.2, 0.34, Color("8a4a6a"), T_BODY, 8, false)
	_ell(b, head + Vector3(0, 0.06, 0.8), Vector3(0.3, 0.3, 0.1), GULLET, T_BODY, 6, _yb(mdir))
	_ell(b, head + Vector3(0, 0.06, 0.82), Vector3(0.16, 0.16, 0.08), Color("d6ff6a"), T_GLOW, 5, _yb(mdir))
	for i in 6:
		var a := TAU * i / 6.0
		_cone(b, head + Vector3(cos(a) * 0.32, 0.06 + sin(a) * 0.32, 0.8), Vector3(-cos(a) * 0.4, -sin(a) * 0.4, 1), 0.04, 0.2, BONE, T_BODY, 3)
	_eyes(b, head + Vector3(0, 0.32, 0.18), Vector3.BACK, 0.36, 0.06)
	for i in 3:
		_cone(b, pts[2 + i] + Vector3(0.0, radii[2 + i] * 0.9, -0.1), Vector3(0, 1, -0.6), 0.05, 0.24, BONE.darkened(0.2), T_BODY, 3)


static func _mackowiec(b: MeshBuilder) -> void:
	var pts := [Vector3(0, 0.4, -3.3), Vector3(0, 0.5, -2.7), Vector3(0, 0.62, -2.1), Vector3(0, 0.74, -1.5),
		Vector3(0, 0.85, -0.9), Vector3(0, 0.95, -0.3), Vector3(0, 1.1, 0.3), Vector3(0, 1.32, 0.85),
		Vector3(0, 1.62, 1.35), Vector3(0, 1.95, 1.75)]
	var radii := [0.3, 0.44, 0.56, 0.65, 0.7, 0.72, 0.7, 0.66, 0.62, 0.6]
	var col := Color("4d2a5c")
	_chain(b, pts, radii, col, col.lightened(0.15), T_BODY, 6, 1.3)
	# jasne boki
	for i in range(2, 9, 2):
		var p: Vector3 = pts[i]
		_ell(b, p + Vector3(0, -radii[i] * 0.45, 0.1), Vector3(radii[i] * 0.7, radii[i] * 0.35, 0.5), Color("a8a070"), T_BODY, 5)
	var head: Vector3 = pts[9]
	var dir := Vector3(0, -0.25, 1)
	_maw(b, head + dir.normalized() * 0.55, dir, 0.46, 8, 0.28, Color("9a4a78"))
	_eyes(b, head + Vector3(0, 0.45, 0.25), Vector3.BACK, 0.7, 0.075, 2)
	var tip := SECOND
	# wieniec macek wokół paszczy
	for i in 3:
		var a := TAU * i / 3.0 + 0.4
		var root := head + dir.normalized() * 0.4 + Vector3(cos(a) * 0.5, sin(a) * 0.5, 0)
		var d := Vector3(cos(a) * 0.55, sin(a) * 0.55 - 0.1, 1.0)
		_tentacle(b, root, d, Vector3(cos(a + PI / 2), sin(a + PI / 2), 0).normalized(), 4, 0.5, 0.1, 0.03, 0.22, col.lightened(0.1), tip, 3)
	# długie macki boczne i grzbietowe
	for s in [-1.0, 1.0]:
		for j in 1:
			var root: Vector3 = pts[6 + j] + Vector3(s * 0.6, 0.15, 0)
			_tentacle(b, root, Vector3(s * 1.0, 0.6, -0.3 - 0.5 * j), Vector3(0, 0, -s), 5, 0.55, 0.11, 0.03, 0.3, col.lightened(0.05), tip, 3)


static func _drazyciel(b: MeshBuilder) -> void:
	var plate := Color("3e3150")
	var rim := Color("8a7f9a")
	# miękki tułów pod pancerzem
	var pts := []
	for i in 6:
		pts.append(Vector3(0, 0.55, -1.7 + 0.55 * i))
	_chain(b, pts, [0.42, 0.55, 0.62, 0.64, 0.6, 0.55], MAIN.darkened(0.25), MAIN, T_BODY, 6, 1.3)
	# nachodzące płyty pancerza
	for i in 6:
		var z := -1.8 + 0.55 * i
		var h := 0.72 + 0.1 * sin(i * 1.1)
		_ell(b, Vector3(0, 0.82, z), Vector3(0.78, 0.5, 0.42), plate if i % 2 == 0 else plate.lightened(0.1), T_ARMOR, 8, Basis(Vector3.RIGHT, -0.15))
		_cone(b, Vector3(0, 1.22, z - 0.05), Vector3(0, 1, -0.5), 0.09, 0.3 + 0.05 * (i % 2), rim, T_ARMOR, 4)
		if i % 2 == 0:
			for s in [-1.0, 1.0]:
				_cone(b, Vector3(s * 0.7, 0.8 + h * 0.0, z), Vector3(s * 1, 0.35, -0.3), 0.07, 0.3, rim, T_ARMOR, 4)
	# ryjące pazury po bokach przodu
	for s in [-1.0, 1.0]:
		for j in 2:
			_cone(b, Vector3(s * 0.62, 0.25 + 0.2 * j, 0.45 - 0.3 * j), Vector3(s * 0.7, -0.2, 1.0), 0.1, 0.62, BONE.darkened(0.2), T_ARMOR, 4)
	# wiertło: stożek z rowkami, obraca się w shaderze
	var dbase := Vector3(0, 0.75, 0.95)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.62
	cone.height = 1.5
	cone.radial_segments = 8
	cone.rings = 1
	b.add(cone, _t(Color("c0b8b0"), T_DRILL), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), dbase + Vector3(0, 0, 0.75)))
	for i in 8:
		var t := float(i) / 8.0
		var ang := t * 5.5
		var r := lerpf(0.6, 0.06, t)
		var p := dbase + Vector3(cos(ang) * r, sin(ang) * r, 0.1 + t * 1.35)
		b.add(_box_mesh(Vector3(0.1, 0.1, 0.22)), _t(MAIN.lightened(0.05), T_DRILL), Transform3D(Basis(Vector3.BACK, ang) * Basis(Vector3.UP, 0.0), p))
	for s in [-1.0, 1.0]:
		_ell(b, Vector3(s * 0.74, 0.8, -0.2), Vector3(0.1, 0.16, 0.16), Color("ff9a3c"), T_GLOW, 5)
	_eyes(b, Vector3(0, 1.1, 0.55), Vector3.BACK, 0.45, 0.06)


static func _box_mesh(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


static func _matka(b: MeshBuilder) -> void:
	var pale := Color("a58bb8")
	var dark := MAIN.darkened(0.1)
	# ogromny, nabrzmiały odwłok
	_ell(b, Vector3(0, 2.3, -2.3), Vector3(2.5, 2.2, 2.9), pale, T_BODY, 10)
	# worki z jajami
	for i in 7:
		var a := TAU * i / 7.0 + 0.3
		var p := Vector3(cos(a) * 2.3, 2.1 + 0.5 * sin(i * 2.0), -2.3 + sin(a) * 2.6)
		_ell(b, p, Vector3.ONE * (0.38 + 0.12 * (i % 3)), SECOND, T_GLOW, 5)
	# tułów i szyja wznoszą się ku głowie
	var pts := [Vector3(0, 2.6, -0.3), Vector3(0, 3.1, 0.5), Vector3(0, 3.8, 1.2), Vector3(0, 4.5, 1.7)]
	_chain(b, pts, [1.4, 1.25, 1.1, 1.05], dark, dark.lightened(0.14), T_BODY, 7, 1.15)
	for i in 2:
		_ell(b, pts[i] + Vector3(0, -0.7, 0.4), Vector3(0.9, 0.5, 0.7), Color("c6b890"), T_BODY, 6)
	var head: Vector3 = pts[3]
	var dir := Vector3(0, -0.22, 1)
	_maw(b, head + dir.normalized() * 0.95, dir, 0.85, 12, 0.5, Color("a8567a"))
	_eyes(b, head + Vector3(0, 0.8, 0.5), Vector3.BACK, 0.45, 0.12, 5)
	# korona kolców
	for i in 7:
		var a := TAU * i / 7.0
		var base := head + Vector3(cos(a) * 0.85, 0.75 + 0.18 * sin(a * 2.0) + sin(a) * 0.35, -0.2 + sin(a) * 0.4)
		_cone(b, base, Vector3(cos(a) * 0.45, 1.0, -0.2), 0.11, 0.9 + 0.35 * (i % 2), Color("d6cfa0"), T_BODY, 4)
	# macki: osiem górą (kołyszą się), cztery grube jako podpory
	for i in 6:
		var s := 1.0 if i % 2 == 0 else -1.0
		var z := 0.0 + 0.5 * (i / 2) - 0.5
		_tentacle(b, Vector3(s * 1.1, 3.3 + 0.1 * (i / 2), z), Vector3(s * 1.0, 0.5 + 0.2 * (i / 2), 0.35), Vector3(0, 0, -s), 5, 0.75, 0.2, 0.05, 0.3, dark.lightened(0.08), SECOND, 3)
	for i in 4:
		var s := 1.0 if i % 2 == 0 else -1.0
		var z := -3.0 if i < 2 else -0.6
		_limb(b, Vector3(s * 1.7, 1.7, z), Vector3(s * 2.9, 0.05, z + 0.3), 0.55, 0.28, dark, 3, 6, false)


static func _larwa_kwasna(b: MeshBuilder) -> void:
	_larwa(b)
	# wielki, żółtozielony worek kwasu na grzbiecie
	_ell(b, Vector3(0, 0.36, -0.05), Vector3(0.25, 0.22, 0.3), Color("c8f03a"), T_GLOW, 6)
	_ell(b, Vector3(0.11, 0.3, -0.25), Vector3.ONE * 0.1, Color("e6ff6a"), T_GLOW, 4)


static func _larwa_skoczek(b: MeshBuilder) -> void:
	_larwa(b)
	# długie, ugięte odnóża skoczne i kolce na grzbiecie
	for s in [-1.0, 1.0]:
		_limb(b, Vector3(s * 0.1, 0.22, -0.25), Vector3(s * 0.3, 0.42, -0.5), 0.045, 0.03, BONE, T_BODY, 4)
		_limb(b, Vector3(s * 0.3, 0.42, -0.5), Vector3(s * 0.38, 0.0, -0.4), 0.03, 0.02, BONE, T_BODY, 4)
		_limb(b, Vector3(s * 0.1, 0.2, 0.1), Vector3(s * 0.26, 0.05, 0.28), 0.03, 0.02, BONE, T_BODY, 4)
	for i in 3:
		_cone(b, Vector3(0, 0.32, -0.3 + 0.2 * i), Vector3(0, 1, -0.4), 0.035, 0.16, MAIN.lightened(0.2), T_BODY, 3)


static func _larwa_pancerna(b: MeshBuilder) -> void:
	_larwa(b)
	var plate := Color("3e3150")
	for i in 4:
		_ell(b, Vector3(0, 0.27, -0.35 + 0.2 * i), Vector3(0.2, 0.12, 0.13), plate if i % 2 == 0 else plate.lightened(0.1), T_ARMOR, 6)
	_ell(b, Vector3(0, 0.33, 0.35), Vector3(0.17, 0.1, 0.12), plate.lightened(0.15), T_ARMOR, 6)


static func _pozeracz(b: MeshBuilder) -> void:
	var dark := Color("5a2f52")
	var belly := Color("c9a46a")
	# ciężki tułów leżący na ziemi i podnoszona przednia część z paszczą
	var pts := [Vector3(0, 0.7, -4.4), Vector3(0, 0.95, -3.2), Vector3(0, 1.2, -2.0), Vector3(0, 1.5, -0.8),
		Vector3(0, 2.1, 0.2), Vector3(0, 2.9, 1.0), Vector3(0, 3.6, 1.7)]
	var radii := [0.7, 1.0, 1.3, 1.4, 1.3, 1.2, 1.2]
	_chain(b, pts, radii, dark, dark.lightened(0.14), T_BODY, 7, 1.3)
	for i in range(1, 6):
		var p: Vector3 = pts[i]
		_ell(b, p + Vector3(0, -radii[i] * 0.4, radii[i] * 0.5), Vector3(radii[i] * 0.6, radii[i] * 0.4, radii[i] * 0.45), belly, T_BODY, 5)
	var head: Vector3 = pts[6]
	var dir := Vector3(0, -0.3, 1)
	_maw(b, head + dir.normalized() * 1.0, dir, 1.05, 14, 0.5, Color("c04a6a"))
	_eyes(b, head + Vector3(0, 1.0, 0.5), Vector3.BACK, 0.8, 0.12)
	# żołądek: pulsujący, pomarańczowy blask pod skórą
	_ell(b, pts[3] + Vector3(0, 0.1, 0.1), Vector3(1.3, 0.9, 1.2), Color("ff8a2c"), T_GLOW, 6)
	for i in range(1, 6):
		var p: Vector3 = pts[i]
		_cone(b, p + Vector3(0, radii[i] * 0.9, -0.15), Vector3(0, 1, -0.5), 0.14, 0.55, BONE.darkened(0.1), T_BODY, 4)
	for s in [-1.0, 1.0]:
		_limb(b, Vector3(s * 1.1, 1.4, 0.9), Vector3(s * 2.0, 0.1, 1.9), 0.38, 0.18, dark, T_BODY, 5)


static func _kolos(b: MeshBuilder) -> void:
	var dark := Color("55306a")
	var pale := Color("a58bb8")
	var plate := Color("3e3150")
	# gigantyczny, wzniesiony tułów (ok. 11 m), oparty na potężnych odnóżach
	var pts := [Vector3(0, 1.8, -7.5), Vector3(0, 2.6, -5.0), Vector3(0, 3.8, -2.6), Vector3(0, 5.4, -0.8),
		Vector3(0, 7.4, 0.6), Vector3(0, 9.0, 1.9), Vector3(0, 10.0, 3.4)]
	var radii := [1.8, 2.5, 3.0, 3.1, 2.8, 2.4, 2.3]
	_chain(b, pts, radii, dark, dark.lightened(0.14), T_BODY, 8, 1.3)
	for i in range(1, 6):
		var p: Vector3 = pts[i]
		_ell(b, p + Vector3(0, -radii[i] * 0.3, radii[i] * 0.6), Vector3(radii[i] * 0.6, radii[i] * 0.5, radii[i] * 0.4), pale, T_BODY, 6)
	# pancerz z płyt na grzbiecie i długie kolce
	for i in range(1, 6):
		var p: Vector3 = pts[i]
		_ell(b, p + Vector3(0, radii[i] * 0.7, -0.3), Vector3(radii[i] * 0.9, radii[i] * 0.45, 0.8), plate, T_ARMOR, 6)
		_cone(b, p + Vector3(0, radii[i] * 1.05, -0.4), Vector3(0, 1, -0.5), 0.3, 1.6 + 0.3 * (i % 2), BONE.darkened(0.1), T_ARMOR, 4)
	var head: Vector3 = pts[6]
	var dir := Vector3(0, -0.25, 1)
	_maw(b, head + dir.normalized() * 2.0, dir, 1.9, 14, 0.9, Color("a8567a"))
	_eyes(b, head + Vector3(0, 1.9, 1.0), Vector3.BACK, 1.1, 0.26, 4)
	# worki jadowe wzdłuż boków
	for i in 6:
		var s := 1.0 if i % 2 == 0 else -1.0
		_ell(b, pts[2 + i / 2] + Vector3(s * 2.9, 0.3, 0.3), Vector3(0.5, 0.7, 0.5), SECOND, T_GLOW, 5)
	# cztery potężne filary-odnóża
	for i in 4:
		var s := 1.0 if i % 2 == 0 else -1.0
		var z := -5.0 if i < 2 else -0.5
		_limb(b, Vector3(s * 2.2, 3.4, z), Vector3(s * 3.8, 0.1, z + 0.9), 1.2, 0.6, dark, T_BODY, 6)
		_cone(b, Vector3(s * 3.8, 0.4, z + 0.9), Vector3(s * 0.3, -1, 0.5), 0.5, 0.7, BONE, T_BODY, 4)
	# macki wokół paszczy
	for i in 4:
		var s := 1.0 if i % 2 == 0 else -1.0
		_tentacle(b, head + Vector3(s * 1.5, -0.4 - 0.5 * (i / 2), 0.8), Vector3(s * 1.0, -0.2, 0.7), Vector3(0, 0, -s), 4, 1.2, 0.4, 0.1, 0.3, dark.lightened(0.08), SECOND, 3)


## Smok Królestwa Zaklętej Puszczy: zielone łuski, długa szyja, skrzydła (znaczniki 1..9 kołyszą końcówki), ogon.
static func _smok(b: MeshBuilder) -> void:
	var scale_col := Color("2f7a4a")
	var belly := Color("c9b87a")
	var pts := [Vector3(0, 3.2, -4.5), Vector3(0, 3.6, -2.5), Vector3(0, 3.9, -0.5), Vector3(0, 4.0, 1.2)]
	_chain(b, pts, [1.2, 1.6, 1.7, 1.4], scale_col, scale_col.lightened(0.1), T_BODY, 8, 1.3)
	_ell(b, Vector3(0, 3.4, 0.6), Vector3(1.3, 0.9, 2.2), belly, T_BODY, 6)
	# szyja i głowa
	var neck := [Vector3(0, 4.3, 2.0), Vector3(0, 5.0, 2.8), Vector3(0, 5.8, 3.5), Vector3(0, 6.3, 4.4)]
	_chain(b, neck, [0.8, 0.65, 0.55, 0.5], scale_col, scale_col.lightened(0.12), T_BODY, 7, 1.2)
	_maw(b, Vector3(0, 6.3, 5.3), Vector3(0, -0.1, 1), 0.75, 8, 0.3, Color("a8384a"))
	_eyes(b, Vector3(0, 6.7, 4.9), Vector3.BACK, 0.45, 0.14, 2)
	for s in [-1.0, 1.0]:
		_cone(b, Vector3(s * 0.4, 6.7, 4.2), Vector3(s * 0.5, 0.6, -1.0), 0.14, 1.1, BONE, T_ARMOR, 4)
	# nogi
	for i in 4:
		var sx := 1.0 if i % 2 == 0 else -1.0
		var z := -3.2 if i < 2 else 1.0
		_limb(b, Vector3(sx * 1.0, 3.0, z), Vector3(sx * 1.3, 0.1, z + 0.5), 0.6, 0.3, scale_col, T_BODY, 6)
		_cone(b, Vector3(sx * 1.3, 0.3, z + 0.7), Vector3(0, -0.2, 1), 0.25, 0.6, BONE, T_BODY, 4)
	# grzbiet z kolcami
	for i in 4:
		_cone(b, pts[i] + Vector3(0, 1.3, 0), Vector3(0, 1, -0.5), 0.25, 1.0, BONE.darkened(0.2), T_ARMOR, 4)
	# ogon: znaczniki 1..4 rosną ku końcowi
	var p := Vector3(0, 3.2, -5.2)
	for i in 5:
		var q := p + Vector3(0, -0.15 + 0.1 * i, -1.4)
		_limb(b, p, q, 0.9 - 0.16 * i, 0.74 - 0.16 * i, scale_col, 1 + i, 6)
		p = q
	# skrzydła: kości i błona, znaczniki 1..9 od barku do końca
	for s in [-1.0, 1.0]:
		var root := Vector3(s * 1.0, 4.6, -0.6)
		var prev := root
		for i in 5:
			var nxt := root + Vector3(s * (1.8 + 1.9 * i), 1.4 + 0.5 * i, -1.0 - 0.5 * i)
			var tg := 2 + i * 2 if i < 4 else 9
			_limb(b, prev, nxt, 0.22 - 0.03 * i, 0.18 - 0.03 * i, scale_col.darkened(0.15), tg, 5)
			_ell(b, (prev + nxt) * 0.5 + Vector3(0, -0.2, -1.2), Vector3(1.1, 0.05, 1.8), Color("86a85a"), tg, 5)
			prev = nxt

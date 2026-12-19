class_name UnitModels
extends RefCounted
## Siatki postaci w bitwie, sklejone z prymitywów (MeshBuilder). Ciało i broń
## to osobne siatki: broń obraca się przy cięciu wokół barku.
## Początek układu: stopy (lub kopyta), przód = +Z. Wymiary w metrach.
## Wygląd (czapka, broń) to czysta oprawa, więc siedzi w kodzie, nie w balansie.

const SKIN := Color("d9ad8a")
const DARK := Color("2b221c")
const WOOD := Color("6b4a2b")
const STEEL := Color("b9bec4")
const HORSE := [Color("5a3b22"), Color("3b2a1e"), Color("7a5534"), Color("2a2522"), Color("8c7a66")]

## id jednostki -> [czapka, broń, zbroja]
const LOOKS := {
	"czeladz": ["cap", "axe", false], "piechota_lanowa": ["kolpak", "sabre", false],
	"muszkieter": ["kolpak", "musket", false], "pacholek": ["kolpak", "sabre", false],
	"pancerny": ["helmet", "sabre", true], "husarz": ["helmet", "lance", true],
	"czern": ["cap", "scythe", false], "molojec": ["tall", "sabre", false],
	"kozak_rejestrowy": ["tall", "musket", false], "jezdziec_kozacki": ["tall", "sabre", false],
	"ordyniec": ["fur", "sabre", false], "lucznik_konny": ["fur", "bow", false], "mirza": ["fur", "sabre", true],
	"strzelec": ["tall", "musket", false], "bojar_konny": ["helmet", "sabre", true],
	"rozbojnik": ["hood", "axe", false], "hajdamaka": ["cap", "sabre", false],
}

## Wysokość barku (punkt obrotu broni) dla piechura i jeźdźca.
const SHOULDER_FOOT := Vector3(0.24, 1.38, 0.02)
const SHOULDER_RIDER := Vector3(0.24, 2.18, 0.02)

## Znaczniki części w alfie koloru wierzchołka (patrz shaders/unit.gdshader).
const LEG_A := 0.8
const LEG_B := 0.6
const HORSE_A := 0.4
const HORSE_B := 0.2

static var _cache := {}
static var _material: ShaderMaterial


## Materiał postaci: kolory wierzchołków, animacja nóg i błysk trafienia w shaderze.
static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load("res://shaders/unit.gdshader")
	return _material


static func look(uid: String) -> Array:
	return LOOKS.get(uid, ["cap", "sabre", false])


static func body(uid: String, mounted: bool, main: Color, second: Color, variant := 0) -> ArrayMesh:
	var key := "b|%s|%s|%s|%s|%d" % [uid, mounted, main.to_html(), second.to_html(), variant]
	if _cache.has(key):
		return _cache[key]
	var lk := look(uid)
	var b := MeshBuilder.new()
	var y0 := 0.0
	if mounted:
		_horse(b, HORSE[variant % HORSE.size()], lk[2], main)
		y0 = 0.8
		# nogi jeźdźca po bokach konia
		for sx in [-0.27, 0.27]:
			b.box(Vector3(0.13, 0.5, 0.16), DARK, Vector3(sx, y0 + 0.45, 0.05))
	else:
		for k in 2:
			var sx := -0.1 if k == 0 else 0.1
			var tag := LEG_A if k == 0 else LEG_B
			b.box(Vector3(0.15, 0.8, 0.17), Color(DARK.lerp(second, 0.25), tag), Vector3(sx, 0.4, 0.0))
			b.box(Vector3(0.16, 0.12, 0.24), Color(Color("1c1410"), tag), Vector3(sx, 0.06, 0.04))
	var torso := STEEL.lerp(main, 0.15) if lk[2] else main
	# żupan / kontusz: tułów rozszerzony u dołu
	b.cylinder(0.25, 0.75, torso, Vector3(0, y0 + 1.15, 0), 0.21, 8)
	b.cylinder(0.27, 0.18, main.darkened(0.15), Vector3(0, y0 + 0.82, 0), 0.25, 8)
	b.cylinder(0.26, 0.07, second, Vector3(0, y0 + 0.95, 0), -1.0, 8)  # pas
	# ramiona
	b.box(Vector3(0.12, 0.5, 0.13), torso.darkened(0.1), Vector3(-0.3, y0 + 1.18, 0.02))
	b.box(Vector3(0.12, 0.42, 0.13), torso.darkened(0.1), Vector3(0.3, y0 + 1.24, 0.06))
	b.sphere(0.14, SKIN, Vector3(0, y0 + 1.66, 0), 8)
	_hat(b, lk[0], main, second, y0 + 1.66)
	if uid == "husarz":
		# skrzydła na plecach
		for sx in [-0.16, 0.16]:
			b.box(Vector3(0.05, 1.1, 0.06), WOOD, Vector3(sx, y0 + 1.75, -0.24))
			b.box(Vector3(0.03, 0.9, 0.16), Color("efe9dc"), Vector3(sx, y0 + 1.85, -0.31))
	var mesh := b.commit()
	_cache[key] = mesh
	return mesh


static func _horse(b: MeshBuilder, col: Color, barded: bool, main: Color) -> void:
	b.box(Vector3(0.5, 0.55, 1.45), col, Vector3(0, 1.05, 0))
	b.box(Vector3(0.28, 0.62, 0.32), col, Vector3(0, 1.45, 0.66), 0.0)
	b.box(Vector3(0.24, 0.26, 0.55), col.darkened(0.08), Vector3(0, 1.72, 0.92))
	b.box(Vector3(0.08, 0.5, 0.1), Color("1c1410"), Vector3(0, 1.55, 0.5))  # grzywa
	for lx in [-0.16, 0.16]:
		for lz in [-0.52, 0.52]:
			var tag := HORSE_A if (lx < 0.0) == (lz > 0.0) else HORSE_B
			b.box(Vector3(0.12, 0.82, 0.13), Color(col.darkened(0.2), tag), Vector3(lx, 0.41, lz))
			b.box(Vector3(0.13, 0.1, 0.15), Color(Color("1c1410"), tag), Vector3(lx, 0.05, lz))
	b.box(Vector3(0.09, 0.5, 0.09), Color("1c1410"), Vector3(0, 0.95, -0.78))
	# czaprak w barwie frakcji
	b.box(Vector3(0.56, 0.3, 0.62), main.darkened(0.2) if not barded else STEEL.darkened(0.2), Vector3(0, 1.28, -0.05))


static func _hat(b: MeshBuilder, kind: String, main: Color, second: Color, head_y: float) -> void:
	match kind:
		"kolpak":
			b.cylinder(0.15, 0.2, Color("3a2418"), Vector3(0, head_y + 0.15, 0), 0.13, 8)
			b.box(Vector3(0.04, 0.16, 0.04), second, Vector3(0.05, head_y + 0.3, 0.08))
		"helmet":
			b.sphere(0.16, STEEL, Vector3(0, head_y + 0.06, 0), 8, 0.85)
			b.cone(0.05, 0.16, STEEL, Vector3(0, head_y + 0.26, 0), 6)
		"tall":
			b.cylinder(0.14, 0.32, main.darkened(0.3), Vector3(0, head_y + 0.2, 0), 0.11, 8)
			b.sphere(0.07, second, Vector3(0, head_y + 0.37, 0), 6)
		"fur":
			b.cylinder(0.16, 0.12, Color("4a3524"), Vector3(0, head_y + 0.1, 0), 0.16, 8)
			b.cone(0.13, 0.22, main.darkened(0.2), Vector3(0, head_y + 0.26, 0), 8)
		"hood":
			b.cone(0.2, 0.42, Color("3d3127"), Vector3(0, head_y + 0.12, -0.03), 8)
		_:
			b.cylinder(0.15, 0.1, Color("4a3a2a"), Vector3(0, head_y + 0.1, 0), 0.14, 8)


## Broń w układzie barku: w spoczynku skierowana w górę i lekko do przodu.
static func weapon(kind: String) -> ArrayMesh:
	var key := "w|" + kind
	if _cache.has(key):
		return _cache[key]
	var b := MeshBuilder.new()
	match kind:
		"sabre":
			b.box(Vector3(0.05, 0.16, 0.05), Color("3a2418"), Vector3(0, -0.05, 0.12))
			b.box(Vector3(0.16, 0.03, 0.05), UiTheme.GOLD_DEEP, Vector3(0, 0.04, 0.12))
			b.box(Vector3(0.03, 0.85, 0.07), STEEL, Vector3(0, 0.48, 0.14))
		"axe":
			b.box(Vector3(0.05, 0.95, 0.05), WOOD, Vector3(0, 0.35, 0.12))
			b.box(Vector3(0.04, 0.24, 0.2), STEEL.darkened(0.2), Vector3(0, 0.75, 0.2))
		"scythe":
			b.box(Vector3(0.05, 1.7, 0.05), WOOD, Vector3(0, 0.6, 0.12))
			b.box(Vector3(0.03, 0.6, 0.08), STEEL, Vector3(0, 1.55, 0.12))
		"lance":
			b.box(Vector3(0.07, 0.07, 3.6), Color("efe9dc"), Vector3(0, 0.05, 1.3))
			b.box(Vector3(0.02, 0.24, 0.4), Color("b8202e"), Vector3(0, 0.15, 2.6))
			b.cone(0.05, 0.25, STEEL, Vector3(0, 0.05, 3.2), 5)
		"musket":
			b.box(Vector3(0.07, 0.1, 0.5), WOOD, Vector3(0, -0.02, 0.1))
			b.box(Vector3(0.04, 0.04, 1.0), Color("2e2e30"), Vector3(0, 0.03, 0.8))
		"bow":
			b.box(Vector3(0.03, 1.1, 0.04), WOOD.darkened(0.2), Vector3(0, 0.2, 0.3))
			b.box(Vector3(0.01, 1.0, 0.01), Color("e8e0cc"), Vector3(0, 0.2, 0.22))
		"pistol":
			b.box(Vector3(0.05, 0.12, 0.18), WOOD, Vector3(0, 0.0, 0.08))
			b.box(Vector3(0.03, 0.03, 0.3), Color("2e2e30"), Vector3(0, 0.04, 0.3))
	var mesh := b.commit()
	_cache[key] = mesh
	return mesh


## Bohater: jeździec w złocie i karmazynie, z peleryną, kołpakiem z piórem i buzdyganem
## za pasem. Jedna siatka, rysowana osobno (nie w MultiMesh).
static func hero_body(main: Color, second: Color) -> ArrayMesh:
	var b := MeshBuilder.new()
	_horse(b, Color("e8e2d6"), false, UiTheme.GOLD_DEEP)
	var y0 := 0.8
	for sx in [-0.27, 0.27]:
		b.box(Vector3(0.13, 0.5, 0.16), Color("c8a020").darkened(0.5), Vector3(sx, y0 + 0.45, 0.05))
	b.cylinder(0.27, 0.8, main, Vector3(0, y0 + 1.15, 0), 0.22, 10)
	b.cylinder(0.28, 0.08, UiTheme.GOLD, Vector3(0, y0 + 0.95, 0), -1.0, 10)
	b.box(Vector3(0.62, 0.9, 0.06), second.darkened(0.1), Vector3(0, y0 + 1.05, -0.26))  # peleryna
	b.box(Vector3(0.13, 0.5, 0.14), main.darkened(0.1), Vector3(-0.32, y0 + 1.18, 0.02))
	b.box(Vector3(0.13, 0.42, 0.14), main.darkened(0.1), Vector3(0.32, y0 + 1.24, 0.06))
	b.sphere(0.15, SKIN, Vector3(0, y0 + 1.68, 0), 8)
	b.cylinder(0.17, 0.22, Color("2a1a12"), Vector3(0, y0 + 1.84, 0), 0.15, 10)
	b.box(Vector3(0.05, 0.36, 0.05), Color("f2ece0"), Vector3(0.08, y0 + 2.05, -0.04))
	b.box(Vector3(0.04, 0.05, 0.05), UiTheme.GOLD, Vector3(0.08, y0 + 1.9, 0.1))
	return b.commit()

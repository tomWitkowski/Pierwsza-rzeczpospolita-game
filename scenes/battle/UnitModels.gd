class_name UnitModels
extends RefCounted
## Siatki postaci w bitwie, sklejone z prymitywów (MeshBuilder). Ciało i broń
## to osobne siatki: broń obraca się przy cięciu wokół barku.
## Początek układu: stopy (lub kopyta), przód = +Z. Wymiary w metrach.
## Wygląd (czapka, broń, ubiór) to czysta oprawa, więc siedzi w kodzie, nie w balansie.

const SKIN := Color("d9ad8a")
const DARK := Color("2b221c")
const WOOD := Color("6b4a2b")
const STEEL := Color("b9bec4")
const MAIL := Color("8d949b")
const FUR := Color("4a3524")
const LEATHER := Color("3a2418")
## Liczba maści koni w shaderze (INSTANCE_CUSTOM.w = indeks / 8); 7 = biała (bohater).
const COATS := 7
const COAT_WHITE := 7

## id jednostki -> [czapka, broń, zbroja, ubiór]
const LOOKS := {
	"czeladz": ["cap", "axe", false, "peasant"], "piechota_lanowa": ["kolpak", "sabre", false, "kontusz"],
	"muszkieter": ["kolpak", "musket", false, "bandolier"], "pacholek": ["kolpak", "sabre", false, "kontusz"],
	"pancerny": ["misiurka", "sabre", true, "mail"], "husarz": ["helmet", "lance", true, "husar"],
	"czern": ["osel", "scythe", false, "sharo"], "molojec": ["tall", "sabre", false, "sharo"],
	"kozak_rejestrowy": ["kuczma", "musket", false, "sharo"], "jezdziec_kozacki": ["osel", "sabre", false, "sharo"],
	"ordyniec": ["fur", "sabre", false, "tatar"], "lucznik_konny": ["fur", "bow", false, "quiver"],
	"mirza": ["fur", "sabre", true, "tatar"],
	"strzelec": ["strzelec", "musket", false, "streltsy"], "bojar_konny": ["helmet", "sabre", true, "boyar"],
	"rozbojnik": ["hood", "axe", false, "rags"], "hajdamaka": ["cap", "sabre", false, "rags"],
}

## Wysokość barku (punkt obrotu broni) dla piechura i jeźdźca.
const SHOULDER_FOOT := Vector3(0.24, 1.38, 0.02)
const SHOULDER_RIDER := Vector3(0.24, 2.18, 0.02)

## Znaczniki części w alfie koloru wierzchołka (patrz shaders/unit.gdshader).
const LEG_A := 0.8
const LEG_B := 0.6
const HORSE_A := 0.4
const HORSE_B := 0.2
const HORSE_BODY := 0.5
const CLOTH := 0.95

static var _cache := {}
static var _material: ShaderMaterial


## Materiał postaci: kolory wierzchołków, animacja nóg i błysk trafienia w shaderze.
static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load("res://shaders/unit.gdshader")
	return _material


static func look(uid: String) -> Array:
	return LOOKS.get(uid, ["cap", "sabre", false, ""])


## Ile wariantów ubioru ma jednostka (kozacy: żupan czerwony albo niebieski).
static func variant_count(uid: String) -> int:
	return 2 if look(uid)[3] == "sharo" else 1


## Maść konia zakodowana w INSTANCE_CUSTOM.w dla jednostki o danym numerze.
static func coat_for(unit_id: int) -> float:
	return float(unit_id % COATS) / 8.0


static func _tbox(b: MeshBuilder, size: Vector3, col: Color, pos: Vector3, basis := Basis.IDENTITY) -> void:
	var m := BoxMesh.new()
	m.size = size
	b.add(m, col, Transform3D(basis, pos))


## Tarcza lub dysk zwrócony płasko w stronę osi X.
static func _disc(b: MeshBuilder, radius: float, thick: float, col: Color, pos: Vector3) -> void:
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = thick
	m.radial_segments = 10
	m.rings = 1
	b.add(m, col, Transform3D(Basis(Vector3.BACK, PI * 0.5), pos))


static func body(uid: String, mounted: bool, main: Color, second: Color, variant := 0) -> ArrayMesh:
	var key := "b|%s|%s|%s|%s|%d" % [uid, mounted, main.to_html(), second.to_html(), variant]
	if _cache.has(key):
		return _cache[key]
	var lk := look(uid)
	var style: String = lk[3]
	var b := MeshBuilder.new()
	var y0 := 0.0
	var coat := main
	var trousers := DARK.lerp(second, 0.25)
	match style:
		"sharo":
			# żupan na przemian czerwony i niebieski, szerokie szarawary w barwie przeciwnej
			coat = Color("a82f2a") if variant == 1 else Color("2c4f96")
			trousers = Color("2c4f96").darkened(0.1) if variant == 1 else Color("a82f2a")
		"rags":
			coat = main.lerp(Color("5a4a3a"), 0.65).darkened(0.1)
			trousers = Color("3c3228")
		"streltsy":
			trousers = Color("2a2a30")
		"tatar", "quiver":
			coat = main.lerp(Color("c8a46a"), 0.35)
			trousers = Color("5a4630")
	if mounted:
		_horse(b, style == "tatar" or style == "quiver", lk[2], main)
		y0 = 0.8
		var leg_col := trousers if style == "sharo" else DARK
		var leg_w := 0.2 if style == "sharo" else 0.13
		for sx in [-0.27, 0.27]:
			b.box(Vector3(leg_w, 0.5, 0.17), leg_col, Vector3(sx, y0 + 0.45, 0.05))
			b.box(Vector3(0.1, 0.2, 0.14), Color("1c1410"), Vector3(sx, y0 + 0.14, 0.07))
	else:
		for k in 2:
			var sx := -0.1 if k == 0 else 0.1
			var tag := LEG_A if k == 0 else LEG_B
			if style == "sharo":
				b.box(Vector3(0.25, 0.6, 0.24), Color(trousers, tag), Vector3(sx * 1.2, 0.5, 0.0))
				b.box(Vector3(0.15, 0.2, 0.2), Color(Color("1c1410"), tag), Vector3(sx * 1.2, 0.1, 0.03))
			else:
				b.box(Vector3(0.15, 0.8, 0.17), Color(trousers, tag), Vector3(sx, 0.4, 0.0))
				b.box(Vector3(0.16, 0.12, 0.24), Color(Color("1c1410"), tag), Vector3(sx, 0.06, 0.04))
	var torso := coat.lerp(STEEL if style == "husar" else MAIL, 0.3 if style == "husar" else 0.5) if lk[2] else coat
	var long_coat := (style == "streltsy" or style == "boyar") and true
	if long_coat and not mounted:
		# długi kaftan do łydek
		b.cylinder(0.3, 1.12, torso, Vector3(0, y0 + 0.83, 0), 0.22, 8)
		b.box(Vector3(0.04, 0.9, 0.02), second, Vector3(0, y0 + 0.9, 0.27))  # listwa guzików
		for r in 4:
			b.box(Vector3(0.3, 0.035, 0.03), Color("e6dcc0"), Vector3(0, y0 + 1.1 + r * 0.1, 0.25))
	else:
		# żupan / kontusz: tułów rozszerzony u dołu
		b.cylinder(0.25, 0.75, torso, Vector3(0, y0 + 1.15, 0), 0.21, 8)
		b.cylinder(0.27, 0.18, coat.darkened(0.15), Vector3(0, y0 + 0.82, 0), 0.25, 8)
		if style == "boyar":
			b.cylinder(0.36, 0.3, coat.darkened(0.1), Vector3(0, y0 + 0.7, 0), 0.27, 8)
	b.cylinder(0.26, 0.07, second, Vector3(0, y0 + 0.95, 0), -1.0, 8)  # pas
	# ramiona
	var arm := torso.darkened(0.1)
	b.box(Vector3(0.12, 0.5, 0.13), arm, Vector3(-0.3, y0 + 1.18, 0.02))
	b.box(Vector3(0.12, 0.42, 0.13), arm, Vector3(0.3, y0 + 1.24, 0.06))
	b.sphere(0.14, SKIN, Vector3(0, y0 + 1.66, 0), 8)
	_hat(b, lk[0], main, second, y0 + 1.66)
	_dress(b, style, uid, mounted, coat, second, y0, variant)
	var mesh := b.commit()
	_cache[key] = mesh
	return mesh


## Dodatki ubioru i oporządzenia zależne od formacji (po plecach, na piersi).
static func _dress(b: MeshBuilder, style: String, uid: String, mounted: bool, coat: Color, second: Color, y0: float, variant: int) -> void:
	match style:
		"husar":
			# skrzydła: dwa łuki z piór, skóra lamparcia na lewym ramieniu
			for side in [-1.0, 1.0]:
				_tbox(b, Vector3(0.04, 1.3, 0.05), WOOD, Vector3(side * 0.12, y0 + 2.0, -0.27), Basis(Vector3.BACK, -side * 0.22))
				for i in 6:
					var fl := 0.95 + 0.12 * i
					var ang: float = -side * (0.12 + 0.11 * i)
					var col := Color("f1ebde") if i % 2 == 0 else Color("e2d6bc")
					_tbox(b, Vector3(0.05, fl, 0.1), Color(col, CLOTH), Vector3(side * (0.1 + 0.075 * i), y0 + 1.5 + fl * 0.5, -0.3 - 0.01 * i), Basis(Vector3.BACK, ang))
			_tbox(b, Vector3(0.2, 0.75, 0.06), Color("c79a54"), Vector3(-0.17, y0 + 1.0, -0.22), Basis(Vector3.BACK, 0.12))
			for sp in 5:
				_tbox(b, Vector3(0.05, 0.05, 0.02), Color("2a1c14"), Vector3(-0.17 + (sp % 2) * 0.05, y0 + 0.75 + sp * 0.12, -0.255))
			b.box(Vector3(0.12, 0.1, 0.16), Color("c79a54"), Vector3(-0.31, y0 + 1.5, 0.0))
		"mail":
			b.cylinder(0.31, 0.26, MAIL, Vector3(0, y0 + 0.75, 0), 0.27, 8)
			b.cylinder(0.27, 0.12, MAIL.darkened(0.1), Vector3(0, y0 + 1.45, 0), 0.2, 8)
			_disc(b, 0.22, 0.05, second.darkened(0.1), Vector3(-0.42, y0 + 1.1, 0.12))
			_disc(b, 0.07, 0.08, STEEL, Vector3(-0.45, y0 + 1.1, 0.12))
		"boyar":
			b.cylinder(0.28, 0.1, Color("d8b440"), Vector3(0, y0 + 1.46, 0), -1.0, 8)  # kołnierz
			_tbox(b, Vector3(0.5, 0.7, 0.05), coat.lightened(0.1), Vector3(0, y0 + 1.0, -0.27))
			_disc(b, 0.2, 0.05, Color("d8b440"), Vector3(-0.42, y0 + 1.1, 0.12))
		"tatar", "quiver":
			b.cylinder(0.25, 0.14, FUR, Vector3(0, y0 + 1.48, 0), 0.2, 8)  # futrzany kołnierz
			if style == "quiver":
				_tbox(b, Vector3(0.1, 0.55, 0.12), LEATHER, Vector3(-0.14, y0 + 1.25, -0.28), Basis(Vector3.RIGHT, 0.15))
				for a in 4:
					_tbox(b, Vector3(0.025, 0.2, 0.025), Color("e8e0cc"), Vector3(-0.17 + a * 0.025, y0 + 1.62, -0.34), Basis(Vector3.RIGHT, 0.15))
			else:
				_disc(b, 0.17, 0.04, Color("8a5a30"), Vector3(-0.4, y0 + 1.12, 0.1))
		"streltsy":
			# berdysz na plecach i ładownice na piersi
			_tbox(b, Vector3(0.04, 1.7, 0.04), WOOD, Vector3(0.2, y0 + 1.2, -0.3), Basis(Vector3.RIGHT, -0.06))
			_tbox(b, Vector3(0.05, 0.5, 0.26), STEEL, Vector3(0.2, y0 + 1.85, -0.33), Basis(Vector3.RIGHT, -0.06))
			_tbox(b, Vector3(0.05, 0.26, 0.4), STEEL.darkened(0.1), Vector3(0.2, y0 + 1.97, -0.27))
			_tbox(b, Vector3(0.06, 0.6, 0.05), LEATHER, Vector3(0, y0 + 1.1, 0.27), Basis(Vector3.BACK, 0.7))
		"bandolier":
			_tbox(b, Vector3(0.07, 0.75, 0.04), LEATHER, Vector3(0, y0 + 1.1, 0.25), Basis(Vector3.BACK, 0.65))
			for a in 6:
				_tbox(b, Vector3(0.035, 0.1, 0.045), Color("d9c9a0"), Vector3(-0.2 + a * 0.08, y0 + 0.78 + a * 0.1, 0.27), Basis(Vector3.BACK, 0.65))
			b.box(Vector3(0.14, 0.16, 0.1), LEATHER, Vector3(0.18, y0 + 0.9, 0.2))
		"sharo":
			_tbox(b, Vector3(0.2, 0.035, 0.04), DARK, Vector3(0, y0 + 1.58, 0.13))  # wąsy
			b.box(Vector3(0.3, 0.09, 0.28), second.darkened(0.1), Vector3(0, y0 + 0.97, 0.0))  # szeroki pas
			if variant == 0:
				b.box(Vector3(0.1, 0.5, 0.05), Color("e0c060"), Vector3(0, y0 + 1.12, 0.24))
		"rags":
			for t in 5:
				var tc: Color = [Color("4a3a2a"), Color("6a5a40"), Color("2e2a24"), Color("5a3a30"), Color("463c2c")][t]
				b.box(Vector3(0.09, 0.2 + 0.05 * (t % 3), 0.04), tc, Vector3(-0.2 + t * 0.1, y0 + 0.68, 0.18 - 0.02 * (t % 2)))
			b.box(Vector3(0.3, 0.05, 0.3), Color("a08a5a"), Vector3(0, y0 + 0.97, 0.0))  # sznur
			b.box(Vector3(0.14, 0.14, 0.04), Color("6a4a30"), Vector3(0.1, y0 + 1.22, 0.24))  # łata
			b.sphere(0.2, Color("5a4630"), Vector3(0, y0 + 1.15, -0.3), 6)  # tobół
		"peasant":
			b.box(Vector3(0.3, 0.05, 0.28), Color("a08a5a"), Vector3(0, y0 + 0.97, 0.0))
		"kontusz":
			# żupan z wiszącymi rękawami kontusza
			b.box(Vector3(0.09, 0.55, 0.1), second.darkened(0.1), Vector3(-0.33, y0 + 0.95, -0.02))


static func _horse(b: MeshBuilder, small: bool, barded: bool, main: Color) -> void:
	# maść koloruje shader (INSTANCE_CUSTOM.w), dlatego siatka jest jasna
	var col := Color(0.95, 0.95, 0.95, HORSE_BODY)
	var dk := Color(0.8, 0.8, 0.8, HORSE_BODY)
	var hl := 1.25 if small else 1.45
	b.box(Vector3(0.5, 0.55, hl), col, Vector3(0, 1.05, 0))
	b.box(Vector3(0.28, 0.62, 0.32), col, Vector3(0, 1.45, hl * 0.45))
	b.box(Vector3(0.24, 0.26, 0.55), dk, Vector3(0, 1.72 if not small else 1.66, hl * 0.45 + 0.26))
	b.box(Vector3(0.08, 0.5, 0.1), Color("1c1410"), Vector3(0, 1.55, hl * 0.35))  # grzywa
	b.box(Vector3(0.06, 0.1, 0.06), dk, Vector3(-0.09, 1.9, hl * 0.45 + 0.05))
	b.box(Vector3(0.06, 0.1, 0.06), dk, Vector3(0.09, 1.9, hl * 0.45 + 0.05))
	for lx in [-0.16, 0.16]:
		for lz in [-hl * 0.36, hl * 0.36]:
			var tag := HORSE_A if (lx < 0.0) == (lz > 0.0) else HORSE_B
			b.box(Vector3(0.12, 0.82, 0.13), Color(0.7, 0.7, 0.7, tag), Vector3(lx, 0.41, lz))
			b.box(Vector3(0.13, 0.1, 0.15), Color(0.2, 0.17, 0.15, tag), Vector3(lx, 0.05, lz))
	var tail := 0.7 if small else 0.5
	b.box(Vector3(0.12 if small else 0.09, tail, 0.12 if small else 0.09), Color("1c1410"), Vector3(0, 0.95, -hl * 0.54))
	# czaprak w barwie frakcji; pancerz konia dla ciężkiej jazdy
	b.box(Vector3(0.56, 0.3, 0.62), main.darkened(0.2) if not barded else STEEL.darkened(0.2), Vector3(0, 1.28, -0.05))
	b.box(Vector3(0.2, 0.08, 0.3), LEATHER, Vector3(0, 1.36, -0.05))  # siodło


static func _hat(b: MeshBuilder, kind: String, main: Color, second: Color, head_y: float) -> void:
	match kind:
		"kolpak":
			b.cylinder(0.15, 0.2, Color("3a2418"), Vector3(0, head_y + 0.15, 0), 0.13, 8)
			b.box(Vector3(0.04, 0.16, 0.04), second, Vector3(0.05, head_y + 0.3, 0.08))
		"helmet":
			b.sphere(0.16, STEEL, Vector3(0, head_y + 0.06, 0), 8, 0.85)
			b.cone(0.05, 0.16, STEEL, Vector3(0, head_y + 0.26, 0), 6)
			_tbox(b, Vector3(0.02, 0.1, 0.02), STEEL, Vector3(0, head_y + 0.05, 0.16))  # nosal
		"misiurka":
			b.sphere(0.155, STEEL, Vector3(0, head_y + 0.07, 0), 8, 0.85)
			b.cone(0.03, 0.12, STEEL, Vector3(0, head_y + 0.25, 0), 5)
			b.cylinder(0.18, 0.22, MAIL, Vector3(0, head_y - 0.07, -0.02), 0.14, 8)  # kolczy rąbek
			_tbox(b, Vector3(0.02, 0.12, 0.02), STEEL, Vector3(0, head_y + 0.02, 0.16))
		"osel":
			# głowa ogolona, na ciemieniu osełedec zwisający za ucho
			b.sphere(0.13, SKIN.lightened(0.08), Vector3(0, head_y + 0.07, 0), 8, 0.7)
			b.box(Vector3(0.05, 0.05, 0.05), DARK, Vector3(0.0, head_y + 0.16, 0.0))
			_tbox(b, Vector3(0.04, 0.26, 0.04), DARK, Vector3(0.12, head_y + 0.06, 0.0), Basis(Vector3.FORWARD, 0.4))
		"kuczma":
			b.cylinder(0.16, 0.3, Color("2a2420"), Vector3(0, head_y + 0.18, 0), 0.15, 8)
			b.sphere(0.12, second, Vector3(0.06, head_y + 0.36, 0), 6, 0.6)  # wierzch (worek)
		"strzelec":
			b.cylinder(0.17, 0.1, FUR, Vector3(0, head_y + 0.08, 0), 0.17, 8)
			b.cylinder(0.12, 0.3, second.lerp(main, 0.3), Vector3(0, head_y + 0.28, 0), 0.17, 8)
		"tall":
			b.cylinder(0.14, 0.32, main.darkened(0.3), Vector3(0, head_y + 0.2, 0), 0.11, 8)
			b.sphere(0.07, second, Vector3(0, head_y + 0.37, 0), 6)
		"fur":
			b.cylinder(0.17, 0.14, FUR, Vector3(0, head_y + 0.1, 0), 0.17, 8)
			b.cone(0.14, 0.2, main.darkened(0.2), Vector3(0, head_y + 0.27, 0), 8)
			for sx in [-0.17, 0.17]:
				b.box(Vector3(0.07, 0.16, 0.12), FUR.darkened(0.15), Vector3(sx, head_y - 0.02, 0.0))  # nauszniki
		"hood":
			b.cone(0.2, 0.42, Color("3d3127"), Vector3(0, head_y + 0.12, -0.03), 8)
			_tbox(b, Vector3(0.1, 0.18, 0.04), Color("3d3127"), Vector3(0.0, head_y - 0.04, -0.2), Basis(Vector3.RIGHT, 0.4))
		_:
			b.cylinder(0.15, 0.1, Color("4a3a2a"), Vector3(0, head_y + 0.1, 0), 0.14, 8)
			if kind == "cap":
				b.box(Vector3(0.05, 0.12, 0.04), Color("b8a060"), Vector3(0.1, head_y + 0.18, 0.05))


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
			UnitModels._tbox(b, Vector3(0.03, 0.06, 0.7), STEEL, Vector3(0, 1.52, 0.45), Basis(Vector3.RIGHT, -0.2))
			UnitModels._tbox(b, Vector3(0.03, 0.05, 0.3), STEEL, Vector3(0, 1.45, 0.88), Basis(Vector3.RIGHT, -0.7))
		"lance":
			b.box(Vector3(0.07, 0.07, 3.6), Color("efe9dc"), Vector3(0, 0.05, 1.3))
			# proporczyk (tag tkaniny: faluje w shaderze)
			b.box(Vector3(0.012, 0.13, 0.55), Color(Color("c4222e"), UnitModels.CLOTH), Vector3(0, 0.15, 2.82))
			b.box(Vector3(0.012, 0.11, 0.5), Color(Color("f2ece0"), UnitModels.CLOTH), Vector3(0, 0.03, 2.8))
			b.cone(0.05, 0.25, STEEL, Vector3(0, 0.05, 3.2), 5)
		"musket":
			b.box(Vector3(0.07, 0.1, 0.5), WOOD, Vector3(0, -0.02, 0.1))
			b.box(Vector3(0.04, 0.04, 1.2), Color("2e2e30"), Vector3(0, 0.03, 0.9))
			b.box(Vector3(0.06, 0.08, 0.1), Color("5a5a5e"), Vector3(0, 0.0, 0.3))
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
	_horse(b, false, false, UiTheme.GOLD_DEEP)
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

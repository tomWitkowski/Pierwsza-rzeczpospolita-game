class_name UnitModels
extends RefCounted
## Siatki postaci w bitwie, sklejone z prymitywów (MeshBuilder): zaokrąglone głowy,
## zwężane kończyny, żupany, pasy, buty, szable przy boku, konie z czaprakami.
## Każda postać ma DWIE siatki: bliską (lod 0, ok. 600-900 trójkątów pieszy,
## do ok. 1800 z koniem) i dalszą (lod 1, 150-300), zbudowane tym samym kodem z
## mniejszą liczbą segmentów i bez drobiazgów. Broń z ręką jest częścią siatki ciała:
## obraca się w shaderze wokół barku (umowa znaczników w shaders/unit.gdshader).
## Początek układu: stopy (lub kopyta), przód = +Z. Wymiary w metrach.
## Wygląd to czysta oprawa, więc siedzi w kodzie, nie w balansie.

const SKIN := Color("d9ad8a")
const DARK := Color("2b221c")
const HAIR := Color("3b2a1c")
const WOOD := Color("6b4a2b")
const STEEL := Color("b9bec4")
const MAIL := Color("8d949b")
const FUR := Color("4a3524")
const LEATHER := Color("3a2418")
const BOOT := Color("2a1b14")
const GOLD := Color("d8b440")
const CREAM := Color("efe6d0")
## Liczba maści koni w shaderze; 7 = biała (bohater).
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
	# oddziały dodawane w kolejnych falach (frakcje)
	"dragon": ["kolpak", "musket", false, "bandolier"], "rajtar": ["misiurka", "sabre", true, "mail"],
	"arkebuzer": ["kolpak", "musket", false, "bandolier"], "piechota_wegierska": ["fur", "axe", false, "kontusz"],
	"kozak_rejestrowy_jazda": ["osel", "sabre", false, "sharo"], "serdiuk": ["kuczma", "sabre", false, "sharo"],
	"samopalnik": ["kuczma", "musket", false, "sharo"],
	"tatar_bej": ["fur", "sabre", true, "tatar"], "nogaj": ["fur", "bow", false, "quiver"],
	"pikinier": ["strzelec", "spear", false, "streltsy"], "rejtar": ["helmet", "sabre", true, "boyar"],
	"zbojnik": ["hood", "axe", false, "rags"], "watazka": ["kuczma", "sabre", false, "rags"],
	"banita_konny": ["hood", "sabre", false, "rags"],
	"towarzysz_husarski": ["helmet", "lance", true, "husar"], "kozak_zaporoski": ["osel", "sabre", false, "sharo"],
	"bej_tatarski": ["fur", "sabre", true, "tatar"], "pikinier_moskiewski": ["strzelec", "spear", false, "streltsy"],
	"rejtar_moskiewski": ["helmet", "sabre", true, "boyar"], "strzelec_carski": ["strzelec", "musket", false, "streltsy"],
	"chlop_buntownik": ["cap", "scythe", false, "peasant"],
	"_hero": ["kolpak", "sabre", false, "hero"],
	"gorol_strzelec": ["fur", "musket", false, "kontusz"], "gorol_ciupagarz": ["fur", "axe", false, "kontusz"],
	"jazda_gorska": ["fur", "sabre", false, "kontusz"],
	# Szwedzi (Swedes): niebiesko-żółte kaftany, filcowe kapelusze z piórem, skórzane kurty
	"szwedzki_pikinier": ["kapelusz", "spear", true, "swede"], "szwedzki_muszkieter": ["kapelusz", "musket", false, "swede"],
	"szwedzki_dragon": ["kapelusz", "musket", false, "swede"], "szwedzki_rajtar": ["helmet", "sabre", true, "swede"],
	"szwedzka_artyleria": ["kapelusz", "spear", false, "swede_gun"], "gwardia_szwedzka": ["kapelusz", "sabre", true, "swede_guard"],
	# orkowie (OrcModels): własne siatki, tu tylko rodzaj broni dla animacji ramienia
	"ork_topornik": ["", "axe", false, "orc"], "ork_lucznik": ["", "bow", false, "orc"], "ork_tarczownik": ["", "axe", true, "orc"],
	"ork_wilczy_jezdziec": ["", "sabre", false, "orc"], "ork_szaman": ["", "spear", false, "orc"], "ork_ogr": ["", "axe", false, "orc"],
	"ork_troll": ["", "axe", false, "orc"], "ork_wodz": ["", "axe", true, "orc"],
	# czarodzieje frakcji (WizardModels): własne siatki, tu tylko rodzaj broni dla animacji ramienia
	"zakonnik_egzorcysta": ["", "spear", false, "wizard"], "charakternik": ["", "spear", false, "wizard"], "szaman_stepowy": ["", "spear", false, "wizard"],
	"wolchw": ["", "spear", false, "wizard"], "runiarz": ["", "spear", false, "wizard"], "astrolog": ["", "spear", false, "wizard"],
	"wiedzma": ["", "spear", false, "wizard"], "larwa_umysl": ["", "spear", false, "wizard"], "ork_wrozbita": ["", "spear", false, "wizard"],
	"alchemik_szwedzki": ["", "spear", false, "wizard"], "elf_zaklinacz": ["", "spear", false, "wizard"],
}

## Słowa kluczowe w id, gdy jednostki nie ma w LOOKS: [fragment, wygląd].
const GUESS := [
	["kozak", ["kuczma", "sabre", false, "sharo"]], ["serdiuk", ["kuczma", "sabre", false, "sharo"]],
	["samopal", ["kuczma", "musket", false, "sharo"]], ["tatar", ["fur", "sabre", false, "tatar"]],
	["nogaj", ["fur", "bow", false, "quiver"]], ["bej", ["fur", "sabre", true, "tatar"]],
	["orda", ["fur", "sabre", false, "tatar"]], ["pikin", ["strzelec", "spear", false, "streltsy"]],
	["strzel", ["strzelec", "musket", false, "streltsy"]], ["bojar", ["helmet", "sabre", true, "boyar"]],
	["zboj", ["hood", "axe", false, "rags"]], ["banit", ["hood", "sabre", false, "rags"]],
	["watah", ["kuczma", "sabre", false, "rags"]], ["hajd", ["cap", "sabre", false, "rags"]],
	["rozb", ["hood", "axe", false, "rags"]], ["husar", ["helmet", "lance", true, "husar"]], ["towarzysz", ["helmet", "lance", true, "husar"]],
	["rejtar", ["helmet", "sabre", true, "boyar"]], ["rajtar", ["misiurka", "sabre", true, "mail"]], ["pancern", ["misiurka", "sabre", true, "mail"]],
	["arkebuz", ["kolpak", "musket", false, "bandolier"]], ["muszkiet", ["kolpak", "musket", false, "bandolier"]],
	["dragon", ["kolpak", "musket", false, "bandolier"]], ["lucz", ["fur", "bow", false, "quiver"]],
	["szwed", ["kapelusz", "musket", false, "swede"]],
	["elf_lucznik", ["hood", "bow", false, "quiver"]], ["elf_zwiad", ["hood", "bow", false, "quiver"]], ["krasnolud_kusznik", ["kolpak", "musket", false, "bandolier"]],
	["krasnolud", ["helmet", "axe", true, "mail"]], ["jelen", ["hood", "spear", false, "tatar"]], ["niedzwie", ["helmet", "sabre", true, "mail"]],
		["chlop", ["cap", "axe", false, "peasant"]], ["czelad", ["cap", "axe", false, "peasant"]],
]

## Barki: punkt obrotu ramienia z bronią (piechur / jeździec). Zgodne z shaderem.
const SHOULDER_FOOT := Vector3(0.25, 1.4, 0.0)
const RIDER_Y := 0.62
const SHOULDER_RIDER := Vector3(0.25, 2.02, 0.0)

## Znaczniki części w alfie koloru wierzchołka (round(alfa*20), patrz shader).
const LEG_A := 0.8       # 16 lewa noga piechura
const LEG_B := 0.6       # 12 prawa noga
const HORSE_A := 0.4     # 8 nogi konia (przekątna)
const HORSE_B := 0.2     # 4
const HORSE_BODY := 0.5  # 10 korpus konia (maść)
const ARM_L := 0.7       # 14 lewa ręka piechura (wymach)
const ARM_FOOT := 0.1    # 2 ręka z bronią piechura
const ARM_RIDER := 0.15  # 3 ręka z bronią jeźdźca
const PENNON := 0.85     # 17 proporzec (faluje i obraca się z lancą)
const CLOTH := 0.95      # 19 tkanina i włosie (faluje)
const T_RIDER := 0.3     # 6 tułów jeźdźca (kołysanie na koniu)

static var _cache := {}
static var _material: ShaderMaterial


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load("res://shaders/unit.gdshader")
	return _material


## Rasy baśniowe (frakcja basn): elfy smuklejsze i wyższe, krasnoludy niskie i brodate.
static var _kin := ""

static func kin(uid: String) -> String:
	if uid.begins_with("elf"):
		return "elf"
	if uid.begins_with("krasnolud"):
		return "dwarf"
	return ""


## Skala całej postaci (mnożona w BattleView jak u orków).
static func kin_scale(uid: String) -> float:
	match kin(uid):
		"elf": return 1.07
		"dwarf": return 0.8
	return 1.0


static func look(uid: String) -> Array:
	if LOOKS.has(uid):
		return LOOKS[uid]
	for g in GUESS:
		if uid.find(g[0]) >= 0:
			return g[1]
	return ["kolpak", "sabre", false, "kontusz"]


## Ile wariantów ubioru ma jednostka (kozacy: żupan czerwony albo niebieski).
static func variant_count(uid: String) -> int:
	if OrcModels.is_orc(uid):
		return OrcModels.variant_count(uid)
	if WizardModels.is_wizard(uid):
		return 1
	return 2 if look(uid)[3] == "sharo" else 1


## Maść konia: indeks 0..6 zapisany w INSTANCE_CUSTOM.w.
static func coat_index(unit_id: int) -> int:
	return unit_id % COATS


static func coat_for(unit_id: int) -> float:
	return float(coat_index(unit_id)) / 8.0


# --- prymitywy ---

static func _ct(c: Color, t: float) -> Color:
	return Color(c.r, c.g, c.b, t)


static func _basis_y(up: Vector3) -> Basis:
	var axis := Vector3.UP.cross(up)
	var al := axis.length()
	if al < 0.0001:
		return Basis.IDENTITY if up.y > 0.0 else Basis(Vector3.RIGHT, PI)
	return Basis(axis / al, acos(clampf(up.y, -1.0, 1.0)))


## Zwężana kończyna od p0 (promień r0) do p1 (promień r1).
static func _limb(b: MeshBuilder, p0: Vector3, p1: Vector3, r0: float, r1: float, col: Color, seg := 6, caps := false) -> void:
	var d := p1 - p0
	var l := d.length()
	if l < 0.001:
		return
	var m := CylinderMesh.new()
	m.bottom_radius = r0
	m.top_radius = r1
	m.height = l
	m.radial_segments = seg
	m.rings = 0
	m.cap_top = caps
	m.cap_bottom = caps
	b.add(m, col, Transform3D(_basis_y(d / l), (p0 + p1) * 0.5))


## Elipsoida (kula ze skalą r).
static func _ball(b: MeshBuilder, c: Vector3, r: Vector3, col: Color, seg := 8, rings := 4, rot := Basis.IDENTITY) -> void:
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = seg
	m.rings = rings
	b.add(m, col, Transform3D(rot * Basis.from_scale(r), c))


## Ścięty stożek (walec o różnych promieniach), opcjonalnie spłaszczony w XZ.
static func _tube(b: MeshBuilder, c: Vector3, r_bot: float, r_top: float, h: float, col: Color, seg := 8, sx := 1.0, sz := 1.0, cap_top := true, rot := Basis.IDENTITY) -> void:
	var m := CylinderMesh.new()
	m.bottom_radius = r_bot
	m.top_radius = r_top
	m.height = h
	m.radial_segments = seg
	m.rings = 0
	m.cap_top = cap_top
	m.cap_bottom = false
	b.add(m, col, Transform3D(rot * Basis.from_scale(Vector3(sx, 1.0, sz)), c))


static func _tbox(b: MeshBuilder, size: Vector3, col: Color, pos: Vector3, basis := Basis.IDENTITY) -> void:
	var m := BoxMesh.new()
	m.size = size
	b.add(m, col, Transform3D(basis, pos))


## Tarcza lub dysk zwrócony płasko w stronę osi X.
static func _disc(b: MeshBuilder, radius: float, thick: float, col: Color, pos: Vector3, seg := 10) -> void:
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = thick
	m.radial_segments = seg
	m.rings = 0
	b.add(m, col, Transform3D(Basis(Vector3.BACK, PI * 0.5), pos))


## Stożek ustawiony wzdłuż Y (czubek w górę) w danym punkcie.
static func _cone(b: MeshBuilder, base: Vector3, r: float, h: float, col: Color, seg := 6, rot := Basis.IDENTITY) -> void:
	var m := CylinderMesh.new()
	m.bottom_radius = r
	m.top_radius = 0.0
	m.height = h
	m.radial_segments = seg
	m.rings = 0
	m.cap_top = false
	b.add(m, col, Transform3D(rot, base + rot * Vector3(0, h * 0.5, 0)))


## Ostrze złożone z prostych odcinków; zwraca koniec (kąt = pochylenie do przodu).
static func _blade(b: MeshBuilder, p0: Vector3, ang: float, length: float, w: float, th: float, col: Color) -> Vector3:
	var dir := Vector3(0, cos(ang), sin(ang))
	_tbox(b, Vector3(th, length, w), col, p0 + dir * length * 0.5, Basis(Vector3.RIGHT, ang))
	return p0 + dir * length


# --- budowa ciała ---

## lod 0 = siatka bliska, 1 = daleka.
static func body(uid: String, mounted: bool, main: Color, second: Color, variant := 0, lod := 0) -> ArrayMesh:
	if OrcModels.is_orc(uid):
		return OrcModels.body(uid, mounted, main, second, variant, lod)
	if WizardModels.is_wizard(uid):
		return WizardModels.body(uid, mounted, main, second, variant, lod)
	var lk := look(uid)
	return _build(uid, mounted, main, second, variant, lod, lk[1])


static func _build(uid: String, mounted: bool, main: Color, second: Color, variant: int, lod: int, wkind: String) -> ArrayMesh:
	var key := "b|%s|%s|%s|%s|%d|%d|%s" % [uid, mounted, main.to_html(), second.to_html(), variant, lod, wkind]
	if _cache.has(key):
		return _cache[key]
	var lk := look(uid)
	var style: String = lk[3]
	var armored: bool = lk[2]
	var near := lod == 0
	var seg := 8 if near else 5
	var b := MeshBuilder.new()
	var y0 := RIDER_Y if mounted else 0.0
	var tt := T_RIDER if mounted else 1.0
	var coat := main
	var trousers := DARK.lerp(second, 0.25)
	_kin = kin(uid)
	match style:
		"sharo":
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
		"peasant":
			coat = main.lerp(Color("b8a88a"), 0.55)
			trousers = Color("6a5a44")
		"hero":
			trousers = Color("2a1a14")
	if _kin == "elf":
		coat = main.lerp(Color("3d6e45"), 0.55)
		trousers = Color("4a5a3c")
	elif _kin == "dwarf":
		coat = main.lerp(Color("7a4e2c"), 0.5)
		trousers = Color("3a2a1e")
	var torso := coat
	if armored:
		torso = coat.lerp(STEEL if style == "husar" else MAIL, 0.3 if style == "husar" else 0.5)
	if mounted:
		_horse(b, style == "tatar" or style == "quiver", armored and (style == "husar" or style == "boyar"), main, second, near, style == "hero")
		_rider_legs(b, style, trousers, y0, tt, near)
	else:
		_foot_legs(b, style, trousers, near)
	_torso(b, style, coat, torso, second, y0, tt, near, seg, mounted)
	_left_arm(b, style, torso, y0, near, mounted)
	_head(b, style, y0, tt, near)
	_hat(b, lk[0], main, second, y0 + 1.66, tt, near)
	_dress(b, style, mounted, coat, second, y0, variant, tt, near)
	_weapon_arm(b, wkind, torso.darkened(0.1), mounted, near, second)
	var mesh := b.commit()
	_cache[key] = mesh
	return mesh


static func _foot_legs(b: MeshBuilder, style: String, trousers: Color, near: bool) -> void:
	var lseg := 6 if near else 4
	var wide := style == "sharo"
	for k in 2:
		var sx := -0.1 if k == 0 else 0.1
		var tag := LEG_A if k == 0 else LEG_B
		var tr := _ct(trousers, tag)
		var bt := _ct(BOOT, tag)
		var bx := sx * (1.2 if wide else 1.0)
		if not near:
			_limb(b, Vector3(bx, 0.9, 0), Vector3(bx, 0.46, 0.0), 0.13 if wide else 0.088, 0.1 if wide else 0.07, tr, 4)
			_limb(b, Vector3(bx, 0.5, 0.0), Vector3(bx, 0.1, 0.0), 0.075, 0.062, bt, 4)
			_tbox(b, Vector3(0.125, 0.085, 0.27), bt, Vector3(bx, 0.045, 0.06))
			continue
		if wide:
			# szerokie szarawary wpuszczone w buty
			_limb(b, Vector3(bx, 0.9, 0), Vector3(bx, 0.4, 0.02), 0.15, 0.115, tr, lseg)
		else:
			_limb(b, Vector3(sx, 0.9, 0), Vector3(sx, 0.48, 0.02), 0.092, 0.068, tr, lseg)
		_limb(b, Vector3(bx, 0.5, 0.02), Vector3(bx, 0.1, 0.0), 0.075, 0.062, bt, lseg)
		_tbox(b, Vector3(0.125, 0.085, 0.27), bt, Vector3(bx, 0.045, 0.06))
		if near:
			_tbox(b, Vector3(0.12, 0.03, 0.06), _ct(Color("160e0a"), tag), Vector3(bx, 0.015, -0.03))  # obcas
			_tube(b, Vector3(bx, 0.43, 0.01), 0.095, 0.088, 0.09, bt, lseg)  # cholewa
			_ball(b, Vector3(bx, 0.48, 0.05), Vector3(0.07, 0.065, 0.06), tr, 5, 2)  # kolano


static func _rider_legs(b: MeshBuilder, style: String, trousers: Color, y0: float, tt: float, near: bool) -> void:
	var lseg := 6 if near else 4
	var wide := style == "sharo"
	for sx in [-1.0, 1.0]:
		if not near:
			_limb(b, Vector3(sx * 0.16, y0 + 0.88, -0.02), Vector3(sx * 0.3, y0 + 0.56, 0.2), 0.1, 0.08, _ct(trousers, tt), 4)
			_limb(b, Vector3(sx * 0.3, y0 + 0.58, 0.2), Vector3(sx * 0.33, y0 + 0.2, 0.12), 0.075, 0.06, _ct(BOOT, tt), 4)
			_tbox(b, Vector3(0.12, 0.08, 0.26), _ct(BOOT, tt), Vector3(sx * 0.33, y0 + 0.13, 0.19))
			continue
		_limb(b, Vector3(sx * 0.16, y0 + 0.88, -0.02), Vector3(sx * 0.3, y0 + 0.56, 0.2), 0.12 if wide else 0.098, 0.095 if wide else 0.075, _ct(trousers, tt), lseg)
		_limb(b, Vector3(sx * 0.3, y0 + 0.58, 0.2), Vector3(sx * 0.33, y0 + 0.2, 0.12), 0.078, 0.06, _ct(BOOT, tt), lseg)
		_tbox(b, Vector3(0.12, 0.08, 0.26), _ct(BOOT, tt), Vector3(sx * 0.33, y0 + 0.13, 0.19))
		_tube(b, Vector3(sx * 0.31, y0 + 0.48, 0.15), 0.095, 0.09, 0.1, _ct(BOOT, tt), lseg)  # cholewa


static func _torso(b: MeshBuilder, style: String, coat: Color, torso: Color, second: Color, y0: float, tt: float, near: bool, seg: int, mounted: bool) -> void:
	var long_coat := (style == "streltsy" or style == "boyar") and not mounted
	var hem := 0.3 if long_coat else (0.5 if style == "boyar" else 0.6)
	# tułów: talia -> pierś, spłaszczony z przodu
	_tube(b, Vector3(0, y0 + 1.18, 0), 0.2, 0.255, 0.52, _ct(torso, tt), seg, 1.14, 0.78)
	_ball(b, Vector3(0, y0 + 1.42, 0), Vector3(0.29, 0.11, 0.2), _ct(torso, tt), seg if near else 4, 2)  # barki
	# skrzydła żupana / poły kaftana
	var skirt_h := 0.93 - hem
	_tube(b, Vector3(0, y0 + hem + skirt_h * 0.5, 0), 0.33 if long_coat else 0.3, 0.22, skirt_h, _ct(coat.darkened(0.12), tt), seg, 1.1, 0.86, false)
	# pas z końcami
	_tube(b, Vector3(0, y0 + 0.97, 0), 0.232, 0.232, 0.085, _ct(second, tt), seg, 1.14, 0.8)
	if near:
		_tbox(b, Vector3(0.06, 0.3, 0.025), _ct(second.lightened(0.1), tt), Vector3(0.17, y0 + 0.78, 0.2), Basis(Vector3.FORWARD, 0.08))
		_tbox(b, Vector3(0.1, 0.1, 0.04), _ct(GOLD, tt), Vector3(0, y0 + 0.97, 0.2))  # sprzączka
		# szabla w pochwie przy lewym biodrze
		_limb(b, Vector3(-0.26, y0 + 0.92, 0.02), Vector3(-0.31, y0 + 0.3, -0.34), 0.03, 0.028, _ct(LEATHER, tt), 5)
		_tbox(b, Vector3(0.05, 0.03, 0.04), _ct(GOLD, tt), Vector3(-0.27, y0 + 0.9, 0.0))
		# guziki na piersi
		for i in 3:
			var y := 1.34 - i * 0.11
			var r := 0.2 + 0.055 * (y - 0.92) / 0.52
			_tbox(b, Vector3(0.028, 0.028, 0.02), _ct(GOLD, tt), Vector3(0.0, y0 + y, r * 0.78 + 0.006))
		_tube(b, Vector3(0, y0 + 1.5, 0), 0.065, 0.06, 0.1, _ct(SKIN, tt), 6)  # szyja
	else:
		_tbox(b, Vector3(0.03, 0.2, 0.03), _ct(LEATHER, tt), Vector3(-0.28, y0 + 0.6, -0.1), Basis(Vector3.RIGHT, 0.4))


static func _left_arm(b: MeshBuilder, style: String, torso: Color, y0: float, near: bool, mounted: bool) -> void:
	var tag := T_RIDER if mounted else ARM_L
	var sl := torso.darkened(0.1)
	var s := Vector3(-0.27, y0 + 1.39, 0.0)
	var el := Vector3(-0.31, y0 + 1.11, 0.0)
	var wr := Vector3(-0.3, y0 + 0.86, 0.1)
	if mounted:
		el = Vector3(-0.3, y0 + 1.12, 0.1)
		wr = Vector3(-0.2, y0 + 1.02, 0.34)
	if not near:
		_limb(b, s, wr, 0.065, 0.05, _ct(sl, tag), 4)
		return
	var aseg := 6
	_limb(b, s, el, 0.07, 0.058, _ct(sl, tag), aseg)
	_limb(b, el, wr, 0.058, 0.048, _ct(sl, tag), aseg)
	if style == "kontusz" and near:
		_tbox(b, Vector3(0.09, 0.5, 0.1), _ct(torso.lightened(0.05), tag), Vector3(-0.34, y0 + 1.0, -0.04))  # wiszący rękaw kontusza
	_ball(b, wr + Vector3(0, -0.05, 0.02), Vector3(0.05, 0.055, 0.05), _ct(SKIN, tag), 5, 2)
	_tube(b, wr + Vector3(0, 0.0, 0.0), 0.056, 0.052, 0.05, _ct(torso.lightened(0.2), tag), 6)  # mankiet
	_ball(b, wr + Vector3(0.02, -0.09, 0.05), Vector3(0.024, 0.03, 0.03), _ct(SKIN, tag), 4, 2)  # kciuk


static func _head(b: MeshBuilder, style: String, y0: float, tt: float, near: bool) -> void:
	var hy := y0 + 1.66
	var skin := SKIN if _kin != "elf" else SKIN.lightened(0.18)
	if style == "tatar" or style == "quiver":
		skin = SKIN.darkened(0.1)
	elif style == "streltsy" or style == "boyar":
		skin = SKIN.lightened(0.04)
	var hair := HAIR
	var beard := style == "streltsy" or style == "boyar" or style == "rags" or _kin == "dwarf"
	if style == "streltsy" or style == "boyar":
		hair = Color("6b4220")
	elif style == "sharo" or style == "tatar" or style == "quiver":
		hair = Color("181210")
	elif style == "kontusz" or style == "bandolier" or style == "hero" or style.begins_with("swede"):
		hair = Color("c9a45c") if style.begins_with("swede") else Color("5a3c22")
	_ball(b, Vector3(0, hy, 0.01), Vector3(0.122, 0.136, 0.13), _ct(skin, tt), 8 if near else 5, 4 if near else 2)
	if not near:
		return
	_ball(b, Vector3(0, hy + 0.04, -0.035), Vector3(0.127, 0.11, 0.115), _ct(hair, tt), 6, 2)  # włosy z tyłu
	_ball(b, Vector3(0, hy - 0.015, 0.125), Vector3(0.026, 0.034, 0.03), _ct(skin.darkened(0.07), tt), 4, 2)  # nos
	for sx in [-1.0, 1.0]:
		_tbox(b, Vector3(0.026, 0.02, 0.014), _ct(DARK, tt), Vector3(sx * 0.047, hy + 0.025, 0.122))  # oczy
		_tbox(b, Vector3(0.045, 0.012, 0.014), _ct(hair, tt), Vector3(sx * 0.047, hy + 0.05, 0.12))  # brwi
		_ball(b, Vector3(sx * 0.12, hy - 0.005, 0.0), Vector3(0.018, 0.034, 0.026), _ct(skin, tt), 4, 2)  # uszy
	# szczęka, białka z źrenicami, usta, kości policzkowe
	_ball(b, Vector3(0, hy - 0.075, 0.07), Vector3(0.085, 0.06, 0.08), _ct(skin, tt), 6, 2)
	for sx in [-1.0, 1.0]:
		_tbox(b, Vector3(0.034, 0.024, 0.01), _ct(CREAM, tt), Vector3(sx * 0.047, hy + 0.025, 0.128))
		_tbox(b, Vector3(0.014, 0.02, 0.01), _ct(Color("2a1c14"), tt), Vector3(sx * 0.047, hy + 0.025, 0.133))
		_ball(b, Vector3(sx * 0.07, hy - 0.03, 0.09), Vector3(0.03, 0.025, 0.03), _ct(skin.lightened(0.04), tt), 4, 2)
	_tbox(b, Vector3(0.05, 0.012, 0.012), _ct(skin.darkened(0.35), tt), Vector3(0, hy - 0.078, 0.128))
	if style == "kontusz" or style == "bandolier" or style == "hero" or style.begins_with("swede"):
		for sx in [-1.0, 1.0]:  # bakenbardy
			_tbox(b, Vector3(0.016, 0.06, 0.03), _ct(hair, tt), Vector3(sx * 0.115, hy - 0.04, 0.05))
	# wąsy: poziomy pas i opadające końce
	var mc := hair if style != "sharo" else Color("12100e")
	_tbox(b, Vector3(0.1, 0.022, 0.03), _ct(mc, tt), Vector3(0, hy - 0.052, 0.122))
	for sx in [-1.0, 1.0]:
		_tbox(b, Vector3(0.025, 0.07, 0.022), _ct(mc, tt), Vector3(sx * 0.062, hy - 0.075, 0.115), Basis(Vector3.BACK, -sx * 0.25))
	if _kin == "dwarf":
		# krasnolud: ruda, gęsta broda do piersi
		_ball(b, Vector3(0, hy - 0.17, 0.08), Vector3(0.12, 0.19, 0.09), _ct(Color("8a4a22"), tt), 6, 3)
	elif beard:
		_ball(b, Vector3(0, hy - 0.115, 0.06), Vector3(0.088, 0.1, 0.075), _ct(hair if style != "rags" else Color("3a3028"), tt), 6, 2)
	if _kin == "elf":
		# elf: długie, spiczaste uszy i jasne włosy do ramion
		for sx in [-1.0, 1.0]:
			_tbox(b, Vector3(0.022, 0.12, 0.03), _ct(skin, tt), Vector3(sx * 0.135, hy + 0.04, -0.01), Basis(Vector3.BACK, -sx * 0.55))
		_ball(b, Vector3(0, hy - 0.06, -0.07), Vector3(0.12, 0.17, 0.07), _ct(Color("e8dca8"), tt), 6, 2)


static func _hat(b: MeshBuilder, kind: String, main: Color, second: Color, hy: float, tt: float, near: bool) -> void:
	var seg := 8 if near else 5
	match kind:
		"kolpak":
			var crown := second.lerp(main, 0.35).darkened(0.25)
			_tube(b, Vector3(0, hy + 0.1, 0), 0.15, 0.142, 0.11, _ct(FUR, tt), seg)  # obrzeże z futra
			_tube(b, Vector3(0, hy + 0.245, 0), 0.138, 0.09, 0.19, _ct(crown, tt), seg)
			_ball(b, Vector3(0.015, hy + 0.34, 0), Vector3(0.09, 0.05, 0.09), _ct(crown, tt), 6, 2)
			if near:
				_ball(b, Vector3(0.07, hy + 0.15, 0.125), Vector3(0.026, 0.026, 0.02), _ct(GOLD, tt), 5, 2)  # broszka
				_limb(b, Vector3(0.07, hy + 0.17, 0.1), Vector3(0.13, hy + 0.5, 0.0), 0.012, 0.004, _ct(CREAM, CLOTH), 4)  # pióro czapli
				_limb(b, Vector3(0.07, hy + 0.17, 0.1), Vector3(0.09, hy + 0.44, 0.07), 0.01, 0.003, _ct(CREAM.darkened(0.1), CLOTH), 4)
		"kapelusz":
			# filcowy kapelusz z szerokim rondem, wywiniętym z boku, i piórem
			_tube(b, Vector3(0, hy + 0.07, 0), 0.27, 0.25, 0.025, _ct(Color("3a2e22"), tt), seg)
			_tube(b, Vector3(0, hy + 0.17, 0), 0.16, 0.135, 0.2, _ct(Color("3a2e22"), tt), seg)
			if near:
				_tube(b, Vector3(0, hy + 0.12, 0), 0.165, 0.165, 0.035, _ct(second, tt), seg, 1.0, 1.0, false)  # żółta tasiemka
				_limb(b, Vector3(-0.14, hy + 0.16, 0.05), Vector3(-0.24, hy + 0.34, -0.1), 0.014, 0.005, _ct(CREAM, CLOTH), 4)  # pióro
				_limb(b, Vector3(-0.14, hy + 0.16, 0.05), Vector3(-0.2, hy + 0.3, 0.05), 0.012, 0.004, _ct(CREAM.darkened(0.1), CLOTH), 4)
		"helmet":
			_ball(b, Vector3(0, hy + 0.06, 0), Vector3(0.152, 0.145, 0.158), _ct(STEEL, tt), seg, 4)
			_cone(b, Vector3(0, hy + 0.2, 0), 0.035, 0.15, _ct(STEEL, tt), 5 if near else 4)
			_tbox(b, Vector3(0.02, 0.15, 0.025), _ct(STEEL, tt), Vector3(0, hy + 0.0, 0.15))  # nosal
			if near:
				for sx in [-1.0, 1.0]:
					_tbox(b, Vector3(0.025, 0.11, 0.1), _ct(STEEL.darkened(0.1), tt), Vector3(sx * 0.14, hy - 0.04, 0.02))  # policzki
				_tbox(b, Vector3(0.2, 0.1, 0.03), _ct(STEEL.darkened(0.12), tt), Vector3(0, hy - 0.03, -0.14), Basis(Vector3.RIGHT, 0.25))  # karczek
				_tbox(b, Vector3(0.018, 0.04, 0.24), _ct(STEEL.darkened(0.05), tt), Vector3(0, hy + 0.2, 0.0))  # grzebień
		"misiurka":
			_ball(b, Vector3(0, hy + 0.07, 0), Vector3(0.15, 0.14, 0.155), _ct(STEEL, tt), seg, 4)
			_cone(b, Vector3(0, hy + 0.19, 0), 0.03, 0.12, _ct(STEEL, tt), 5)
			_tube(b, Vector3(0, hy - 0.08, -0.02), 0.19, 0.15, 0.2, _ct(MAIL, tt), seg, 1.0, 1.0, false)  # kolczy rąbek
			_tbox(b, Vector3(0.02, 0.13, 0.025), _ct(STEEL, tt), Vector3(0, hy + 0.0, 0.15))
		"osel":
			_ball(b, Vector3(0, hy + 0.045, 0), Vector3(0.12, 0.1, 0.125), _ct(SKIN.lightened(0.08), tt), seg, 3)  # ogolona głowa
			_ball(b, Vector3(0.0, hy + 0.15, 0.0), Vector3(0.035, 0.03, 0.035), _ct(DARK, tt), 5, 2)
			_limb(b, Vector3(0.0, hy + 0.15, 0.0), Vector3(0.12, hy + 0.03, 0.0), 0.022, 0.012, _ct(DARK, CLOTH), 4)  # osełedec
			_limb(b, Vector3(0.12, hy + 0.03, 0.0), Vector3(0.14, hy - 0.16, 0.02), 0.014, 0.007, _ct(DARK, CLOTH), 4)
		"kuczma":
			_tube(b, Vector3(0, hy + 0.17, 0), 0.165, 0.15, 0.28, _ct(Color("2a2420"), tt), seg)
			_ball(b, Vector3(0.07, hy + 0.34, 0), Vector3(0.11, 0.08, 0.11), _ct(second, tt), 6, 2)  # wierzch (worek)
			if near:
				_limb(b, Vector3(0.12, hy + 0.32, 0), Vector3(0.2, hy + 0.12, 0.0), 0.022, 0.012, _ct(second.darkened(0.1), CLOTH), 4)
				_ball(b, Vector3(0.2, hy + 0.1, 0.0), Vector3(0.02, 0.03, 0.02), _ct(GOLD, CLOTH), 4, 2)
		"strzelec":
			var cc := second.lerp(main, 0.3)
			_tube(b, Vector3(0, hy + 0.09, 0), 0.17, 0.165, 0.1, _ct(FUR, tt), seg)
			_tube(b, Vector3(0, hy + 0.28, 0), 0.15, 0.185, 0.3, _ct(cc, tt), seg)
			_tube(b, Vector3(0, hy + 0.44, 0), 0.18, 0.18, 0.02, _ct(cc.darkened(0.2), tt), seg)
		"tall":
			_tube(b, Vector3(0, hy + 0.2, 0), 0.145, 0.105, 0.34, _ct(main.darkened(0.3), tt), seg)
			_ball(b, Vector3(0, hy + 0.38, 0), Vector3(0.075, 0.05, 0.075), _ct(second, tt), 6, 2)
			if near:
				_tube(b, Vector3(0, hy + 0.06, 0), 0.15, 0.15, 0.04, _ct(FUR, tt), seg)
		"fur":
			_tube(b, Vector3(0, hy + 0.1, 0), 0.172, 0.168, 0.14, _ct(FUR, tt), seg)
			_cone(b, Vector3(0, hy + 0.17, 0), 0.15, 0.2, _ct(main.darkened(0.2), tt), seg)
			if near:
				for sx in [-1.0, 1.0]:
					_tbox(b, Vector3(0.07, 0.16, 0.12), _ct(FUR.darkened(0.15), tt), Vector3(sx * 0.17, hy - 0.02, 0.0))  # nauszniki
		"hood":
			_cone(b, Vector3(0, hy - 0.11, -0.03), 0.2, 0.44, _ct(Color("3d3127"), tt), seg)
			_tube(b, Vector3(0, hy - 0.03, -0.04), 0.2, 0.18, 0.14, _ct(Color("352a21"), tt), seg, 1.0, 1.0, false)
			if near:
				_tbox(b, Vector3(0.1, 0.18, 0.04), _ct(Color("3d3127"), tt), Vector3(0.0, hy - 0.06, -0.2), Basis(Vector3.RIGHT, 0.4))
		_:
			_ball(b, Vector3(0, hy + 0.1, 0), Vector3(0.15, 0.085, 0.15), _ct(Color("4a3a2a"), tt), seg, 3)
			_tube(b, Vector3(0, hy + 0.06, 0), 0.19, 0.19, 0.02, _ct(Color("3a2c20"), tt), seg)
			if kind == "cap" and near:
				_limb(b, Vector3(0.1, hy + 0.17, 0.05), Vector3(0.14, hy + 0.34, 0.03), 0.012, 0.004, _ct(Color("b8a060"), CLOTH), 4)


## Dodatki ubioru zależne od formacji (po plecach, na piersi).
static func _dress(b: MeshBuilder, style: String, mounted: bool, coat: Color, second: Color, y0: float, variant: int, tt: float, near: bool) -> void:
	var seg := 8 if near else 5
	match style:
		"husar":
			# napierśnik, naramienniki, skóra lamparcia i skrzydła
			_ball(b, Vector3(0, y0 + 1.22, 0.04), Vector3(0.235, 0.3, 0.18), _ct(STEEL, tt), seg, 4)
			_tube(b, Vector3(0, y0 + 1.42, 0), 0.27, 0.26, 0.06, _ct(GOLD, tt), seg, 1.14, 0.8)
			for sx in [-1.0, 1.0]:
				_ball(b, Vector3(sx * 0.3, y0 + 1.42, 0), Vector3(0.1, 0.07, 0.11), _ct(STEEL, tt), 6, 2)
			_wings(b, y0, near)
			_tbox(b, Vector3(0.2, 0.7, 0.05), _ct(Color("c79a54"), tt), Vector3(-0.17, y0 + 1.0, -0.22), Basis(Vector3.BACK, 0.12))
			if near:
				for sp in 4:
					_tbox(b, Vector3(0.05, 0.05, 0.015), _ct(Color("2a1c14"), tt), Vector3(-0.17 + (sp % 2) * 0.06, y0 + 0.72 + sp * 0.09, -0.25))
			_ball(b, Vector3(-0.3, y0 + 1.46, 0.0), Vector3(0.1, 0.06, 0.13), _ct(Color("c79a54"), tt), 6, 2)
		"mail":
			_tube(b, Vector3(0, y0 + 0.75, 0), 0.31, 0.27, 0.26, _ct(MAIL, tt), seg, 1.1, 0.88, false)
			_tube(b, Vector3(0, y0 + 1.45, 0), 0.27, 0.2, 0.12, _ct(MAIL.darkened(0.1), tt), seg, 1.14, 0.85)
			_disc(b, 0.22, 0.05, _ct(second.darkened(0.1), tt), Vector3(-0.42, y0 + 1.1, 0.12))
			if near:
				_disc(b, 0.07, 0.08, _ct(STEEL, tt), Vector3(-0.45, y0 + 1.1, 0.12), 8)
		"boyar":
			_tube(b, Vector3(0, y0 + 1.46, 0), 0.26, 0.24, 0.1, _ct(GOLD, tt), seg, 1.14, 0.85)  # stójka
			_tbox(b, Vector3(0.5, 0.7, 0.04), _ct(coat.lightened(0.12), tt), Vector3(0, y0 + 1.0, -0.27))
			_disc(b, 0.2, 0.05, _ct(GOLD, tt), Vector3(-0.42, y0 + 1.1, 0.12))
			if near:
				_ball(b, Vector3(-0.45, y0 + 1.1, 0.12), Vector3(0.05, 0.05, 0.05), _ct(second, tt), 5, 2)
		"tatar", "quiver":
			_tube(b, Vector3(0, y0 + 1.48, 0), 0.25, 0.2, 0.14, _ct(FUR, tt), seg, 1.14, 0.85)  # futrzany kołnierz
			if style == "quiver":
				_tbox(b, Vector3(0.1, 0.55, 0.12), _ct(LEATHER, tt), Vector3(-0.14, y0 + 1.25, -0.28), Basis(Vector3.RIGHT, 0.15))
				if near:
					for a in 4:
						_limb(b, Vector3(-0.17 + a * 0.025, y0 + 1.52, -0.3), Vector3(-0.17 + a * 0.025, y0 + 1.7, -0.34), 0.012, 0.008, _ct(CREAM, CLOTH), 4)
			else:
				_disc(b, 0.17, 0.04, _ct(Color("8a5a30"), tt), Vector3(-0.4, y0 + 1.12, 0.1))
				if near:
					_disc(b, 0.04, 0.06, _ct(GOLD, tt), Vector3(-0.42, y0 + 1.12, 0.1), 6)
		"streltsy":
			if not mounted:
				_limb(b, Vector3(0.2, y0 + 0.4, -0.3), Vector3(0.2, y0 + 1.95, -0.33), 0.022, 0.02, _ct(WOOD, tt), 5)  # berdysz
				_tbox(b, Vector3(0.04, 0.5, 0.26), _ct(STEEL, tt), Vector3(0.2, y0 + 1.82, -0.33))
				_tbox(b, Vector3(0.04, 0.2, 0.06), _ct(STEEL.darkened(0.1), tt), Vector3(0.2, y0 + 2.1, -0.33))
			_tbox(b, Vector3(0.06, 0.62, 0.04), _ct(LEATHER, tt), Vector3(0, y0 + 1.1, 0.2), Basis(Vector3.BACK, 0.7))
			if near:
				for r in 4:
					_tbox(b, Vector3(0.3, 0.03, 0.025), _ct(CREAM, tt), Vector3(0, y0 + 1.1 + r * 0.08, 0.2))  # sznurowania
		"swede", "swede_gun", "swede_guard":
			# skórzana kurta (buff coat), żółta szarfa przez pierś, dwanaście apostołów na bandolecie
			var buff := Color("b88b52") if style != "swede_guard" else Color("d8c8a0")
			_tube(b, Vector3(0, y0 + 1.22, 0), 0.215, 0.27, 0.44, _ct(buff, tt), seg, 1.14, 0.8, false)
			_tbox(b, Vector3(0.085, 0.86, 0.04), _ct(second, tt), Vector3(0, y0 + 1.08, 0.2), Basis(Vector3.BACK, -0.62))
			if near:
				for a in 5:
					_tbox(b, Vector3(0.03, 0.09, 0.035), _ct(Color("d9c9a0"), tt), Vector3(0.2 - a * 0.08, y0 + 0.78 + a * 0.1, 0.23), Basis(Vector3.BACK, -0.62))
			if style == "swede_guard":
				_tube(b, Vector3(0, y0 + 1.46, 0), 0.27, 0.25, 0.07, _ct(GOLD, tt), seg, 1.14, 0.85)  # kołnierz-gorget
				_tbox(b, Vector3(0.5, 0.7, 0.04), _ct(coat.lightened(0.1), tt), Vector3(0, y0 + 1.0, -0.27))  # płaszcz
			elif style == "swede_gun":
				# armata pułkowa przy nodze: lufa na drewnianej łożu z kołami
				_tbox(b, Vector3(0.22, 0.12, 0.8), _ct(WOOD, tt), Vector3(0.62, y0 + 0.38, 0.35))
				_limb(b, Vector3(0.62, y0 + 0.5, 0.0), Vector3(0.62, y0 + 0.5, 0.95), 0.1, 0.075, _ct(Color("4a4238"), tt), seg, true)
				for sx in [-1.0, 1.0]:
					_disc(b, 0.26, 0.05, _ct(WOOD.darkened(0.15), tt), Vector3(0.62 + sx * 0.14, y0 + 0.28, 0.3), seg)
		"bandolier":
			_tbox(b, Vector3(0.07, 0.8, 0.035), _ct(LEATHER, tt), Vector3(0, y0 + 1.1, 0.19), Basis(Vector3.BACK, 0.65))
			if near:
				for a in 6:
					_tbox(b, Vector3(0.035, 0.1, 0.04), _ct(Color("d9c9a0"), tt), Vector3(-0.2 + a * 0.08, y0 + 0.78 + a * 0.1, 0.23), Basis(Vector3.BACK, 0.65))
			_tbox(b, Vector3(0.14, 0.16, 0.1), _ct(LEATHER, tt), Vector3(0.18, y0 + 0.88, 0.2))
		"sharo":
			_tbox(b, Vector3(0.34, 0.1, 0.3), _ct(second.darkened(0.1), tt), Vector3(0, y0 + 0.97, 0.0))  # szeroki pas
			if variant == 0 and near:
				_tbox(b, Vector3(0.1, 0.5, 0.03), _ct(Color("e0c060"), tt), Vector3(0, y0 + 1.12, 0.2))
			_tbox(b, Vector3(0.28, 0.05, 0.05), _ct(Color("c8b048"), tt), Vector3(0, y0 + 1.36, 0.19))  # lamówka
		"rags":
			for t in 5:
				var tc: Color = [Color("4a3a2a"), Color("6a5a40"), Color("2e2a24"), Color("5a3a30"), Color("463c2c")][t]
				_tbox(b, Vector3(0.09, 0.2 + 0.05 * (t % 3), 0.03), _ct(tc, tt), Vector3(-0.2 + t * 0.1, y0 + 0.62, 0.17 - 0.02 * (t % 2)))
			_tbox(b, Vector3(0.3, 0.05, 0.28), _ct(Color("a08a5a"), tt), Vector3(0, y0 + 0.97, 0.0))
			_tbox(b, Vector3(0.14, 0.14, 0.03), _ct(Color("6a4a30"), tt), Vector3(0.1, y0 + 1.22, 0.2))
			_ball(b, Vector3(0, y0 + 1.15, -0.3), Vector3(0.2, 0.2, 0.17), _ct(Color("5a4630"), tt), 6, 2)  # tobół
		"peasant":
			_tbox(b, Vector3(0.3, 0.05, 0.28), _ct(Color("a08a5a"), tt), Vector3(0, y0 + 0.97, 0.0))
			if near:
				_tbox(b, Vector3(0.12, 0.12, 0.03), _ct(Color("7a5a3a"), tt), Vector3(-0.1, y0 + 1.2, 0.2))
		"kontusz":
			if near:
				_tube(b, Vector3(0, y0 + 1.46, 0), 0.26, 0.24, 0.07, _ct(second, tt), 8, 1.14, 0.85)
			# delia przerzucona przez lewe ramię, z futrzanym kołnierzem
			_ball(b, Vector3(-0.28, y0 + 1.44, -0.02), Vector3(0.12, 0.09, 0.15), _ct(FUR, tt), 6, 3)
			_tbox(b, Vector3(0.1, 0.5, 0.2), _ct(second.darkened(0.15), CLOTH), Vector3(-0.31, y0 + 1.2, -0.12), Basis(Vector3.BACK, 0.1))
			_tbox(b, Vector3(0.12, 0.04, 0.22), _ct(GOLD, CLOTH), Vector3(-0.32, y0 + 0.95, -0.12), Basis(Vector3.BACK, 0.1))
		"hero":
			# peleryna, złote lamowanie, buzdygan za pasem
			_tbox(b, Vector3(0.62, 0.95, 0.05), _ct(second.darkened(0.1), CLOTH), Vector3(0, y0 + 1.0, -0.27), Basis(Vector3.RIGHT, 0.06))
			_tube(b, Vector3(0, y0 + 1.46, 0), 0.27, 0.25, 0.08, _ct(GOLD, tt), seg, 1.14, 0.85)
			_tube(b, Vector3(0, y0 + 0.97, 0), 0.245, 0.245, 0.09, _ct(GOLD, tt), seg, 1.14, 0.82)
			if near:
				_limb(b, Vector3(0.26, y0 + 0.9, 0.0), Vector3(0.3, y0 + 0.5, 0.25), 0.02, 0.02, _ct(WOOD, tt), 5)
				_ball(b, Vector3(0.3, y0 + 0.48, 0.27), Vector3(0.05, 0.05, 0.05), _ct(GOLD, tt), 6, 2)


## Skrzydła husarskie: dwa łuki na plecach z rzędami piór.
static func _wings(b: MeshBuilder, y0: float, near: bool) -> void:
	for side in [-1.0, 1.0]:
		_tbox(b, Vector3(0.035, 1.25, 0.04), _ct(WOOD, 0.4), Vector3(side * 0.12, y0 + 1.95, -0.27), Basis(Vector3.BACK, -side * 0.22))
		var n := 5 if near else 3
		var step := 7.0 / float(n)
		for i in n:
			var k := float(i) / float(n - 1)
			var fl := 0.95 + 0.7 * k
			var ang: float = -side * (0.1 + 0.12 * i * step)
			var col := CREAM if i % 2 == 0 else CREAM.darkened(0.12)
			_tbox(b, Vector3(0.085, fl * 0.85, 0.012), _ct(col, CLOTH), Vector3(side * (0.1 + 0.075 * i * step), y0 + 1.5 + fl * 0.5, -0.3 - 0.012 * i), Basis(Vector3.BACK, ang))


## Ręka z bronią w układzie ciała; obraca się w shaderze wokół barku.
static func _weapon_arm(b: MeshBuilder, kind: String, sleeve: Color, mounted: bool, near: bool, second: Color) -> void:
	var tag := ARM_RIDER if mounted else ARM_FOOT
	var s := SHOULDER_RIDER if mounted else SHOULDER_FOOT
	var h := s
	match kind:
		"musket": h += Vector3(0.0, -0.1, 0.4)
		"bow": h += Vector3(0.0, -0.12, 0.34)
		"lance": h += Vector3(0.0, -0.3, 0.26)
		"pistol": h += Vector3(0.0, -0.2, 0.4)
		_: h += Vector3(0.0, -0.3, 0.2)
	var el := s + Vector3(0.05, -0.29, clampf((h.z - s.z) * 0.3, -0.05, 0.12))
	if near:
		_limb(b, s, el, 0.07, 0.058, _ct(sleeve, tag), 6)
		_limb(b, el, h + Vector3(0, 0.03, 0), 0.058, 0.046, _ct(sleeve, tag), 6)
		_ball(b, h, Vector3(0.05, 0.055, 0.05), _ct(SKIN, tag), 5, 2)
		_tube(b, h + Vector3(0, 0.055, 0.01), 0.056, 0.052, 0.05, _ct(second.lightened(0.05), tag), 6)  # mankiet
		_ball(b, h + Vector3(0.0, -0.045, 0.02), Vector3(0.024, 0.03, 0.03), _ct(SKIN, tag), 4, 2)  # kciuk
	else:
		_limb(b, s, h, 0.065, 0.05, _ct(sleeve, tag), 4)
	_wpn(b, kind, h, tag, near)


static func _wpn(b: MeshBuilder, kind: String, h: Vector3, tag: float, near: bool) -> void:
	var steel := _ct(STEEL, tag)
	var wood := _ct(WOOD, tag)
	match kind:
		"axe":
			_limb(b, h + Vector3(0, -0.3, 0), h + Vector3(0, 0.72, 0.0), 0.024, 0.02, wood, 5)
			_tbox(b, Vector3(0.035, 0.22, 0.2), _ct(STEEL.darkened(0.2), tag), h + Vector3(0, 0.62, 0.09))
			if near:
				_tbox(b, Vector3(0.03, 0.08, 0.08), _ct(STEEL.darkened(0.3), tag), h + Vector3(0, 0.62, -0.06))
		"scythe":
			_limb(b, h + Vector3(0, -0.4, 0), h + Vector3(0, 1.5, 0.0), 0.026, 0.02, wood, 5)
			var p := _blade(b, h + Vector3(0, 1.5, 0), 1.45, 0.5, 0.07, 0.015, steel)
			if near:
				p = _blade(b, p, 1.1, 0.3, 0.05, 0.012, steel)
				_blade(b, p, 0.5, 0.14, 0.03, 0.01, steel)
		"spear":
			_limb(b, h + Vector3(0, -0.5, 0), h + Vector3(0, 1.7, 0.0), 0.026, 0.02, wood, 5)
			_cone(b, h + Vector3(0, 1.7, 0), 0.045, 0.28, steel, 5)
		"lance":
			_limb(b, h + Vector3(0, 0, -0.9), h + Vector3(0, 0, 3.2), 0.032, 0.02, _ct(CREAM, tag), 5 if near else 4)
			if near:
				_disc(b, 0.07, 0.03, _ct(LEATHER, tag), h + Vector3(0, 0, 0.18), 6)
				_cone(b, h + Vector3(0, 0, 3.2), 0.05, 0.26, steel, 5, Basis(Vector3.RIGHT, PI * 0.5))
			# proporzec: faluje w shaderze i obraca się z lancą
			_tbox(b, Vector3(0.012, 0.14, 0.6), _ct(Color("c4222e"), PENNON), h + Vector3(0, 0.08, 2.62))
			_tbox(b, Vector3(0.012, 0.12, 0.55), _ct(Color("f2ece0"), PENNON), h + Vector3(0, -0.04, 2.6))
		"musket":
			_tbox(b, Vector3(0.06, 0.13, 0.55), wood, h + Vector3(0, 0.03, -0.18))
			_tbox(b, Vector3(0.04, 0.045, 1.2), _ct(Color("2e2e30"), tag), h + Vector3(0, 0.07, 0.72))
			if near:
				_tbox(b, Vector3(0.07, 0.09, 0.12), _ct(Color("5a5a5e"), tag), h + Vector3(0, 0.06, 0.12))
				_tbox(b, Vector3(0.02, 0.03, 0.5), _ct(WOOD.darkened(0.2), tag), h + Vector3(0, 0.03, 0.4))
		"bow":
			if not near:
				_limb(b, h + Vector3(0, -0.5, -0.15), h + Vector3(0, 0.5, -0.15), 0.025, 0.02, _ct(WOOD.darkened(0.2), tag), 4)
				return
			var p1 := h + Vector3(0, 0.32, -0.04)
			var p2 := h + Vector3(0, 0.6, -0.2)
			var q1 := h + Vector3(0, -0.32, -0.04)
			var q2 := h + Vector3(0, -0.6, -0.2)
			var bw := _ct(WOOD.darkened(0.2), tag)
			_limb(b, h, p1, 0.026, 0.02, bw, 4)
			_limb(b, p1, p2, 0.02, 0.012, bw, 4)
			_limb(b, h, q1, 0.026, 0.02, bw, 4)
			_limb(b, q1, q2, 0.02, 0.012, bw, 4)
			_limb(b, p2, q2, 0.004, 0.004, _ct(CREAM, tag), 3)
		"pistol":
			_tbox(b, Vector3(0.05, 0.12, 0.18), wood, h)
			_tbox(b, Vector3(0.03, 0.03, 0.32), _ct(Color("2e2e30"), tag), h + Vector3(0, 0.05, 0.22))
		_:
			# szabla: rękojeść, jelec, lekko wygięte ostrze
			if not near:
				_blade(b, h + Vector3(0, 0.09, 0), 0.1, 0.85, 0.045, 0.014, steel)
				return
			_limb(b, h + Vector3(0, -0.08, 0), h + Vector3(0, 0.06, 0), 0.02, 0.02, _ct(LEATHER, tag), 5)
			_ball(b, h + Vector3(0, -0.09, 0), Vector3(0.025, 0.025, 0.025), _ct(GOLD, tag), 4, 2)
			_tbox(b, Vector3(0.16, 0.025, 0.04), _ct(GOLD, tag), h + Vector3(0, 0.075, 0))
			var p := _blade(b, h + Vector3(0, 0.09, 0), 0.04, 0.5, 0.045, 0.014, steel)
			_blade(b, p, 0.22, 0.4, 0.045, 0.014, steel)


## Samodzielna siatka broni (w układzie ciała): do testów i podglądu.
static func weapon(kind: String) -> ArrayMesh:
	var key := "w|" + kind
	if _cache.has(key):
		return _cache[key]
	var b := MeshBuilder.new()
	_wpn(b, kind, SHOULDER_FOOT + Vector3(0, -0.3, 0.2), ARM_FOOT, true)
	var mesh := b.commit()
	_cache[key] = mesh
	return mesh


# --- koń ---

static func _horse(b: MeshBuilder, small: bool, barded: bool, main: Color, second: Color, near: bool, hero: bool) -> void:
	# maść koloruje shader (INSTANCE_CUSTOM.w), dlatego siatka jest jasna
	var seg := 8 if near else 5
	var rg := 4 if near else 2
	var lseg := 6 if near else 4
	var col := Color(0.95, 0.95, 0.95, HORSE_BODY)
	var dk := Color(0.78, 0.78, 0.78, HORSE_BODY)
	var hl := 1.25 if small else 1.45
	# tułów: dwie elipsoidy (pierś i zad)
	_ball(b, Vector3(0, 1.1, hl * 0.17), Vector3(0.28, 0.32, hl * 0.37), col, seg, rg)
	_ball(b, Vector3(0, 1.09, -hl * 0.17), Vector3(0.28, 0.31, hl * 0.37), col, seg, rg)
	# szyja i głowa
	_limb(b, Vector3(0, 1.2, hl * 0.3), Vector3(0, 1.8, hl * 0.5), 0.18, 0.1, col, lseg)
	_limb(b, Vector3(0, 1.82, hl * 0.5), Vector3(0, 1.56, hl * 0.5 + 0.4), 0.105, 0.062, dk, lseg, not near)
	if near:
		_ball(b, Vector3(0, 1.545, hl * 0.5 + 0.42), Vector3(0.068, 0.062, 0.075), Color(0.55, 0.52, 0.5, HORSE_BODY), 6, 2)
		for sx in [-1.0, 1.0]:
			_cone(b, Vector3(sx * 0.065, 1.86, hl * 0.5 - 0.03), 0.035, 0.13, dk, 4)
	var hair := Color("1c1410")
	if near:
		for sx in [-1.0, 1.0]:
			_tbox(b, Vector3(0.02, 0.025, 0.02), _ct(DARK, 1.0), Vector3(sx * 0.1, 1.76, hl * 0.5 + 0.12))  # oko
	# grzywa i ogon (włosie faluje w shaderze)
	_limb(b, Vector3(0, 1.92, hl * 0.46), Vector3(0, 1.36, hl * 0.26), 0.05, 0.06, _ct(hair, CLOTH), 4)
	if near:
		_ball(b, Vector3(0, 1.93, hl * 0.52), Vector3(0.04, 0.05, 0.06), _ct(hair, CLOTH), 4, 2)  # czupryna
	var tail := 0.7 if small else 0.6
	if near:
		_limb(b, Vector3(0, 1.28, -hl * 0.5), Vector3(0, 1.05, -hl * 0.62), 0.06, 0.05, _ct(hair, CLOTH), 4)
		_limb(b, Vector3(0, 1.05, -hl * 0.62), Vector3(0, 1.05 - tail, -hl * 0.66), 0.05, 0.02, _ct(hair, CLOTH), 4)
	else:
		_limb(b, Vector3(0, 1.28, -hl * 0.5), Vector3(0, 1.05 - tail, -hl * 0.66), 0.06, 0.025, _ct(hair, CLOTH), 3)
	# nogi: udo i nadpęcie, kopyto
	var lz_f := hl * 0.34
	for lx in [-0.17, 0.17]:
		for lz in [-lz_f, lz_f]:
			var tag := HORSE_A if (lx < 0.0) == (lz > 0.0) else HORSE_B
			var lc := Color(0.74, 0.74, 0.74, tag)
			if not near:
				_limb(b, Vector3(lx, 0.92, lz), Vector3(lx, 0.05, lz), 0.1, 0.05, lc, 4)
				continue
			_limb(b, Vector3(lx, 0.92, lz), Vector3(lx, 0.46, lz), 0.115, 0.064, lc, lseg)
			_limb(b, Vector3(lx, 0.46, lz), Vector3(lx, 0.1, lz), 0.052, 0.045, lc, 5)
			_tube(b, Vector3(lx, 0.05, lz + 0.01), 0.065, 0.055, 0.1, Color(0.2, 0.17, 0.15, tag), 5)
	# czaprak w barwie frakcji, siodło, strzemiona
	var cloth := main.darkened(0.15)
	if barded:
		cloth = STEEL.darkened(0.15)
	if hero:
		cloth = Color("7a1a22")
	_tbox(b, Vector3(0.58, 0.04, 0.6), _ct(cloth, 1.0), Vector3(0, 1.4, -0.05))
	for sx in [-1.0, 1.0]:
		_tbox(b, Vector3(0.03, 0.3, 0.55), _ct(cloth, 1.0), Vector3(sx * 0.3, 1.22, -0.05), Basis(Vector3.FORWARD, sx * 0.1))
		_tbox(b, Vector3(0.035, 0.04, 0.57), _ct(GOLD if hero else second, 1.0), Vector3(sx * 0.325, 1.07, -0.05), Basis(Vector3.FORWARD, sx * 0.1))
	_tbox(b, Vector3(0.3, 0.06, 0.5), _ct(LEATHER, 1.0), Vector3(0, 1.43, -0.05))
	if near:
		_tbox(b, Vector3(0.16, 0.12, 0.05), _ct(LEATHER, 1.0), Vector3(0, 1.5, 0.2))
		_tbox(b, Vector3(0.2, 0.14, 0.05), _ct(LEATHER, 1.0), Vector3(0, 1.5, -0.3))
		for sx in [-1.0, 1.0]:
			_limb(b, Vector3(sx * 0.3, 1.4, 0.05), Vector3(sx * 0.34, 0.97, 0.12), 0.012, 0.012, _ct(LEATHER, 1.0), 3)
		_limb(b, Vector3(0, 1.52, hl * 0.3), Vector3(0, 1.58, hl * 0.5 + 0.38), 0.008, 0.008, _ct(LEATHER, 1.0), 3)  # wodze
	if near:
		for sx in [-1.0, 1.0]:
			_ball(b, Vector3(sx * 0.085, 1.74, hl * 0.5 + 0.1), Vector3(0.05, 0.075, 0.1), col, 5, 2)  # policzki
			_limb(b, Vector3(sx * 0.098, 1.7, hl * 0.5 + 0.12), Vector3(sx * 0.06, 1.58, hl * 0.5 + 0.36), 0.01, 0.01, _ct(LEATHER, 1.0), 3)  # nagłówek
			_tbox(b, Vector3(0.012, 0.018, 0.012), _ct(GOLD, 1.0), Vector3(sx * 0.07, 1.6, hl * 0.5 + 0.33))  # wędzidło
			_tbox(b, Vector3(0.026, 0.03, 0.01), _ct(Color("f4f0e8"), 1.0), Vector3(sx * 0.108, 1.762, hl * 0.5 + 0.12))  # białko oka
			_ball(b, Vector3(sx * 0.03, 1.55, hl * 0.5 + 0.47), Vector3(0.012, 0.012, 0.008), _ct(DARK, 1.0), 4, 2)  # chrapy
			_tube(b, Vector3(sx * 0.17, 0.12, -hl * 0.34 + 0.01), 0.07, 0.066, 0.04, Color(0.86, 0.86, 0.86, HORSE_A), 5)  # kosmyk pęcinowy
		for i in 4:
			_limb(b, Vector3(0, 1.88 - i * 0.12, hl * 0.46 - i * 0.04), Vector3(0.02 * (i % 2) - 0.01, 1.7 - i * 0.12, hl * 0.4 - i * 0.07), 0.035, 0.012, _ct(hair, CLOTH), 4)  # kępy grzywy
		_limb(b, Vector3(0, 1.97, hl * 0.52), Vector3(0, 1.8, hl * 0.5 + 0.2), 0.018, 0.008, _ct(hair, CLOTH), 3)  # czoło (grzywka)
		_tbox(b, Vector3(0.5, 0.025, 0.04), _ct(GOLD if hero else second, 1.0), Vector3(0, 1.17, hl * 0.5 + 0.0))  # napierśnik
	if barded and near:
		_ball(b, Vector3(0, 1.12, hl * 0.3), Vector3(0.29, 0.33, 0.22), _ct(STEEL.darkened(0.15), 1.0), 7, 3)
		_limb(b, Vector3(0, 1.25, hl * 0.32), Vector3(0, 1.76, hl * 0.5), 0.2, 0.12, _ct(STEEL.darkened(0.1), 1.0), lseg)
		_limb(b, Vector3(0, 1.86, hl * 0.5 + 0.04), Vector3(0, 1.6, hl * 0.5 + 0.36), 0.075, 0.05, _ct(STEEL, 1.0), lseg)
	if hero:
		_limb(b, Vector3(0, 1.3, hl * 0.3), Vector3(0, 1.78, hl * 0.5), 0.183, 0.103, _ct(GOLD.darkened(0.05), 1.0), 4)


## Bohater: jeździec w złocie i karmazynie, z peleryną i kołpakiem z piórem.
## Jedna siatka rysowana osobno (nie w MultiMesh z LOD-em).
static func hero_body(main: Color, second: Color, wkind := "sabre") -> ArrayMesh:
	return _build("_hero", true, main, second, 0, 0, wkind)

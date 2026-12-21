class_name WizardModels
extends RefCounted
## Siatki czarodziejów w bitwie: po jednym, odmiennym wyglądzie dla każdej frakcji (szata,
## nakrycie głowy, kostur ze świecącym zwieńczeniem). Te same prymitywy, znaczniki części
## w alfie koloru wierzchołka i ta sama para siatek (bliska/daleka) co w UnitModels i
## OrcModels, więc przenikanie LOD (UnitLod) działa bez przeskoków. Czarodziej stoi pieszo;
## ramię z kosturem obraca shader tak samo jak ramię z bronią (rodzaj broni "spear").

## id jednostki -> { robe, trim, hat, staff, glow, beard, skin }
const SPECS := {
	"zakonnik_egzorcysta": { "robe": "e9e2d0", "trim": "7a5a3a", "hat": "cowl", "staff": "cross", "glow": "fff0a0", "beard": false },
	"charakternik": { "robe": "6a3a2a", "trim": "c24a3a", "hat": "kuczma", "staff": "oseledets", "glow": "d8402e", "beard": true },
	"szaman_stepowy": { "robe": "b89860", "trim": "6a8a4a", "hat": "feather", "staff": "totem", "glow": "e8d28a", "beard": false, "skin": "c49670" },
	"wolchw": { "robe": "d8dce4", "trim": "5a7ab0", "hat": "hood", "staff": "crook", "glow": "bfe8ff", "beard": true },
	"runiarz": { "robe": "3a4a6a", "trim": "c8c8d0", "hat": "horned", "staff": "hammer", "glow": "cfe3ff", "beard": true },
	"astrolog": { "robe": "2a2a5a", "trim": "d8b440", "hat": "star", "staff": "orb", "glow": "e8e0ff", "beard": true },
	"wiedzma": { "robe": "3a3a2a", "trim": "5a7a2a", "hat": "scarf", "staff": "gnarled", "glow": "6fcf3a", "beard": false },
	"larwa_umysl": { "robe": "6b3a7a", "trim": "9bd13a", "hat": "brain", "staff": "none", "glow": "b46ae8", "beard": false, "skin": "8a6aa0" },
	"ork_wrozbita": { "robe": "5a4630", "trim": "d8d0b8", "hat": "skull", "staff": "bones", "glow": "ff6a1a", "beard": false, "skin": "6f9440" },
	"elf_zaklinacz": { "robe": "2f7a5a", "trim": "e3ecd8", "hat": "star", "staff": "orb", "glow": "b8ffd8", "beard": false },
	"alchemik_szwedzki": { "robe": "2e5aa8", "trim": "e8c43a", "hat": "felt", "staff": "flask", "glow": "ffb43a", "beard": false },
}

static var _cache := {}


static func is_wizard(uid: String) -> bool:
	return SPECS.has(uid)


static func spec(uid: String) -> Dictionary:
	return SPECS.get(uid, {})


static func weapon_kind(_uid: String) -> String:
	return "spear"


static func _ct(c: Color, t: float) -> Color:
	return Color(c.r, c.g, c.b, t)


static func body(uid: String, _mounted: bool, main: Color, second: Color, _variant := 0, lod := 0) -> ArrayMesh:
	var key := "w|%s|%s|%s|%d" % [uid, main.to_html(), second.to_html(), lod]
	if _cache.has(key):
		return _cache[key]
	var sp := spec(uid)
	var near := lod == 0
	var seg := 8 if near else 5
	var robe := Color(String(sp.get("robe", "444444"))).lerp(main, 0.18)
	var trim := Color(String(sp.get("trim", "888888")))
	var skin := Color(String(sp.get("skin", "d9ad8a")))
	var glow := Color(String(sp.get("glow", "ffffff")))
	var b := MeshBuilder.new()
	var psy := String(sp.get("hat", "")) == "brain"
	_legs(b, near, robe, trim)
	_torso(b, robe, trim, near, seg)
	UnitModels._left_arm(b, "wizard", robe, 0.0, near, false)
	_head(b, sp, skin, near, psy)
	_hat(b, String(sp.get("hat", "")), robe, trim, glow, near, seg)
	_staff_arm(b, sp, robe, skin, glow, near)
	var mesh := b.commit()
	_cache[key] = mesh
	return mesh


static func _legs(b: MeshBuilder, near: bool, robe: Color, trim: Color) -> void:
	# stopy i dolna część nóg animują się znacznikami; szata zasłania resztę
	var lseg := 6 if near else 4
	for k in 2:
		var sx := -0.1 if k == 0 else 0.1
		var tag := UnitModels.LEG_A if k == 0 else UnitModels.LEG_B
		UnitModels._limb(b, Vector3(sx, 0.5, 0.0), Vector3(sx, 0.1, 0.0), 0.07, 0.06, _ct(UnitModels.BOOT, tag), lseg)
		UnitModels._tbox(b, Vector3(0.125, 0.085, 0.27), _ct(UnitModels.BOOT, tag), Vector3(sx, 0.045, 0.06))
	# długa szata do kostek, z lamówką u dołu
	UnitModels._tube(b, Vector3(0, 0.55, 0), 0.4, 0.23, 0.9, _ct(robe, UnitModels.CLOTH), 8 if near else 5, 1.1, 0.95, false)
	if near:
		UnitModels._tube(b, Vector3(0, 0.12, 0), 0.405, 0.4, 0.07, _ct(trim, UnitModels.CLOTH), 8, 1.1, 0.95, false)


static func _torso(b: MeshBuilder, robe: Color, trim: Color, near: bool, seg: int) -> void:
	UnitModels._tube(b, Vector3(0, 1.18, 0), 0.2, 0.255, 0.52, _ct(robe, 1.0), seg, 1.14, 0.78)
	UnitModels._ball(b, Vector3(0, 1.42, 0), Vector3(0.29, 0.11, 0.2), _ct(robe, 1.0), seg if near else 4, 2)
	UnitModels._tube(b, Vector3(0, 0.97, 0), 0.232, 0.232, 0.07, _ct(trim, 1.0), seg, 1.14, 0.8)
	if near:
		# kołnierz-pelerynka i sznur u pasa
		UnitModels._ball(b, Vector3(0, 1.5, -0.02), Vector3(0.3, 0.07, 0.22), _ct(trim.darkened(0.1), 1.0), 6, 2)
		UnitModels._tbox(b, Vector3(0.05, 0.3, 0.025), _ct(trim, UnitModels.CLOTH), Vector3(0.12, 0.78, 0.2), Basis(Vector3.FORWARD, 0.08))
		UnitModels._ball(b, Vector3(0, 1.2, 0.2), Vector3(0.045, 0.045, 0.02), _ct(Color(String("ffe9a0")), 1.0), 4, 2)  # amulet


static func _head(b: MeshBuilder, sp: Dictionary, skin: Color, near: bool, psy: bool) -> void:
	var hy := 1.66
	if psy:
		# larwa-umysł: wielka, pulsująca głowa o bladej skórze
		UnitModels._ball(b, Vector3(0, hy + 0.1, 0.0), Vector3(0.2, 0.22, 0.2), _ct(skin, 1.0), 8 if near else 5, 4 if near else 2)
		if near:
			for sx in [-1.0, 1.0]:
				UnitModels._ball(b, Vector3(sx * 0.07, hy + 0.05, 0.18), Vector3(0.04, 0.05, 0.03), _ct(Color("e8ff7a"), 1.0), 4, 2)
		return
	UnitModels._ball(b, Vector3(0, hy, 0.01), Vector3(0.122, 0.136, 0.13), _ct(skin, 1.0), 8 if near else 5, 4 if near else 2)
	if not near:
		if bool(sp.get("beard", false)):
			UnitModels._ball(b, Vector3(0, hy - 0.12, 0.08), Vector3(0.1, 0.12, 0.07), _ct(Color("d8d4cc"), 1.0), 4, 2)
		return
	UnitModels._ball(b, Vector3(0, hy - 0.015, 0.125), Vector3(0.026, 0.034, 0.03), _ct(skin.darkened(0.07), 1.0), 4, 2)
	for sx in [-1.0, 1.0]:
		UnitModels._tbox(b, Vector3(0.026, 0.02, 0.014), _ct(UnitModels.DARK, 1.0), Vector3(sx * 0.047, hy + 0.025, 0.122))
		UnitModels._tbox(b, Vector3(0.045, 0.012, 0.014), _ct(Color("c8c4bc"), 1.0), Vector3(sx * 0.047, hy + 0.05, 0.12))
	if bool(sp.get("beard", false)):
		UnitModels._ball(b, Vector3(0, hy - 0.12, 0.07), Vector3(0.105, 0.17, 0.09), _ct(Color("d8d4cc"), 1.0), 6, 3)
		UnitModels._cone(b, Vector3(0, hy - 0.42, 0.09), 0.07, 0.3, _ct(Color("d8d4cc"), UnitModels.CLOTH), 5, Basis(Vector3.RIGHT, PI))


static func _hat(b: MeshBuilder, kind: String, robe: Color, trim: Color, glow: Color, near: bool, seg: int) -> void:
	var hy := 1.66
	match kind:
		"cowl":
			UnitModels._ball(b, Vector3(0, hy + 0.04, -0.03), Vector3(0.17, 0.17, 0.17), _ct(Color("6a5238"), 1.0), seg, 3)
		"kuczma":
			UnitModels._tube(b, Vector3(0, hy + 0.2, 0), 0.14, 0.11, 0.3, _ct(Color("2a2420"), 1.0), seg)
			UnitModels._tube(b, Vector3(0, hy + 0.35, 0), 0.115, 0.1, 0.05, _ct(trim, 1.0), seg)
		"feather":
			UnitModels._tube(b, Vector3(0, hy + 0.1, 0), 0.15, 0.12, 0.14, _ct(Color("5a4630"), 1.0), seg)
			if near:
				for i in 3:
					UnitModels._limb(b, Vector3(0.06, hy + 0.16, 0), Vector3(0.1 + i * 0.06, hy + 0.5 - i * 0.04, 0.02), 0.012, 0.004, _ct(Color("e8e0c8"), UnitModels.CLOTH), 3)
		"hood":
			UnitModels._ball(b, Vector3(0, hy + 0.03, -0.03), Vector3(0.165, 0.16, 0.165), _ct(robe.darkened(0.15), 1.0), seg, 3)
		"horned":
			UnitModels._tube(b, Vector3(0, hy + 0.1, 0), 0.14, 0.13, 0.13, _ct(Color("8d949b"), 1.0), seg)
			for sx in [-1.0, 1.0]:
				UnitModels._cone(b, Vector3(sx * 0.14, hy + 0.1, 0), 0.04, 0.26, _ct(Color("e8e0c8"), 1.0), 4, Basis(Vector3.BACK, -sx * 0.55))
		"star":
			UnitModels._cone(b, Vector3(0, hy + 0.1, 0), 0.19, 0.52, _ct(robe.darkened(0.1), 1.0), seg)
			UnitModels._tube(b, Vector3(0, hy + 0.1, 0), 0.19, 0.19, 0.04, _ct(trim, 1.0), seg, 1.0, 1.0, false)
			if near:
				UnitModels._ball(b, Vector3(0, hy + 0.4, 0.14), Vector3(0.035, 0.035, 0.02), _ct(trim.lightened(0.3), 1.0), 4, 2)
		"scarf":
			UnitModels._ball(b, Vector3(0, hy + 0.06, -0.02), Vector3(0.15, 0.12, 0.15), _ct(trim.darkened(0.3), 1.0), seg, 3)
			if near:
				UnitModels._limb(b, Vector3(-0.1, hy + 0.04, -0.08), Vector3(-0.22, hy - 0.4, -0.2), 0.03, 0.012, _ct(trim.darkened(0.3), UnitModels.CLOTH), 4)
		"brain":
			if near:
				for i in 5:
					var a := TAU * i / 5.0
					UnitModels._limb(b, Vector3(cos(a) * 0.08, hy + 0.25, sin(a) * 0.08), Vector3(cos(a) * 0.13, hy + 0.55 + 0.04 * (i % 2), sin(a) * 0.13), 0.02, 0.006, _ct(glow, UnitModels.CLOTH), 3)
		"skull":
			UnitModels._ball(b, Vector3(0, hy + 0.14, 0.02), Vector3(0.14, 0.12, 0.14), _ct(Color("d8d0b8"), 1.0), seg, 3)
			if near:
				for sx in [-1.0, 1.0]:
					UnitModels._cone(b, Vector3(sx * 0.12, hy + 0.2, 0), 0.03, 0.2, _ct(Color("efe6c8"), 1.0), 4, Basis(Vector3.BACK, -sx * 0.6))
		"felt":
			UnitModels._tube(b, Vector3(0, hy + 0.1, 0), 0.26, 0.26, 0.025, _ct(Color("2a2a30"), 1.0), seg, 1.0, 1.0, false)
			UnitModels._tube(b, Vector3(0, hy + 0.21, 0), 0.14, 0.1, 0.2, _ct(Color("2a2a30"), 1.0), seg)
			if near:
				UnitModels._limb(b, Vector3(0.1, hy + 0.2, 0), Vector3(0.2, hy + 0.34, -0.14), 0.015, 0.005, _ct(Color("e8e0c8"), UnitModels.CLOTH), 3)


## Ramię z kosturem; zwieńczenie świeci kolorem czaru (jasny, nasycony kolor).
static func _staff_arm(b: MeshBuilder, sp: Dictionary, sleeve: Color, skin: Color, glow: Color, near: bool) -> void:
	var tag := UnitModels.ARM_FOOT
	var s := UnitModels.SHOULDER_FOOT
	var h := s + Vector3(0.0, -0.3, 0.2)
	var el := s + Vector3(0.05, -0.29, 0.06)
	if near:
		UnitModels._limb(b, s, el, 0.07, 0.058, _ct(sleeve.darkened(0.1), tag), 6)
		UnitModels._limb(b, el, h + Vector3(0, 0.03, 0), 0.058, 0.046, _ct(sleeve.darkened(0.1), tag), 6)
		UnitModels._ball(b, h, Vector3(0.05, 0.055, 0.05), _ct(skin, tag), 5, 2)
	else:
		UnitModels._limb(b, s, h, 0.065, 0.05, _ct(sleeve.darkened(0.1), tag), 4)
	var wood := _ct(UnitModels.WOOD.darkened(0.15), tag)
	var gl := _ct(glow, tag)
	var top := h + Vector3(0, 1.62, 0)
	var kind := String(sp.get("staff", "orb"))
	if kind == "none":
		UnitModels._ball(b, h + Vector3(0, 0.2, 0.15), Vector3(0.11, 0.11, 0.11), gl, 6 if near else 4, 2)   # unosząca się kula psychiczna
		return
	if kind == "flask":
		# kostur z glinianą kolbą pełną żarzącego się płynu
		UnitModels._limb(b, h + Vector3(0, -0.5, 0), h + Vector3(0, 1.4, 0), 0.026, 0.022, wood, 5)
		UnitModels._ball(b, h + Vector3(0, 1.55, 0), Vector3(0.12, 0.13, 0.12), gl, 6 if near else 4, 2)
		UnitModels._tube(b, h + Vector3(0, 1.74, 0), 0.04, 0.04, 0.12, _ct(Color("c8d0d4"), tag), 5)
		return
	UnitModels._limb(b, h + Vector3(0, -0.55, 0), top, 0.03, 0.024, wood, 5)
	match kind:
		"cross":
			UnitModels._tbox(b, Vector3(0.05, 0.4, 0.05), _ct(UnitModels.GOLD, tag), top + Vector3(0, 0.15, 0))
			UnitModels._tbox(b, Vector3(0.05, 0.05, 0.22), _ct(UnitModels.GOLD, tag), top + Vector3(0, 0.22, 0))
			UnitModels._ball(b, top + Vector3(0, 0.3, 0.0), Vector3(0.07, 0.07, 0.07), gl, 5, 2)
		"oseledets":
			UnitModels._ball(b, top + Vector3(0, 0.08, 0), Vector3(0.1, 0.1, 0.1), gl, 5, 2)
			UnitModels._limb(b, top + Vector3(0, 0.0, 0.0), top + Vector3(0.0, -0.3, 0.12), 0.012, 0.004, _ct(Color("181210"), UnitModels.CLOTH), 3)
		"totem":
			UnitModels._ball(b, top + Vector3(0, 0.1, 0), Vector3(0.1, 0.12, 0.1), _ct(Color("e8e0c8"), tag), 5, 2)
			UnitModels._ball(b, top + Vector3(0, 0.12, 0.07), Vector3(0.045, 0.045, 0.03), gl, 4, 2)
			for i in 3:
				UnitModels._limb(b, top, top + Vector3((i - 1) * 0.15, -0.28, 0.04), 0.012, 0.006, _ct(Color("8a6a3a"), UnitModels.CLOTH), 3)
		"crook":
			UnitModels._limb(b, top, top + Vector3(0, 0.12, 0.14), 0.026, 0.022, wood, 4)
			UnitModels._ball(b, top + Vector3(0, 0.14, 0.2), Vector3(0.08, 0.08, 0.08), gl, 5, 2)
		"hammer":
			UnitModels._tbox(b, Vector3(0.14, 0.14, 0.26), _ct(Color("6a6e78"), tag), top + Vector3(0, 0.08, 0))
			UnitModels._ball(b, top + Vector3(0, 0.08, 0.15), Vector3(0.05, 0.05, 0.03), gl, 4, 2)
		"gnarled":
			UnitModels._ball(b, top + Vector3(0, 0.06, 0), Vector3(0.08, 0.1, 0.08), _ct(Color("d8d0b8"), tag), 5, 2)
			UnitModels._ball(b, top + Vector3(0, 0.06, 0.06), Vector3(0.04, 0.04, 0.03), gl, 4, 2)
			if near:
				UnitModels._limb(b, top + Vector3(0, -0.2, 0), top + Vector3(0.14, -0.05, 0.06), 0.015, 0.008, wood, 3)
		"bones":
			for i in 3:
				UnitModels._limb(b, top, top + Vector3((i - 1) * 0.12, 0.2, 0.0), 0.014, 0.01, _ct(Color("d8d0b8"), tag), 3)
			UnitModels._ball(b, top + Vector3(0, 0.0, 0), Vector3(0.07, 0.07, 0.07), gl, 5, 2)
		_:
			UnitModels._ball(b, top + Vector3(0, 0.08, 0), Vector3(0.1, 0.1, 0.1), gl, 6 if near else 4, 2)
			if near:
				for i in 4:
					var a := TAU * i / 4.0
					UnitModels._cone(b, top + Vector3(cos(a) * 0.08, -0.02, sin(a) * 0.08), 0.02, 0.14, wood, 4, Basis(Vector3.BACK, cos(a) * 0.6))

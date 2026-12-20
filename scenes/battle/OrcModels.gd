class_name OrcModels
extends RefCounted
## Siatki orków w bitwie, sklejone z prymitywów jak ludzie w UnitModels (te same znaczniki części
## w alfie koloru wierzchołka, ten sam shader unit.gdshader, ta sama para siatek: bliska i daleka,
## więc przenikanie LOD działa bez przeskoków). Zielona skóra, kły, zgarbiona sylwetka, prymitywny
## pancerz z kości i skór, wilki bojowe zamiast koni. Giganci (ogr, troll, wódz) są zbudowani w skali
## ludzkiej (żeby ramię z bronią obracało się w shaderze wokół właściwego barku), a powiększa je
## skala instancji: scale_of(). Początek układu: stopy, przód = +Z.

const SKIN_A := Color("6f9440")
const SKIN_B := Color("7d8f4e")
const SKIN_TROLL := Color("7f8c78")
const IRON := Color("4d4f54")
const BONE := Color("d8d0b8")
const HIDE := Color("5a4630")
const FANG := Color("efe6c8")
const EYE := Color("e8c43a")

## id jednostki -> { weapon, head, armor (0-3), scale, shield, robe, mounted_ok, skin }
const SPECS := {
	"ork_topornik": { "weapon": "axe", "head": "mohawk", "armor": 0, "scale": 1.0 },
	"ork_lucznik": { "weapon": "bow", "head": "cap", "armor": 0, "scale": 1.0 },
	"ork_tarczownik": { "weapon": "axe", "head": "helm", "armor": 2, "scale": 1.0, "shield": true },
	"ork_wilczy_jezdziec": { "weapon": "sabre", "head": "horned", "armor": 1, "scale": 1.0 },
	"ork_szaman": { "weapon": "spear", "head": "mask", "armor": 0, "scale": 1.0, "robe": true },
	"ork_wrozbita": { "weapon": "spear", "head": "horned", "armor": 0, "scale": 1.0, "robe": true, "glow": "ff6a1a" },
	"ork_ogr": { "weapon": "axe", "head": "mohawk", "armor": 1, "scale": 1.55 },
	"ork_troll": { "weapon": "axe", "head": "bare", "armor": 0, "scale": 2.3, "skin": "troll" },
	"ork_wodz": { "weapon": "axe", "head": "horned", "armor": 3, "scale": 1.3 },
}

static var _cache := {}


static func is_orc(uid: String) -> bool:
	return SPECS.has(uid)


static func spec(uid: String) -> Dictionary:
	return SPECS.get(uid, {})


static func weapon_kind(uid: String) -> String:
	return String(spec(uid).get("weapon", "axe"))


## Skala instancji (giganci). Dla zwykłych jednostek 1.0.
static func scale_of(uid: String) -> float:
	return float(SPECS.get(uid, {}).get("scale", 1.0))


static func variant_count(uid: String) -> int:
	return 2 if SPECS.has(uid) and not SPECS[uid].has("skin") else 1


static func _ct(c: Color, t: float) -> Color:
	return Color(c.r, c.g, c.b, t)


static func body(uid: String, mounted: bool, main: Color, second: Color, variant := 0, lod := 0) -> ArrayMesh:
	var key := "o|%s|%s|%s|%s|%d|%d" % [uid, mounted, main.to_html(), second.to_html(), variant, lod]
	if _cache.has(key):
		return _cache[key]
	var sp := spec(uid)
	var near := lod == 0
	var seg := 8 if near else 5
	var skin := SKIN_B if variant == 1 else SKIN_A
	if sp.get("skin", "") == "troll":
		skin = SKIN_TROLL
	var armor := int(sp.get("armor", 0))
	var y0 := UnitModels.RIDER_Y if mounted else 0.0
	var tt := UnitModels.T_RIDER if mounted else 1.0
	var b := MeshBuilder.new()
	var cloth := main.lerp(HIDE, 0.55).darkened(0.1)
	if mounted:
		_wolf(b, main, second, near)
		UnitModels._rider_legs(b, "orc", HIDE.darkened(0.2), y0, tt, near)
	else:
		_legs(b, skin, cloth, near, bool(sp.get("robe", false)))
	_torso(b, sp, skin, cloth, second, y0, tt, near, seg, mounted)
	_left_arm(b, sp, skin, y0, near, mounted, armor)
	_head(b, sp, skin, second, y0, tt, near)
	_weapon_arm(b, sp, skin, main, mounted, near, armor)
	var mesh := b.commit()
	_cache[key] = mesh
	return mesh


static func _legs(b: MeshBuilder, skin: Color, cloth: Color, near: bool, robe: bool) -> void:
	var lseg := 6 if near else 4
	for k in 2:
		var sx := -0.12 if k == 0 else 0.12
		var tag := UnitModels.LEG_A if k == 0 else UnitModels.LEG_B
		var sk := _ct(skin.darkened(0.12), tag)
		var wrap := _ct(HIDE, tag)
		if not near:
			UnitModels._limb(b, Vector3(sx, 0.92, 0), Vector3(sx, 0.1, 0.0), 0.11, 0.08, sk, 4)
			UnitModels._tbox(b, Vector3(0.15, 0.08, 0.3), wrap, Vector3(sx, 0.04, 0.07))
			continue
		UnitModels._limb(b, Vector3(sx, 0.92, 0.0), Vector3(sx, 0.5, 0.05), 0.125, 0.09, sk, lseg)
		UnitModels._limb(b, Vector3(sx, 0.5, 0.05), Vector3(sx, 0.1, 0.0), 0.085, 0.07, sk, lseg)
		UnitModels._ball(b, Vector3(sx, 0.5, 0.09), Vector3(0.09, 0.08, 0.07), sk, 5, 2)
		UnitModels._tube(b, Vector3(sx, 0.32, 0.01), 0.1, 0.095, 0.2, wrap, lseg)  # owijka z futra
		UnitModels._tbox(b, Vector3(0.16, 0.08, 0.32), wrap, Vector3(sx, 0.04, 0.08))
		for t in 3:
			UnitModels._cone(b, Vector3(sx + (t - 1) * 0.045, 0.06, 0.24), 0.018, 0.07, BONE, 4, Basis(Vector3.RIGHT, PI * 0.5))  # pazury
	if robe:
		UnitModels._tube(b, Vector3(0, 0.62, 0), 0.34, 0.24, 0.62, _ct(cloth, 1.0), 8 if near else 5, 1.1, 0.9, false)


static func _torso(b: MeshBuilder, sp: Dictionary, skin: Color, cloth: Color, second: Color, y0: float, tt: float, near: bool, seg: int, mounted: bool) -> void:
	var armor := int(sp.get("armor", 0))
	var torso := skin
	UnitModels._tube(b, Vector3(0, y0 + 1.16, 0.0), 0.24, 0.34, 0.56, _ct(torso, tt), seg, 1.15, 0.85)
	UnitModels._ball(b, Vector3(0, y0 + 1.4, 0.0), Vector3(0.36, 0.13, 0.22), _ct(torso, tt), seg if near else 4, 2)  # bary
	UnitModels._ball(b, Vector3(0, y0 + 1.5, -0.06), Vector3(0.22, 0.13, 0.18), _ct(torso.darkened(0.08), tt), 5 if near else 4, 2)  # garb
	# przepaska biodrowa w barwie frakcji i pas
	if not bool(sp.get("robe", false)):
		UnitModels._tube(b, Vector3(0, y0 + 0.82, 0), 0.3, 0.22, 0.34, _ct(cloth, tt), seg, 1.1, 0.88, false)
	else:
		UnitModels._tube(b, Vector3(0, y0 + 0.9, 0), 0.34, 0.26, 0.5, _ct(cloth.lerp(Color("2a1f3a"), 0.4), tt), seg, 1.15, 0.9, false)
	UnitModels._tube(b, Vector3(0, y0 + 0.99, 0), 0.26, 0.26, 0.08, _ct(IRON.lerp(HIDE, 0.5), tt), seg, 1.15, 0.85)
	if not near:
		if armor >= 1:
			UnitModels._tbox(b, Vector3(0.5, 0.36, 0.1), _ct(IRON, tt), Vector3(0, y0 + 1.22, 0.2))
		return
	UnitModels._ball(b, Vector3(0, y0 + 0.98, 0.22), Vector3(0.07, 0.08, 0.05), _ct(BONE, tt), 5, 2)  # czaszka u pasa
	UnitModels._tbox(b, Vector3(0.12, 0.3, 0.02), _ct(second.darkened(0.2), tt), Vector3(0.1, y0 + 0.72, 0.26))  # pas materiału
	# blizny i żebra
	for i in 3:
		UnitModels._tbox(b, Vector3(0.22, 0.014, 0.014), _ct(torso.darkened(0.25), tt), Vector3(0.0, y0 + 1.1 + i * 0.07, 0.26), Basis(Vector3.BACK, 0.12 * (i - 1)))
	if armor >= 1:
		# pierś w skórach z żelaznymi płytkami i kościanymi kolcami
		UnitModels._tbox(b, Vector3(0.5, 0.38, 0.12), _ct(HIDE, tt), Vector3(0, y0 + 1.2, 0.2))
		for i in 3:
			UnitModels._tbox(b, Vector3(0.14, 0.12, 0.04), _ct(IRON, tt), Vector3(-0.15 + 0.15 * i, y0 + 1.24, 0.27))
	if armor >= 2:
		for sx in [-1.0, 1.0]:
			UnitModels._ball(b, Vector3(sx * 0.37, y0 + 1.42, 0), Vector3(0.17, 0.1, 0.17), _ct(IRON, tt), 6, 2)  # naramienniki
			UnitModels._cone(b, Vector3(sx * 0.4, y0 + 1.48, 0), 0.04, 0.2, _ct(BONE, tt), 4)
		UnitModels._tube(b, Vector3(0, y0 + 0.9, 0), 0.31, 0.27, 0.2, _ct(IRON, tt), seg, 1.12, 0.88, false)
	if armor >= 3:
		for i in 5:
			var a := PI * (0.2 + 0.15 * i)
			UnitModels._cone(b, Vector3(cos(a) * 0.3, y0 + 1.5, -0.2 + sin(a) * 0.1), 0.03, 0.22, _ct(BONE, tt), 4, Basis(Vector3.BACK, (a - PI * 0.5) * 0.8))
		UnitModels._tbox(b, Vector3(0.7, 0.5, 0.03), _ct(Color("5c1f1c"), UnitModels.CLOTH), Vector3(0, y0 + 1.3, -0.3))  # płaszcz
	if sp.get("skin", "") == "troll":
		for i in 4:  # mech na grzbiecie
			UnitModels._ball(b, Vector3(-0.2 + 0.13 * i, y0 + 1.45, -0.22), Vector3(0.1, 0.05, 0.08), _ct(Color("4b6b34"), tt), 5, 2)


static func _left_arm(b: MeshBuilder, sp: Dictionary, skin: Color, y0: float, near: bool, mounted: bool, armor: int) -> void:
	var tag := UnitModels.T_RIDER if mounted else UnitModels.ARM_L
	var s := Vector3(-0.3, y0 + 1.4, 0.0)
	var el := Vector3(-0.38, y0 + 1.1, 0.03)
	var wr := Vector3(-0.34, y0 + 0.8, 0.12)
	if mounted:
		el = Vector3(-0.34, y0 + 1.12, 0.12)
		wr = Vector3(-0.22, y0 + 1.04, 0.36)
	var sk := _ct(skin, tag)
	if not near:
		UnitModels._limb(b, s, wr, 0.09, 0.07, sk, 4)
	else:
		UnitModels._limb(b, s, el, 0.1, 0.082, sk, 6)
		UnitModels._limb(b, el, wr, 0.082, 0.07, sk, 6)
		UnitModels._ball(b, wr + Vector3(0, -0.05, 0.02), Vector3(0.075, 0.075, 0.07), sk, 5, 2)
		UnitModels._tube(b, wr + Vector3(0, 0.04, 0), 0.085, 0.08, 0.07, _ct(HIDE, tag), 6)  # opaska
	if bool(sp.get("shield", false)):
		var c := wr + Vector3(-0.12, 0.1, 0.12)
		UnitModels._disc(b, 0.36, 0.06, _ct(HIDE.lightened(0.05), tag), c, 8 if near else 6)
		UnitModels._disc(b, 0.3, 0.075, _ct(IRON, tag), c, 8 if near else 6)
		UnitModels._ball(b, c + Vector3(-0.05, 0, 0), Vector3(0.07, 0.1, 0.1), _ct(BONE, tag), 5, 2)
		if near:
			for i in 6:
				var a := TAU * i / 6.0
				UnitModels._cone(b, c + Vector3(-0.04, sin(a) * 0.24, cos(a) * 0.24), 0.03, 0.1, _ct(BONE, tag), 4, Basis(Vector3.BACK, PI * 0.5))


static func _head(b: MeshBuilder, sp: Dictionary, skin: Color, second: Color, y0: float, tt: float, near: bool) -> void:
	var hy := y0 + 1.6
	var hz := 0.1  # zgarbiona głowa wysunięta do przodu
	var kind := String(sp.get("head", "mohawk"))
	var troll: bool = sp.get("skin", "") == "troll"
	UnitModels._ball(b, Vector3(0, hy, hz), Vector3(0.15, 0.15, 0.16), _ct(skin, tt), 8 if near else 5, 4 if near else 2)
	UnitModels._ball(b, Vector3(0, hy - 0.1, hz + 0.07), Vector3(0.12, 0.08, 0.12), _ct(skin.darkened(0.05), tt), 6 if near else 4, 2)  # masywna szczęka
	for sx in [-1.0, 1.0]:  # kły dolne
		UnitModels._cone(b, Vector3(sx * 0.07, hy - 0.14, hz + 0.15), 0.022, 0.13 if troll else 0.1, _ct(FANG, tt), 4)
	if not near:
		_helm(b, kind, second, hy, hz, tt, false)
		return
	UnitModels._tbox(b, Vector3(0.24, 0.04, 0.06), _ct(skin.darkened(0.3), tt), Vector3(0, hy + 0.05, hz + 0.13))  # łuk brwiowy
	for sx in [-1.0, 1.0]:
		UnitModels._tbox(b, Vector3(0.045, 0.03, 0.02), _ct(EYE, tt), Vector3(sx * 0.06, hy + 0.02, hz + 0.155))
		UnitModels._cone(b, Vector3(sx * 0.15, hy + 0.02, hz - 0.02), 0.04, 0.17, _ct(skin.darkened(0.08), tt), 4, Basis(Vector3.BACK, -sx * 1.15))  # spiczaste uszy
	UnitModels._ball(b, Vector3(0, hy - 0.03, hz + 0.17), Vector3(0.045, 0.04, 0.04), _ct(skin.darkened(0.2), tt), 4, 2)  # nos
	UnitModels._tbox(b, Vector3(0.12, 0.014, 0.014), _ct(skin.darkened(0.5), tt), Vector3(0, hy - 0.085, hz + 0.17))  # usta
	_helm(b, kind, second, hy, hz, tt, true)


static func _helm(b: MeshBuilder, kind: String, second: Color, hy: float, hz: float, tt: float, near: bool) -> void:
	match kind:
		"mohawk":
			for i in 4 if near else 2:
				UnitModels._cone(b, Vector3(0, hy + 0.12, hz - 0.1 + i * 0.07), 0.035, 0.16, _ct(Color("2a2420"), UnitModels.CLOTH), 4)
		"cap":
			UnitModels._ball(b, Vector3(0, hy + 0.06, hz - 0.01), Vector3(0.165, 0.11, 0.17), _ct(HIDE.darkened(0.1), tt), 6 if near else 4, 2)
		"helm":
			UnitModels._ball(b, Vector3(0, hy + 0.06, hz - 0.01), Vector3(0.17, 0.12, 0.175), _ct(IRON, tt), 7 if near else 4, 3)
			UnitModels._tbox(b, Vector3(0.025, 0.14, 0.03), _ct(IRON, tt), Vector3(0, hy - 0.02, hz + 0.165))  # nosal
			UnitModels._cone(b, Vector3(0, hy + 0.15, hz), 0.03, 0.14, _ct(IRON, tt), 4)
		"horned":
			UnitModels._ball(b, Vector3(0, hy + 0.06, hz - 0.01), Vector3(0.17, 0.115, 0.175), _ct(IRON, tt), 7 if near else 4, 3)
			for sx in [-1.0, 1.0]:
				UnitModels._cone(b, Vector3(sx * 0.14, hy + 0.08, hz), 0.045, 0.3, _ct(BONE, tt), 5 if near else 4, Basis(Vector3.BACK, -sx * 0.9))
		"mask":
			UnitModels._ball(b, Vector3(0, hy + 0.0, hz + 0.1), Vector3(0.13, 0.15, 0.06), _ct(BONE, tt), 6 if near else 4, 2)
			for i in 5 if near else 3:
				UnitModels._limb(b, Vector3(-0.12 + i * 0.06, hy + 0.14, hz - 0.03), Vector3(-0.2 + i * 0.1, hy + 0.4, hz - 0.12), 0.012, 0.004, _ct(second.lerp(Color("8fd13a"), 0.5), UnitModels.CLOTH), 3)
		_:
			pass


## Ręka z bronią: pivot w shaderze to SHOULDER_FOOT / SHOULDER_RIDER, więc kształt ramienia jak u ludzi.
static func _weapon_arm(b: MeshBuilder, sp: Dictionary, skin: Color, main: Color, mounted: bool, near: bool, armor: int) -> void:
	var kind := String(sp.get("weapon", "axe"))
	var tag := UnitModels.ARM_RIDER if mounted else UnitModels.ARM_FOOT
	var s := UnitModels.SHOULDER_RIDER if mounted else UnitModels.SHOULDER_FOOT
	var h := s
	match kind:
		"bow": h += Vector3(0.0, -0.12, 0.34)
		_: h += Vector3(0.0, -0.3, 0.2)
	var el := s + Vector3(0.06, -0.29, clampf((h.z - s.z) * 0.3, -0.05, 0.12))
	var sk := _ct(skin, tag)
	if near:
		UnitModels._limb(b, s, el, 0.1, 0.082, sk, 6)
		UnitModels._limb(b, el, h + Vector3(0, 0.03, 0), 0.082, 0.07, sk, 6)
		UnitModels._ball(b, h, Vector3(0.075, 0.075, 0.07), sk, 5, 2)
		UnitModels._tube(b, h + Vector3(0, 0.06, 0.01), 0.085, 0.08, 0.07, _ct(HIDE, tag), 6)
		if armor >= 2:
			UnitModels._ball(b, s + Vector3(0.1, 0.02, 0), Vector3(0.17, 0.1, 0.17), _ct(IRON, tag), 6, 2)  # naramiennik
	else:
		UnitModels._limb(b, s, h, 0.09, 0.07, sk, 4)
	_wpn(b, kind, h, tag, near, sp)


static func _wpn(b: MeshBuilder, kind: String, h: Vector3, tag: float, near: bool, sp: Dictionary) -> void:
	var wood := _ct(UnitModels.WOOD.darkened(0.2), tag)
	var iron := _ct(IRON, tag)
	var big := float(sp.get("scale", 1.0)) > 1.2
	match kind:
		"bow":
			UnitModels._wpn(b, "bow", h, tag, near)
		"spear":
			# kostur szamana: czaszka, pióra, zielony kamień
			UnitModels._limb(b, h + Vector3(0, -0.6, 0), h + Vector3(0, 1.55, 0.0), 0.03, 0.025, wood, 5)
			UnitModels._ball(b, h + Vector3(0, 1.66, 0), Vector3(0.09, 0.1, 0.09), _ct(BONE, tag), 6 if near else 4, 2)
			UnitModels._ball(b, h + Vector3(0, 1.66, 0.07), Vector3(0.045, 0.045, 0.03), _ct(Color(String(sp.get("glow", "8fe03a"))), tag), 4, 2)
			if near:
				for i in 3:
					UnitModels._limb(b, h + Vector3(0, 1.5, 0), h + Vector3((i - 1) * 0.14, 1.3, 0.04), 0.012, 0.006, _ct(Color("5a8a3a"), UnitModels.CLOTH), 3)
		"sabre":
			# szeroki, nierówny tasak
			UnitModels._limb(b, h + Vector3(0, -0.08, 0), h + Vector3(0, 0.08, 0), 0.025, 0.025, _ct(UnitModels.LEATHER, tag), 5)
			var p := UnitModels._blade(b, h + Vector3(0, 0.09, 0), 0.05, 0.45, 0.1, 0.025, iron)
			UnitModels._blade(b, p, 0.3, 0.3, 0.13, 0.025, iron)
		_:
			if float(sp.get("scale", 1.0)) > 2.0:
				# pień drzewa z korzeniami
				UnitModels._limb(b, h + Vector3(0, -0.2, 0), h + Vector3(0, 0.9, 0.12), 0.05, 0.11, wood, 6 if near else 4)
				UnitModels._ball(b, h + Vector3(0, 0.95, 0.14), Vector3(0.13, 0.15, 0.13), wood, 5, 2)
				if near:
					for i in 4:
						var a := TAU * i / 4.0
						UnitModels._cone(b, h + Vector3(cos(a) * 0.1, 0.8, 0.12 + sin(a) * 0.1), 0.025, 0.12, iron, 4, Basis(Vector3.BACK, cos(a) * 1.2))
			elif big:
				UnitModels._limb(b, h + Vector3(0, -0.25, 0), h + Vector3(0, 0.85, 0.05), 0.035, 0.03, wood, 5)
				UnitModels._tbox(b, Vector3(0.05, 0.4, 0.34), iron, h + Vector3(0, 0.78, 0.14))
				UnitModels._tbox(b, Vector3(0.05, 0.14, 0.12), iron, h + Vector3(0, 0.78, -0.1))
			else:
				UnitModels._limb(b, h + Vector3(0, -0.3, 0), h + Vector3(0, 0.75, 0.04), 0.028, 0.024, wood, 5)
				UnitModels._tbox(b, Vector3(0.04, 0.26, 0.26), iron, h + Vector3(0, 0.66, 0.12))
				if near:
					UnitModels._tbox(b, Vector3(0.04, 0.1, 0.1), iron, h + Vector3(0, 0.66, -0.08))
					UnitModels._cone(b, h + Vector3(0, 0.79, 0.02), 0.025, 0.1, iron, 4)


## Wilk bojowy: jasna siatka (maść z shadera jak u koni), nogi w znacznikach przekątnych par.
static func _wolf(b: MeshBuilder, main: Color, second: Color, near: bool) -> void:
	var seg := 8 if near else 5
	var rg := 4 if near else 2
	var lseg := 6 if near else 4
	var col := Color(0.9, 0.9, 0.9, UnitModels.HORSE_BODY)
	var dk := Color(0.62, 0.62, 0.62, UnitModels.HORSE_BODY)
	UnitModels._ball(b, Vector3(0, 1.1, 0.25), Vector3(0.3, 0.34, 0.5), col, seg, rg)
	UnitModels._ball(b, Vector3(0, 1.08, -0.3), Vector3(0.28, 0.31, 0.5), col, seg, rg)
	# kark i głowa z długim pyskiem
	UnitModels._limb(b, Vector3(0, 1.2, 0.5), Vector3(0, 1.45, 0.9), 0.22, 0.14, col, lseg)
	UnitModels._ball(b, Vector3(0, 1.48, 1.0), Vector3(0.14, 0.13, 0.17), col, seg, rg)
	UnitModels._limb(b, Vector3(0, 1.44, 1.05), Vector3(0, 1.38, 1.4), 0.085, 0.05, dk, lseg, true)
	UnitModels._ball(b, Vector3(0, 1.4, 1.42), Vector3(0.04, 0.035, 0.04), Color(0.12, 0.1, 0.1, UnitModels.HORSE_BODY), 4, 2)
	for sx in [-1.0, 1.0]:
		UnitModels._cone(b, Vector3(sx * 0.09, 1.56, 0.96), 0.045, 0.16, dk, 4)  # uszy
		if near:
			UnitModels._tbox(b, Vector3(0.03, 0.025, 0.02), UnitModels._ct(EYE, 1.0), Vector3(sx * 0.1, 1.52, 1.12))
			UnitModels._cone(b, Vector3(sx * 0.04, 1.34, 1.34), 0.012, 0.07, UnitModels._ct(FANG, 1.0), 4, Basis(Vector3.RIGHT, PI))
	# kudłaty grzbiet i ogon
	UnitModels._limb(b, Vector3(0, 1.4, 0.55), Vector3(0, 1.38, -0.5), 0.07, 0.06, Color(0.5, 0.5, 0.5, UnitModels.CLOTH), 4)
	UnitModels._limb(b, Vector3(0, 1.1, -0.78), Vector3(0, 0.62, -1.15), 0.09, 0.03, Color(0.55, 0.55, 0.55, UnitModels.CLOTH), 4 if near else 3)
	var lz := 0.55
	for lx in [-0.18, 0.18]:
		for z in [-lz, lz]:
			var tag := UnitModels.HORSE_A if (lx < 0.0) == (z > 0.0) else UnitModels.HORSE_B
			var lc := Color(0.7, 0.7, 0.7, tag)
			if not near:
				UnitModels._limb(b, Vector3(lx, 0.95, z), Vector3(lx, 0.05, z), 0.11, 0.05, lc, 4)
				continue
			UnitModels._limb(b, Vector3(lx, 0.95, z), Vector3(lx, 0.48, z - 0.05), 0.12, 0.07, lc, lseg)
			UnitModels._limb(b, Vector3(lx, 0.48, z - 0.05), Vector3(lx, 0.07, z), 0.06, 0.05, lc, 5)
			UnitModels._tbox(b, Vector3(0.1, 0.06, 0.2), Color(0.2, 0.17, 0.15, tag), Vector3(lx, 0.03, z + 0.06))
	# skórzane siodło i popręg w barwach frakcji
	UnitModels._tbox(b, Vector3(0.5, 0.05, 0.6), UnitModels._ct(HIDE, 1.0), Vector3(0, 1.43, -0.05))
	UnitModels._tbox(b, Vector3(0.52, 0.12, 0.08), UnitModels._ct(main.lerp(HIDE, 0.4), 1.0), Vector3(0, 1.3, 0.3))
	if near:
		UnitModels._limb(b, Vector3(0, 1.5, 0.55), Vector3(0, 1.5, 1.0), 0.01, 0.01, UnitModels._ct(UnitModels.LEATHER, 1.0), 3)  # wodze
		for sx in [-1.0, 1.0]:
			UnitModels._limb(b, Vector3(sx * 0.3, 1.4, 0.0), Vector3(sx * 0.34, 0.98, 0.1), 0.012, 0.012, UnitModels._ct(UnitModels.LEATHER, 1.0), 3)

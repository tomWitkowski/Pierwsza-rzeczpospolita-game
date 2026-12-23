class_name HeroModel
extends Node3D
## Bohater z bliska: jeździec i koń zbudowane z prymitywów w kodzie, każda część
## (korpus, szyja, ogon, cztery nogi z kolanami, tułów jeźdźca, ręka z bronią)
## to osobny węzeł, więc animacje to zwykłe obroty części, bez kości.
## Układ: stopy/kopyta na y=0, przód = +Z, wymiary w metrach.
## API: set_weapon(kind), play(anim), set_speed(ratio), set_mounted(bool), reset().
## Animacje: swing_left, swing_right, thrust, shoot, couch (trzymana), hit, fall (trzymana).
## Chód zależy od prędkości: "idle", "trot", "gallop" (gait_for(ratio)).

const U := preload("res://scenes/battle/UnitModels.gd")
const SHOULDER := Vector3(0.25, 1.4, 0.0)  # względem węzła jeźdźca
const WEAPONS := ["lance", "sabre", "pistol", "musket", "bow"]
const ANIMS := ["swing_left", "swing_right", "thrust", "shoot", "couch", "hit", "fall"]
## Czas trwania animacji jednorazowych (s); couch i fall są trzymane.
const DURATION := {"swing_left": 0.5, "swing_right": 0.5, "thrust": 0.42, "shoot": 0.4, "hit": 0.45}
## Biodra jeźdźca względem węzła _rider: wokół tego punktu się pochyla, więc nie zsuwa się z siodła.
const HIPS := Vector3(0.0, 0.9, -0.02)
const TROT_FROM := 0.1
const GALLOP_FROM := 0.62

static var _material: StandardMaterial3D

var weapon := "sabre"
var mounted := true
var gait := "idle"
var speed_ratio := 0.0
var anim := ""
var anim_t := 0.0
var couched := false

var _main := Color("7a1a22")
var _second := Color("d8b440")
var _coat := Color("e8e4dc")
var _phase := 0.0
var _time := 0.0
var _horse: Node3D
var _neck: Node3D
var _tail: Node3D
var _cape: Node3D
var _legs: Array = []   # [węzeł uda, węzeł podudzia]
var _rider: Node3D
var _arm: Node3D
var _arm_mi: MeshInstance3D
var _foot_legs: MeshInstance3D
var _flash: MeshInstance3D

var guarding := false       # trzymana zasłona (HeroDuelist)
var _guard_k := 0.0


## Rodzaj chodu dla stosunku prędkości do maksymalnej.
static func gait_for(ratio: float) -> String:
	if ratio < TROT_FROM:
		return "idle"
	return "trot" if ratio < GALLOP_FROM else "gallop"


static func normalize_weapon(kind: String) -> String:
	if kind == "saber":
		return "sabre"
	return kind if kind in WEAPONS else "sabre"


static func material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.roughness = 0.78
		_material.metallic_specular = 0.35
	return _material


func _init(main := Color("7a1a22"), second := Color("d8b440"), coat := Color("e8e4dc")) -> void:
	_main = main
	_second = second
	_coat = coat


func _ready() -> void:
	if _horse == null:
		build()


## Buduje wszystkie części (raz).
func build() -> void:
	for c in get_children():
		c.queue_free()
	_legs.clear()
	_horse = Node3D.new()
	_horse.name = "Horse"
	add_child(_horse)
	_build_horse()
	_rider = Node3D.new()
	_rider.name = "Rider"
	_rider.position = Vector3(0, U.RIDER_Y, 0)
	add_child(_rider)
	_build_rider()
	_arm = Node3D.new()
	_arm.name = "Arm"
	_arm.position = SHOULDER
	_rider.add_child(_arm)
	_arm_mi = MeshInstance3D.new()
	_arm.add_child(_arm_mi)
	_flash = MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.12
	fm.height = 0.24
	fm.radial_segments = 6
	fm.rings = 3
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color("ffd86a")
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.material = fmat
	_flash.mesh = fm
	_flash.visible = false
	_arm.add_child(_flash)
	set_weapon(weapon)
	set_mounted(mounted)


func _node(parent: Node3D, pivot: Vector3, parent_pivot: Vector3, mesh: Mesh) -> Node3D:
	var n := Node3D.new()
	n.position = pivot - parent_pivot
	parent.add_child(n)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material()
	mi.position = -pivot
	n.add_child(mi)
	return n


# --- koń ---

func _white(a := 1.0) -> Color:
	return Color(_coat.r, _coat.g, _coat.b, a)


func _build_horse() -> void:
	var c := _coat
	var cd := c.darkened(0.12)
	var hair := c.darkened(0.42) if c.v > 0.5 else c.lightened(0.0).darkened(0.5)
	var cloth := _main
	# korpus: pierś, brzuch, zad + siodło i czaprak
	var b := MeshBuilder.new()
	U._ball(b, Vector3(0, 1.12, 0.42), Vector3(0.33, 0.36, 0.4), c, 10, 5)
	U._ball(b, Vector3(0, 1.09, 0.0), Vector3(0.32, 0.33, 0.46), c, 10, 5)
	U._ball(b, Vector3(0, 1.14, -0.46), Vector3(0.34, 0.35, 0.4), c, 10, 5)
	# czaprak, siodło z łękami, popręg
	U._tbox(b, Vector3(0.62, 0.04, 0.72), cloth, Vector3(0, 1.43, -0.05))
	for sx in [-1.0, 1.0]:
		U._tbox(b, Vector3(0.03, 0.34, 0.7), cloth, Vector3(sx * 0.31, 1.22, -0.05), Basis(Vector3.FORWARD, sx * 0.12))
		U._tbox(b, Vector3(0.035, 0.045, 0.72), _second, Vector3(sx * 0.34, 1.05, -0.05), Basis(Vector3.FORWARD, sx * 0.12))
		U._tbox(b, Vector3(0.035, 0.045, 0.72), _second, Vector3(sx * 0.325, 1.12, -0.05), Basis(Vector3.FORWARD, sx * 0.12))
		U._limb(b, Vector3(sx * 0.3, 1.4, 0.05), Vector3(sx * 0.35, 0.95, 0.1), 0.014, 0.014, U.LEATHER, 4)  # puślisko
		U._tbox(b, Vector3(0.1, 0.012, 0.12), U.STEEL, Vector3(sx * 0.35, 0.93, 0.1))  # strzemię
		U._tbox(b, Vector3(0.1, 0.1, 0.012), U.STEEL, Vector3(sx * 0.35, 0.97, 0.16))
	U._tbox(b, Vector3(0.32, 0.07, 0.52), U.LEATHER, Vector3(0, 1.46, -0.05))
	U._tbox(b, Vector3(0.18, 0.15, 0.05), U.LEATHER, Vector3(0, 1.54, 0.2))
	U._tbox(b, Vector3(0.22, 0.17, 0.05), U.LEATHER, Vector3(0, 1.55, -0.31))
	U._ball(b, Vector3(0, 1.62, 0.2), Vector3(0.03, 0.03, 0.03), U.GOLD, 4, 2)
	U._tube(b, Vector3(0, 0.98, 0.0), 0.31, 0.31, 0.05, U.LEATHER, 10, 1.0, 1.4, false)  # popręg
	# napierśnik z frędzlą
	U._tbox(b, Vector3(0.6, 0.05, 0.04), _second, Vector3(0, 1.1, 0.7), Basis(Vector3.RIGHT, 0.0))
	for i in 5:
		U._limb(b, Vector3(-0.24 + i * 0.12, 1.08, 0.74), Vector3(-0.24 + i * 0.12, 0.88, 0.76), 0.014, 0.01, U.GOLD, 4)
	_horse.add_child(_mesh_node(b.commit(), Vector3.ZERO))
	_horse.get_child(0).name = "Body"
	# szyja z głową i grzywą
	var np := Vector3(0, 1.25, 0.62)
	var n := MeshBuilder.new()
	U._limb(n, Vector3(0, 1.22, 0.6), Vector3(0, 1.88, 0.88), 0.25, 0.13, c, 8)
	U._limb(n, Vector3(0, 1.9, 0.9), Vector3(0, 1.6, 1.3), 0.115, 0.07, cd, 8)  # głowa
	U._ball(n, Vector3(0, 1.78, 0.97), Vector3(0.11, 0.14, 0.15), c, 8, 4)  # potylica i policzki
	U._ball(n, Vector3(0, 1.57, 1.33), Vector3(0.07, 0.065, 0.08), Color("6a625c"), 6, 3)  # pysk
	for sx in [-1.0, 1.0]:
		U._ball(n, Vector3(sx * 0.03, 1.57, 1.4), Vector3(0.014, 0.012, 0.01), Color("2a2220"), 4, 2)  # chrapy
		U._cone(n, Vector3(sx * 0.07, 1.96, 0.9), 0.035, 0.14, cd, 5, Basis(Vector3.FORWARD, sx * 0.12))  # uszy
		U._tbox(n, Vector3(0.02, 0.028, 0.03), Color("1a1210"), Vector3(sx * 0.105, 1.82, 1.04))  # oko
		U._limb(n, Vector3(sx * 0.1, 1.72, 1.1), Vector3(sx * 0.075, 1.6, 1.3), 0.008, 0.008, U.LEATHER, 3)  # nagłówek
	U._tbox(n, Vector3(0.14, 0.012, 0.012), U.LEATHER, Vector3(0, 1.64, 1.2))
	U._tbox(n, Vector3(0.012, 0.012, 0.32), U.GOLD, Vector3(0, 1.88, 0.98))  # naczółek
	# wodze
	for sx in [-1.0, 1.0]:
		U._limb(n, Vector3(sx * 0.07, 1.6, 1.25), Vector3(sx * 0.22, 1.56, 0.34), 0.007, 0.007, U.LEATHER, 3)
	# grzywa (faluje: kolor niesie znacznik tkaniny, ale tu animuje węzeł szyi)
	for i in 7:
		var k := float(i) / 6.0
		var p := Vector3(0, 1.3 + 0.6 * k + 0.03, 0.62 + 0.28 * k)
		U._limb(n, p + Vector3(0, 0.02, 0), p + Vector3(0.03 * (i % 2), -0.2 - 0.04 * (i % 3), -0.07), 0.04, 0.012, hair, 4)
	U._ball(n, Vector3(0, 1.96, 0.93), Vector3(0.04, 0.06, 0.07), hair, 5, 3)  # czupryna
	_neck = _node(_horse, np, Vector3.ZERO, n.commit())
	_neck.name = "Neck"
	# ogon
	var tp := Vector3(0, 1.32, -0.82)
	var t := MeshBuilder.new()
	U._limb(t, tp, tp + Vector3(0, -0.25, -0.2), 0.06, 0.07, hair, 5)
	for i in 4:
		var sx := -0.05 + 0.033 * i
		U._limb(t, tp + Vector3(sx, -0.2, -0.17), tp + Vector3(sx * 1.4, -0.95 - 0.06 * (i % 2), -0.3), 0.045, 0.012, hair, 4)
	_tail = _node(_horse, tp, Vector3.ZERO, t.commit())
	_tail.name = "Tail"
	# nogi: udo + podudzie z kopytem
	var hl := 0.5
	var idx := 0
	for lz in [hl, -hl]:
		for lx in [-0.17, 0.17]:
			var hip := Vector3(lx, 0.98, lz - (0.0 if lz > 0.0 else 0.02))
			var knee := Vector3(lx, 0.5, lz + (0.0 if lz > 0.0 else 0.06))
			var u := MeshBuilder.new()
			U._limb(u, hip, knee, 0.12 if lz < 0.0 else 0.105, 0.062, c, 7)
			U._ball(u, knee, Vector3(0.06, 0.06, 0.07), cd, 5, 3)
			var l := MeshBuilder.new()
			U._limb(l, knee, Vector3(lx, 0.12, lz), 0.05, 0.043, cd, 6)
			U._ball(l, Vector3(lx, 0.14, lz + 0.01), Vector3(0.05, 0.05, 0.05), c.lightened(0.05), 5, 2)  # pęcina
			U._tube(l, Vector3(lx, 0.055, lz + 0.015), 0.066, 0.056, 0.11, Color("2a2420"), 6)
			var up := _node(_horse, hip, Vector3.ZERO, u.commit())
			var lo := _node(up, knee, hip, l.commit())
			_legs.append([up, lo, idx])
			idx += 1


func _mesh_node(mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material()
	mi.position = at
	return mi


# --- jeździec ---

func _build_rider() -> void:
	var b := MeshBuilder.new()
	var trousers := Color("2a1a14")
	var torso := _main
	U._torso(b, "hero", _main, torso, _second, 0.0, 1.0, true, 8, true)
	U._left_arm(b, "hero", torso, 0.0, true, true)
	U._head(b, "hero", 0.0, 1.0, true)
	# kołnierz, pas i buzdygan; delia z futrem przerzucona przez lewe ramię
	U._tube(b, Vector3(0, 1.46, 0), 0.27, 0.25, 0.08, U.GOLD, 8, 1.14, 0.85)
	U._tube(b, Vector3(0, 0.97, 0), 0.245, 0.245, 0.09, U.GOLD, 8, 1.14, 0.82)
	U._limb(b, Vector3(0.26, 0.9, 0.0), Vector3(0.3, 0.5, 0.25), 0.02, 0.02, U.WOOD, 5)
	U._ball(b, Vector3(0.3, 0.48, 0.27), Vector3(0.05, 0.05, 0.05), U.GOLD, 6, 2)
	U._ball(b, Vector3(-0.3, 1.43, -0.02), Vector3(0.13, 0.1, 0.16), U.FUR, 7, 3)
	U._tbox(b, Vector3(0.05, 0.05, 0.03), U.GOLD, Vector3(-0.17, 1.37, 0.2))
	U._limb(b, Vector3(-0.2, 1.4, 0.2), Vector3(0.1, 1.32, 0.21), 0.012, 0.012, U.GOLD, 4)  # sznur delii
	# kołpak z czaplim piórem
	var hy := 1.66
	U._tube(b, Vector3(0, hy + 0.1, 0), 0.155, 0.148, 0.12, U.FUR, 9)
	U._tube(b, Vector3(0, hy + 0.26, 0), 0.145, 0.1, 0.22, _main.darkened(0.1), 9)
	U._ball(b, Vector3(0.0, hy + 0.37, 0), Vector3(0.1, 0.045, 0.1), _main, 7, 2)
	U._ball(b, Vector3(0.0, hy + 0.15, 0.15), Vector3(0.035, 0.035, 0.02), U.GOLD, 5, 2)
	for i in 4:
		var d := float(i) - 1.5
		U._limb(b, Vector3(0.05, hy + 0.2, 0.08), Vector3(0.13 + 0.03 * d, hy + 0.62 + 0.03 * absf(d), -0.02 + 0.08 * d), 0.013, 0.003, U.CREAM, 4)
	_rider.add_child(_mesh_node(b.commit(), Vector3.ZERO))
	_rider.get_child(0).name = "Torso"
	var legs := MeshBuilder.new()
	U._rider_legs(legs, "hero", trousers, 0.0, 1.0, true)
	var lm := _mesh_node(legs.commit(), Vector3.ZERO)
	lm.name = "RiderLegs"
	_rider.add_child(lm)
	var fl := MeshBuilder.new()
	U._foot_legs(fl, "hero", trousers, true)
	_foot_legs = _mesh_node(fl.commit(), Vector3.ZERO)
	_foot_legs.name = "FootLegs"
	_foot_legs.visible = false
	_rider.add_child(_foot_legs)
	# peleryna: płat z lamowaniem, faluje w galopie (obrót wokół barków)
	var top := Vector3(0, 1.46, -0.2)
	var rot := Basis(Vector3.RIGHT, 0.32)
	var cb := MeshBuilder.new()
	var ch := 1.0
	U._tube(cb, top + rot * Vector3(0, -ch * 0.5, 0), 0.5, 0.25, ch, _main.darkened(0.05), 10, 1.0, 0.13, false, rot)
	U._tube(cb, top + rot * Vector3(0, -ch + 0.02, 0), 0.5, 0.5, 0.05, U.GOLD, 10, 1.0, 0.13, false, rot)
	U._tube(cb, top + rot * Vector3(0, -0.02, 0), 0.26, 0.26, 0.05, U.GOLD, 10, 1.0, 0.2, false, rot)
	_cape = _node(_rider, top, Vector3.ZERO, cb.commit())
	_cape.name = "Cape"


# --- broń ---

func set_weapon(kind: String) -> void:
	weapon = normalize_weapon(kind)
	if _arm_mi == null:
		return
	var b := MeshBuilder.new()
	var h := Vector3(0.0, -0.3, 0.2)
	match weapon:
		"musket": h = Vector3(0.0, -0.1, 0.4)
		"bow": h = Vector3(0.0, -0.12, 0.34)
		"lance": h = Vector3(0.0, -0.3, 0.26)
		"pistol": h = Vector3(0.0, -0.2, 0.4)
	var el := Vector3(0.05, -0.29, clampf(h.z * 0.3, -0.05, 0.12))
	var sleeve := _main.darkened(0.1)
	U._limb(b, Vector3.ZERO, el, 0.07, 0.058, sleeve, 6)
	U._limb(b, el, h + Vector3(0, 0.03, 0), 0.058, 0.046, sleeve, 6)
	U._ball(b, h, Vector3(0.05, 0.055, 0.05), U.SKIN, 6, 3)
	U._tube(b, h + Vector3(0, 0.05, 0.0), 0.058, 0.052, 0.06, _second, 6)  # mankiet
	U._wpn(b, weapon, h, 1.0, true)
	_arm_mi.mesh = b.commit()
	_arm_mi.material_override = material()
	var tip := Vector3(0, 0.1, 0.5)
	if weapon == "musket":
		tip = h + Vector3(0, 0.07, 1.35)
	elif weapon == "pistol":
		tip = h + Vector3(0, 0.05, 0.42)
	elif weapon == "bow":
		tip = h + Vector3(0.0, 0.0, 0.3)
	_flash.position = tip
	_flash.visible = false


func set_mounted(on: bool) -> void:
	mounted = on
	if _horse == null:
		return
	_horse.visible = on
	_rider.position.y = U.RIDER_Y if on else 0.0
	_rider.get_node("RiderLegs").visible = on
	_foot_legs.visible = not on


func set_speed(ratio: float) -> void:
	speed_ratio = maxf(ratio, 0.0)
	gait = gait_for(speed_ratio) if mounted else ("idle" if speed_ratio < TROT_FROM else "trot")


## Uruchamia animację; "" albo "idle" kończy trzymaną (couch, fall).
func play(name: String) -> void:
	if name == "" or name == "idle" or name == "release":
		anim = ""
		couched = false
		anim_t = 0.0
		return
	if not (name in ANIMS):
		push_warning("HeroModel: nieznana animacja %s" % name)
		return
	anim = name
	anim_t = 0.0
	couched = name == "couch"


func reset() -> void:
	anim = ""
	anim_t = 0.0
	couched = false
	if _rider != null:
		_rider.rotation = Vector3.ZERO
		_horse.rotation = Vector3.ZERO


## Czy bieżąca animacja jest jednorazowa i już się skończyła.
func anim_done() -> bool:
	return anim == "" or (DURATION.has(anim) and anim_t >= float(DURATION[anim]))


func _process(delta: float) -> void:
	advance(delta)


## Jeden krok animacji (do testów można wołać ręcznie).
func advance(delta: float) -> void:
	if _horse == null:
		return
	_time += delta
	if anim != "":
		anim_t += delta
		if DURATION.has(anim) and anim_t >= float(DURATION[anim]):
			anim = ""
	var freq := 0.0
	var amp := 0.0
	match gait:
		"trot":
			freq = 7.5
			amp = 0.42
		"gallop":
			freq = 10.5
			amp = 0.7
	if mounted and gait != "idle" and anim != "fall":
		_phase = fposmod(_phase + delta * freq, TAU)
	_pose_horse(amp)
	_pose_rider(amp)
	_pose_arm()


func _pose_horse(amp: float) -> void:
	var falling := anim == "fall"
	var bob := 0.0
	var pitch := 0.0
	var breathe := sin(_time * 1.8) * 0.006
	if gait == "gallop":
		bob = absf(sin(_phase * 0.5 + 0.4)) * 0.11
		pitch = sin(_phase + 0.3) * 0.075
	elif gait == "trot":
		bob = absf(sin(_phase)) * 0.045
		pitch = sin(_phase * 2.0) * 0.015
	_horse.position.y = bob + breathe
	var tilt := 0.0
	if anim == "hit":
		tilt = -sin(clampf(anim_t / 0.45, 0.0, 1.0) * PI) * 0.08
	_horse.rotation.x = -pitch + tilt
	for e in _legs:
		var k: int = e[2]  # 0 PL, 1 PP, 2 TL, 3 TP
		var up: Node3D = e[0]
		var lo: Node3D = e[1]
		var off := 0.0
		if gait == "gallop":
			off = [0.0, 0.5, 1.9, 2.4][k]
		else:
			off = [0.0, PI, PI, 0.0][k]
		var a := sin(_phase + off) * amp
		var knee := maxf(0.0, sin(_phase + off + 1.3)) * amp * (1.3 if k < 2 else 0.9)
		if falling:
			a = 0.0
			knee = 0.0
		up.rotation.x = a
		lo.rotation.x = knee
	# głowa i szyja: kiwanie przy chodzie, spokojne oddychanie w spoczynku
	var nod := sin(_time * 1.1) * 0.03
	if gait == "gallop":
		nod = sin(_phase + 0.9) * 0.12 + 0.12
	elif gait == "trot":
		nod = sin(_phase * 2.0) * 0.05
	_neck.rotation.x = nod
	var swish := sin(_time * 1.4) * 0.12
	_tail.rotation.x = -0.1 - amp * 0.4 + sin(_phase * 1.0 + 1.0) * amp * 0.12
	_tail.rotation.z = swish * (1.0 - clampf(amp * 2.0, 0.0, 1.0)) + sin(_time * 3.0) * 0.04


func _pose_rider(amp: float) -> void:
	var base_y := U.RIDER_Y if mounted else 0.0
	var by := _horse.position.y if mounted else 0.0
	_rider.position.y = base_y + by * 0.9
	var rot := Vector3.ZERO
	var off := Vector3.ZERO
	if gait == "gallop" and mounted:
		rot.x = 0.1 + sin(_phase + 0.5) * 0.04  # pochylenie do przodu
	elif gait == "trot" and mounted:
		rot.x = sin(_phase * 2.0) * 0.02
	match anim:
		"swing_left", "swing_right":
			var k := clampf(anim_t / 0.5, 0.0, 1.0)
			var sgn := 1.0 if anim == "swing_left" else -1.0
			rot.y = sgn * lerpf(-0.35, 0.4, smoothstep(0.2, 0.6, k)) * (1.0 - smoothstep(0.7, 1.0, k))
			rot.z = -sgn * 0.12 * sin(k * PI)
		"thrust":
			var k2 := clampf(anim_t / 0.42, 0.0, 1.0)
			rot.x += 0.2 * sin(k2 * PI)
			off.z = 0.1 * sin(k2 * PI)
		"shoot":
			rot.x -= 0.1 * sin(clampf(anim_t / 0.4, 0.0, 1.0) * PI) * 0.5
		"hit":
			var k3 := clampf(anim_t / 0.45, 0.0, 1.0)
			rot.x -= 0.32 * sin(k3 * PI)
			off.z = -0.08 * sin(k3 * PI)
		"fall":
			var k4 := smoothstep(0.0, 1.0, clampf(anim_t / 1.0, 0.0, 1.0))
			rot.z = -1.45 * k4
			off.x = 1.0 * k4
			off.y = -(U.RIDER_Y if mounted else 0.0) * 0.2 * k4 - 0.55 * k4
			rot.x = -0.2 * k4
	_rider.rotation = rot
	if mounted and anim != "fall":
		off += HIPS - Basis.from_euler(rot) * HIPS
	_rider.position += off
	var flap := 0.05 + amp * 0.5 + sin(_time * 7.0) * amp * 0.12
	if gait == "gallop":
		flap += sin(_phase + 1.0) * 0.12
	_cape.rotation.x = flap
	_cape.rotation.z = sin(_time * 2.0) * 0.03 + (_rider.rotation.y * 0.5)


func _pose_arm() -> void:
	var guard_roll := 0.0
	# ang = pochylenie do przodu (rad), yaw = odchylenie, zoff = wysunięcie w przód
	var ang := 0.35
	var yaw := 0.0
	var zoff := 0.0
	var roll := 0.0
	var is_lance := weapon == "lance"
	match weapon:
		"lance":
			ang = -1.1
		"sabre":
			ang = 0.85
		"musket":
			ang = 0.0
		"bow":
			ang = 0.0
		"pistol":
			ang = -0.15
	if couched and is_lance:
		ang = 0.1
		yaw = 0.18
		zoff = 0.12
	elif couched:
		ang = 0.4
	_guard_k = move_toward(_guard_k, 1.0 if guarding else 0.0, 0.2)
	if _guard_k > 0.0:
		# zasłona: broń w poprzek przed sobą, wysoko
		ang = lerpf(ang, 0.15, _guard_k)
		yaw = lerpf(yaw, 0.55, _guard_k)
		zoff += 0.2 * _guard_k
		guard_roll = 1.1 * _guard_k
	var k := anim_t
	match anim:
		"swing_left", "swing_right":
			var s := clampf(k / 0.5, 0.0, 1.0)
			var sgn := 1.0 if anim == "swing_left" else -1.0
			var wind := 1.0 - smoothstep(0.0, 0.25, s)
			var cut := smoothstep(0.25, 0.55, s)
			var rec := smoothstep(0.7, 1.0, s)
			var a_wind := ang - 1.0
			var a_cut := (1.35 if not is_lance else 0.5)
			var y_wind := -sgn * 0.95
			var y_cut := sgn * 1.0
			if s < 0.25:
				ang = lerpf(ang, a_wind, 1.0 - wind)
				yaw = lerpf(yaw, y_wind, 1.0 - wind)
			else:
				var a1 := lerpf(a_wind, a_cut, cut)
				var y1 := lerpf(y_wind, y_cut, cut)
				ang = lerpf(a1, ang, rec)
				yaw = lerpf(y1, yaw, rec)
			roll = -sgn * 0.4 * sin(s * PI)
		"thrust":
			var s2 := clampf(k / 0.42, 0.0, 1.0)
			var out := smoothstep(0.0, 0.35, s2) * (1.0 - smoothstep(0.55, 1.0, s2))
			ang = lerpf(ang, 1.5 if not is_lance else 0.05, out)
			yaw = lerpf(yaw, 0.1, out)
			zoff += 0.5 * out
		"shoot":
			var s3 := clampf(k / 0.4, 0.0, 1.0)
			var raise := smoothstep(0.0, 0.2, s3) * (1.0 - smoothstep(0.55, 1.0, s3))
			var kick := 0.0
			if weapon == "bow":
				ang = lerpf(ang, 0.0, raise)
				zoff -= 0.15 * raise
			else:
				ang = lerpf(ang, 1.55, raise)  # lufa/pistolet do poziomu
				kick = exp(-s3 * 9.0) * 0.28 * (1.0 if s3 > 0.2 else 0.0)
				ang -= kick
				zoff -= kick * 0.5
			_flash.visible = weapon != "bow" and s3 > 0.15 and s3 < 0.3
		"hit":
			var s4 := clampf(k / 0.45, 0.0, 1.0)
			ang -= 0.5 * sin(s4 * PI)
			roll += 0.3 * sin(s4 * PI)
		"fall":
			var s5 := smoothstep(0.0, 1.0, clampf(k / 1.0, 0.0, 1.0))
			ang = lerpf(ang, -0.6, s5)
			yaw = lerpf(yaw, 0.6, s5)
	if anim != "shoot":
		_flash.visible = false
	roll += guard_roll * (1.0 if anim == "" else 0.0)
	var bas := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, ang) * Basis(Vector3.BACK, roll)
	_arm.basis = bas
	_arm.position = SHOULDER + Vector3(0, 0, zoff)

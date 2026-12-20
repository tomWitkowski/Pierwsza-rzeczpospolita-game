class_name SortieCamp
extends Node3D
## Nocny wypad na obóz oblegających (logic/SiegeInside.gd): machiny oblężnicze (działa i taran) stoją
## wśród namiotów po stronie wroga. Żołnierze i bohater przy machinie ją podpalają; po spaleniu
## wymaganej liczby trzeba wrócić do bramy (strefa przy własnym brzegu pola) i bitwa kończy się zwycięstwem.
## Stan palenia zapisuje się w ctx.sortie (burned), skąd czyta go SiegeInside.after_sortie.

var engines: Array = []          # { pos: Vector2, burn: float (0..1), node: Node3D, fire: Node3D, done: bool }
var gate_pos := Vector2.ZERO
var phase := "burn"              # "burn" | "retreat" | "done"
var elapsed := 0.0
var _sc: Dictionary = {}
var _ctx: Dictionary = {}
var _label: Label
var _hud: CanvasLayer
var _t := 0.0


## ctx = ctx.sortie (słownik wspólny z GameState.pending_battle), c = sieges.json -> inside -> sortie.
func setup(field, sim, ctx: Dictionary, c: Dictionary, rng: RandomNumberGenerator) -> void:
	_ctx = ctx
	_sc = c
	var n := int(ctx.get("engines", 3))
	var pts := SiegeInside.engine_positions(n, sim.half_w, sim.half_d, c, rng)
	gate_pos = Vector2(0.0, sim.half_d - float(c.get("gate_y_off", 10.0)))
	for p in pts:
		var e := { "pos": p, "burn": 0.0, "done": false }
		var y := 0.0
		if field != null and field.has_method("height_at"):
			y = field.height_at(p)
		var root := Node3D.new()
		root.position = Vector3(p.x, y, p.y)
		add_child(root)
		root.add_child(_build_engine(rng.randi() % 2 == 0, false))
		var burnt := _build_engine(false, true)
		burnt.visible = false
		root.add_child(burnt)
		e["node"] = root
		e["burnt"] = burnt
		var fire := _build_fire()
		fire.visible = false
		root.add_child(fire)
		e["fire"] = fire
		engines.append(e)
		_tent_ring(p, field, rng)
	_make_hud(float(c.get("retreat_radius", 16.0)))


func _tent_ring(p: Vector2, field, rng: RandomNumberGenerator) -> void:
	var b := MeshBuilder.new()
	for k in 3:
		var a := rng.randf() * TAU
		var q := p + Vector2(cos(a), sin(a)) * rng.randf_range(7.0, 11.0)
		var y: float = field.height_at(q) if field != null and field.has_method("height_at") else 0.0
		b.prism(Vector3(3.2, 2.2, 3.6), Color("8d7e5c"), Vector3(q.x, y + 1.1, q.y), rng.randf() * PI)
		b.box(Vector3(0.1, 3.4, 0.1), Color("4a3420"), Vector3(q.x, y + 1.7, q.y))
	add_child(b.instance())


func _build_engine(cannon: bool, charred: bool) -> MeshInstance3D:
	var wood := Color("2b2420") if charred else Color("6b4a2b")
	var iron := Color("1c1a18") if charred else Color("3a3a3e")
	var b := MeshBuilder.new()
	if cannon:
		b.box(Vector3(1.6, 0.35, 3.4), wood, Vector3(0, 0.85, 0))
		var barrel := CylinderMesh.new()
		barrel.top_radius = 0.28
		barrel.bottom_radius = 0.38
		barrel.height = 3.2
		barrel.radial_segments = 8
		b.add(barrel, iron, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 1.4, 0)))
		for s in [-1.0, 1.0]:
			var w := CylinderMesh.new()
			w.top_radius = 0.8
			w.bottom_radius = 0.8
			w.height = 0.2
			w.radial_segments = 10
			b.add(w, wood, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(s * 0.95, 0.8, 0)))
	else:
		# taran w szopie na kołach
		b.box(Vector3(2.2, 0.3, 5.0), wood, Vector3(0, 0.75, 0))
		b.prism(Vector3(2.8, 1.6, 5.2), Color("3a2c1e") if charred else Color("7a5a36"), Vector3(0, 1.8, 0))
		var ram := CylinderMesh.new()
		ram.top_radius = 0.3
		ram.bottom_radius = 0.3
		ram.height = 5.6
		ram.radial_segments = 6
		b.add(ram, iron, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 1.2, 0)))
		for sx in [-1.0, 1.0]:
			for sz in [-1.6, 1.6]:
				b.cylinder(0.5, 0.3, wood, Vector3(sx * 1.2, 0.5, sz), -1.0, 8)
	return b.instance()


func _build_fire() -> Node3D:
	var n := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.55, 0.12)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.45, 0.08)
	mat.emission_energy_multiplier = 2.2
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for k in 4:
		var m := CylinderMesh.new()
		m.top_radius = 0.0
		m.bottom_radius = 0.55 - k * 0.07
		m.height = 2.4 + k * 0.6
		m.radial_segments = 6
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = mat
		mi.position = Vector3(cos(k * 1.7) * 0.8, 1.6 + k * 0.2, sin(k * 1.7) * 1.1)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.25)
	light.light_energy = 2.4
	light.omni_range = 16.0
	light.position = Vector3(0, 3.0, 0)
	n.add_child(light)
	return n


func _make_hud(retreat_r: float) -> void:
	_hud = CanvasLayer.new()
	_hud.layer = 3
	var box := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.07, 0.06, 0.72)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	box.add_theme_stylebox_override("panel", sb)
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.offset_left = -190
	box.offset_right = 190
	box.offset_top = 84
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_color", Color("f2e6c8"))
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_label)
	_hud.add_child(box)
	# znacznik bramy na ziemi: pierścień strefy odwrotu
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = retreat_r - 0.5
	tm.outer_radius = retreat_r
	ring.mesh = tm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.4, 0.9, 0.5, 0.5)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = mat
	ring.position = Vector3(gate_pos.x, 0.25, gate_pos.y)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.name = "GateRing"
	ring.visible = false
	add_child(ring)


func hud_node() -> CanvasLayer:
	return _hud


func burned() -> int:
	var n := 0
	for e in engines:
		if bool(e.done):
			n += 1
	return n


## Ile "jednostek palenia" stoi przy machinie: żywi gracza minus ważeni wrogowie; bohater liczy się za kilku.
static func burners(near_player: int, hero_near: bool, near_foes: int, c: Dictionary) -> float:
	var n := float(mini(near_player, int(c.get("burn_max_units", 14))))
	if hero_near:
		n += float(c.get("burn_hero_units", 5))
	return maxf(n - near_foes * float(c.get("burn_foe_weight", 1.5)), 0.0)


## Co krok symulacji (sim-czas): palenie machin, warunek odwrotu, limit czasu.
func tick(sim, dt: float) -> void:
	if sim.phase != "battle" or phase == "done" or sim.result != "":
		return
	elapsed += dt
	_t += dt
	var r := float(_sc.get("burn_radius", 5.5))
	var burn_s := float(_sc.get("burn_s", 14.0))
	if phase == "burn":
		for e in engines:
			if bool(e.done):
				continue
			var near_p := 0
			var near_f := 0
			var hero_near := false
			for u in sim.units:
				if not u.alive() or u.pos.distance_to(e.pos) > r:
					continue
				if u.side == BattleSim.PLAYER:
					near_p += 1
					if u.is_hero:
						hero_near = true
				else:
					near_f += 1
			var k := burners(near_p, hero_near, near_f, _sc)
			if k > 0.0:
				e["burn"] = float(e.burn) + dt * (k / 10.0) / burn_s
				(e.fire as Node3D).visible = float(e.burn) > 0.12
			if float(e.burn) >= 1.0:
				e["done"] = true
				(e.node.get_child(0) as Node3D).visible = false
				(e.burnt as Node3D).visible = true
				(e.fire as Node3D).visible = true
				_ctx["burned"] = burned()
		var target := int(_ctx.get("target", 3))
		if burned() >= target:
			phase = "retreat"
			(get_node("GateRing") as Node3D).visible = true
			EventBus.notify.emit("Machiny płoną! Wracajcie do bramy!", "good")
	elif phase == "retreat":
		if _retreated(sim):
			phase = "done"
			_ctx["retreated"] = true
			sim.result = "win"
	if elapsed >= float(_sc.get("time_limit_s", 420)) and sim.result == "":
		phase = "done"
		sim.result = "win" if burned() >= int(_ctx.get("target", 3)) else "loss"
		EventBus.notify.emit("Świta! Trzeba się wycofać.", "warn")
	# płomienie falują
	for e in engines:
		if (e.fire as Node3D).visible:
			(e.fire as Node3D).scale = Vector3.ONE * (1.0 + 0.12 * sin(_t * 9.0 + float(e.pos.x)))


## Odwrót udany: bohater przy bramie albo połowa żywych żołnierzy w strefie.
func _retreated(sim) -> bool:
	var rr := float(_sc.get("retreat_radius", 16.0))
	if sim.hero != null and sim.hero.alive() and sim.hero.pos.distance_to(gate_pos) <= rr:
		return true
	var tot := 0
	var inside := 0
	for u in sim.units:
		if u.side != BattleSim.PLAYER or not u.alive():
			continue
		tot += 1
		if u.pos.distance_to(gate_pos) <= rr:
			inside += 1
	return tot > 0 and float(inside) / float(tot) >= float(_sc.get("retreat_share", 0.5))


func status_text() -> String:
	var target := int(_ctx.get("target", 3))
	if phase == "retreat":
		return "Machiny spalone (%d/%d) · wracaj do bramy!" % [burned(), target]
	return "Spal machiny: %d/%d · podejdź do nich bohaterem lub oddziałem" % [burned(), target]


func update_hud() -> void:
	if _label != null:
		_label.text = status_text()

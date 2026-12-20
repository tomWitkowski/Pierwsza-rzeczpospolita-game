extends GutTest
## Widok zza ramienia: czysta matematyka HeroCam (gałka względem kamery,
## ograniczenia kąta, celowanie z promienia, kolizje kamery) i machnięcia AimHud.


func _flat(_p: Vector2) -> float:
	return 0.0


func _veq(a: Vector2, b: Vector2) -> void:
	assert_lt(a.distance_to(b), 0.001, "%s != %s" % [a, b])


func test_forward_matches_sim_facing() -> void:
	# symulacja: przód jednostki = (sin facing, cos facing)
	_veq(HeroCam.forward(0.0), Vector2(0, 1))
	_veq(HeroCam.forward(PI), Vector2(0, -1))


func test_stick_relative_to_camera() -> void:
	# kamera patrzy na północ (-z): gałka w górę = -z, w prawo = +x (jak dawny widok)
	var y := PI
	_veq(HeroCam.stick_to_world(Vector2(0, -1), y), Vector2(0, -1))
	_veq(HeroCam.stick_to_world(Vector2(1, 0), y), Vector2(1, 0))
	# kamera patrzy na wschód (+x): gałka w górę = +x, w prawo = +z (prawa ręka patrzącego)
	y = PI * 0.5
	_veq(HeroCam.stick_to_world(Vector2(0, -1), y), Vector2(1, 0))
	_veq(HeroCam.stick_to_world(Vector2(1, 0), y), Vector2(0, 1))


func test_stick_keeps_magnitude() -> void:
	var v := HeroCam.stick_to_world(Vector2(0.3, -0.2), 1.234)
	assert_almost_eq(v.length(), Vector2(0.3, -0.2).length(), 0.001)
	assert_almost_eq(HeroCam.stick_to_world(Vector2(3, 4), 0.5).length(), 1.0, 0.001)


func test_look_right_turns_right() -> void:
	var r := HeroCam.apply_look(PI, 0.0, Vector2(100, 0), 0.005, -0.5, 0.5)
	var f := HeroCam.forward(r.x)
	assert_gt(f.x, 0.0, "palec w prawo: kamera skręca na wschód")


func test_pitch_clamped_and_yaw_wrapped() -> void:
	var r := HeroCam.apply_look(0.0, 0.0, Vector2(0, -10000), 0.01, -0.5, 0.55)
	assert_almost_eq(r.y, 0.55, 0.0001)
	r = HeroCam.apply_look(0.0, 0.0, Vector2(0, 10000), 0.01, -0.5, 0.55)
	assert_almost_eq(r.y, -0.5, 0.0001)
	r = HeroCam.apply_look(3.0, 0.0, Vector2(-100, 0), 0.01, -0.5, 0.5)
	assert_between(r.x, -PI, PI)
	assert_almost_eq(r.x, wrapf(4.0, -PI, PI), 0.0001)


func test_aim_from_ray_level_and_up() -> void:
	var look := HeroCam.look_dir(PI, 0.0)
	var a := HeroCam.aim_from_ray(Vector3(0, 2.3, 4), look, Vector3(0, 2.3, 0), 40.0)
	_veq(a.dir, Vector2(0, -1))
	assert_almost_eq(a.pitch, 0.0, 0.001)
	var b := HeroCam.aim_from_ray(Vector3(0, 2.3, 4), HeroCam.look_dir(PI, 0.3), Vector3(0, 2.3, 0), 40.0)
	assert_gt(b.pitch, 0.25)


func test_terrain_pulls_camera_in() -> void:
	var hill := func(p: Vector2) -> float: return 5.0 if p.y > 2.0 else 0.0
	var free := HeroCam.terrain_clear(Vector3(0, 2.4, 0), Vector3(0, 3.0, 4.0), hill, 0.4)
	assert_lt(free, 0.6)
	assert_eq(HeroCam.terrain_clear(Vector3(0, 2.4, 0), Vector3(0, 3.0, 4.0), _flat, 0.4), 1.0)


func test_wall_pulls_camera_in() -> void:
	var walls := [{ "a": Vector2(-5, 2), "b": Vector2(5, 2), "height": 3.5 }]
	var f := HeroCam.wall_clear(Vector3(0, 2.4, 0), Vector3(0, 3.0, 4.0), walls, _flat)
	assert_lt(f, 0.5)
	var low := [{ "a": Vector2(-5, 2), "b": Vector2(5, 2), "height": 1.0 }]
	assert_eq(HeroCam.wall_clear(Vector3(0, 2.4, 0), Vector3(0, 3.0, 4.0), low, _flat), 1.0, "płot niżej niż kamera nie zasłania")


func test_spread_px_and_fov() -> void:
	assert_almost_eq(HeroCam.spread_px(0.0, 60.0, 720.0), 0.0, 0.001)
	assert_gt(HeroCam.spread_px(0.05, 60.0, 720.0), HeroCam.spread_px(0.05, 75.0, 720.0))
	assert_eq(HeroCam.target_fov(62.0, 9.0, 0.2, 14.0, false), 62.0)
	assert_eq(HeroCam.target_fov(62.0, 9.0, 1.0, 14.0, false), 71.0)
	assert_eq(HeroCam.target_fov(62.0, 9.0, 0.0, 14.0, true), 48.0)


func test_hitstop_short() -> void:
	var c := HeroCam.new({ "hitstop_s": 0.5, "hitstop_scale": 0.1 })
	c.on_kill()
	assert_almost_eq(c.time_mult(), 0.1, 0.0001)
	var cam := Camera3D.new()
	c.update(0.081, cam, Vector3.ZERO, 0.0, 0.0, _flat, [], Vector2.ZERO, false)
	assert_eq(c.time_mult(), 1.0, "hit-stop najwyżej 0.08 s")
	cam.free()


func test_camera_behind_hero() -> void:
	var c := HeroCam.new(DataDB.battle.get("third_person", {}))
	c.enter(PI)     # bohater patrzy na północ
	var cam := Camera3D.new()
	c.update(0.016, cam, Vector3(0, 0, 0), PI, 0.0, _flat, [], Vector2.ZERO, false)
	assert_gt(cam.position.z, 2.0, "kamera za plecami (na południe)")
	assert_between(cam.position.y, 1.5, 4.5)
	cam.free()


func test_swipe_side() -> void:
	assert_eq(AimHud.swipe_side(Vector2(-60, 5)), "left")
	assert_eq(AimHud.swipe_side(Vector2(60, -10)), "right")
	assert_eq(AimHud.swipe_side(Vector2(5, -60)), "thrust")
	assert_eq(AimHud.swipe_side(Vector2(3, 2)), "auto")

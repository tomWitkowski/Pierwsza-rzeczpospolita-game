extends GutTest
## HeroModel: zmiana broni, animacje nie wywalają się, chód zależy od prędkości.

var hero: HeroModel


func before_each() -> void:
	hero = HeroModel.new()
	add_child(hero)


func after_each() -> void:
	hero.queue_free()


func test_set_weapon_swaps_mesh() -> void:
	var arm: MeshInstance3D = hero.get_node("Rider/Arm").get_child(0)
	var sizes := {}
	for w in HeroModel.WEAPONS:
		hero.set_weapon(w)
		assert_eq(hero.weapon, w)
		assert_gt(arm.mesh.surface_get_array_len(0), 0)
		sizes[w] = arm.mesh.surface_get_array_len(0)
	assert_ne(sizes["lance"], sizes["pistol"])
	hero.set_weapon("saber")
	assert_eq(hero.weapon, "sabre", "saber to alias sabre")
	hero.set_weapon("nonsens")
	assert_eq(hero.weapon, "sabre")


func test_every_animation_plays() -> void:
	for w in HeroModel.WEAPONS:
		hero.set_weapon(w)
		for a in HeroModel.ANIMS:
			hero.play(a)
			for i in 30:
				hero.advance(0.05)
			assert_true(is_finite(hero.get_node("Rider").position.y))
		hero.play("")
	hero.play("bogus")
	assert_eq(hero.anim, "")


func test_one_shot_ends_and_hold_stays() -> void:
	hero.play("swing_left")
	assert_false(hero.anim_done())
	for i in 20:
		hero.advance(0.05)
	assert_true(hero.anim_done())
	hero.play("couch")
	for i in 40:
		hero.advance(0.05)
	assert_eq(hero.anim, "couch")
	assert_true(hero.couched)
	hero.play("")
	assert_false(hero.couched)


func test_gait_by_speed() -> void:
	assert_eq(HeroModel.gait_for(0.0), "idle")
	assert_eq(HeroModel.gait_for(0.3), "trot")
	assert_eq(HeroModel.gait_for(1.0), "gallop")
	hero.set_speed(1.0)
	assert_eq(hero.gait, "gallop")
	hero.advance(0.1)
	hero.advance(0.1)
	var moved := false
	for e in hero._legs:
		moved = moved or absf(e[0].rotation.x) > 0.01
	assert_true(moved, "nogi ruszają się w galopie")
	hero.set_speed(0.0)
	assert_eq(hero.gait, "idle")


func test_dismounted_hides_horse() -> void:
	hero.set_mounted(false)
	assert_false(hero.get_node("Horse").visible)
	assert_true(hero.get_node("Rider/FootLegs").visible)
	hero.set_speed(1.0)
	hero.advance(0.1)
	hero.set_mounted(true)
	assert_true(hero.get_node("Horse").visible)


func test_near_meshes_within_budget() -> void:
	var m := UnitModels.body("husarz", true, Color.RED, Color.WHITE, 0, 0)
	assert_lt(UnitLod.triangles(m), 3900, "husarz blisko < 2x poprzednio (1972)")
	var f := UnitModels.body("czeladz", false, Color.RED, Color.WHITE, 0, 0)
	assert_lt(UnitLod.triangles(f), 1700)


func test_rider_stays_in_saddle_when_hit():
	var m: Node3D = HeroModel.new()
	add_child_autofree(m)
	m.build()
	m.set_mounted(true)
	m.advance(0.01)
	var seat: Vector3 = m._rider.transform * HeroModel.HIPS
	m.play("hit")
	m.advance(0.22)     # szczyt odchylenia
	var moved: Vector3 = m._rider.transform * HeroModel.HIPS
	assert_lt(moved.distance_to(seat), 0.15, "biodra zostają nad siodłem")

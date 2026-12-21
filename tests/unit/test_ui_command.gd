extends GutTest
## Wave 1.2 "ui": płynne spowolnienie przy wyborze rozkazu oraz edycja szablonu rozstawienia.


func test_select_target() -> void:
	assert_eq(BattleTiming.select_target(true, 0.35), 0.35)
	assert_eq(BattleTiming.select_target(false, 0.35), 1.0)


func test_ease_scale_moves_smoothly_and_reaches_target() -> void:
	var s := 1.0
	s = BattleTiming.ease_scale(s, 0.35, 1.0 / 60.0, 0.25)
	assert_lt(s, 1.0)
	assert_gt(s, 0.35)
	for i in 60:
		s = BattleTiming.ease_scale(s, 0.35, 1.0 / 60.0, 0.25)
	assert_eq(s, 0.35)
	for i in 60:
		s = BattleTiming.ease_scale(s, 1.0, 1.0 / 60.0, 0.25)
	assert_eq(s, 1.0)


func test_set_slot_moves_kind() -> void:
	var t := Deployment.set_slot(Deployment.template({}), "cav", "left", "back")
	assert_eq(t.slots.cav.wing, "left")
	assert_eq(t.slots.cav.row, "back")
	assert_eq(t.slots.inf.wing, Deployment.template({}).slots.inf.wing)


func test_set_slot_reserve_has_no_rows_and_ignores_garbage() -> void:
	var t := Deployment.set_slot(Deployment.template({}), "inf", "reserve", "back")
	assert_eq(t.slots.inf.row, "front")
	var same := Deployment.set_slot(t, "inf", "nowhere", "front")
	assert_eq(same.slots.inf.wing, "reserve")


func test_cells_groups_kinds() -> void:
	var t := Deployment.set_slot(Deployment.template({}), "ranged", "centre", "back")
	t = Deployment.set_slot(t, "inf", "centre", "back")
	var cells := Deployment.cells(t)
	assert_true((cells["centre|back"] as Array).has("inf"))
	assert_true((cells["centre|back"] as Array).has("ranged"))


func test_diagram_cell_hit() -> void:
	var d := DeployDiagram.new()
	d.size = Vector2(900, 300)
	var r := d.cell_rect("right", "back")
	var hit := d.cell_at(r.get_center())
	assert_eq(hit, ["right", "back"])
	assert_eq(d.cell_at(Vector2(2, 2)), [])
	d.free()

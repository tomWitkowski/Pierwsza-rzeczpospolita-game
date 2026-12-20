extends GutTest
## Domyślne rozstawienie (Deployment) i grupy oddziałów (SquadGroups).


func _sq(id: int, kind: String, name: String, w := 10.0) -> Dictionary:
	return { "id": id, "kind": kind, "name": name, "width": w }


func test_template_defaults_and_merge():
	var t := Deployment.template({})
	assert_eq(t.slots.cav.wing, "flanks")
	assert_eq(t.slots.inf.row, "back")
	var t2 := Deployment.template({ "auto": true, "slots": { "inf": { "wing": "left", "row": "front", "formation": "wedge" }, "cav": { "wing": "nonsens" } } })
	assert_true(t2.auto)
	assert_eq(t2.slots.inf.wing, "left")
	assert_eq(t2.slots.inf.formation, "wedge")
	assert_eq(t2.slots.cav.wing, "flanks", "zła wartość wraca do domyślnej")
	assert_eq(Deployment.template(null).slots.ranged.wing, "centre")


func test_plan_wings_and_rows():
	var t := Deployment.template({ "slots": { "inf": { "wing": "left", "row": "front" }, "ranged": { "wing": "right", "row": "back" } } })
	var pl := Deployment.plan(t, [_sq(0, "inf", "Piechota"), _sq(1, "ranged", "Strzelcy")], { "half_w": 55.0, "front_z": 6.0, "dir": 1.0 })
	assert_true(pl[0].pos.x < -10.0)
	assert_true(pl[1].pos.x > 10.0)
	assert_true(pl[1].pos.y > pl[0].pos.y, "drugi szereg dalej od wroga")


func test_plan_flanks_alternate_and_inside_field():
	var t := Deployment.template({})
	var sq := [_sq(0, "cav", "Jazda I"), _sq(1, "cav", "Jazda II"), _sq(2, "cav", "Jazda III")]
	var pl := Deployment.plan(t, sq, { "half_w": 40.0, "front_z": 6.0, "dir": 1.0 })
	assert_true(pl[0].pos.x > 0.0 and pl[1].pos.x < 0.0)
	for id in pl:
		assert_true(absf(pl[id].pos.x) <= 40.0)


func test_plan_same_slot_does_not_overlap():
	var t := Deployment.template({ "slots": { "inf": { "wing": "centre", "row": "front" } } })
	var pl := Deployment.plan(t, [_sq(0, "inf", "Piechota I", 12.0), _sq(1, "inf", "Piechota II", 12.0)], { "half_w": 55.0, "front_z": 6.0, "dir": 1.0 })
	assert_true(absf(pl[0].pos.x - pl[1].pos.x) >= 12.0)


func test_cycle():
	assert_eq(Deployment.cycle(["a", "b", "c"], "c"), "a")
	assert_eq(Deployment.cycle(["a", "b"], "zz"), "a")


func test_apply_in_sim():
	var sim := BattleSim.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var b: Dictionary = DataDB.battle
	sim.setup(b.test_battle.player, b.test_battle.enemy, DataDB.units, b, rng, 70, true)
	sim.phase = "deploy"
	var t := Deployment.template({ "slots": { "inf": { "wing": "left", "row": "front", "formation": "wedge" } } })
	var n := Deployment.apply(sim, t)
	assert_true(n >= 3)
	for sq in sim.player_squads():
		if sq.kind == "inf":
			assert_true(sq.pos.x < 0.0)
			assert_eq(sq.formation, "wedge")
	var cap := Deployment.capture(sim, t)
	assert_eq(cap.slots.inf.wing, "left")
	assert_eq(cap.slots.inf.formation, "wedge")


func test_groups_matching_and_keys():
	var sim := BattleSim.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var b: Dictionary = DataDB.battle
	sim.setup(b.test_battle.player, b.test_battle.enemy, DataDB.units, b, rng, 70, true)
	var sqs := sim.player_squads()
	var g := { "name": "Jazda", "keys": ["kind:cav"] }
	var ids := SquadGroups.ids_for(g, sqs)
	assert_true(not ids.is_empty())
	for id in ids:
		assert_eq(sim.squads[id].kind, "cav")
	var all_cav := sqs.filter(func(s): return s.kind == "cav")
	assert_eq(SquadGroups.keys_for(all_cav, sqs), ["kind:cav"])
	var named := SquadGroups.ids_for({ "name": "x", "keys": [all_cav[0].name] }, sqs)
	assert_true(named.has(all_cav[0].id))


func test_groups_edit_ops():
	var gs := SquadGroups.normalize([{ "name": "A", "keys": ["kind:inf"] }, { "bad": 1 }])
	assert_eq(gs.size(), 1)
	gs = SquadGroups.add(gs, SquadGroups.next_name(gs), ["kind:cav"])
	assert_eq(gs[1].name, "Grupa 1")
	gs = SquadGroups.toggle_key(gs, "A", "kind:ranged")
	assert_true(gs[0].keys.has("kind:ranged"))
	gs = SquadGroups.toggle_key(gs, "A", "kind:ranged")
	assert_false(gs[0].keys.has("kind:ranged"))
	gs = SquadGroups.remove(gs, "A")
	assert_eq(gs.size(), 1)
	assert_eq(SquadGroups.add(gs, "", []).size(), 1, "pusta grupa nie powstaje")
	assert_true(SquadGroups.same_set([1, 2], [2, 1]))
	assert_false(SquadGroups.same_set([], []))

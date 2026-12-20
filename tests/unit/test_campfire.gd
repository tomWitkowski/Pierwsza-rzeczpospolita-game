extends GutTest
## Towarzysze z charakterem: lojalność, ogniska, kłótnie, zadania osobiste, dramat, zdolność dowódcy.

var rng := RandomNumberGenerator.new()
var cfg: Dictionary


func before_each():
	GameState.new_game()
	rng.seed = 5
	cfg = DataDB.campfire


func test_new_companions_and_data_valid():
	for id in ["bajda", "wol", "niemy", "burza"]:
		assert_true(DataDB.companions.has(id), id)
		var cd: Dictionary = DataDB.companions[id]
		assert_true(DataDB.locations.has(cd.home), "dom " + id)
		assert_eq(cd.quest.size(), 3)
		assert_true(cd.has("recruit") and cd.has("drama") and cd.has("squad_perk"))
		for st in cd.quest:
			if st.kind == "visit":
				assert_true(DataDB.locations.has(st.loc), "cel zadania " + String(st.loc))
	for sc in cfg.scenes:
		for id in sc.who:
			assert_true(DataDB.companions.has(id), "scena " + String(sc.id))
		for ch in sc.choices:
			for id in ch.get("loyalty", {}):
				assert_true(DataDB.companions.has(id))


func test_loyalty_clamped_and_perk_scale():
	var s := Campfire.default_story()
	assert_eq(Campfire.loyalty(s, "bajda", cfg), 50)
	Campfire.shift(s, "bajda", 500, cfg)
	assert_eq(Campfire.loyalty(s, "bajda", cfg), 100)
	Campfire.shift(s, "bajda", -500, cfg)
	assert_eq(Campfire.loyalty(s, "bajda", cfg), 0)
	assert_true(Campfire.perk_scale(100, cfg) > Campfire.perk_scale(0, cfg))
	assert_true(Campfire.perk_scale(0, cfg) >= float(cfg.perk_scale_min))


func test_scene_needs_hired_and_healthy():
	var s := Campfire.default_story()
	var sc := Campfire.scene_by_id(cfg.scenes, "bajda_niemy")
	assert_false(Campfire.eligible(sc, ["bajda"], {}, s, cfg))
	assert_true(Campfire.eligible(sc, ["bajda", "niemy"], {}, s, cfg))
	assert_false(Campfire.eligible(sc, ["bajda", "niemy"], { "niemy": 9 }, s, cfg))


func test_once_scene_not_repeated_and_choice_changes_loyalty():
	var s := Campfire.default_story()
	var sc := Campfire.scene_by_id(cfg.scenes, "wol_chleb")
	var r := Campfire.apply_choice(s, sc, 0, cfg)
	assert_eq(Campfire.loyalty(s, "wol", cfg), 57)
	assert_ne(r.text, "")
	assert_false(Campfire.eligible(sc, ["wol"], {}, s, cfg))


func test_quarrel_only_when_loyalty_low_and_can_make_leave():
	var s := Campfire.default_story()
	var sc := Campfire.scene_by_id(cfg.scenes, "klotnia_bajda_burza")
	assert_false(Campfire.eligible(sc, ["bajda", "burza"], {}, s, cfg))
	s.loyalty["bajda"] = 12
	assert_true(Campfire.eligible(sc, ["bajda", "burza"], {}, s, cfg))
	var r := Campfire.apply_choice(s, sc, 1, cfg)
	assert_true(r.leave.has("bajda"))
	assert_true(Campfire.leavers(s, ["bajda", "burza"], cfg).has("bajda"))


func test_day_tick_queues_scene_with_gap():
	var s := Campfire.default_story()
	var found := false
	for d in range(10, 60):
		Campfire.day_tick(s, ["wol", "burza"], {}, cfg.scenes, d, cfg, rng)
		if not s.pending.is_empty():
			found = true
			break
	assert_true(found)
	s.pending.clear()
	Campfire.day_tick(s, ["wol", "burza"], {}, cfg.scenes, int(s.last_scene_day) + 1, cfg, rng)
	assert_true(s.pending.is_empty(), "odstęp między scenami")


func test_quest_chain_visit_win_visit_gives_boost():
	var s := Campfire.default_story()
	var cd: Dictionary = DataDB.companions.bajda
	Campfire.on_hired(s, "bajda", cd, cfg)
	Campfire.apply_recruit_choice(s, "bajda", cd, 0, cfg)
	assert_eq(Campfire.quest_step(s, "bajda", cd).kind, "visit")
	assert_true(Campfire.on_visit(s, ["bajda"], {}, DataDB.companions, "lublin", cfg).is_empty())
	var r := Campfire.on_visit(s, ["bajda"], {}, DataDB.companions, "zamosc", cfg)
	assert_eq(r.id, "bajda")
	assert_eq(Campfire.quest_step(s, "bajda", cd).kind, "win")
	for i in 2:
		assert_true(Campfire.on_win(s, ["bajda"], {}, DataDB.companions, cfg).is_empty())
	assert_eq(Campfire.on_win(s, ["bajda"], {}, DataDB.companions, cfg).size(), 1)
	var fin := Campfire.on_visit(s, ["bajda"], {}, DataDB.companions, "lwow", cfg)
	assert_true(fin.finished)
	assert_true(Campfire.quest_done(s, "bajda", cd))
	assert_true(float(s.boost.bajda.hp) > 0.0)
	assert_true(float(Campfire.apply_boost(cd, s.boost.bajda).hp) > float(cd.hp))


func test_drama_rare_and_death_needs_permadeath():
	var cd: Dictionary = DataDB.companions.niemy
	var wound := 0
	var death := 0
	var none := 0
	for i in 400:
		var r := Campfire.drama_roll("niemy", cd, cfg, true, rng)
		match r.kind:
			"death": death += 1
			"wound": wound += 1
			_: none += 1
	assert_true(none > wound + death, "rzadkie")
	assert_true(death > 0 and wound > 0)
	for i in 300:
		assert_ne(Campfire.drama_roll("niemy", cd, cfg, false, rng).kind, "death")
	assert_ne(Campfire.drama_roll("ostroga", DataDB.companions.ostroga, { "drama": { "chance_down": 2.0, "death_share": 2.0, "default": cfg.drama.default } }, true, rng).text, "")


func test_squad_perk_scales_with_loyalty():
	var cd: Dictionary = DataDB.companions.niemy
	var hi := Campfire.squad_perk(cd, 100, cfg)
	var lo := Campfire.squad_perk(cd, 0, cfg)
	assert_true(float(hi.attack_mult) > float(lo.attack_mult))
	assert_true(float(lo.attack_mult) > 1.0)
	assert_true(Campfire.squad_perk(DataDB.companions.ostroga, 50, cfg).is_empty())


func test_battle_perk_applies_and_reverts():
	var b: Dictionary = DataDB.battle
	var sim := BattleSim.new()
	var cd: Dictionary = DataDB.companions.niemy.duplicate()
	cd["role"] = "inf"
	cd["loyalty"] = 100
	sim.setup({ "piechota_lanowa": 8 }, { "rozbojnik": 6 }, DataDB.units, b, rng, 70, true, [], {}, [cd])
	var sq: BattleSim.Squad = null
	for s in sim.player_squads():
		if s.commander != null and s.commander.is_companion:
			sq = s
	assert_true(sq != null)
	var other: BattleSim.Unit = null
	for u in sq.units:
		if u != sq.commander:
			other = u
			break
	var base: float = float(DataDB.get_unit(other.uid).attack)
	assert_true(other.attack > base)
	sim.assign_commander(sim.hero_squad, sq.commander)
	assert_almost_eq(other.attack, base, 0.01)


func test_save_roundtrip_and_old_saves():
	GameState.companion_story = Campfire.default_story()
	GameState.companions.append("wol")
	Campfire.on_hired(GameState.companion_story, "wol", DataDB.companions.wol, cfg)
	Campfire.shift(GameState.companion_story, "wol", 9, cfg)
	var d := GameState.to_dict()
	d.erase("companion_story")
	GameState.from_dict(d.duplicate(true))
	assert_eq(Campfire.loyalty(GameState.companion_story, "wol", cfg), 50)
	GameState.companion_story = Campfire.default_story()
	Campfire.shift(GameState.companion_story, "wol", 9, cfg)
	var d2: Dictionary = JSON.parse_string(JSON.stringify(GameState.to_dict()))
	GameState.from_dict(d2)
	assert_eq(Campfire.loyalty(GameState.companion_story, "wol", cfg), 59)


func test_min_fame_gates_hiring():
	GameState.fame = 0
	assert_false(GameState.companion_available("krakow").has("niemy"))
	GameState.fame = 50
	assert_true(GameState.companion_available("krakow").has("niemy"))


func test_hire_queues_recruit_card():
	GameState.gold = 1000
	GameState.fame = 50
	assert_eq(GameState.hire_companion("burza"), "")
	assert_eq(GameState.companion_story.pending[0].kind, "recruit")

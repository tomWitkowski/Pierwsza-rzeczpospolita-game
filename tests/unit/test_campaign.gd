extends GutTest
## Kampania 1648-51: dane, rozdziały i oś czasu, bitwy historyczne i rozgałęzienia, łańcuchy zadań, zakończenia, zapis.

const LORD_IDS := ["wisniowiecki", "potocki", "kalinowski", "ossolinski", "firlej", "lanckoronski", "chmielnicki", "krzywonos",
	"nieczaj", "dzedzalij", "islam_girej", "tuhaj_bej"]
const STEP_TYPES := ["visit", "fight", "battle", "wait", "nest"]


func before_each():
	GameState.new_game()
	GameState.campaign = Campaign.default_state()


func _day(d: int) -> void:
	GameState.day = d
	Campaign.on_new_day(GameState)


func _cards() -> Array:
	return GameState.campaign.pending


func _accept_side(side: String) -> void:
	Campaign.start(GameState)
	GameState.campaign.pending.clear()
	Campaign.choose_side(GameState, side)


func test_data_is_consistent():
	var c: Dictionary = DataDB.campaign
	assert_eq(c.battles.size(), 6)
	for id in ["zolte_wody", "korsun", "pilawce", "zbaraz", "zborow", "beresteczko"]:
		assert_true(c.battles.has(id), id)
	for id in c.battles:
		var b: Dictionary = c.battles[id]
		if b.has("loc"):
			assert_true(DataDB.locations.has(b.loc), id)
		for side in ["korona", "kozacy"]:
			assert_true(b.sides.has(side), id)
			for uid in b.sides[side].units:
				assert_true(DataDB.units.has(uid), "%s: %s" % [id, uid])
			for lid in b.sides[side].lords:
				assert_true(LORD_IDS.has(lid), lid)
		assert_true(b.outcomes.has(b.default_winner), id)
		assert_true(int(b.open_day) < int(b.close_day), id)
	assert_true(c.chains.size() >= 4)
	for id in c.chains:
		var ch: Dictionary = c.chains[id]
		assert_true(LORD_IDS.has(ch.giver), id)
		assert_between(ch.steps.size(), 3, 5, id)
		for st in ch.steps:
			assert_true(STEP_TYPES.has(st.type), id)
			if st.has("loc"):
				assert_true(DataDB.locations.has(st.loc), id)
			if st.type == "fight":
				assert_true(c.parties.has(st.template), id)
				assert_true(DataDB.locations.has(st.near), id)
				for uid in c.parties[st.template].units:
					assert_true(DataDB.units.has(uid), uid)
			if st.type == "battle":
				assert_true(c.battles.has(st.site), id)
	assert_true(c.endings.size() >= 3)
	for t in c.finale.surge.targets:
		assert_true(DataDB.locations.has(t), t)


func test_first_chapter_card_on_day_one():
	Campaign.start(GameState)
	assert_eq(_cards().size(), 1)
	assert_eq(_cards()[0].id, "chapter:ch1")
	assert_eq(_cards()[0].choices.size(), 3)
	Campaign.start(GameState)
	assert_eq(_cards().size(), 1, "karta tylko raz")


func test_side_choice_sets_relations():
	var before := GameState.relation("kozacy")
	Campaign.on_choice(GameState, "chapter:ch1", "kozacy")
	assert_eq(Campaign.side_of(GameState), "kozacy")
	assert_gt(GameState.relation("kozacy"), before)


func test_chapter_and_timeline_trigger_days():
	_accept_side("wlasna")
	_day(49)
	assert_false(GameState.campaign.timeline.has("t_smierc_krola"))
	assert_false(GameState.campaign.chapters.has("ch2"))
	_day(50)
	assert_true(GameState.campaign.timeline.has("t_smierc_krola"))
	assert_true(GameState.campaign.chapters.has("ch2"))
	assert_eq(Campaign.current_chapter(GameState).id, "ch2")


func test_pacing_news_every_ten_days_after_rumor_start():
	_accept_side("wlasna")
	var before := GameState.chronicle_log.size()
	for d in range(60, 100):
		_day(d)
	assert_true(GameState.chronicle_log.size() - before >= 4, "plotki co ~10 dni")


func test_site_window_and_default_resolution():
	_accept_side("wlasna")
	GameState.day = 26
	assert_eq(Campaign.site_state(GameState, "zolte_wody"), "future")
	GameState.day = 27
	assert_eq(Campaign.site_state(GameState, "zolte_wody"), "open")
	assert_eq(Campaign.open_sites(GameState), ["zolte_wody"])
	_day(36)
	assert_eq(Campaign.site_state(GameState, "zolte_wody"), "done")
	assert_eq(GameState.campaign.flags.zolte_wody, "kozacy")
	assert_false(GameState.campaign.sites.zolte_wody.player)


func test_battle_ctx_big_armies_and_lord():
	var ctx := Campaign.battle_ctx(GameState, "korsun", "korona")
	assert_eq(ctx.historical, "korsun")
	assert_eq(ctx.enemy_faction, "kozacy")
	var n := 0
	for u in ctx.enemy_units:
		n += int(ctx.enemy_units[u])
	assert_gt(n, 80)
	assert_true(ctx.has("ally_units"))
	assert_eq(Campaign.battle_ctx(GameState, "korsun", "kozacy").enemy_faction, "rp")


func test_result_branches_timeline_and_relations():
	_accept_side("korona")
	GameState.day = 50
	var rel_before := GameState.relation("rp")
	GameState.pending_battle = Campaign.battle_ctx(GameState, "korsun", "korona")
	Campaign.on_battle_end(GameState, GameState.pending_battle, true)
	assert_eq(GameState.campaign.flags.korsun, "korona")
	assert_gt(GameState.relation("rp"), rel_before)
	assert_true(GameState.campaign.sites.korsun.player)
	GameState.day = 62
	Campaign.on_new_day(GameState)
	var titles := GameState.chronicle_log.map(func(e): return String(e.title))
	assert_true(titles.has("Hetmani wolni"))
	# ta sama oś czasu po porażce
	GameState.new_game()
	GameState.campaign = Campaign.default_state()
	_accept_side("korona")
	GameState.pending_battle = Campaign.battle_ctx(GameState, "korsun", "korona")
	Campaign.on_battle_end(GameState, GameState.pending_battle, false)
	assert_eq(GameState.campaign.flags.korsun, "kozacy")
	GameState.day = 62
	Campaign.on_new_day(GameState)
	titles = GameState.chronicle_log.map(func(e): return String(e.title))
	assert_true(titles.has("Hetmani w niewoli"))


func test_beresteczko_zborow_branch_flags():
	Campaign.resolve_site(GameState, "zborow", "draw", false)
	assert_eq(GameState.campaign.flags.zborow, "draw")
	Campaign.resolve_site(GameState, "beresteczko", "kozacy", true, "kozacy", true)
	assert_eq(Campaign.score(GameState).kozacy, 1)


func test_chain_offer_and_steps():
	_accept_side("korona")
	_day(2)
	assert_eq(GameState.campaign.chains.list_hetmana.state, "offered")
	assert_true(_cards().any(func(c): return c.id == "offer:list_hetmana"))
	assert_false(GameState.campaign.chains.has("poslaniec_hetmana"), "oferta kozacka nie dla Korony")
	assert_true(Campaign.accept(GameState, "list_hetmana"))
	var gold := GameState.gold
	Campaign.on_location(GameState, "lwow")
	assert_eq(int(GameState.campaign.chains.list_hetmana.step), 0)
	Campaign.on_location(GameState, "kudak")
	assert_eq(int(GameState.campaign.chains.list_hetmana.step), 1)
	assert_gt(GameState.gold, gold)
	# krok walki: oddział z mapy
	var pid := int(GameState.campaign.chains.list_hetmana.party)
	var p := GameState.find_map_party(pid)
	assert_false(p.is_empty())
	assert_eq(p.camp_chain, "list_hetmana")
	Campaign.on_party_beaten(GameState, p)
	assert_eq(int(GameState.campaign.chains.list_hetmana.step), 2)
	Campaign.on_location(GameState, "bialocerkiew")
	assert_eq(GameState.campaign.chains.list_hetmana.state, "done")


func test_chain_fails_after_deadline():
	_accept_side("korona")
	_day(2)
	Campaign.accept(GameState, "list_hetmana")
	_day(2 + 31)
	assert_eq(GameState.campaign.chains.list_hetmana.state, "failed")


func test_chain_battle_step():
	_accept_side("korona")
	GameState.day = 430
	Campaign.resolve_site(GameState, "zolte_wody", "kozacy", false)
	GameState.campaign.chains["pod_zbarazem"] = { "state": "offered", "step": 0, "deadline": 0, "party": -1 }
	assert_true(Campaign.accept(GameState, "pod_zbarazem"))
	Campaign.on_location(GameState, "lwow")
	Campaign.on_location(GameState, "tarnopol")
	assert_eq(int(GameState.campaign.chains.pod_zbarazem.step), 2)
	Campaign.resolve_site(GameState, "zbaraz", "korona", true, "korona", true)
	assert_eq(GameState.campaign.chains.pod_zbarazem.state, "done")


func test_marks_show_open_battle_and_quest_target():
	_accept_side("korona")
	GameState.day = 30
	var m := Campaign.marks(GameState)
	assert_true(m.any(func(x): return x.kind == "battle" and x.id == "zolte_wody"))
	GameState.day = 2
	Campaign.on_new_day(GameState)
	Campaign.accept(GameState, "list_hetmana")
	m = Campaign.marks(GameState)
	assert_true(m.any(func(x): return x.kind == "quest" and x.id == "list_hetmana"))


func test_finale_starts_and_surge_spawns_armies():
	_accept_side("wlasna")
	GameState.day = 849
	assert_false(Campaign.finale_due(GameState))
	GameState.day = 850
	var n := GameState.map_parties.size()
	Campaign.on_new_day(GameState)
	assert_gt(int(GameState.campaign.finale), 0)
	assert_gt(GameState.map_parties.size(), n)
	assert_eq(GameState.campaign.chains.konfederacja.state, "offered")
	assert_true(Campaign.accept(GameState, "konfederacja"))


func test_endings():
	_accept_side("korona")
	for id in ["zolte_wody", "korsun", "pilawce"]:
		Campaign.resolve_site(GameState, id, "korona", true, "korona", true)
	GameState.campaign.finale = 850
	GameState.day = 860
	GameState.campaign.chains["konfederacja"] = { "state": "active", "step": 4, "deadline": 900, "party": -1 }
	Campaign.finish_chain(GameState, "konfederacja")
	assert_eq(GameState.campaign.ending, "konfederacja_korona")
	assert_true(_cards().any(func(c): return c.kind == "ending"))
	# kozacka wersja
	GameState.new_game()
	GameState.campaign = Campaign.default_state()
	for id in ["zolte_wody", "korsun", "pilawce"]:
		Campaign.resolve_site(GameState, id, "kozacy", false)
	GameState.campaign.finale = 850
	GameState.campaign.chains["konfederacja"] = { "state": "active", "step": 4, "deadline": 900, "party": -1 }
	Campaign.finish_chain(GameState, "konfederacja")
	assert_eq(GameState.campaign.ending, "konfederacja_kozacy")
	# wspólna sprawa
	GameState.new_game()
	GameState.campaign = Campaign.default_state()
	GameState.campaign.finale = 850
	GameState.campaign.chains["konfederacja"] = { "state": "active", "step": 4, "deadline": 900, "party": -1 }
	Campaign.finish_chain(GameState, "konfederacja")
	assert_eq(GameState.campaign.ending, "pokoj_konfederacki")
	# upadek po terminie
	GameState.new_game()
	GameState.campaign = Campaign.default_state()
	GameState.campaign.finale = 850
	GameState.day = 850 + 151
	Campaign.check_ending(GameState)
	assert_eq(GameState.campaign.ending, "upadek")


func test_save_roundtrip():
	_accept_side("kozacy")
	_day(3)
	Campaign.resolve_site(GameState, "zolte_wody", "korona", true, "korona", true)
	Campaign.accept(GameState, "poslaniec_hetmana")
	var text := JSON.stringify(SaveFormat.wrap(GameState.to_dict(), 0))
	var chains_before: Dictionary = GameState.campaign.chains.duplicate(true)
	GameState.new_game()
	GameState.from_dict(SaveFormat.unwrap(JSON.parse_string(text)))
	assert_eq(GameState.campaign.side, "kozacy")
	assert_eq(GameState.campaign.flags.zolte_wody, "korona")
	assert_eq(GameState.campaign.chains.poslaniec_hetmana.state, "active")
	assert_eq(int(GameState.campaign.chains.poslaniec_hetmana.step), int(chains_before.poslaniec_hetmana.step))
	assert_eq(Campaign.site_state(GameState, "zolte_wody"), "done")
	# dalej działa po wczytaniu
	Campaign.on_location(GameState, "czehryn")
	assert_eq(int(GameState.campaign.chains.poslaniec_hetmana.step), 1)


func test_old_save_without_campaign():
	var d := GameState.to_dict()
	d.erase("campaign")
	GameState.from_dict(d)
	assert_eq(GameState.campaign.side, "")
	Campaign.start(GameState)
	assert_eq(GameState.campaign.pending.size(), 1)

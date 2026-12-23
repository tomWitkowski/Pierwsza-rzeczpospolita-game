extends Node3D
## Mapa strategiczna: sceneria, oddział gracza, trasa marszu, kamera dotykowa,
## upływ czasu z porą dnia.

const PartyScene := preload("res://scenes/world_map/Party.tscn")
const TAP_MAX_MOVE := 14.0      # px: większy ruch palca to przeciąganie, nie tap
const TAP_MAX_TIME := 0.45      # s
const LOCATION_TAP_PX := 80.0
const ROUTE_SPACING := 0.7

var scenery: MapScenery
var geo: MapGeo
var field: TerrainField
var rig: CameraRig
var party: Node3D
var hud: MapHUD
var town_menu: TownMenu
var siege_dialog: SiegeDialog
var inside_card: SiegeInsideCard
var party_screen: PartyScreen
var character: CharacterScreen
var game_menu: GameMenu
var encounter: ModalLayer
var event_dialog: EventDialog
var battle_summary: BattleSummary
var lord_dialog: PrisonerDialog
var bandits: Array = []          # MapParty
var allies: Array = []           # MapParty z danymi oddziału podkomendnego
var _chase: MapParty = null      # banda, za którą jedziemy (tap na bandę)
var _chase_repath := 0.0
var _chase_id := -1               # id oddziału, który gracz świadomie ściga (do spotkań z neutralnymi)
var nav_map: RID
var roads: Roads
var follow_party := true
var _night_acc := 0.0             # godziny od ostatniego losowania nocnej zasadzki (logic/Ambush.gd)
var _ambush_mark: MeshInstance3D
var _ambush_ui_t := 0.0
var _springing := false
var chronicle_screen: ChronicleScreen
var infection_overlay: InfectionOverlay
var chapter_card: ChapterCard           # kampania 1648-51: karty rozdziałów, oferty, bitwy historyczne
var camp_markers: CampaignMarkers
var _site_target := ""                  # bitwa historyczna, do której jedziemy po tapnięciu znacznika
var locations: Array[Node3D] = []

var _touches := {}
var _tap_start := Vector2.ZERO
var _tap_time := 0.0
var _tap_moved := 0.0
var _pinch_dist := 0.0
var _ring: MeshInstance3D
var _route: MultiMeshInstance3D
var _route_total := 0


func _ready() -> void:
	Music.play_map()
	if not GameState.in_game:
		GameState.new_game()
	scenery = MapScenery.new()
	add_child(scenery)
	scenery.build()
	geo = scenery.geo
	field = scenery.field
	locations = scenery.locations
	infection_overlay = InfectionOverlay.new()
	add_child(infection_overlay)
	infection_overlay.setup(field)

	roads = Roads.new(DataDB.map, DataDB.locations)
	add_child(_road_mesh())
	# dwie siatki: gościńce są "tańsze", więc trasy same się do nich kleją
	var near_road := func(x, z): return roads.is_near(Vector2(x, z), 1.0)
	var region := NavigationRegion3D.new()
	region.navigation_mesh = NavMeshBuilder.build(geo, 2.0, func(x, z): return not near_road.call(x, z))
	add_child(region)
	var road_region := NavigationRegion3D.new()
	road_region.navigation_mesh = NavMeshBuilder.build(geo, 2.0, near_road)
	road_region.travel_cost = 1.0 / roads.speed_mult
	add_child(road_region)
	nav_map = get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(nav_map, region.navigation_mesh.cell_size)

	_ring = Decor.target_ring(1.1)
	_ring.visible = false
	add_child(_ring)
	_route = _make_route()
	add_child(_route)

	party = PartyScene.instantiate()
	party.field = field
	party.roads = roads
	add_child(party)
	party.arrived.connect(_on_party_arrived)
	party.started_moving.connect(_on_party_started)

	rig = CameraRig.new()
	rig.bounds = Rect2(geo.min_x, geo.min_z, geo.max_x - geo.min_x, geo.max_z - geo.min_z)
	rig.ground_height = field.height_at
	rig.max_distance = float(geo.camera_cfg.get("max_distance", rig.max_distance))
	add_child(rig)
	rig.look_at_point(party.position, true)
	rig.zoom_changed.connect(_on_zoom_changed)
	_on_zoom_changed(rig.distance)

	hud = MapHUD.new()
	add_child(hud)
	hud.menu_pressed.connect(_on_menu)
	hud.ambush_pressed.connect(_toggle_ambush)
	hud.center_pressed.connect(func():
		follow_party = true
		rig.look_at_point(party.position))

	town_menu = TownMenu.new()
	add_child(town_menu)
	town_menu.leave_pressed.connect(_on_leave_town)
	town_menu.party_pressed.connect(_open_party)
	town_menu.parties_changed.connect(_sync_parties)
	_init_sieges()
	party_screen = PartyScreen.new()
	add_child(party_screen)
	party_screen.closed.connect(func():
		get_tree().paused = false
		hud.refresh()
		town_menu.refresh())
	hud.party_pressed.connect(_open_party)
	character = CharacterScreen.new()
	add_child(character)
	hud.hero_pressed.connect(func(): character.open())
	character.closed.connect(_sync_ally_nodes)
	character.closed.connect(_sync_parties)
	game_menu = GameMenu.new()
	add_child(game_menu)
	add_child(Toasts.new())
	add_child(HintBanner.new())
	EventBus.hint_trigger.emit.call_deferred("map")
	encounter = ModalLayer.new()
	encounter.layer = 8
	add_child(encounter)
	event_dialog = EventDialog.new()
	event_dialog.layer = 8
	add_child(event_dialog)
	event_dialog.finished.connect(_on_event_finished)
	add_child(CampfireCard.new())  # towarzysze: ogniska, zadania osobiste
	battle_summary = BattleSummary.new()
	add_child(battle_summary)
	battle_summary.done.connect(func():
		hud.refresh()
		_update_status()
		_check_lord_event.call_deferred())

	for d in GameState.map_parties:
		_add_bandit_node(d)
	if not GameState.parties_seeded:
		GameState.parties_seeded = true
		for i in int(_mp_cfg().get("initial_parties", 0)):
			_spawn_bandits(false)
	_sync_ally_nodes()
	_init_chronicle()
	EventBus.time_advanced.connect(_on_time_advanced)
	_refresh_ambush.call_deferred()

	EventBus.day_passed.connect(func(_d): hud.refresh())
	for sig in [EventBus.gold_changed, EventBus.food_changed, EventBus.morale_changed]:
		sig.connect(func(_v): hud.refresh())
	EventBus.party_changed.connect(hud.refresh)
	_init_career()
	scenery.set_time_of_day(GameState.hours)
	if GameState.current_location != "":
		town_menu.open(GameState.current_location)
		if String(GameState.player_siege.get("loc", "")) == GameState.current_location:
			_open_siege.call_deferred(GameState.current_location)
	_update_status()
	_check_lord_event.call_deferred()


var _ui_t := 0.0
var _pw_pos := Vector3.ZERO
var _pw_dist := 0.0
var _pw_busy_t := 0.0


## Dla Power.gd: czy na mapie coś się rusza (oddział, kamera) i trzeba pełnej płynności.
func power_busy() -> bool:
	var moved := false
	if rig:
		moved = rig.position.distance_squared_to(_pw_pos) > 1.0e-6 or absf(rig.distance - _pw_dist) > 1.0e-4
		_pw_pos = rig.position
		_pw_dist = rig.distance
	if party.is_moving() or moved:
		_pw_busy_t = 0.4
	else:
		_pw_busy_t = maxf(0.0, _pw_busy_t - 0.2)
	return _pw_busy_t > 0.0


func _process(delta: float) -> void:
	_ambush_process(delta)
	if party.is_moving():
		# odświeżanie interfejsu i pory dnia ~10 razy na sekundę zamiast co klatkę
		_ui_t += delta
		if _ui_t >= 0.1:
			_ui_t = 0.0
			hud.refresh()
			scenery.set_time_of_day(GameState.hours)
		_update_route_progress()
		if follow_party:
			rig.look_at_point(party.position)


func _on_zoom_changed(distance: float) -> void:
	for l in locations:
		l.update_label(distance)
	for bnd in bandits + allies:
		bnd.update_label(distance)


# --- bandy na mapie ---

func _mp_cfg() -> Dictionary:
	return DataDB.battle.get("map_parties", {})


func _add_bandit_node(d: Dictionary) -> MapParty:
	var n := MapParty.new()
	add_child(n)
	n.setup(d, field, nav_map)
	if rig:
		n.update_label(rig.distance)
	bandits.append(n)
	return n


func _spawn_bandits(announce: bool) -> void:
	var cfg := _mp_cfg()
	if GameState.map_parties.filter(func(p): return not p.has("vassal")).size() >= int(cfg.get("max_parties", 0)):
		return
	var player := Vector2(GameState.party_position.x, GameState.party_position.z)
	var t := MapAI.pick_template(cfg.templates, GameState.rng, GameState.day)
	var spawn_faction: String = t.get("spawn_faction", "")
	# zwykłe bandy (bez spawn_faction) nie pojawiają się na północy: tam rządzi Pomiot i duńska straż
	var far_north: Array = cfg.get("no_bandit_factions", ["dania", "pomiot"])
	var spots: Array = DataDB.locations.values()
	if spawn_faction == "":
		spots = spots.filter(func(l): return not far_north.has(l.get("faction", "")))
	var pos = MapAI.pick_spawn(spots, player, cfg, GameState.rng,
		func(x, z): return geo.is_land(x, z) and field.is_dry(x, z), spawn_faction)
	if pos == null:
		return
	var d := MapAI.make_party(t, GameState.next_party_id, pos, GameState.rng)
	if String(d.faction) != "pomiot":
		var sc: Dictionary = cfg.get("scaling", {})
		MapAI.scale_party(d, MapAI.growth(GameState.day, GameState.party_size(), int(GameState.hero.get("level", 1)), GameState.fame, sc),
			DataDB.units, sc, GameState.rng)
		Spells.add_map_wizards(d, float(d.get("strength_k", 0.0)), GameState.day, DataDB.units, GameState.rng)   # rzadko: czarodziej w szeregach
	Lords.assign(d, GameState.rng, GameState.map_parties)
	Angels.maybe_join_army(DataDB.angels, d, GameState.day, GameState.rng.randf())   # rzadko: anioł w wielkiej armii królewskiej
	GameState.next_party_id += 1
	GameState.map_parties.append(d)
	_add_bandit_node(d)
	if announce:
		var near := _nearest_location_name(pos)
		if d.faction == "bandy":
			EventBus.notify.emit("Wieść niesie: %s grasują w okolicy, gdzie leży %s." % [d.name, near], "warn")
		elif GameState.is_hostile(d.faction):
			EventBus.notify.emit("Wrogi %s ruszył w pole koło: %s." % [d.name.to_lower(), near], "warn")
		else:
			EventBus.notify.emit("%s ciągnie przez okolicę, gdzie leży %s." % [d.name, near], "info")


## Oddziały podkomendne na mapie: żetony w barwach gracza.
func _sync_ally_nodes() -> void:
	for n in allies.duplicate():
		if not GameState.detachments.has(n.data):
			allies.erase(n)
			n.queue_free()
		else:
			n.refresh_label()
	for d in GameState.detachments:
		var found := false
		for n in allies:
			if n.data == d:
				found = true
		if not found:
			var n := MapParty.new()
			add_child(n)
			n.setup(d, field, nav_map)
			n.label.modulate = Color("b9dc8a")
			if rig:
				n.update_label(rig.distance)
			allies.append(n)


func _advance_allies(dh: float) -> void:
	_sync_ally_nodes()
	var cfg := _mp_cfg()
	var player := Vector2(GameState.party_position.x, GameState.party_position.z)
	# poczet ściga i bije tylko wrogów (bandy, wrogie strony, nemezis) – nigdy swoich
	var band_data := GameState.map_parties.filter(func(p): return GameState.is_hostile(String(p.get("faction", "bandy"))) or bool(p.get("nemesis", false)))
	for n in allies.duplicate():
		var d: Dictionary = n.data
		var goal := Detachments.goal(d, player, DataDB.locations, band_data, 30.0)
		if n.flat_pos().distance_to(goal) > 0.3:
			n.move_towards(goal, float(cfg.get("speed_units_per_hour", 2.3)) * (1.2 if d.order == "return" else 1.0), dh)
		if d.order == "return" and n.flat_pos().distance_to(player) < 1.6:
			GameState.rejoin_detachment(int(d.id))
			continue
		for b in bandits:
			if is_instance_valid(b) and band_data.has(b.data) and b.flat_pos().distance_to(n.flat_pos()) < float(cfg.get("encounter_radius", 1.6)):
				var msg := GameState.detachment_fight(int(d.id), int(b.data.id))
				if msg != "":
					EventBus.notify.emit(msg, "bad" if msg.contains("przegrał") else "good")
				_sync_bandit_nodes()
				break
	_sync_ally_nodes()
	hud.refresh()


## Bandy z zadań "Rozbij bandę": pojawiają się koło miasta zleceniodawcy.
func _spawn_quest_bands() -> void:
	var cfg := _mp_cfg()
	for q in GameState.active_quests():
		if q.type != "destroy_band" or int(q.get("band_id", -1)) >= 0 or q.get("band_done", false):
			continue
		var loc := DataDB.get_location(q.giver)
		var c := Vector2(loc.get("x", 0.0), loc.get("z", 0.0))
		for attempt in 30:
			var a := GameState.rng.randf() * TAU
			var pos := c + Vector2(cos(a), sin(a)) * GameState.rng.randf_range(4.5, 8.0)
			if not (geo.is_land(pos.x, pos.y) and field.is_dry(pos.x, pos.y)):
				continue
			var templates: Array = cfg.templates
			var t: Dictionary = templates[mini(1, templates.size() - 1)].duplicate(true)
			t.name = "Banda grasująca pod: " + String(loc.get("name", ""))
			var d := MapAI.make_party(t, GameState.next_party_id, pos, GameState.rng)
			d["quest"] = int(q.id)
			GameState.next_party_id += 1
			GameState.map_parties.append(d)
			q["band_id"] = int(d.id)
			_add_bandit_node(d)
			EventBus.notify.emit("Zwiadowcy wypatrzyli bandę ze zlecenia koło: " + String(loc.get("name", "")), "warn")
			break


func _nearest_location_name(p: Vector2) -> String:
	var best := ""
	var bd := INF
	for loc in DataDB.locations.values():
		var d := p.distance_to(Vector2(loc.x, loc.z))
		if d < bd:
			bd = d
			best = loc.name
	return best


func _player_strength() -> float:
	return BattleRules.party_strength(GameState.party, DataDB.units) + float(_mp_cfg().get("hero_map_strength", 15.0))


func _on_time_advanced(dh: float) -> void:
	var cfg := _mp_cfg()
	var player := Vector2(GameState.party_position.x, GameState.party_position.z)
	var safe := GameState.current_location != "" or MapAI.is_safe_spot(player, DataDB.locations.values(), cfg) or GameState.ambush_hidden
	var strength := _player_strength()
	var all_data: Array = GameState.map_parties
	for n in bandits:
		n.advance(dh, player, strength, safe, cfg, GameState.rng, GameState.is_hostile(n.data.get("faction", "bandy")), all_data)
	_resolve_clashes(cfg, player)
	_war_tick(dh)
	_raid_villages(cfg, player)
	_update_chase.call_deferred(dh)
	_spawn_quest_bands()
	_advance_allies(dh)
	GameState.spawn_hours += dh
	var every := float(cfg.get("spawn_check_hours", 24.0))
	while GameState.spawn_hours >= every:
		GameState.spawn_hours -= every
		if GameState.rng.randf() < float(cfg.get("spawn_chance", 0.0)):
			_spawn_bandits(true)
	if not safe and GameState.now_hours() >= GameState.immune_until:
		_check_encounters.call_deferred()
	_event_tick(dh)
	_check_site_reach()
	_ambush_tick(dh, player)


# --- zdarzenia losowe (data/map_events.json) ---

## Co `check_hours` godzin podróży losuje zdarzenie fabularne (nie w mieście, nie przy innym oknie).
func _event_tick(dh: float) -> void:
	if GameState.current_location != "" or _modal_open():
		return
	var cfg: Dictionary = DataDB.map_events.get("config", {})
	GameState.event_hours += dh
	if GameState.event_hours < float(cfg.get("check_hours", 5.0)):
		return
	GameState.event_hours = 0.0
	var now := GameState.now_hours()
	if now < float(cfg.get("first_event_after_hours", 10.0)):
		return
	if now - float(GameState.event_seen.get("_any", -1.0e9)) < float(cfg.get("global_cooldown_hours", 8.0)):
		return
	if GameState.rng.randf() >= float(cfg.get("chance", 0.4)):
		return
	var ev := _pick_event(cfg, now)
	if not ev.is_empty():
		_open_event(ev, now)


func _pick_event(cfg: Dictionary, now: float) -> Dictionary:
	var player := Vector2(GameState.party_position.x, GameState.party_position.z)
	if party != null:
		player = Vector2(party.position.x, party.position.z)
	for n in bandits:
		if is_instance_valid(n) and GameState.is_hostile(n.data.get("faction", "bandy")) and n.flat_pos().distance_to(player) < 5.0:
			return {}
	var st := {
		"x": player.x, "z": player.y, "hours": GameState.hours, "day": GameState.day, "now_hours": now,
		"gold": GameState.gold, "food": GameState.food, "fame": GameState.fame,
		"party_size": GameState.party_size(), "wounded": GameState.wounded_count(),
	}
	var ctx := MapEvents.build_context(st, DataDB.locations.values(), geo.rivers, cfg)
	return MapEvents.pick(DataDB.map_events.get("events", []), ctx, GameState.rng, GameState.event_seen, GameState.event_last, cfg)


func _open_event(ev: Dictionary, now: float) -> void:
	GameState.event_seen[String(ev.id)] = now
	GameState.event_seen["_any"] = now
	GameState.event_last = String(ev.id)
	_chase = null
	_chase_id = -1
	party.stop()
	_ring.visible = false
	_route.multimesh.visible_instance_count = 0
	event_dialog.open_event(ev)


func _on_event_finished(report: Dictionary) -> void:
	hud.refresh()
	var b: Dictionary = report.get("battle", {})
	if not b.is_empty():
		_spawn_event_battle(b)
	_update_status()
	SaveSystem.autosave()


## Wrogi oddział ze zdarzenia pojawia się tuż obok gracza i od razu zagaduje.
func _spawn_event_battle(tpl: Dictionary) -> void:
	var cfg: Dictionary = DataDB.map_events.get("config", {})
	var c := Vector2(party.position.x, party.position.z)
	var dist := float(cfg.get("spawn_distance", 1.3))
	var pos := c + Vector2(dist, 0.0)
	var a0 := GameState.rng.randf() * TAU
	for i in 16:
		var a := a0 + TAU * float(i) / 16.0
		var q := c + Vector2(cos(a), sin(a)) * dist
		if geo.is_land(q.x, q.y) and field.is_dry(q.x, q.y):
			pos = q
			break
	var d := MapAI.make_party(tpl, GameState.next_party_id, pos, GameState.rng)
	GameState.next_party_id += 1
	GameState.map_parties.append(d)
	var n := _add_bandit_node(d)
	GameState.immune_until = 0.0
	if GameState.is_hostile(String(d.faction)):
		_open_encounter.call_deferred(n)


## Wrogie oddziały na mapie, które się zetknęły, walczą ze sobą.
func _resolve_clashes(cfg: Dictionary, player: Vector2) -> void:
	var r := float(cfg.get("encounter_radius", 1.6))
	var notify_r := float(cfg.get("notify_radius", 25.0))
	var changed := false
	for i in bandits.size():
		var na: MapParty = bandits[i]
		if not is_instance_valid(na) or not GameState.map_parties.has(na.data):
			continue
		for j in range(i + 1, bandits.size()):
			var nb: MapParty = bandits[j]
			if not is_instance_valid(nb) or not GameState.map_parties.has(nb.data) or not GameState.map_parties.has(na.data):
				continue
			if na.flat_pos().distance_to(nb.flat_pos()) >= r:
				continue
			if not MapAI.are_enemies(String(na.data.get("faction", "bandy")), String(nb.data.get("faction", "bandy")), DataDB.factions, cfg):
				continue
			var rep := GameState.map_party_clash(na.data, nb.data)
			if rep.is_empty():
				continue
			changed = true
			var at := Vector2(rep.x, rep.z)
			if at.distance_to(player) <= notify_r:
				EventBus.notify.emit("Na szlaku koło %s: %s rozbił: %s." % [_nearest_location_name(at), rep.winner_name, rep.loser_name], "info")
	if changed:
		_sync_bandit_nodes()


## Bandy łupią pobliskie wsie (z cooldownem w GameState).
func _raid_villages(cfg: Dictionary, player: Vector2) -> void:
	var rr := float(cfg.get("raid_radius", 2.5))
	var notify_r := float(cfg.get("notify_radius", 25.0))
	for n in bandits:
		if not is_instance_valid(n) or n.data.get("faction", "") != "bandy":
			continue
		var p: Vector2 = n.flat_pos()
		for loc in DataDB.locations.values():
			if loc.get("type", "") != "village" or p.distance_to(Vector2(loc.x, loc.z)) > rr:
				continue
			if GameState.raid_village(String(loc.id)) and p.distance_to(player) <= notify_r:
				EventBus.notify.emit("Rozbójnicy łupią wieś %s!" % loc.name, "bad")


func _check_encounters() -> void:
	if _modal_open() or GameState.current_location != "":
		return
	var player := Vector2(GameState.party_position.x, GameState.party_position.z)
	var r := float(_mp_cfg().get("encounter_radius", 1.0))
	for n in bandits:
		var rr := maxf(r, float(_mp_cfg().get("chase_encounter_radius", 2.6))) if int(n.data.id) == _chase_id else r
		if not is_instance_valid(n) or n.flat_pos().distance_to(player) >= rr:
			continue
		# neutralne oddziały zaczepiamy tylko wtedy, gdy gracz sam za nimi jechał
		if not GameState.is_hostile(n.data.get("faction", "bandy")) and not bool(n.data.get("nemesis", false)) and int(n.data.id) != _chase_id:
			continue
		_open_encounter(n)
		return


func _battle_terrain(p: Vector2) -> String:
	# miasto przy miastach i twierdzach, kaniony i góry w strefach górskich (BattleMaps)
	return BattleMaps.pick_terrain(_base_terrain(p), p, DataDB.locations.values(), DataDB.battle, randf(), randf())


func _base_terrain(p: Vector2) -> String:
	var base := "forest" if p.y < float(geo.terrain.get("battle_steppe_from_z", 22.0)) else "steppe"
	for loc in DataDB.locations.values():
		if loc.type == "village" and p.distance_to(Vector2(loc.x, loc.z)) < 6.0:
			base = "village"
			break
	return base


## Pobliskie oddziały dołączające do starcia (BattleAllies): { allies, foes }.
func _collect_allies(enemy: Dictionary) -> Dictionary:
	var career_fac := String(GameState.career.get("faction", ""))
	var friend := func(f: String) -> bool:
		return f == GameState.player_faction or f == career_fac or GameState.relation(f) >= 0
	var foe := func(f: String) -> bool:
		return GameState.is_hostile(f)
	var lord_names := {}
	for lid in Lords.defs():
		lord_names[lid] = String(Lords.defs()[lid].name)
	var colors := {}
	for fid in DataDB.factions:
		colors[fid] = String(DataDB.get_faction(fid).get("color", ""))
	return BattleAllies.collect(enemy, Vector2(GameState.party_position.x, GameState.party_position.z), GameState.map_parties,
		GameState.detachments, DataDB.battle.get("allies", {}), friend, foe, lord_names, colors)


func _open_encounter(n: MapParty) -> void:
	_chase = null
	_chase_id = -1
	party.stop()
	_ring.visible = false
	_route.multimesh.visible_instance_count = 0
	follow_party = true
	rig.look_at_point(party.position)
	var d := n.data
	if d.has("vassal"):
		_open_vassal(d)
		return
	encounter.clear_body()
	encounter.card.accent = DataDB.faction_color(d.get("faction", "bandy"))
	var fac: String = d.get("faction", "bandy")
	var lord_id := String(d.get("lord_id", ""))
	var hostile := GameState.is_hostile(fac) or (lord_id != "" and bool(d.get("nemesis", false)))
	var parts := []
	for uid in d.units:
		parts.append("%d× %s" % [int(d.units[uid]), DataDB.get_unit(uid).get("name", uid)])
	if d.has("garrison_of") and fac == Orcs.FACTION:
		var oname: String = DataDB.get_location(String(d.garrison_of)).get("name", "")
		if Orcs.is_home(String(d.garrison_of)):
			encounter.header("Kłowisko: legowisko orków", "Wódz strzeże twierdzy", 54)
			encounter.text("Z palisady wylewa się cała horda: " + ", ".join(parts) + ". Zabij wodza, a orkowie na długo ucichną.", 25, UiTheme.PARCHMENT)
		else:
			encounter.header("Odbij miejsce: " + oname, d.name, 54)
			encounter.text("Bramę zajęli orkowie. Przed nią czeka: " + ", ".join(parts) + ". Rozbij załogę, a miejsce wróci do swoich.", 25, UiTheme.PARCHMENT)
	elif d.has("garrison_of"):
		var gname: String = DataDB.get_location(String(d.garrison_of)).get("name", "")
		if Infection.is_nest(String(d.garrison_of)):
			encounter.header("Serce roju: " + gname, "Matka Roju strzeże gniazda", 54)
			encounter.text("Z tuneli wypełza cały rój: " + ", ".join(parts) + ". Zabij Matkę, a zaraza osłabnie.", 25, UiTheme.PARCHMENT)
		else:
			encounter.header("Odbij gród: " + gname, d.name, 54)
			encounter.text("Mury należą do Pomiotu. Przed bramą czeka: " + ", ".join(parts) + ". Rozbij załogę, a miasto wróci do swoich.", 25, UiTheme.PARCHMENT)
	elif fac == Orcs.FACTION:
		encounter.header("Orkowie na szlaku!", d.name, 54)
		encounter.text("Z gór schodzą zielonoskórzy: " + ", ".join(parts) + ". Słychać bębny i wycie wilków.", 25, UiTheme.PARCHMENT)
	elif fac == "pomiot":
		encounter.header("Rój na szlaku!", d.name, 54)
		encounter.text("Ziemia drży, a z mgły wypełzają stwory: " + ", ".join(parts) + ".", 25, UiTheme.PARCHMENT)
	elif fac == "bandy":
		encounter.header("Zasadzka na szlaku!", d.name, 54)
		encounter.text("Drogę zastępuje wam banda: " + ", ".join(parts) + ".", 25, UiTheme.PARCHMENT)
	elif hostile:
		encounter.header("Wrogi podjazd!", "%s · %s" % [d.name, DataDB.get_faction(fac).get("name", fac)], 54)
		encounter.text("Ludzie wrogiej strony ruszają na was: " + ", ".join(parts) + ".", 25, UiTheme.PARCHMENT)
	else:
		encounter.header("Spotkanie na szlaku", "%s · %s" % [d.name, DataDB.get_faction(fac).get("name", fac)], 54)
		encounter.text("Dogoniliście obcy oddział: " + ", ".join(parts) + ". Stosunki: %+d." % GameState.relation(fac), 25, UiTheme.PARCHMENT)
		encounter.text("Napaść pogorszy stosunki z tą stroną, ale jej wrogowie przyjmą to życzliwie.", 21, Color("f2c15a"))
	if lord_id != "" and Lords.defs().has(lord_id):
		Lords.state(lord_id).met = true
		var ld: Dictionary = Lords.defs()[lord_id]
		encounter.text("%s, %s · %s" % [ld.name, ld.title, ", ".join(PackedStringArray(Lords.trait_names(lord_id)))], 24, UiTheme.GOLD)
		var said := Lords.encounter_line(lord_id, hostile, GameState.rng)
		if said != "":
			encounter.text("„%s”" % said, 23, UiTheme.PARCHMENT)
		var mem_lines := Lords.memory_lines(lord_id, 1)
		if not mem_lines.is_empty():
			encounter.text(mem_lines[0], 19, UiTheme.PARCHMENT_DIM)
	var ours := _player_strength()
	var theirs := BattleRules.party_strength(d.units, DataDB.units)
	var ratio := ours / maxf(theirs, 0.01)
	var verdict := "Wróg ma wyraźną przewagę!"
	var kind_col := Color("f08a7a")
	if ratio > 1.6:
		verdict = "Masz wyraźną przewagę."
		kind_col = Color("b9dc8a")
	elif ratio > 1.1:
		verdict = "Masz lekką przewagę."
		kind_col = Color("b9dc8a")
	elif ratio > 0.8:
		verdict = "Siły są wyrównane."
		kind_col = Color("f2c15a")
	encounter.text("Twoi: %d ludzi i ty · Wrogów: %d. %s" % [GameState.party_size(), MapAI.size_of(d), verdict], 23, kind_col)
	var joined := _collect_allies(d)
	if not joined.allies.is_empty():
		encounter.text("Po twojej stronie: " + BattleAllies.describe(joined.allies), 21, Color("b9dc8a"))
	if not joined.foes.is_empty():
		encounter.text("Po stronie wroga: " + BattleAllies.describe(joined.foes), 21, Color("f08a7a"))
	var fight := UiTheme.make_button("Do boju!", 0, true)
	fight.icon_name = "sword"
	fight.pressed.connect(func():
		var p := n.flat_pos()
		GameState.start_battle(int(d.id), _battle_terrain(p))
		GameState.pending_battle["allies"] = joined.allies + joined.foes
		SaveSystem.autosave()
		Router.go(Router.BATTLE))
	var auto := UiTheme.make_button("Rozstrzygnij szybko")
	auto.icon_name = "scales"
	auto.subtitle = "bez sterowania bitwą"
	auto.pressed.connect(func():
		var report := GameState.auto_battle(int(d.id))
		report["button"] = "Dalej"
		encounter.close()
		_sync_bandit_nodes()
		hud.refresh()
		SaveSystem.autosave()
		battle_summary.show_report(report))
	var setup_btn := UiTheme.make_button("Rozstawienie")
	setup_btn.icon_name = "men"
	setup_btn.subtitle = "grupy i układ wojska"
	setup_btn.pressed.connect(func(): DeploymentModal.show_in(self))
	var buttons: Array = [fight, auto, setup_btn]
	if d.has("garrison_of"):
		fight.text = "Szturm!"
		var back := UiTheme.make_button("Wycofaj się")
		back.icon_name = "flag"
		back.pressed.connect(func():
			GameState.immune_until = GameState.now_hours() + 3.0
			encounter.close())
		buttons.append(back)
	var friendly := fac != "bandy" and fac != "pomiot" and not hostile and not d.has("garrison_of") \
			and (GameState.relation(fac) >= 0 or d.has("escort_until") or String(GameState.career.get("faction", "")) == fac)
	if Realm.can_be_persuaded(GameState, d):
		_persuade_row(n)
	if hostile and Realm.powers().has(fac):
		_truce_row(fac)
	if friendly:
		encounter.text("To swoi – twój poczet nie uderzy na nich bez rozkazu.", 21, Color("b9dc8a"))
		var greet := UiTheme.make_button("Pozdrów i jedź dalej", 0, true)
		greet.icon_name = "flag"
		greet.pressed.connect(func():
			GameState.immune_until = GameState.now_hours() + 2.0
			encounter.close())
		var betray := UiTheme.make_button("Napadnij…")
		betray.subtitle = "zdrada sojusznika"
		betray.pressed.connect(func():
			betray.disabled = true
			encounter.text("Napaść na swoich mocno pogorszy stosunki (a w służbie to zdrada). Na pewno?", 21, Color("f08a7a"))
			fight.text = "Uderz mimo to"
			encounter.button_row([fight, auto]))
		encounter.button_row([greet, betray])
		encounter.open_anim()
		return
	if fac != "bandy" and not hostile:
		fight.text = "Uderz!"
		var leave := UiTheme.make_button("Rozjedźcie się")
		leave.icon_name = "flag"
		leave.pressed.connect(func():
			GameState.immune_until = GameState.now_hours() + 2.0
			encounter.close())
		buttons.append(leave)
	encounter.button_row(buttons)
	encounter.open_anim()


## Przekonanie obcej chorągwi: wódz może przejść do twojego państwa, inni jadą z tobą kilka dni.
func _persuade_row(n: MapParty) -> void:
	var d := n.data
	var b := UiTheme.make_button("Przekonaj do dołączenia")
	b.icon_name = "men"
	var err := Realm.persuade_error(GameState, d)
	var what := "na stałe, jako wasal" if Realm.can_defect(GameState, d) else "na kilka dni"
	b.subtitle = err if err != "" else "%s · szansa %d%% · %d zł" % [what, int(round(Realm.persuade_chance(GameState, d) * 100.0)), Realm.persuade_cost(d)]
	b.disabled = err != ""
	b.pressed.connect(func():
		var r := Realm.persuade(GameState, d, GameState.rng)
		GameState.immune_until = GameState.now_hours() + 2.0
		EventBus.notify.emit(String(r.text), "good" if r.ok else "warn")
		EventBus.gold_changed.emit(GameState.gold)
		encounter.close()
		_sync_parties()
		hud.refresh())
	encounter.button_row([b])


func _truce_row(fac: String) -> void:
	var b := UiTheme.make_button("Zaproponuj rozejm")
	b.icon_name = "scales"
	var err := Realm.truce_error(GameState, fac)
	b.subtitle = err if err != "" else "%d zł · %d dni pokoju" % [Realm.truce_cost(GameState, fac), int(DataDB.realm.truce.days)]
	b.disabled = err != ""
	b.pressed.connect(func():
		var e := Realm.make_truce(GameState, fac)
		if e == "":
			GameState.immune_until = GameState.now_hours() + 3.0
			EventBus.notify.emit("Rozejm zawarty: %s." % DataDB.get_faction(fac).get("name", fac), "good")
			EventBus.gold_changed.emit(GameState.gold)
			encounter.close()
			_sync_parties()
			hud.refresh()
		else:
			EventBus.notify.emit(e, "warn"))
	encounter.button_row([b])


## Spotkanie z własną chorągwią: rozkazy.
func _open_vassal(d: Dictionary) -> void:
	encounter.clear_body()
	encounter.card.accent = DataDB.faction_color(Realm.ID)
	encounter.header(Realm.realm_name(GameState), String(d.name), 48)
	encounter.text("Ludzi: %d · %s" % [MapAI.size_of(d), String(d.get("order_text", ""))], 24, UiTheme.PARCHMENT)
	var vid := String(d.vassal)
	var follow := UiTheme.make_button("Jedź za mną", 0, true)
	follow.pressed.connect(func():
		Realm.order(GameState, vid, "follow")
		GameState.immune_until = GameState.now_hours() + 1.0
		encounter.close()
		_sync_parties())
	var free := UiTheme.make_button("Działaj sam")
	free.pressed.connect(func():
		Realm.order(GameState, vid, "auto")
		encounter.close()
		_sync_parties())
	var all := UiTheme.make_button("Inne rozkazy…")
	all.pressed.connect(func():
		encounter.close()
		character._open_realm())
	var bye := UiTheme.make_button("Jedź dalej")
	bye.pressed.connect(func(): encounter.close())
	encounter.button_row([follow, free, all, bye])
	encounter.open_anim()


## Po bitwie z wodzem: rozmowa z jeńcem albo własna niewola.
func _check_lord_event() -> void:
	if GameState.lord_event.is_empty() or _modal_open():
		return
	if lord_dialog == null:
		lord_dialog = PrisonerDialog.new()
		lord_dialog.layer = 9
		add_child(lord_dialog)
		lord_dialog.finished.connect(_on_lord_dialog_finished)
	if GameState.lord_event.get("type", "") == "captured":
		lord_dialog.open_captured(GameState.lord_event)
	else:
		lord_dialog.open_prisoner(String(GameState.lord_event.get("lord_id", "")))


func _on_lord_dialog_finished() -> void:
	# po niewoli oddział stoi gdzie indziej
	var pp := GameState.party_position
	party.stop()
	party.position = Vector3(pp.x, field.height_at(pp.x, pp.z), pp.z)
	rig.look_at_point(party.position, true)
	_sync_bandit_nodes()
	hud.refresh()
	_update_status()
	SaveSystem.autosave()


## Usuwa z mapy bandy, których już nie ma w stanie gry, i odświeża podpisy.
func _sync_bandit_nodes() -> void:
	for n in bandits.duplicate():
		if not GameState.map_parties.has(n.data):
			bandits.erase(n)
			n.queue_free()
		else:
			n.refresh_label()


# --- gościńce ---

func _road_mesh() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := float(DataDB.map.get("roads", {}).get("width", 0.5)) * 0.5
	for line in roads.lines:
		for i in line.size() - 1:
			var a: Vector2 = line[i]
			var b: Vector2 = line[i + 1]
			var n := (b - a).normalized().orthogonal() * w
			var pts := [a - n, a + n, b - n, b + n]
			var vs := []
			for q in pts:
				var h := maxf(field.height_at(q.x, q.y), TerrainField.WATER_LEVEL)
				vs.append(Vector3(q.x, h + 0.04, q.y))
			var col := Color(0.62, 0.5, 0.33)
			for k in [0, 1, 2, 1, 3, 2]:
				st.set_color(col)
				st.set_normal(Vector3.UP)
				st.add_vertex(vs[k])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


# --- trasa marszu ---

func _make_route() -> MultiMeshInstance3D:
	var disc := CylinderMesh.new()
	disc.top_radius = 0.12
	disc.bottom_radius = 0.12
	disc.height = 0.04
	disc.radial_segments = 8
	disc.rings = 1
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.86, 0.5)
	disc.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = disc
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


## Kropki co ROUTE_SPACING od celu wstecz, więc ubywają od strony oddziału.
func _show_route(path: PackedVector3Array) -> void:
	var pts: Array[Vector3] = []
	var carry := 0.0
	for i in range(path.size() - 1, 0, -1):
		var a := path[i]
		var b := path[i - 1]
		var seg := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
		var d := carry
		while d < seg:
			var p := a.lerp(b, d / seg)
			pts.append(Vector3(p.x, maxf(field.height_at(p.x, p.z), TerrainField.WATER_LEVEL) + 0.05, p.z))
			d += ROUTE_SPACING
		carry = d - seg
	var mm := _route.multimesh
	mm.instance_count = pts.size()
	for i in pts.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pts[i]))
	_route_total = pts.size()
	mm.visible_instance_count = pts.size()


func _update_route_progress() -> void:
	var left := int(party.remaining_distance() / ROUTE_SPACING)
	_route.multimesh.visible_instance_count = clampi(left, 0, _route_total)


# --- wejście dotykowe ---

func _modal_open() -> bool:
	for m in get_tree().get_nodes_in_group("modal"):
		if m.visible:
			return true
	return false


func _open_party() -> void:
	# mapa staje na czas przeglądania oddziału (UI działa dalej: PROCESS_MODE_ALWAYS)
	get_tree().paused = true
	party_screen.open()


func _unhandled_input(event: InputEvent) -> void:
	if _modal_open():
		_touches.clear()
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 1:
				_tap_start = event.position
				_tap_time = Time.get_ticks_msec() / 1000.0
				_tap_moved = 0.0
			elif _touches.size() == 2:
				_pinch_dist = _two_finger_distance()
				_tap_moved = INF
		else:
			var was_single := _touches.size() == 1
			_touches.erase(event.index)
			if was_single and _tap_moved < TAP_MAX_MOVE \
					and Time.get_ticks_msec() / 1000.0 - _tap_time < TAP_MAX_TIME:
				_on_tap(event.position)
	elif event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _touches.size() == 1:
			var was_tap := _tap_moved < TAP_MAX_MOVE
			_tap_moved += event.relative.length()
			if _tap_moved >= TAP_MAX_MOVE:
				follow_party = false
				# pierwszy ruch po przekroczeniu progu: nadrabiamy pominięty dystans (bez "skoku" mapy)
				rig.pan_pixels(event.position - _tap_start if was_tap else event.relative)
		elif _touches.size() == 2:
			var d := _two_finger_distance()
			var mid_before := _two_finger_mid(event.index, event.position - event.relative)
			var mid_now := _two_finger_mid(event.index, event.position)
			if _pinch_dist > 0.0 and d > 0.0:
				rig.zoom_by(d / _pinch_dist)
				follow_party = false
				rig.pan_pixels((mid_now - mid_before))     # dwa palce przesuwają też mapę
			_pinch_dist = d
	elif event is InputEventMagnifyGesture:
		rig.zoom_by(event.factor)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			rig.zoom_by(1.15)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			rig.zoom_by(1.0 / 1.15)


## Środek między dwoma palcami, z palcem "index" w podanym miejscu.
func _two_finger_mid(index: int, pos: Vector2) -> Vector2:
	var sum := Vector2.ZERO
	for k in _touches:
		sum += pos if k == index else (_touches[k] as Vector2)
	return sum / maxf(_touches.size(), 1)


func _two_finger_distance() -> float:
	var pts := _touches.values()
	return pts[0].distance_to(pts[1]) if pts.size() >= 2 else 0.0


func _on_tap(screen_pos: Vector2) -> void:
	if _tap_campaign_mark(screen_pos):
		return
	var bnd := _bandit_at(screen_pos)
	if bnd and not _modal_open() and GameState.current_location == "" \
			and bnd.flat_pos().distance_to(Vector2(party.position.x, party.position.z)) < float(_mp_cfg().get("chase_encounter_radius", 2.6)):
		_open_encounter(bnd)
		return
	_chase = bnd
	_chase_id = int(bnd.data.id) if bnd else -1
	_chase_repath = 0.5
	var loc: Node3D = null if bnd else _location_at(screen_pos)
	var target: Vector3
	if bnd:
		target = bnd.position
	elif loc:
		target = loc.position
	else:
		var hit = rig.ground_point(screen_pos)
		if hit == null:
			return
		target = hit
	var path := NavigationServer3D.map_get_path(nav_map, Vector3(party.position.x, 0, party.position.z),
		Vector3(target.x, 0, target.z), true)
	if path.is_empty():
		return
	var end := path[path.size() - 1]
	_ring.position = Vector3(end.x, maxf(field.height_at(end.x, end.z), TerrainField.WATER_LEVEL) + 0.08, end.z)
	_ring.visible = true
	_show_route(path)
	party.go(path, loc.location_id if loc else "")
	follow_party = true
	_update_status()


func _bandit_at(screen_pos: Vector2) -> MapParty:
	var best: MapParty = null
	var best_d := LOCATION_TAP_PX
	for b in bandits:
		if not is_instance_valid(b) or rig.camera.is_position_behind(b.position):
			continue
		var d := rig.camera.unproject_position(b.position + Vector3(0, 0.5, 0)).distance_to(screen_pos)
		if d < best_d:
			best_d = d
			best = b
	return best


## Pościg: co pół godziny gry poprawiamy trasę do bieżącej pozycji ściganej bandy.
func _update_chase(dh: float) -> void:
	if _chase == null:
		return
	if not is_instance_valid(_chase) or not bandits.has(_chase) or not party.is_moving():
		_chase = null
		return
	_chase_repath -= dh
	if _chase_repath > 0.0:
		return
	# blisko celu poprawiamy trasę częściej
	var gap := Vector2(party.position.x, party.position.z).distance_to(_chase.flat_pos())
	_chase_repath = 0.5 if gap > 4.0 else 0.1
	var t := _chase.position
	var path := NavigationServer3D.map_get_path(nav_map, Vector3(party.position.x, 0, party.position.z), Vector3(t.x, 0, t.z), true)
	if path.is_empty():
		return
	_ring.position = Vector3(t.x, t.y + 0.08, t.z)
	_show_route(path)
	party.go(path, "")


func _location_at(screen_pos: Vector2) -> Node3D:
	var best: Node3D = null
	var best_d := LOCATION_TAP_PX
	for l in locations:
		if rig.camera.is_position_behind(l.position):
			continue
		var d := rig.camera.unproject_position(l.position + Vector3(0, 0.8, 0)).distance_to(screen_pos)
		if d < best_d:
			best_d = d
			best = l
	return best


# --- miasta ---

func _on_party_started() -> void:
	_set_ambush(false)
	if not GameState.player_siege.is_empty():
		EventBus.notify.emit("Zwinęliście obóz oblężniczy.", "info")
		SiegeRules.lift(GameState)
		_refresh_war_labels.call_deferred()
	if GameState.current_location != "":
		EventBus.location_left.emit(GameState.current_location)
		GameState.current_location = ""


func _on_party_arrived(location_id: String) -> void:
	_ring.visible = false
	_check_site_reach()
	if location_id == "" and GameState.now_hours() >= GameState.immune_until:
		_check_encounters.call_deferred()
	_route.multimesh.visible_instance_count = 0
	hud.refresh()
	if location_id != "" and Infection.is_pomiot_held(GameState, location_id):
		_open_garrison(location_id)
		_update_status()
		return
	if location_id != "" and Orcs.is_held(GameState, location_id):
		_open_orc_garrison(location_id)
		_update_status()
		return
	if location_id != "" and DataDB.get_location(location_id).get("type", "") == "nest":
		# gniazdo nie jest miejscem do obozowania: bez menu miasta
		EventBus.notify.emit("Gniazdo Pomiotu — tu nie wejdziesz bez walki.", "bad")
	elif location_id != "":
		GameState.current_location = location_id
		EventBus.location_entered.emit(location_id)
		SaveSystem.autosave()
		town_menu.open(location_id)
		if not GameState.completable_quests(location_id).is_empty():
			EventBus.notify.emit("Możesz tu oddać zlecenie: zajrzyj do karczmy.", "good")
	_update_status()


## Dotarliśmy do miejsca zajętego przez Pomiot: wychodzi załoga ("Odbij gród!"). Gniazdo ma Matkę.
func _open_garrison(location_id: String) -> void:
	var loc := DataDB.get_location(location_id)
	if Strongholds.is_stronghold(location_id) and Strongholds.is_down(GameState, location_id):
		EventBus.notify.emit("%s: tunele puste i zimne. Rój jeszcze się tu nie odrodził." % loc.get("name", ""), "info")
		return
	if Infection.is_nest(location_id) and Infection.nest_down(GameState):
		EventBus.notify.emit("Gniazdo jest martwe: zapadnięte tunele i śluz. Rój jeszcze się nie odrodził.", "info")
		return
	var d := Infection.find_garrison(GameState.map_parties, location_id)
	if d.is_empty():
		d = Infection.make_garrison(location_id, GameState.next_party_id, Vector2(party.position.x, party.position.z), GameState.rng)
		if d.is_empty():
			return
		if Infection.is_nest(location_id):
			d["lord_id"] = "matka_roju"
		GameState.next_party_id += 1
		GameState.map_parties.append(d)
	var n: MapParty = null
	for b in bandits:
		if is_instance_valid(b) and b.data == d:
			n = b
	if n == null:
		n = _add_bandit_node(d)
	EventBus.notify.emit("Brama %s jest pod władzą Pomiotu." % loc.get("name", ""), "warn")
	_open_encounter(n)


## Dotarliśmy do miejsca zajętego przez orków: z bramy wychodzi załoga (Kłowisko ma wodza i całe wojsko).
func _open_orc_garrison(location_id: String) -> void:
	var loc := DataDB.get_location(location_id)
	if Strongholds.is_stronghold(location_id) and Strongholds.is_down(GameState, location_id):
		EventBus.notify.emit("%s jest wyludnione: porzucone szałasy i zimne paleniska. Orkowie wrócą dopiero za jakiś czas." % loc.get("name", ""), "info")
		return
	if Orcs.is_home(location_id) and Orcs.is_down(GameState):
		EventBus.notify.emit("Kłowisko jest wyludnione: spalone szałasy i zimne paleniska. Orkowie wrócą dopiero za jakiś czas.", "info")
		return
	var d := Infection.find_garrison(GameState.map_parties, location_id)
	if d.is_empty():
		d = Orcs.make_garrison(location_id, GameState.next_party_id, Vector2(party.position.x, party.position.z), GameState.rng)
		if d.is_empty():
			return
		GameState.next_party_id += 1
		GameState.map_parties.append(d)
	var n: MapParty = null
	for b in bandits:
		if is_instance_valid(b) and b.data == d:
			n = b
	if n == null:
		n = _add_bandit_node(d)
	EventBus.notify.emit("Brama %s jest w rękach orków." % loc.get("name", ""), "warn")
	_open_encounter(n)


func _on_leave_town() -> void:
	town_menu.close()
	_update_status()


func _update_status() -> void:
	if party.is_moving() and _chase != null and is_instance_valid(_chase):
		hud.set_status("Pościg: " + String(_chase.data.get("name", "banda")))
	elif party.is_moving():
		var name: String = DataDB.get_location(party.target_location).get("name", "")
		hud.set_status("W drodze" + (" do: " + name if name != "" else ""))
	elif GameState.current_location != "":
		hud.set_status("Obóz pod: " + DataDB.get_location(GameState.current_location).get("name", ""))
	else:
		hud.set_status("Dotknij mapę lub miasto, by ruszyć")


# --- zasadzka i zaskoczenie (logic/Ambush.gd, data/battle.json "ambush") ---

func _ambush_cfg() -> Dictionary:
	return Ambush.cfg(DataDB.battle)


func _ambush_here() -> bool:
	var p := Vector2(party.position.x, party.position.z)
	return Ambush.can_hide(_base_terrain(p), _ambush_cfg())


## Pokazuje przycisk „Zasadzka” tylko w lesie, gdy oddział stoi w polu.
func _refresh_ambush() -> void:
	if hud == null or party == null:
		return
	var ok: bool = GameState.current_location == "" and not party.is_moving() and _ambush_here()
	hud.set_ambush(ok, GameState.ambush_hidden)
	if GameState.ambush_hidden and (GameState.current_location != "" or party.is_moving()):
		_set_ambush(false)
	_update_ambush_mark()


func _toggle_ambush() -> void:
	if GameState.ambush_hidden:
		_set_ambush(false)
		EventBus.notify.emit("Wychodzicie z ukrycia.", "info")
	elif GameState.current_location == "" and not party.is_moving() and _ambush_here():
		_set_ambush(true)
		EventBus.notify.emit("Zasadzka! Ludzie kryją się w lesie – czas płynie, czekajcie na wroga.", "good")


func _set_ambush(on: bool) -> void:
	if GameState.ambush_hidden == on:
		return
	GameState.ambush_hidden = on
	_refresh_ambush()
	_update_status()


func _update_ambush_mark() -> void:
	if GameState.ambush_hidden and _ambush_mark == null and party != null:
		_ambush_mark = MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 0.28
		cm.height = 0.6
		cm.radial_segments = 6
		_ambush_mark.mesh = cm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.12, 0.28, 0.12)
		_ambush_mark.material_override = mat
		_ambush_mark.position = Vector3(0, 1.4, 0)
		party.add_child(_ambush_mark)
	elif not GameState.ambush_hidden and _ambush_mark != null:
		_ambush_mark.queue_free()
		_ambush_mark = null


## Czekanie w ukryciu: czas płynie sam, a przycisk odświeża się co chwilę.
func _ambush_process(delta: float) -> void:
	if party == null or hud == null:
		return
	_ambush_ui_t += delta
	if _ambush_ui_t >= 0.4:
		_ambush_ui_t = 0.0
		_refresh_ambush()
	if GameState.ambush_hidden and not party.is_moving() and not _modal_open() and not _springing:
		GameState.advance_time(delta * float(_ambush_cfg().get("hours_per_sec", 0.5)))
		hud.refresh()
		scenery.set_time_of_day(GameState.hours)


## Po każdym kroku czasu: ukryty oddział wpada na wroga albo noc zaskakuje podróżnych.
func _ambush_tick(dh: float, player: Vector2) -> void:
	if _springing or GameState.current_location != "" or _modal_open():
		return
	var c := _ambush_cfg()
	if GameState.ambush_hidden:
		var best: MapParty = null
		var bd := INF
		for n in bandits:
			if not is_instance_valid(n) or n.data.has("garrison_of") or not GameState.is_hostile(n.data.get("faction", "bandy")):
				continue
			var dd: float = n.flat_pos().distance_to(player)
			if dd < bd:
				bd = dd
				best = n
		if best == null:
			return
		var res := Ambush.spring(bd, GameState.rng.randf(), c)
		if res == "ambush":
			_spring_battle(best, Ambush.ENEMY_SURPRISED)
		elif res == "spotted":
			_set_ambush(false)
			EventBus.notify.emit("Wróg wypatrzył waszą zasadzkę!", "warn")
			_open_encounter.call_deferred(best)
		return
	if GameState.now_hours() < GameState.immune_until or MapAI.is_safe_spot(player, DataDB.locations.values(), _mp_cfg()):
		return
	_night_acc += dh
	if _night_acc < Ambush.night_interval(c):
		return
	_night_acc = 0.0
	if GameState.rng.randf() >= Ambush.night_chance(GameState.hours, GameState.perk("scout"), c):
		return
	var near: MapParty = null
	var nd := float(c.get("night_hostile_radius", 14.0))
	for n in bandits:
		if is_instance_valid(n) and not n.data.has("garrison_of") and GameState.is_hostile(n.data.get("faction", "bandy")):
			var dd2: float = n.flat_pos().distance_to(player)
			if dd2 < nd:
				nd = dd2
				near = n
	if near != null:
		_spring_battle(near, Ambush.PLAYER_SURPRISED)


func _spring_battle(n: MapParty, mode: String) -> void:
	_springing = true
	_spring_battle_deferred.call_deferred(n, mode)


func _spring_battle_deferred(n: MapParty, mode: String) -> void:
	if not is_instance_valid(n) or not GameState.map_parties.has(n.data):
		_springing = false
		return
	_chase = null
	_chase_id = -1
	party.stop()
	_set_ambush(false)
	var ban := Ambush.banner(mode)
	if not ban.is_empty():
		EventBus.notify.emit(String(ban[0]), "good" if mode == Ambush.ENEMY_SURPRISED else "bad")
	GameState.start_battle(int(n.data.id), _battle_terrain(Vector2(party.position.x, party.position.z)), mode)
	SaveSystem.autosave()
	Router.go(Router.BATTLE)


func _on_menu() -> void:
	SaveSystem.autosave()
	game_menu.open("main", true)


# --- kronika i wojna armii (logic/Chronicle.gd, logic/WarSim.gd) ---

func _init_chronicle() -> void:
	chronicle_screen = ChronicleScreen.new()
	add_child(chronicle_screen)
	EventBus.chronicle_event.connect(chronicle_screen.enqueue)
	_init_campaign()
	_refresh_war_labels()


## Kampania 1648-51: karty rozdziałów, znaczniki bitew historycznych i celów zadań wodzów.
func _init_campaign() -> void:
	chapter_card = ChapterCard.new()
	add_child(chapter_card)
	camp_markers = CampaignMarkers.new()
	camp_markers.field = field
	add_child(camp_markers)
	Campaign.start(GameState)
	camp_markers.refresh()
	EventBus.location_entered.connect(func(id: String):
		Campaign.on_location(GameState, id)
		camp_markers.refresh())
	EventBus.day_passed.connect(func(_d): camp_markers.refresh())
	EventBus.chapter_card_queued.connect(camp_markers.refresh)


## Tapnięcie znacznika otwartej bitwy: jedziemy tam, a w zasięgu pojawia się okno wyboru strony.
func _tap_campaign_mark(screen_pos: Vector2) -> bool:
	if camp_markers == null or rig == null or rig.camera == null:
		return false
	var m: Dictionary = camp_markers.mark_at(rig.camera, screen_pos)
	if m.is_empty() or m.kind != "battle":
		return false
	_site_target = String(m.id)
	var here := Vector2(party.position.x, party.position.z)
	if Campaign.site_near(GameState, here) == _site_target:
		_open_site()
		return true
	var target: Vector2 = m.pos
	var path := NavigationServer3D.map_get_path(nav_map, Vector3(party.position.x, 0, party.position.z), Vector3(target.x, 0, target.y), true)
	if path.is_empty():
		return false
	var end := path[path.size() - 1]
	_ring.position = Vector3(end.x, maxf(field.height_at(end.x, end.z), TerrainField.WATER_LEVEL) + 0.08, end.z)
	_ring.visible = true
	_show_route(path)
	party.go(path, "")
	follow_party = true
	_update_status()
	return true


func _open_site() -> void:
	var id := _site_target
	_site_target = ""
	if id != "" and Campaign.site_state(GameState, id) == "open":
		party.stop()
		chapter_card.open_site(id)


## Czy dojechaliśmy do wybranego znacznika bitwy (woła krok czasu i przyjazd).
func _check_site_reach() -> void:
	if _site_target == "" or chapter_card == null or _modal_open():
		return
	var here := Vector2(party.position.x, party.position.z)
	if Campaign.site_near(GameState, here) == _site_target:
		_open_site.call_deferred()


## Krok wojny armii; dodaje żetony nowych armii i odświeża flagi/podpisy miejsc.
func _war_tick(dh: float) -> void:
	GameState.war_step(dh)
	if GameState.parties_dirty:
		_sync_parties()
	for n in bandits:
		if is_instance_valid(n) and n.data.has("vassal"):
			n.refresh_label()
	_refresh_war_labels()
	infection_overlay.refresh()


## Żetony zgodne z GameState.map_parties (nowe armie, zmiana barw po przejściu wodza).
func _sync_parties() -> void:
	GameState.parties_dirty = false
	for n in bandits.duplicate():
		if is_instance_valid(n) and String(n.data.get("faction", "")) != n.shown_faction:
			bandits.erase(n)
			n.queue_free()
	_sync_bandit_nodes()
	var known := {}
	for n in bandits:
		known[int(n.data.id)] = true
		n.refresh_label()
	for d in GameState.map_parties:
		if not known.has(int(d.id)):
			_add_bandit_node(d)


# --- kariera (logic/Career.gd): uroczystość awansu i znacznik wezwania ---

var career_screen: CareerScreen
var _summons_mark: Label3D


func _init_career() -> void:
	career_screen = CareerScreen.new()
	add_child(career_screen)
	EventBus.career_promoted.connect(func(rank: int, _n: String): career_screen.open_ceremony(rank))
	EventBus.career_summons.connect(func(_s: Dictionary): _refresh_summons_mark())
	EventBus.day_passed.connect(func(_d): _refresh_summons_mark())
	_refresh_summons_mark()


## Złoty napis nad miejscem zbiórki, gdy pan wezwał do wojska.
func _refresh_summons_mark() -> void:
	var s: Dictionary = GameState.career.get("summons", {})
	if s.is_empty():
		if _summons_mark != null:
			_summons_mark.visible = false
		return
	for l in locations:
		if l.location_id == String(s.loc):
			if _summons_mark == null:
				_summons_mark = Label3D.new()
				_summons_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				_summons_mark.font_size = 56
				_summons_mark.outline_size = 14
				_summons_mark.modulate = Color("e2b863")
				_summons_mark.no_depth_test = true
				_summons_mark.pixel_size = 0.012
				add_child(_summons_mark)
			_summons_mark.text = "Zbiórka · %d dni" % Career.summons_days_left(GameState)
			_summons_mark.global_position = l.global_position + Vector3(0, 2.4, 0)
			_summons_mark.visible = true
			return


func _refresh_war_labels() -> void:
	for l in locations:
		l.refresh_war()


# --- oblężenia (logic/SiegeRules.gd, scenes/ui/SiegeDialog.gd) ---

func _init_sieges() -> void:
	siege_dialog = SiegeDialog.new()
	siege_dialog.layer = 8
	add_child(siege_dialog)
	town_menu.siege_pressed.connect(_open_siege)
	town_menu.defend_pressed.connect(func(loc_id: String):
		if SiegeRules.defend(GameState, loc_id):
			SaveSystem.autosave()
			Router.go(Router.BATTLE))
	inside_card = SiegeInsideCard.new()
	inside_card.layer = 8
	add_child(inside_card)
	town_menu.inside_pressed.connect(func(loc_id: String):
		town_menu.close()
		inside_card.open_for(loc_id))
	inside_card.sortie_pressed.connect(func():
		SaveSystem.autosave()
		Router.go(Router.BATTLE))
	inside_card.finished.connect(func():
		_refresh_war_labels()
		hud.refresh()
		_update_status()
		if GameState.current_location != "":
			town_menu.open(GameState.current_location))
	siege_dialog.assault_pressed.connect(func():
		SaveSystem.autosave()
		Router.go(Router.BATTLE))
	siege_dialog.relief_arrived.connect(func(d: Dictionary):
		town_menu.close()
		var n: MapParty = null
		for bn in bandits:
			if is_instance_valid(bn) and int(bn.data.id) == int(d.id):
				n = bn
		if n == null:
			n = _add_bandit_node(d)
		_open_encounter(n))
	siege_dialog.finished.connect(func():
		_refresh_war_labels()
		hud.refresh()
		_update_status()
		if GameState.current_location != "":
			town_menu.open(GameState.current_location))


func _open_siege(loc_id: String) -> void:
	town_menu.close()
	siege_dialog.open_for(loc_id)
	_refresh_war_labels()
	if not siege_dialog.visible:
		town_menu.open(loc_id)

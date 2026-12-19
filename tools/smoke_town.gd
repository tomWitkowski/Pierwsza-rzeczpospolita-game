extends SceneTree
## Test dymny M2: w mieście startowym werbujemy armię, kupujemy prowiant,
## przechodzimy przez wszystkie podstrony menu i ekran oddziału, potem
## odpoczywamy 30 dni (dokupując jedzenie). Opcjonalnie robi zrzuty ekranu.
## godot --headless --path . -s tools/smoke_town.gd [-- katalog_na_zrzuty]

var map: Node3D
var gs: Node
var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		shots = args[0]
	root.theme = UiTheme.shared()
	root.get_node("DataDB").load_all()
	gs = root.get_node("GameState")
	gs.new_game()
	map = load("res://scenes/world_map/WorldMap.tscn").instantiate()
	root.add_child(map)
	_run.call_deferred()


func _shot(name: String) -> void:
	for i in 30:
		await process_frame
	if shots != "":
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _fail(msg: String) -> void:
	printerr("BŁĄD: ", msg)
	quit(1)


func _run() -> void:
	var tm = map.town_menu
	if not tm.visible:
		return _fail("menu miasta nie otwarte na starcie")
	var loc: String = gs.current_location
	await _shot("m2_town")
	for p in ["recruit", "tavern", "market", "rest"]:
		tm._show_page(p)
		await _shot("m2_" + p)

	# werbunek: bierzemy ile się da z puli
	var start_size: int = gs.party_size()
	for uid in gs.recruit_pool(loc).keys():
		gs.recruit(loc, uid, 99)
	print("oddział: %d -> %d ludzi, złoto %d" % [start_size, gs.party_size(), gs.gold])
	if gs.party_size() <= start_size:
		return _fail("werbunek nic nie dał")
	tm._show_page("recruit")
	await _shot("m2_recruit_after")

	map._open_party()
	await _shot("m2_party")
	map.party_screen.close()
	await _shot("m2_town_after")
	if paused:
		return _fail("gra została zapauzowana po zamknięciu ekranu oddziału")

	# 30 dni: odpoczynek, dokupowanie jedzenia, gdy kończy się prowiant
	var start_day: int = gs.day
	var deserted := 0
	var paid := 0
	EventBus_connect()
	while gs.day < start_day + 30:
		if gs.days_of_food() < 2:
			gs.buy_food(loc, 5)
		var before: int = gs.party_size()
		if gs.morale > 60:
			gs.guard_duty(loc)
		else:
			gs.rest_day()
		deserted += maxi(0, before - gs.party_size())
	tm.refresh()
	await _shot("m2_after30")
	print("dzień %d, złoto %d, prowiant %d, morale %d, ludzie %d, dezercje %d, komunikaty %d" % [
		gs.day, gs.gold, gs.food, gs.morale, gs.party_size(), deserted, _notes])
	if gs.day != start_day + 30:
		return _fail("zły licznik dni")
	if gs.party_size() == 0:
		return _fail("cały oddział zdezerterował")
	print("SMOKE M2 OK")
	quit(0)


var _notes := 0
func EventBus_connect() -> void:
	root.get_node("EventBus").notify.connect(func(_t, _k): _notes += 1)

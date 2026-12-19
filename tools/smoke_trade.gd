extends SceneTree
## Test dymny kupiectwa: otwiera stronę Kupiec w menu miasta, robi kilka transakcji
## i zapisuje zrzut ekranu.
## godot --path . -s tools/smoke_trade.gd [-- katalog_na_zrzuty]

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


func _run() -> void:
	var tm = map.town_menu
	var loc: String = gs.current_location
	gs.gold = 2000
	gs.trade_buy(loc, "zboze", 10)
	gs.remember_prices("kaffa")
	tm._show_page("trade")
	for i in 30:
		await process_frame
	if shots != "":
		root.get_texture().get_image().save_png(shots.path_join("trade.png"))
	if gs.cargo.get("zboze", 0) != 10:
		printerr("BŁĄD: brak towaru")
		quit(1)
		return
	print("SMOKE TRADE OK, złoto ", gs.gold)
	quit(0)

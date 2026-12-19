class_name PartyScreen
extends ModalLayer
## Ekran oddziału: lista oddziałów z liczebnością i statystykami, odprawa ludzi,
## podsumowanie kosztów (żołd, prowiant) i morale.

signal closed


func _init() -> void:
	super()
	layer = 7


func open() -> void:
	_build()
	open_anim()


func close() -> void:
	super()
	closed.emit()


func _rebuild() -> void:
	call_deferred("_build")


func _build() -> void:
	clear_body()
	header("Twoja chorągiew", "Oddział", 48)

	var stats := HBoxContainer.new()
	stats.alignment = BoxContainer.ALIGNMENT_CENTER
	stats.add_theme_constant_override("separation", 34)
	body.add_child(stats)
	var food_days := GameState.days_of_food()
	var morale_col := UiTheme.PARCHMENT if GameState.morale >= int(DataDB.economy().get("desertion_morale_threshold", 30)) else Color("f08a7a")
	for s in [
		["men", "%d/%d" % [GameState.party_size(), GameState.party_limit()], UiTheme.PARCHMENT],
		["flag", str(GameState.morale), morale_col],
		["bread", "%d dni" % food_days, Color("d9a466") if food_days > 2 else Color("f08a7a")],
		["coin", "%d zł/tydz." % GameState.weekly_wage(), UiTheme.GOLD],
	]:
		var chip := StatChip.new(s[0], s[2])
		chip.set_value(s[1])
		stats.add_child(chip)
	text("Żołd za %d dni · złoto w skarbcu: %d zł · dziennie %d racji" % [
		GameState.days_to_payday(), GameState.gold, GameState.food_need()], 21, UiTheme.PARCHMENT_DIM)

	var wn := GameState.wounded_count()
	if wn > 0:
		text("Ranni w taborze: %d (wracają do szeregu po kilku dniach)" % wn, 21, Color("f2c15a"))
	var list := scroll_list(290 if wn == 0 else 256)
	var ids := GameState.party.keys()
	ids.sort_custom(func(a, b): return int(DataDB.get_unit(a).tier) > int(DataDB.get_unit(b).tier))
	if ids.is_empty():
		var l := UiTheme.label("Nikt nie służy pod twoją chorągwią. Zwerbuj ludzi w mieście lub wsi.", 24, UiTheme.PARCHMENT_DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(l)
	for uid in ids:
		var unit := DataDB.get_unit(uid)
		var n := int(GameState.party[uid])
		var pr := ModalLayer.list_row()
		list.add_child(pr[0])
		var row: HBoxContainer = pr[1]
		var count := UiTheme.title_label("%d×" % n, 34)
		count.custom_minimum_size.x = 76
		row.add_child(count)
		row.add_child(ModalLayer.unit_info_column(unit, " · razem %d zł" % (int(unit.weekly_wage) * n)))
		var dismiss := UiTheme.make_button("Odpraw 1")
		dismiss.pressed.connect(func():
			GameState.dismiss(uid, 1)
			EventBus.notify.emit("Odprawiono: %s." % unit.name, "info")
			_rebuild())
		row.add_child(dismiss)

	var close_btn := UiTheme.make_button("Zamknij", 0, true)
	close_btn.pressed.connect(close)
	button_row([close_btn])

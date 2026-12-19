extends Control
## Zaślepka mapy strategicznej (M0). Pełna mapa powstaje w M1.


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var safe := SafeAreaContainer.new()
	add_child(safe)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	safe.add_child(col)
	var l := Label.new()
	l.text = "Dzień %d · %s · %d złotych · %d ludzi" % [GameState.day,
		DataDB.get_location(GameState.current_location).get("name", "?"),
		GameState.gold, GameState.party_size()]
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(l)
	var back := UiTheme.make_button("Menu główne")
	back.pressed.connect(func():
		SaveSystem.autosave()
		Router.go(Router.MAIN_MENU))
	col.add_child(back)

class_name DeploymentEditor
extends RefCounted
## Strona ustawień „Rozstawienie i grupy": szablon domyślnego rozstawienia armii
## (skrzydło / szereg / szyk dla rodzaju oddziału) oraz grupy oddziałów.


static func build(menu: GameMenu) -> void:
	var c := Deployment.cfg()
	var t := Deployment.load_template()
	menu.header("Ustawienia", "Rozstawienie i grupy", 40)
	menu.text("Tak ustawisz wojsko na początku każdej bitwy. W fazie rozstawienia przycisk „Ustaw domyślnie” robi to na żądanie.", 22)
	var auto := UiTheme.make_button("Rozstawiaj automatycznie: " + ("tak" if t.auto else "nie"))
	auto.pressed.connect(func():
		t.auto = not t.auto
		_save(menu, t))
	menu.button_row([auto])
	var kind_names: Dictionary = c.get("kind_names", {})
	for kind in ["ranged", "inf", "cav"]:
		var slot: Dictionary = t.slots[kind]
		menu.body.add_child(UiTheme.label(String(kind_names.get(kind, kind)), 26, UiTheme.GOLD))
		var wb := UiTheme.make_button(String(c.wing_names.get(slot.wing, slot.wing)))
		wb.pressed.connect(func():
			slot.wing = Deployment.cycle(c.wings, String(slot.wing))
			_save(menu, t))
		var rb := UiTheme.make_button(String(c.row_names.get(slot.row, slot.row)))
		rb.pressed.connect(func():
			slot.row = Deployment.cycle(c.rows, String(slot.row))
			_save(menu, t))
		var fb := UiTheme.make_button("Szyk: " + String(c.formation_names.get(slot.formation, "bez zmian")))
		fb.pressed.connect(func():
			slot.formation = Deployment.cycle(c.formation_names.keys(), String(slot.formation))
			_save(menu, t))
		menu.button_row([wb, rb])
		menu.button_row([fb])
	var reset := UiTheme.make_button("Przywróć układ standardowy")
	reset.pressed.connect(func():
		Deployment.save_template({})
		SquadGroups.save_groups(SquadGroups.normalize(c.get("default_groups", [])))
		menu._go("deploy"))
	menu.button_row([reset])
	# grupy
	menu.body.add_child(UiTheme.label("Grupy oddziałów", 30, UiTheme.GOLD))
	menu.text("W bitwie karta grupy zaznacza wszystkie jej chorągwie jednym dotknięciem; rozkaz idzie do całej grupy.", 22)
	var groups := SquadGroups.load_groups()
	for g in groups:
		var gname: String = g.name
		menu.body.add_child(UiTheme.label(gname, 24))
		var chips := []
		for kind in ["inf", "ranged", "cav"]:
			var key: String = "kind:" + String(kind)
			var on: bool = (g.keys as Array).has(key)
			var kb := UiTheme.make_button(("✓ " if on else "") + String(kind_names.get(kind, kind)))
			kb.pressed.connect(func():
				SquadGroups.save_groups(SquadGroups.toggle_key(SquadGroups.load_groups(), gname, key))
				menu._go("deploy"))
			chips.append(kb)
		var del := UiTheme.make_button("Usuń")
		del.pressed.connect(func():
			SquadGroups.save_groups(SquadGroups.remove(SquadGroups.load_groups(), gname))
			menu._go("deploy"))
		chips.append(del)
		menu.button_row(chips)
	if groups.size() < int(c.get("max_groups", 6)):
		var add := UiTheme.make_button("Dodaj grupę")
		add.pressed.connect(func():
			SquadGroups.save_groups(SquadGroups.add(SquadGroups.load_groups(), SquadGroups.next_name(SquadGroups.load_groups()), ["kind:inf"]))
			menu._go("deploy"))
		menu.button_row([add])
	var back := UiTheme.make_button("Wróć", 0, true)
	back.pressed.connect(func(): menu._go("settings"))
	menu.button_row([back])


static func _save(menu: GameMenu, t: Dictionary) -> void:
	Deployment.save_template(t)
	menu._go("deploy")

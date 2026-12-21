class_name DeploymentEditor
extends RefCounted
## Edytor „Rozstawienie i grupy": schemat z góry (skrzydło × szereg), na którym dotyka się
## pole i rodzaj wojska, szyki oraz grupy oddziałów. Ta sama treść służy stronie ustawień
## (GameMenu) i oknu przed bitwą oraz w fazie rozstawienia (DeploymentModal).


## Strona ustawień.
static func build(menu: GameMenu) -> void:
	populate(menu, func(): menu._go("deploy"), "Wróć", func(): menu._go("settings"))


## Buduje treść w oknie `menu`. rebuild: przebudowa po zmianie grup; back_text/on_back: przycisk na dole.
static func populate(menu: ModalLayer, rebuild: Callable, back_text: String, on_back: Callable) -> void:
	var c := Deployment.cfg()
	var t := Deployment.load_template()
	menu.header("Ustawienia", "Rozstawienie i grupy", 40)
	menu.text("Tak ustawisz wojsko na początku bitwy. Dotknij pole na schemacie, potem rodzaj wojska – tam stanie. Wróg jest u góry.", 21)
	var auto := UiTheme.make_button("Rozstawiaj automatycznie: " + ("tak" if t.auto else "nie"))
	auto.pressed.connect(func():
		var tt := Deployment.load_template()
		tt.auto = not tt.auto
		Deployment.save_template(tt)
		auto.text = "Rozstawiaj automatycznie: " + ("tak" if tt.auto else "nie"))
	menu.button_row([auto])
	var kind_names: Dictionary = c.get("kind_names", {})
	var kinds := ["inf", "ranged", "cav"]
	# schemat
	var diagram := DeployDiagram.new()
	diagram.set_template(t)
	menu.body.add_child(diagram)
	var hint := menu.text("Wybierz pole na schemacie.", 21, UiTheme.GOLD)
	var state := { "kind": "" }
	var pal: Array = []
	var place := func():
		if state.kind == "" or diagram.sel_wing == "":
			return
		var nt := Deployment.set_slot(Deployment.load_template(), String(state.kind), diagram.sel_wing, diagram.sel_row)
		Deployment.save_template(nt)
		diagram.set_template(nt)
		hint.text = "%s: %s. Dotknij inne pole albo rodzaj, by zmienić." % [String(kind_names.get(state.kind, state.kind)), _place_name(c, diagram.sel_wing, diagram.sel_row)]
		state.kind = ""
		for e in pal:
			e[0].primary = false
	diagram.cell_tapped.connect(func(_w: String, _r: String):
		if state.kind == "":
			hint.text = "%s – teraz dotknij rodzaj wojska." % _place_name(c, diagram.sel_wing, diagram.sel_row)
		place.call())
	var pal_row := []
	for kind in kinds:
		var kb := UiTheme.make_button(String(kind_names.get(kind, kind)))
		kb.icon_name = {"inf": "shield", "ranged": "target", "cav": "horse"}[kind]
		var k: String = kind
		kb.pressed.connect(func():
			state.kind = k
			for e in pal:
				e[0].primary = (e[1] == k)
			if diagram.sel_wing == "":
				hint.text = "%s – teraz dotknij pole na schemacie." % String(kind_names.get(k, k))
			place.call())
		pal.append([kb, kind])
		pal_row.append(kb)
	menu.button_row(pal_row)
	# szyki
	var form_row := []
	for kind in kinds:
		var k2: String = kind
		var fb := UiTheme.make_button(_form_text(c, kind_names, t, k2))
		fb.pressed.connect(func():
			var tt := Deployment.load_template()
			tt.slots[k2].formation = Deployment.cycle(c.formation_names.keys(), String(tt.slots[k2].formation))
			Deployment.save_template(tt)
			fb.text = _form_text(c, kind_names, tt, k2))
		form_row.append(fb)
	menu.body.add_child(UiTheme.label("Szyk początkowy (dotknij, by zmienić)", 22, UiTheme.GOLD))
	menu.button_row(form_row)
	var reset := UiTheme.make_button("Przywróć układ standardowy")
	reset.pressed.connect(func():
		Deployment.save_template({})
		SquadGroups.save_groups(SquadGroups.normalize(c.get("default_groups", [])))
		rebuild.call())
	menu.button_row([reset])
	# grupy
	menu.body.add_child(UiTheme.label("Grupy oddziałów", 30, UiTheme.GOLD))
	menu.text("W bitwie karta grupy zaznacza wszystkie jej chorągwie jednym dotknięciem; rozkaz idzie do całej grupy. Dotknij rodzaju, by dodać go do grupy lub usunąć.", 21)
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
				rebuild.call())
			chips.append(kb)
		var del := UiTheme.make_button("Usuń")
		del.pressed.connect(func():
			SquadGroups.save_groups(SquadGroups.remove(SquadGroups.load_groups(), gname))
			rebuild.call())
		chips.append(del)
		menu.button_row(chips)
	if groups.size() < int(c.get("max_groups", 6)):
		var add := UiTheme.make_button("Dodaj grupę")
		add.pressed.connect(func():
			SquadGroups.save_groups(SquadGroups.add(SquadGroups.load_groups(), SquadGroups.next_name(SquadGroups.load_groups()), ["kind:inf"]))
			rebuild.call())
		menu.button_row([add])
	var back := UiTheme.make_button(back_text, 0, true)
	back.pressed.connect(on_back)
	menu.button_row([back])


static func _place_name(c: Dictionary, wing: String, row: String) -> String:
	var w: String = String(c.get("wing_names", {}).get(wing, wing))
	if wing == "reserve":
		return w
	return "%s, %s" % [w, String(c.get("row_names", {}).get(row, row)).to_lower()]


static func _form_text(c: Dictionary, kind_names: Dictionary, t: Dictionary, kind: String) -> String:
	return "%s: %s" % [String(kind_names.get(kind, kind)), String(c.formation_names.get(t.slots[kind].formation, "bez zmian"))]

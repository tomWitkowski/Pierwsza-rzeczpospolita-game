class_name BattleSummary
extends ModalLayer
## Podsumowanie bitwy: wynik, straty (polegli i ranni), pokonani wrogowie,
## łupy, doświadczenie i awanse. Używane po bitwie 3D i po szybkim rozstrzygnięciu.

signal done


func _init() -> void:
	super()
	layer = 9


func show_report(report: Dictionary, title_override := "") -> void:
	clear_body()
	var won: bool = report.get("won", false)
	header(report.get("enemy_name", "Bitwa"), title_override if title_override != "" else ("Zwycięstwo!" if won else "Klęska"), 56)
	card.accent = Color("3f8a3a") if won else UiTheme.CRIMSON
	card.queue_redraw()
	var lines := []
	var defeated := _count(report.get("enemy_defeated", {}))
	if won:
		lines.append("Pokonani wrogowie: %d" % defeated)
		if int(report.get("loot", 0)) > 0:
			lines.append("Łupy: +%d zł   ·   Sława: +%d" % [report.loot, int(report.get("fame", 0))])
		if int(report.get("xp", 0)) > 0:
			lines.append("Doświadczenie oddziału: +%d" % report.xp)
	else:
		lines.append("Padłeś z konia i ledwo uszedłeś z życiem. Wrogowie złupili tabor.")
		if int(report.get("gold_lost", 0)) > 0:
			lines.append("Stracone złoto: %d zł" % report.gold_lost)
	if String(report.get("horse_lost", "")) != "":
		lines.append("Koń przepadł: %s." % report.horse_lost)
	elif bool(report.get("hero_unhorsed", false)) and won:
		lines.append("Zrzucony z siodła, ale po bitwie odnalazłeś rumaka.")
	var dead := _count(report.get("dead", {}))
	var wounded := _count(report.get("wounded", {}))
	lines.append("Twoje straty: %d poległych, %d rannych" % [dead, wounded] if dead + wounded > 0 else "Twoje straty: brak")
	for l in lines:
		text(l, 26, UiTheme.PARCHMENT)
	if String(report.get("deeds", "")) != "":
		text(String(report.deeds), 24, UiTheme.GOLD)
	if String(report.get("deeds_title", "")) != "":
		text(String(report.deeds_title), 28, Color("ffb04a"))
	var detail := _names(report.get("dead", {}), "polegli") + _names(report.get("wounded", {}), "ranni")
	if detail != "":
		text(detail.strip_edges(), 21, UiTheme.PARCHMENT_DIM)
	if String(report.get("lord_note", "")) != "":
		text(String(report.lord_note), 23, UiTheme.GOLD)
	for l in report.get("ally_lines", []):
		text(String(l), 20, UiTheme.PARCHMENT_DIM)
	if not report.get("companions_injured", []).is_empty():
		text("Ranni towarzysze: %s. Wrócą do sił po kilku dniach." % ", ".join(PackedStringArray(report.companions_injured)), 20, UiTheme.PARCHMENT_DIM)
	for dr in report.get("companion_drama", []):
		text(String(dr.title), 23, Color("f08a7a") if dr.kind == "death" else UiTheme.GOLD)
		text(String(dr.text), 20, UiTheme.PARCHMENT_DIM)
	if not report.get("companions_dead", []).is_empty():
		text("Polegli towarzysze: %s." % ", ".join(PackedStringArray(report.companions_dead)), 21, Color("f08a7a"))
	for p in report.get("promotions", []):
		text("Awans: %s → %s" % [DataDB.get_unit(p.from).get("name", p.from), DataDB.get_unit(p.to).get("name", p.to)], 23, UiTheme.GOLD)
	if wounded > 0:
		text("Ranni dochodzą do siebie w taborze i wracają do szeregu po kilku dniach.", 20, UiTheme.PARCHMENT_DIM)
	var ok := UiTheme.make_button(report.get("button", "Dalej"), 0, true)
	ok.pressed.connect(func():
		close()
		done.emit())
	button_row([ok])
	open_anim()


## Podsumowanie pojedynku w karczmie (logic/Duels.gd): res = win | lose | draw, o = Duels.outcome.
func show_duel(offer: Dictionary, res: String, o: Dictionary) -> void:
	clear_body()
	var won := res == "win"
	header("Pojedynek: %s" % offer.get("name", ""), "Zwycięstwo!" if won else ("Remis" if res == "draw" else "Przegrana"), 52)
	card.accent = Color("3f8a3a") if won else UiTheme.CRIMSON
	card.queue_redraw()
	text(String(o.get("text", "")), 24, UiTheme.PARCHMENT)
	var parts := []
	if int(o.get("gold", 0)) != 0:
		parts.append("Złoto: %+d zł" % int(o.gold))
	if int(o.get("fame", 0)) != 0:
		parts.append("Sława: %+d" % int(o.fame))
	if int(o.get("relation", 0)) != 0:
		parts.append("Szacunek szlachty: %+d" % int(o.relation))
	if not parts.is_empty():
		text("   ·   ".join(PackedStringArray(parts)), 24, UiTheme.GOLD)
	if String(o.get("item", "")) != "":
		text("Zdobyczna szabla: %s" % o.item, 24, UiTheme.GOLD)
	var ok := UiTheme.make_button("Wróć do karczmy", 0, true)
	ok.pressed.connect(func():
		close()
		done.emit())
	button_row([ok])
	open_anim()


static func _count(d: Dictionary) -> int:
	var n := 0
	for k in d:
		n += int(d[k])
	return n


static func _names(d: Dictionary, label: String) -> String:
	if d.is_empty():
		return ""
	var parts := []
	for uid in d:
		parts.append("%d× %s" % [int(d[uid]), DataDB.get_unit(uid).get("name", uid)])
	return "%s: %s.  " % [label.capitalize(), ", ".join(parts)]

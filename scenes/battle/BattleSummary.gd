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
	var dead := _count(report.get("dead", {}))
	var wounded := _count(report.get("wounded", {}))
	lines.append("Twoje straty: %d poległych, %d rannych" % [dead, wounded] if dead + wounded > 0 else "Twoje straty: brak")
	for l in lines:
		text(l, 26, UiTheme.PARCHMENT)
	var detail := _names(report.get("dead", {}), "polegli") + _names(report.get("wounded", {}), "ranni")
	if detail != "":
		text(detail.strip_edges(), 21, UiTheme.PARCHMENT_DIM)
	if String(report.get("lord_note", "")) != "":
		text(String(report.lord_note), 23, UiTheme.GOLD)
	if not report.get("companions_injured", []).is_empty():
		text("Ranni towarzysze: %s. Wrócą do sił po kilku dniach." % ", ".join(PackedStringArray(report.companions_injured)), 20, UiTheme.PARCHMENT_DIM)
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

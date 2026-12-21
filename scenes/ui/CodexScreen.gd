class_name CodexScreen
extends ModalLayer
## Księga: encyklopedia gry (jednostki, frakcje, zasady bitwy, mapa, miejsca).
## Treści z data/codex.json, liczby z units/factions/battle/locations.json.

signal closed

const TABS := [["units", "Jednostki"], ["factions", "Frakcje"], ["battle", "Bitwa"], ["map", "Mapa"], ["places", "Miejsca"]]
const FACTION_ORDER := ["rp", "prusy", "kozacy", "tatarzy", "moskwa", "dania", "bandy", "pomiot", "orkowie", "szwecja", "basn"]
const TYPE_NAMES := { "city": "miasto", "town": "miasteczko", "fort": "twierdza", "village": "wieś", "nest": "gniazdo", "orc_hold": "twierdza orków" }
const TIERS := ["", "I", "II", "III", "IV", "V"]
const BODY_H := 292.0

var tab := "units"
var _scroll: ScrollContainer


## Mała kontrolka rysująca ikonę z Icons.
class IconRect extends Control:
	var icon := ""
	var color := UiTheme.GOLD

	func _init(p_icon := "", p_size := 34.0, p_color := UiTheme.GOLD) -> void:
		icon = p_icon
		color = p_color
		custom_minimum_size = Vector2(p_size, p_size)

	func _draw() -> void:
		Icons.draw(self, icon, size * 0.5, minf(size.x, size.y) * 0.9, color)


func _init() -> void:
	super()
	layer = 10


func open(p_tab := "units") -> void:
	tab = p_tab
	card.custom_minimum_size.x = 1140
	_build()
	open_anim()


func close() -> void:
	super()
	closed.emit()


func _go(t: String) -> void:
	tab = t
	call_deferred("_build")


func _build() -> void:
	clear_body()
	var t := UiTheme.title_label("Księga", 38)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(t)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	body.add_child(row)
	for tb in TABS:
		var b := UiTheme.make_button(tb[1], 0, tab == tb[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var id: String = tb[0]
		b.pressed.connect(func(): _go(id))
		row.add_child(b)
	var list := scroll_list(BODY_H)
	_scroll = list.get_parent()
	match tab:
		"factions": _factions(list)
		"battle": _battle(list)
		"map": _map(list)
		"places": _places(list)
		_: _units(list)
	var close_b := UiTheme.make_button("Zamknij", 0, true)
	close_b.pressed.connect(close)
	button_row([close_b])


# --- pomocnicze ---

func _faction_color(id: String) -> Color:
	return Color(DataDB.get_faction(id).get("color", "#888888"))


func _wrap(text: String, size := 22, color := UiTheme.PARCHMENT) -> Label:
	var l := UiTheme.label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _bold(text: String, size := 26, color := UiTheme.PARCHMENT) -> Label:
	var l := UiTheme.label(text, size, color)
	l.add_theme_font_override("font", UiTheme.bold_font())
	return l


func _swatch(c: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = c
	r.custom_minimum_size = Vector2(10, 0)
	return r


func _section(list: VBoxContainer, title: String, text: String) -> VBoxContainer:
	var pr := ModalLayer.list_row()
	list.add_child(pr[0])
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	col.add_child(_bold(title, 26, UiTheme.GOLD))
	if text != "":
		col.add_child(_wrap(text))
	pr[1].add_child(col)
	return col


func _bar(label: String, value: float, vmax: float, color: Color) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	var l := UiTheme.label(label, 18, UiTheme.PARCHMENT_DIM)
	l.custom_minimum_size.x = 74
	h.add_child(l)
	var pb := ProgressBar.new()
	pb.show_percentage = false
	pb.min_value = 0.0
	pb.max_value = vmax
	pb.value = value
	pb.custom_minimum_size = Vector2(130, 14)
	pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.5)
	bg.set_corner_radius_all(3)
	var fg := StyleBoxFlat.new()
	fg.bg_color = color
	fg.set_corner_radius_all(3)
	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fg)
	h.add_child(pb)
	var v := UiTheme.label(str(int(value)) if value >= 10.0 else "%.1f" % value, 18)
	h.add_child(v)
	return h


static func pct(mult: float) -> String:
	var d := int(round((mult - 1.0) * 100.0))
	return "%+d%%" % d if d != 0 else "bez zmian"


# --- Jednostki ---

func _units(list: VBoxContainer) -> void:
	var texts: Dictionary = Hints.codex().get("units", {})
	var mx := { "hp": 1.0, "attack": 1.0, "defense": 1.0, "speed": 1.0 }
	for u in DataDB.units.values():
		for k in mx:
			mx[k] = maxf(mx[k], float(u.get(k, 0)))
	var ids := DataDB.units.keys()
	ids.sort_custom(func(a, b):
		var ua: Dictionary = DataDB.units[a]
		var ub: Dictionary = DataDB.units[b]
		var fa := FACTION_ORDER.find(ua.faction)
		var fb := FACTION_ORDER.find(ub.faction)
		if fa != fb:
			return fa < fb
		if int(ua.tier) != int(ub.tier):
			return int(ua.tier) < int(ub.tier)
		return String(a) < String(b))
	for id in ids:
		var u: Dictionary = DataDB.units[id]
		var pr := ModalLayer.list_row()
		list.add_child(pr[0])
		var row: HBoxContainer = pr[1]
		row.add_child(_swatch(_faction_color(u.faction)))
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 0)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 8)
		head.add_child(_bold(u.name, 27))
		head.add_child(UiTheme.label(TIERS[clampi(int(u.tier), 0, 5)], 22, UiTheme.GOLD))
		if bool(u.get("mounted", false)):
			head.add_child(IconRect.new("horse", 30))
		if float(u.get("range", 0)) > 3.0:
			head.add_child(IconRect.new("target", 30))
		col.add_child(head)
		var info := "%s · %s · koszt %d zł, żołd %d zł/tydz." % [
			DataDB.get_faction(u.faction).get("name", u.faction),
			"jazda" if u.get("mounted", false) else "piechota", int(u.recruit_cost), int(u.weekly_wage)]
		var up: String = u.get("upgrades_to", "")
		if up != "":
			info += "  ·  → %s" % DataDB.get_unit(up).get("name", up)
		col.add_child(UiTheme.label(info, 19, UiTheme.PARCHMENT_DIM))
		col.add_child(_wrap(texts.get(id, ""), 20))
		row.add_child(col)
		var bars := VBoxContainer.new()
		bars.add_theme_constant_override("separation", 0)
		bars.add_child(_bar("Życie", float(u.hp), mx.hp, Color("b24a3a")))
		bars.add_child(_bar("Atak", float(u.attack), mx.attack, Color("d19a3a")))
		bars.add_child(_bar("Obrona", float(u.defense), mx.defense, Color("5a86b8")))
		bars.add_child(_bar("Szybkość", float(u.speed), mx.speed, Color("7aa85a")))
		row.add_child(bars)


# --- Frakcje ---

func _factions(list: VBoxContainer) -> void:
	var texts: Dictionary = Hints.codex().get("factions", {})
	for id in FACTION_ORDER:
		var f: Dictionary = DataDB.get_faction(id)
		if f.is_empty():
			continue
		var pr := ModalLayer.list_row()
		list.add_child(pr[0])
		var row: HBoxContainer = pr[1]
		row.add_child(_swatch(_faction_color(id)))
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 0)
		col.add_child(_bold(f.name, 28, _faction_color(id).lightened(0.35)))
		col.add_child(_wrap(texts.get(id, "")))
		var rel := ""
		for oid in FACTION_ORDER:
			if oid != id and f.get("relations", {}).has(oid):
				rel += "%s %+d   " % [DataDB.get_faction(oid).get("name", oid), int(f.relations[oid])]
		col.add_child(_wrap("Stosunki z innymi: " + rel.strip_edges(), 19, UiTheme.PARCHMENT_DIM))
		var mine: int = GameState.relation(id)
		col.add_child(_wrap("Twoje stosunki: %+d" % mine, 20, UiTheme.GOLD))
		row.add_child(col)


# --- Bitwa ---

func _battle(list: VBoxContainer) -> void:
	var tx: Dictionary = Hints.codex().get("texts", {})
	var b: Dictionary = DataDB.battle
	_section(list, "Sterowanie bohaterem", tx.get("battle_controls", ""))
	_section(list, "Chorągwie i dowódcy", tx.get("squads", ""))
	var flavour := { "line": "Zwarta linia świetnie trzyma szarżę wroga, ale jest łatwym celem.",
		"wedge": "Klin służy do uderzenia, bo rozpędza własną szarżę, lecz słabo broni.",
		"loose": "Luźny szyk rozprasza ludzi, więc strzały trafiają rzadziej, ale w zwarciu jest słabszy." }
	for id in ["line", "wedge", "loose"]:
		var f: Dictionary = b.get("formations", {}).get(id, {})
		if f.is_empty():
			continue
		_section(list, "Szyk: " + String(f.name), "%s\nObrona %s · odporność na szarżę %s · własna szarża %s · obrażenia od strzałów %s · tempo %s." % [
			flavour.get(id, ""), pct(float(f.def_mult)), pct(float(f.hold_vs_charge)), pct(float(f.charge_mult)), pct(float(f.ranged_taken)), pct(float(f.speed_mult))])
	_section(list, "Ogień salwą", "%s\nSalwa trafia %s celniej i odbiera wrogom %d morale." % [
		tx.get("volley", ""), pct(float(b.volley.accuracy_mult)), int(b.volley.morale_shock)])
	_section(list, "Szarża", "%s\nSkuteczne uderzenie odrzuca wroga i odbiera mu %d morale." % [tx.get("charge", ""), int(b.charge_impact.morale)])
	var t: Dictionary = b.get("terrain_mods", {})
	_section(list, "Teren: las", "Jazda w lesie spowolniona o %s, piechota o %s, a strzały zadają %s obrażeń." % [
		pct(float(t.forest_speed_cav)).trim_prefix("+"), pct(float(t.forest_speed_foot)).trim_prefix("+"), pct(float(t.forest_ranged_taken))])
	_section(list, "Teren: wzgórze", "Kto stoi na wzgórzu, zadaje %s obrażeń i strzela %s dalej." % [pct(float(t.hill_damage)), pct(float(t.hill_range))])
	_section(list, "Teren: rzeka i bród", "W nurcie piechota idzie z szybkością %d%%, jazda %d%%, przyjmuje %s obrażeń i zadaje %s. W brodzie tempo spada tylko do %d%%." % [
		int(float(t.river_speed_foot) * 100), int(float(t.river_speed_cav) * 100), pct(float(t.river_damage_taken)), pct(float(t.river_damage_dealt)), int(float(t.ford_speed) * 100)])
	_section(list, "Teren: wieś", "Chaty osłaniają przed strzałami: obrażenia od ostrzału %s." % pct(float(t.village_ranged_taken)))


# --- Mapa ---

func _map(list: VBoxContainer) -> void:
	var tx: Dictionary = Hints.codex().get("texts", {})
	_section(list, "Drogi i trasa", tx.get("map_roads", ""))
	_section(list, "Bandy", tx.get("map_bands", ""))
	_section(list, "Frakcje i wrogość", tx.get("map_factions", ""))
	_section(list, "Zlecenia", tx.get("map_quests", ""))
	_section(list, "Towarzysze", tx.get("map_companions", ""))
	_section(list, "Żołd i prowiant", tx.get("map_upkeep", ""))


# --- Miejsca ---

func _places(list: VBoxContainer) -> void:
	var texts: Dictionary = Hints.codex().get("locations", {})
	for fid in FACTION_ORDER:
		var ids := []
		for id in DataDB.locations:
			if DataDB.locations[id].faction == fid:
				ids.append(id)
		if ids.is_empty():
			continue
		ids.sort_custom(func(a, c): return String(DataDB.locations[a].name) < String(DataDB.locations[c].name))
		var h := _bold(DataDB.get_faction(fid).get("name", fid), 26, _faction_color(fid).lightened(0.35))
		list.add_child(h)
		for id in ids:
			var loc: Dictionary = DataDB.locations[id]
			var pr := ModalLayer.list_row()
			list.add_child(pr[0])
			var row: HBoxContainer = pr[1]
			row.add_child(_swatch(_faction_color(fid)))
			var col := VBoxContainer.new()
			col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			col.add_theme_constant_override("separation", 0)
			col.add_child(_bold("%s · %s" % [loc.name, TYPE_NAMES.get(loc.type, loc.type)], 24))
			col.add_child(_wrap(texts.get(id, ""), 20, UiTheme.PARCHMENT_DIM))
			row.add_child(col)

class_name DeployDiagram
extends Control
## Schemat rozstawienia z góry: kolumny (lewe skrzydło, środek, prawe skrzydło, oba skrzydła,
## odwód) × szeregi (pierwszy z przodu, drugi z tyłu). Dotknięcie pola je zaznacza;
## rodzaje oddziałów rysowane są w polach jako kółka z ikoną.

signal cell_tapped(wing: String, row: String)

const COLS := ["left", "centre", "right", "flanks", "reserve"]
const TITLES := { "left": "Lewe skrzydło", "centre": "Środek", "right": "Prawe skrzydło", "flanks": "Oba skrzydła", "reserve": "Odwód" }
const KIND_ICON := { "inf": "shield", "cav": "horse", "ranged": "target" }
const KIND_COL := { "inf": Color("7aa6d8"), "cav": Color("e0a24a"), "ranged": Color("8cc46a") }
const KIND_SHORT := { "inf": "Piech.", "cav": "Jazda", "ranged": "Strz." }
const HEAD_H := 34.0
const GAP := 8.0

var template: Dictionary = {}
var sel_wing := ""
var sel_row := ""


func _init() -> void:
	custom_minimum_size = Vector2(0, 300)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS


func set_template(t: Dictionary) -> void:
	template = t
	queue_redraw()


func select_cell(wing: String, row: String) -> void:
	sel_wing = wing
	sel_row = row
	queue_redraw()


## Prostokąt pola; odwód to jedno wysokie pole przez oba szeregi.
func cell_rect(wing: String, row: String) -> Rect2:
	var n := COLS.size()
	var cw := (size.x - GAP * (n - 1)) / n
	var top := HEAD_H
	var ch := (size.y - HEAD_H - GAP) * 0.5
	var x := COLS.find(wing) * (cw + GAP)
	if wing == "reserve":
		return Rect2(x, top, cw, ch * 2.0 + GAP)
	return Rect2(x, top + (0.0 if row == "front" else ch + GAP), cw, ch)


## Które pole leży pod punktem: [wing, row] albo pusta lista.
func cell_at(p: Vector2) -> Array:
	for w in COLS:
		for r in ["front", "back"]:
			if cell_rect(w, r).has_point(p):
				return [w, r]
	return []


func _gui_input(event: InputEvent) -> void:
	var pos := Vector2.ZERO
	var hit := false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		pos = event.position
		hit = true
	if not hit:
		return
	var c := cell_at(pos)
	if c.is_empty():
		return
	var row: String = "front" if c[0] == "reserve" else String(c[1])
	select_cell(String(c[0]), row)
	cell_tapped.emit(String(c[0]), row)
	accept_event()


func _draw() -> void:
	var f := UiTheme.bold_font()
	var cells := Deployment.cells(template)
	# nagłówki kolumn
	for w in COLS:
		var r0 := cell_rect(w, "front")
		var t: String = TITLES[w]
		var fs := 17
		var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2(r0.position.x + (r0.size.x - tw) * 0.5, HEAD_H - 10.0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.GOLD)
	for w in COLS:
		for r in ["front", "back"]:
			if w == "reserve" and r == "back":
				continue
			var rect := cell_rect(w, r)
			var sel: bool = (w == sel_wing and r == sel_row)
			draw_rect(rect, Color("23301f") if w != "reserve" else Color("2a2620"))
			draw_rect(rect, Color(UiTheme.GOLD, 0.95) if sel else Color(UiTheme.PARCHMENT, 0.22), false, 3.0 if sel else 1.5)
			if w != "reserve":
				var lbl := "z przodu" if r == "front" else "z tyłu"
				draw_string(f, rect.position + Vector2(8, 20), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(UiTheme.PARCHMENT, 0.45))
			var kinds: Array = cells.get(w + "|" + r, [])
			var n := kinds.size()
			for i in n:
				var kind: String = kinds[i]
				var cc := rect.position + Vector2(rect.size.x * 0.5, rect.size.y * 0.58 + (i - (n - 1) * 0.5) * 50.0) if w == "reserve" \
						else rect.position + Vector2(rect.size.x * (i + 0.5) / n, rect.size.y * 0.6)
				draw_circle(cc, 21.0, Color(KIND_COL.get(kind, Color.GRAY), 0.9))
				draw_arc(cc, 21.0, 0, TAU, 24, Color(UiTheme.PARCHMENT, 0.8), 1.5, true)
				Icons.draw(self, String(KIND_ICON.get(kind, "men")), cc, 24.0, UiTheme.INK)
				var nm: String = KIND_SHORT.get(kind, kind)
				var nw := f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
				draw_string(f, cc + Vector2(-nw * 0.5, 36), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiTheme.PARCHMENT)

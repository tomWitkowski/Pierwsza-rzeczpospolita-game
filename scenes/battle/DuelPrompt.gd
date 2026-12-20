class_name DuelPrompt
extends Node
## Wyzwanie na pojedynek przed bitwą (BattleSim.prepare_duel): okno z wyborem,
## przełączanie HUD-u na czas pojedynku i komunikaty o wyniku.
## Battle.gd: po zbudowaniu HUD-u – DuelPrompt.attach(self), gdy sim.duel_pending().

var battle: Node
var modal: ModalLayer


static func attach(p_battle: Node) -> DuelPrompt:
	var d := DuelPrompt.new()
	d.battle = p_battle
	p_battle.add_child(d)
	return d


func _ready() -> void:
	modal = ModalLayer.new()
	modal.layer = 9
	add_child(modal)
	EventBus.duel_finished.connect(_on_finished)
	# chwila na rozejrzenie się po polu, zanim dowódca wyjedzie przed szeregi
	get_tree().create_timer(1.6).timeout.connect(_ask)


func _sim() -> BattleSim:
	return battle.sim


func _ask() -> void:
	var sim := _sim()
	if sim == null or not sim.duel_pending():
		return
	var who: String = sim.duel_champion.name
	battle.hud.blocked = true
	modal.clear_body()
	modal.header("Wyzwanie", "Pojedynek przed szykami", 44)
	modal.text("%s wyjeżdża przed swoje szeregi i wyzywa cię na pojedynek.\nWygrana doda ducha twoim ludziom i podetnie go wrogom. Przegrana – odwrotnie, a odmowa też nie ujdzie uwagi.\nPoddajesz się, gdy rany są ciężkie: w pojedynku nie zginiesz." % who, 20)
	var yes := UiTheme.make_button("Stań do pojedynku", 0, true)
	yes.pressed.connect(_accept)
	var no := UiTheme.make_button("Odmów")
	no.pressed.connect(_decline)
	modal.button_row([yes, no])
	modal.open_anim()


func _accept() -> void:
	modal.close()
	battle.hud.blocked = false
	var sim := _sim()
	if sim.accept_duel():
		battle.hud.set_deploy(false)
		battle.cam_mode = "hero"
		EventBus.notify.emit("Pojedynek! Reszta wojska patrzy.", "warn")


func _decline() -> void:
	modal.close()
	battle.hud.blocked = false
	_sim().decline_duel()
	EventBus.notify.emit("Odmowa. W szeregach szemrzą, wróg drwi.", "bad")


func _on_finished(won: bool) -> void:
	var sim := _sim()
	if sim.phase == "deploy":
		battle.hud.set_deploy(true)
	match sim.duel_result:
		"won":
			EventBus.notify.emit("Zwycięstwo w pojedynku! Twoi wiwatują, wróg traci ducha.", "good")
		"lost":
			EventBus.notify.emit("Trzeba było ustąpić pola. Ludzie zwiesili głowy.", "bad")
		_:
			EventBus.notify.emit("Pojedynek bez rozstrzygnięcia.", "info")

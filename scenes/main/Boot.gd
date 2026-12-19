extends Node
## Punkt startowy: ustawia motyw, sprawdza dane i przechodzi do menu.


func _ready() -> void:
	get_tree().root.theme = UiTheme.shared()
	if not DataDB.errors.is_empty():
		push_error("Błędy danych: %s" % ", ".join(DataDB.errors))
	Router.go(Router.MAIN_MENU)

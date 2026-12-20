extends Node
## Pomocnik smoke testów: zamyka karty kampanii (jak gracz), żeby nie wstrzymywały czasu.

var _t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	_t += delta
	if _t < 0.3:
		return
	_t = 0.0
	var map = get_tree().current_scene
	if map == null or map.get("chapter_card") == null:
		map = null
		for c in get_tree().root.get_children():
			if c.get("chapter_card") != null:
				map = c
		if map == null:
			return
	if map.chapter_card.visible:
		map.chapter_card._choose("")
	elif not get_node("/root/GameState").campaign.pending.is_empty():
		map.chapter_card._pump()

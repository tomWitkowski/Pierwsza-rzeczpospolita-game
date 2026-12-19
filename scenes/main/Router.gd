class_name Router
extends RefCounted
## Ścieżki głównych scen i przejścia między nimi.

const MAIN_MENU := "res://scenes/main/MainMenu.tscn"
const WORLD_MAP := "res://scenes/world_map/WorldMap.tscn"


static func go(path: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	tree.change_scene_to_file.call_deferred(path)

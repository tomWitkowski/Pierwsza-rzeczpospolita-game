class_name Router
extends RefCounted
## Ścieżki głównych scen i przejścia między nimi z wygaszeniem do czerni.

const MAIN_MENU := "res://scenes/main/MainMenu.tscn"
const WORLD_MAP := "res://scenes/world_map/WorldMap.tscn"
const BATTLE := "res://scenes/battle/Battle.tscn"
const FADE_TIME := 0.35

static var _layer: CanvasLayer
static var _rect: ColorRect
static var _busy := false


static func go(path: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if DisplayServer.get_name() == "headless":
		tree.change_scene_to_file.call_deferred(path)
		return
	if _busy:
		return
	_busy = true
	_ensure_layer(tree)
	var tw := tree.create_tween()
	tw.tween_property(_rect, "color:a", 1.0, FADE_TIME)
	tw.tween_callback(func(): tree.change_scene_to_file(path))
	tw.tween_interval(0.08)
	tw.tween_property(_rect, "color:a", 0.0, FADE_TIME)
	tw.tween_callback(func(): _busy = false)


static func _ensure_layer(tree: SceneTree) -> void:
	if is_instance_valid(_layer):
		return
	_layer = CanvasLayer.new()
	_layer.layer = 100
	_rect = ColorRect.new()
	_rect.color = Color(0, 0, 0, 0)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_rect)
	tree.root.add_child(_layer)

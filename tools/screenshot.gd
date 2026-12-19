extends SceneTree
## Narzędzie deweloperskie: uruchamia scenę i zapisuje zrzut ekranu.
## godot --path . -s tools/screenshot.gd -- <scena.tscn> <wyjście.png> [klatki] [new_game]

var _frames := 0
var _target := 60
var _out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[1]
	if args.size() > 2:
		_target = int(args[2])
	root.theme = UiTheme.shared()
	if args.size() > 3 and args[3] == "new_game":
		root.get_node("DataDB").load_all()
		root.get_node("GameState").new_game()
	change_scene_to_file(args[0])


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == _target:
		var img := root.get_texture().get_image()
		img.save_png(_out)
		print("zapisano ", _out)
		return true
	return false

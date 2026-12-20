extends Node
## Ładuje każdy skrypt .gd w projekcie (z autoloadami), by wyłapać błędy parsowania.
func _ready() -> void:
	var bad := 0
	var stack: Array[String] = ["res://autoload", "res://logic", "res://scenes"]
	while not stack.is_empty():
		var dir: String = stack.pop_back()
		for sub in DirAccess.get_directories_at(dir):
			stack.append(dir + "/" + sub)
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd"):
				var s: Script = load(dir + "/" + f)
				if s == null or not s.can_instantiate():
					print("BAD ", dir + "/" + f)
					bad += 1
	print("CHECK_ALL bad=", bad)
	get_tree().quit()

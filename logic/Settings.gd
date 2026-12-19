class_name Settings
extends RefCounted
## Ustawienia gracza (user://settings.cfg), niezależne od zapisów gry.

const PATH := "user://settings.cfg"

static var _cfg: ConfigFile


static func _load() -> void:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(PATH)


static func get_value(key: String, default_value = null):
	_load()
	return _cfg.get_value("game", key, default_value)


static func set_value(key: String, value) -> void:
	_load()
	_cfg.set_value("game", key, value)
	_cfg.save(PATH)

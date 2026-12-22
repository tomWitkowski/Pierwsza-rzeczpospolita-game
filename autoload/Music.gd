extends Node
## Muzyka gry (assets/music, policzona w tools/music/make_music.py). Mapa: jedna pętla.
## Bitwa: dwie równe pętle grane razem (bębny i melodia); melodia i głośność rosną,
## gdy robi się gorąco (set_intensity 0..1). Ustawienie "music" 0..1 (0 = wyłączona).

const DIR := "res://assets/music/"
const FADE := 1.6             # ile jednostek głośności (0..1) na sekundę / FADE

var _p := {}                  # nazwa -> AudioStreamPlayer
var _want := {}               # nazwa -> docelowa głośność 0..1
var _now := {}
var mode := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in ["map", "battle_drums", "battle_melody", "win", "lose"]:
		var path: String = DIR + n + ".ogg"
		if not ResourceLoader.exists(path):
			continue
		var st: AudioStream = load(path)
		if st is AudioStreamOggVorbis:
			(st as AudioStreamOggVorbis).loop = n in ["map", "battle_drums", "battle_melody"]
		var pl := AudioStreamPlayer.new()
		pl.stream = st
		pl.volume_db = -80.0
		add_child(pl)
		_p[n] = pl
		_want[n] = 0.0
		_now[n] = 0.0


static func level() -> float:
	return clampf(float(Settings.get_value("music", 0.6)), 0.0, 1.0) * clampf(float(Settings.get_value("volume", 0.8)), 0.0, 1.0)


func play_map() -> void:
	mode = "map"
	_all_off()
	_start("map", 0.55)


func play_battle() -> void:
	if mode == "battle":
		return
	mode = "battle"
	_all_off()
	_start("battle_drums", 0.35)
	_start("battle_melody", 0.0)
	# obie pętle od zera, żeby szły równo
	for n in ["battle_drums", "battle_melody"]:
		if _p.has(n) and level() > 0.0:
			(_p[n] as AudioStreamPlayer).play()


## 0 = rozstawienie i cisza przed burzą, 1 = środek rzezi.
func set_intensity(k: float) -> void:
	if mode != "battle":
		return
	var c := clampf(k, 0.0, 1.0)
	_want["battle_drums"] = 0.3 + 0.4 * c
	_want["battle_melody"] = clampf((c - 0.2) / 0.6, 0.0, 1.0) * 0.6


func sting(won: bool) -> void:
	mode = "sting"
	_all_off()
	var n := "win" if won else "lose"
	if _p.has(n) and level() > 0.0:
		_want[n] = 0.8
		_now[n] = 0.8
		(_p[n] as AudioStreamPlayer).play()


func _all_off() -> void:
	for n in _want:
		_want[n] = 0.0


func _start(n: String, v: float) -> void:
	if not _p.has(n):
		return
	_want[n] = v
	if level() > 0.0 and not (_p[n] as AudioStreamPlayer).playing:
		(_p[n] as AudioStreamPlayer).play()


func _process(delta: float) -> void:
	var lv := level()
	for n in _p:
		var pl: AudioStreamPlayer = _p[n]
		_now[n] = move_toward(float(_now[n]), float(_want[n]), delta / FADE)
		var v := float(_now[n]) * lv
		if v <= 0.001:
			pl.volume_db = -80.0
			# wyciszone pętle nie zjadają baterii (melodia bitwy musi iść równo z bębnami)
			if pl.playing and (lv <= 0.0 or (float(_want[n]) <= 0.0 and not (mode == "battle" and n == "battle_melody"))):
				pl.stop()
			continue
		if not pl.playing and float(_want[n]) > 0.0 and not (n in ["win", "lose"]):
			pl.play()
		pl.volume_db = linear_to_db(v)

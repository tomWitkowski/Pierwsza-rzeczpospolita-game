class_name BattleAudio
extends Node
## Proste dźwięki bitwy generowane w kodzie (bez plików z zewnątrz): wystrzał,
## salwa, szczęk szabli, uderzenie, tętent szarży i okrzyk. Pula odtwarzaczy;
## głośność maleje z odległością od środka kadru.

const RATE := 22050

var listener := Vector2.ZERO
var volume_db := -4.0
var hear_distance := 45.0
var _sounds := {}           # nazwa -> [AudioStreamWAV]
var _players: Array = []
var _next := 0
var _rng := RandomNumberGenerator.new()
var _recent := {}           # nazwa -> czas od ostatniego odtworzenia


func setup(cfg: Dictionary, master_volume: float) -> void:
	_rng.seed = 1648
	volume_db = float(cfg.get("master_db", -4.0)) + linear_to_db(maxf(master_volume, 0.001))
	hear_distance = float(cfg.get("hear_distance", 45.0))
	for i in int(cfg.get("max_voices", 14)):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_sounds["shot"] = [_shot(0.55, 1.0), _shot(0.6, 0.85), _shot(0.5, 1.15)]
	_sounds["volley"] = [_shot(1.3, 0.7)]
	_sounds["clash"] = [_clash(2400.0), _clash(3100.0), _clash(2750.0)]
	_sounds["hit"] = [_thud(110.0), _thud(80.0)]
	_sounds["charge"] = [_gallop()]
	_sounds["shout"] = [_shout(220.0), _shout(180.0)]
	_sounds["death"] = [_shout(140.0, 0.45)]
	_sounds["thunder"] = [_thunder()]
	_sounds["wings"] = [_wings()]
	for n in ["parry", "whoosh", "slice", "cheer"]:
		var path := "res://assets/music/%s.ogg" % n
		if ResourceLoader.exists(path):
			_sounds[n] = [load(path)]


func _process(delta: float) -> void:
	for k in _recent:
		_recent[k] += delta


func play(name: String, at: Vector2, gain_db := 0.0) -> void:
	if not _sounds.has(name) or _players.is_empty() or volume_db < -60.0:
		return
	if _recent.get(name, 9.0) < 0.05:
		return
	_recent[name] = 0.0
	var d := at.distance_to(listener)
	if d > hear_distance:
		return
	var list: Array = _sounds[name]
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = list[_rng.randi() % list.size()]
	p.volume_db = volume_db + gain_db - 18.0 * (d / hear_distance)
	p.pitch_scale = _rng.randf_range(0.92, 1.08)
	p.play()


## Reakcja na zdarzenia symulacji z jednej klatki.
func on_events(events: Array) -> void:
	for e in events:
		match e.type:
			"shot":
				if e.get("volley", false):
					continue
				play("shot", e.from, -3.0 if not e.unit.is_hero else 0.0)
			"volley":
				play("volley", e.squad.center(), 2.0)
			"hit":
				var by = e.get("by")
				if by != null and not by.ranged or (by != null and by.is_hero):
					if by.is_hero:
						play("slice", e.unit.pos, 0.0)
					else:
						play("clash", e.unit.pos, -6.0 if not e.unit.is_hero else 0.0)
				if e.get("charge", false):
					play("hit", e.unit.pos)
			"swing":
				play("whoosh", e.unit.pos, -4.0)
			"trample":
				play("hit", e.unit.pos, 2.0)
			"parry", "blocked":
				play("parry", e.unit.pos, 2.0 if e.type == "parry" else -7.0)
			"fury", "streak":
				play("cheer", e.unit.pos, 3.0 if e.type == "fury" else -2.0)
			"rally":
				play("cheer", e.squad.center(), -3.0)
			"breath":
				play("thunder", e.unit.pos, 2.0)
			"charge":
				play("charge", e.unit.pos, 2.0)
				play("shout", e.unit.pos)
			"death":
				if _rng.randf() < 0.4:
					play("death", e.unit.pos, -8.0)
			"rout":
				play("shout", e.squad.center(), -4.0)


func _wav(data: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	return w


func _shot(length: float, tone: float) -> AudioStreamWAV:
	var n := int(RATE * length)
	var d := PackedFloat32Array()
	d.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := exp(-t * 9.0 / length) * minf(1.0, t * 400.0)
		var noise := _rng.randf_range(-1.0, 1.0)
		lp += (noise - lp) * 0.35 * tone
		lp2 += (lp - lp2) * 0.2
		var boom := sin(TAU * 55.0 * t * tone) * exp(-t * 14.0)
		d[i] = (lp * 0.9 + lp2 * 1.6 + boom * 0.8) * env
	return _wav(d)


func _clash(freq: float) -> AudioStreamWAV:
	var n := int(RATE * 0.32)
	var d := PackedFloat32Array()
	d.resize(n)
	for i in n:
		var t := float(i) / RATE
		var env := exp(-t * 18.0)
		var ring := sin(TAU * freq * t) * 0.5 + sin(TAU * freq * 1.47 * t) * 0.3 + sin(TAU * freq * 2.31 * t) * 0.2
		var click := _rng.randf_range(-1.0, 1.0) * exp(-t * 120.0)
		d[i] = (ring * env * 0.55 + click * 0.6)
	return _wav(d)


func _thud(freq: float) -> AudioStreamWAV:
	var n := int(RATE * 0.25)
	var d := PackedFloat32Array()
	d.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * 0.1
		d[i] = (sin(TAU * freq * t * (1.0 - t)) * 0.8 + lp * 1.5) * exp(-t * 16.0)
	return _wav(d)


func _gallop() -> AudioStreamWAV:
	var n := int(RATE * 1.6)
	var d := PackedFloat32Array()
	d.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var beat := fmod(t, 0.2)
		var hoof := exp(-beat * 60.0) + exp(-absf(beat - 0.07) * 70.0) * 0.6
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * 0.08
		var fade := minf(1.0, (1.6 - t) * 2.0)
		d[i] = (lp * 2.5 * hoof + sin(TAU * 70.0 * beat) * hoof * 0.5) * fade * 0.8
	return _wav(d)


func _shout(base: float, length := 0.8) -> AudioStreamWAV:
	var n := int(RATE * length)
	var d := PackedFloat32Array()
	d.resize(n)
	var ph := [0.0, 0.0, 0.0, 0.0]
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := minf(1.0, t * 12.0) * minf(1.0, (length - t) * 4.0)
		var s := 0.0
		# kilka głosów naraz, lekko rozstrojonych
		for v in 4:
			var f: float = base * (1.0 + v * 0.13) * (1.0 + 0.08 * sin(t * 5.0 + v))
			ph[v] += f / RATE
			s += (fmod(ph[v], 1.0) * 2.0 - 1.0) * 0.25
		lp += (s - lp) * 0.18
		d[i] = lp * env * 0.9
	return _wav(d)


## Grzmot kopyt wielu koni: niski, narastający pomruk z szumem.
func _thunder() -> AudioStreamWAV:
	var n := int(RATE * 2.2)
	var d := PackedFloat32Array()
	d.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := minf(1.0, t * 3.0) * minf(1.0, (2.2 - t) * 1.5)
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * 0.03
		var beat := 0.5 + 0.5 * sin(TAU * 7.0 * t)
		d[i] = (lp * 3.2 * (0.5 + beat) + sin(TAU * 48.0 * t) * 0.35 * beat) * env * 0.8
	return _wav(d)


## Szum skrzydeł husarii: szybko drżący, wysoki szum (pióra na wietrze).
func _wings() -> AudioStreamWAV:
	var n := int(RATE * 1.8)
	var d := PackedFloat32Array()
	d.resize(n)
	var lp := 0.0
	var hp := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := minf(1.0, t * 5.0) * minf(1.0, (1.8 - t) * 2.5)
		var x := _rng.randf_range(-1.0, 1.0)
		lp += (x - lp) * 0.35
		hp = lp - hp * 0.0
		var flutter := 0.55 + 0.45 * sin(TAU * 23.0 * t + sin(t * 9.0))
		d[i] = (x - lp * 0.6) * flutter * env * 0.45
	return _wav(d)

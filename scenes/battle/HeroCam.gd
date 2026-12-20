class_name HeroCam
extends RefCounted
## Kamera zza ramienia bohatera (tryb "third"): nisko, za plecami, z widocznym
## horyzontem. Lewa gałka porusza bohatera względem kierunku kamery, przeciąganie
## po prawej stronie obraca kamerę (odchylenie i pochylenie) i jednocześnie celuje.
## Kamera omija teren (wzgórza) i mury, ma wstrząs, poszerzenie kąta widzenia
## w galopie, zbliżenie przy celowaniu i krótkie "zatrzymanie" czasu po zabiciu.
## Kąty w konwencji symulacji: przód = Vector2(sin yaw, cos yaw) w płaszczyźnie (x, z).
## Funkcje statyczne są czystą matematyką (testy w tests/unit/test_hero_cam.gd).
## Liczby z data/battle.json, klucz "third_person".

var cfg: Dictionary = {}
var yaw := 0.0                  # kierunek patrzenia (i celowania) w poziomie
var pitch := 0.0                # + w górę; 0 = patrzysz przed siebie, lekko w dół
var dist := 3.6                 # bieżąca odległość kamery od punktu za ramieniem
var fov := 62.0
var aiming := false             # trzymany przycisk strzału: zbliżenie, węższy rozrzut
var shake := 0.0
var cam_pos := Vector3.ZERO     # ostatnia pozycja kamery (do celowania)
var look := Vector3.FORWARD     # ostatni kierunek patrzenia kamery
var _pivot := Vector3.ZERO
var _inited := false
var _hitstop := 0.0
var _look_idle := 0.0
var _time := 0.0


func _init(p_cfg: Dictionary = {}) -> void:
	cfg = p_cfg
	dist = float(cfg.get("dist", 3.6))
	fov = float(cfg.get("fov", 62.0))


# --- czysta matematyka ---

## Wektor "przód" dla kąta yaw (konwencja symulacji).
static func forward(p_yaw: float) -> Vector2:
	return Vector2(sin(p_yaw), cos(p_yaw))


## Wektor "w prawo" na ekranie dla kamery patrzącej w kierunku yaw.
static func right_of(p_yaw: float) -> Vector2:
	return Vector2(-cos(p_yaw), sin(p_yaw))


## Gałka (x w prawo, y w dół ekranu) -> kierunek ruchu w świecie względem kamery.
## Długość zachowana (najwyżej 1), więc mały wychył nadal znaczy stęp.
static func stick_to_world(stick: Vector2, p_yaw: float) -> Vector2:
	var s := stick.limit_length(1.0)
	return forward(p_yaw) * -s.y + right_of(p_yaw) * s.x


## Przeciągnięcie palcem (piksele) -> nowe [yaw, pitch]. Palec w prawo obraca
## kamerę w prawo, w górę podnosi wzrok. Pochylenie ograniczone, yaw w (-PI, PI].
static func apply_look(p_yaw: float, p_pitch: float, drag: Vector2, sens: float, pmin: float, pmax: float) -> Vector2:
	var y := wrapf(p_yaw - drag.x * sens, -PI, PI)
	var p := clampf(p_pitch - drag.y * sens, pmin, pmax)
	return Vector2(y, p)


## Kierunek patrzenia w 3D (świat: x, wysokość, z).
static func look_dir(p_yaw: float, p_pitch: float) -> Vector3:
	return Vector3(sin(p_yaw) * cos(p_pitch), sin(p_pitch), cos(p_yaw) * cos(p_pitch))


## Jaka część odcinka pivot -> kamera jest wolna od terenu (0..1).
## height_fn: Callable(Vector2) -> float, wysokość gruntu.
static func terrain_clear(pivot: Vector3, cam: Vector3, height_fn: Callable, clearance: float, samples := 6) -> float:
	for i in range(1, samples + 1):
		var t := float(i) / samples
		var p := pivot.lerp(cam, t)
		if float(height_fn.call(Vector2(p.x, p.z))) + clearance > p.y:
			return maxf(0.0, (float(i) - 1.0) / samples)
	return 1.0


## Jaka część odcinka pivot -> kamera jest wolna od murów (0..1). Mur zasłania,
## gdy jego wierzch (grunt + wysokość) jest nad linią kamery w miejscu przecięcia.
static func wall_clear(pivot: Vector3, cam: Vector3, walls: Array, height_fn: Callable, margin := 0.35) -> float:
	var a := Vector2(pivot.x, pivot.z)
	var b := Vector2(cam.x, cam.z)
	var seg := b - a
	var len := seg.length()
	if len < 0.01:
		return 1.0
	var best := 1.0
	for w in walls:
		var hit = Geometry2D.segment_intersects_segment(a, b, w.a, w.b)
		if hit == null:
			continue
		var t: float = (hit as Vector2).distance_to(a) / len
		var line_y := lerpf(pivot.y, cam.y, t)
		var top := float(height_fn.call(hit)) + float(w.get("height", 2.0))
		if top + 0.2 > line_y:
			best = minf(best, maxf(0.0, t - margin / len))
	return best


## Punkt celowania: promień ze środka ekranu, w odległości aim_range za ramieniem.
## Zwraca { dir: Vector2 (jednostkowy, świat), pitch: float (+ w górę) } dla strzału
## z punktu muzzle (lufa przy bohaterze).
static func aim_from_ray(p_cam: Vector3, p_look: Vector3, muzzle: Vector3, aim_range: float) -> Dictionary:
	var p := p_cam + p_look.normalized() * aim_range
	var d := p - muzzle
	var flat := Vector2(d.x, d.z)
	if flat.length() < 0.001:
		flat = Vector2(p_look.x, p_look.z)
	return { "dir": flat.normalized(), "pitch": atan2(d.y, maxf(flat.length(), 0.001)) }


## Promień rozrzutu (rad) w pikselach dla kąta widzenia fov (stopnie, pionowy).
static func spread_px(spread: float, fov_deg: float, screen_h: float) -> float:
	return tan(clampf(spread, 0.0, 1.2)) / tan(deg_to_rad(fov_deg) * 0.5) * screen_h * 0.5


## Kąt widzenia: bazowy + kopnięcie w galopie (speed_k 0..1+) - zbliżenie przy celowaniu.
static func target_fov(base: float, kick: float, speed_k: float, aim_zoom: float, p_aiming: bool) -> float:
	var g := clampf((speed_k - 0.6) / 0.4, 0.0, 1.0)
	return base + kick * g - (aim_zoom if p_aiming else 0.0)


## Wróg najbliżej promienia celowania (do podświetlenia celownika); null gdy brak.
static func ray_pick(p_cam: Vector3, p_look: Vector3, units: Array, side: int, max_range: float, height_fn: Callable, tol := 0.9) -> Variant:
	var best = null
	var bd := max_range
	var l := p_look.normalized()
	var l2 := Vector2(l.x, l.z).normalized()
	var o2 := Vector2(p_cam.x, p_cam.z)
	for u in units:
		if u.side == side or not u.alive():
			continue
		# wstępne sito w 2D (bez liczenia wysokości terenu)
		var r2: Vector2 = u.pos - o2
		var t2 := r2.dot(l2)
		if t2 < 0.5 or t2 > bd or absf(r2.cross(l2)) > tol + 1.0:
			continue
		var c := Vector3(u.pos.x, float(height_fn.call(u.pos)) + (1.6 if u.mounted else 1.1), u.pos.y)
		var rel := c - p_cam
		var t := rel.dot(l)
		if t < 1.0 or t > bd:
			continue
		if (rel - l * t).length() < tol + (0.4 if u.mounted else 0.0):
			bd = t
			best = u
	return best


# --- stan i ruch kamery ---

## Wejście w tryb: kamera za plecami bohatera.
func enter(hero_facing: float) -> void:
	yaw = hero_facing
	pitch = float(cfg.get("pitch_start", 0.0))
	_inited = false
	aiming = false


## Przeciągnięcie palca (piksele); mult z ustawień (czułość).
func look_by(drag: Vector2, mult: float) -> void:
	var sens := float(cfg.get("sens", 0.0055)) * mult * (float(cfg.get("aim_sens_mult", 0.6)) if aiming else 1.0)
	var r := apply_look(yaw, pitch, drag, sens, float(cfg.get("pitch_min", -0.5)), float(cfg.get("pitch_max", 0.5)))
	yaw = r.x
	pitch = r.y
	_look_idle = 0.0


## Zabicie wroga przez bohatera: krótkie zatrzymanie czasu (≤ 0.08 s rzeczywistych).
func on_kill() -> void:
	_hitstop = minf(float(cfg.get("hitstop_s", 0.06)), 0.08)
	shake = maxf(shake, float(cfg.get("kill_shake", 0.25)))


## Mnożnik czasu symulacji (hit-stop); działa razem ze spowolnieniem BattleTiming.
func time_mult() -> float:
	return float(cfg.get("hitstop_scale", 0.08)) if _hitstop > 0.0 else 1.0


## Ustawia kamerę. hero_pos3: stopy bohatera w świecie; vel/speed: prędkość
## bohatera i jego bazowa; stick: gałka (do łagodnego dociągania kamery).
func update(delta: float, camera: Camera3D, hero_pos3: Vector3, hero_facing: float, speed_k: float,
		height_fn: Callable, walls: Array, stick: Vector2, charging: bool) -> void:
	_time += delta
	_hitstop = maxf(0.0, _hitstop - delta)
	_look_idle += delta
	# łagodne dociąganie za bohaterem, gdy gracz nie rusza kamerą i jedzie prosto przed siebie
	var align := float(cfg.get("auto_align", 0.6))
	if align > 0.0 and _look_idle > float(cfg.get("auto_align_after", 1.5)) and stick.y < -0.5 and absf(stick.x) < 0.35:
		yaw = rotate_toward(yaw, hero_facing, align * delta)
	var f := forward(yaw)
	var r := right_of(yaw)
	var want_pivot := hero_pos3 + Vector3(0, float(cfg.get("height", 2.35)), 0) + Vector3(r.x, 0, r.y) * float(cfg.get("shoulder", 0.55)) * (float(cfg.get("aim_shoulder_mult", 1.5)) if aiming else 1.0)
	if not _inited:
		_pivot = want_pivot
		_inited = true
	var k := 1.0 - exp(-float(cfg.get("follow", 14.0)) * delta)
	_pivot = _pivot.lerp(want_pivot, k)
	var cam_pitch := pitch - float(cfg.get("look_down", 0.14))
	look = look_dir(yaw, cam_pitch)
	var want_dist := float(cfg.get("dist", 3.6)) * (float(cfg.get("aim_dist_mult", 0.8)) if aiming else 1.0)
	var full := _pivot - look * want_dist
	var clr := float(cfg.get("clearance", 0.45))
	var free := minf(terrain_clear(_pivot, full, height_fn, clr), wall_clear(_pivot, full, walls, height_fn))
	var d := maxf(want_dist * free, float(cfg.get("min_dist", 1.2)))
	# do środka szybko (żeby nie wejść w zbocze), na zewnątrz powoli
	dist = lerpf(dist, d, clampf(delta * (25.0 if d < dist else 4.0), 0.0, 1.0))
	var pos := _pivot - look * dist
	var ground := float(height_fn.call(Vector2(pos.x, pos.z)))
	pos.y = maxf(pos.y, ground + clr)
	# wstrząs: szum zamiast losu, żeby nie mrugało
	shake = maxf(0.0, shake - delta * 1.6)
	var jit := Vector3.ZERO
	if shake > 0.0:
		var m := shake * float(cfg.get("shake_mult", 0.35))
		jit = Vector3(sin(_time * 53.0), sin(_time * 61.0 + 1.3), 0) * m * 0.4
	cam_pos = pos
	camera.look_at_from_position(pos + jit, pos + look * 10.0 + jit * 0.5, Vector3.UP)
	var kick := float(cfg.get("fov_kick", 9.0)) * (float(cfg.get("charge_kick_mult", 1.4)) if charging else 1.0)
	var tf := target_fov(float(cfg.get("fov", 62.0)), kick, speed_k, float(cfg.get("aim_zoom", 14.0)), aiming)
	fov = lerpf(fov, tf, clampf(delta * 6.0, 0.0, 1.0))
	camera.fov = fov

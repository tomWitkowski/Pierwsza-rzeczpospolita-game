class_name UnitLod
extends RefCounted
## Czysta logika poziomów szczegółowości postaci w bitwie (bez scen, do testów).
## Każda jednostka ma dwie siatki: bliską i dalszą. Wybór dystansem z histerezą,
## przejście płynne (rozpuszczanie rastrem Bayera w shaderze, ok. 0,3 s), a jednostki
## spoza widoku (z zapasem) w ogóle nie są rysowane. To oprawa graficzna, nie balans.

## Do tej odległości (m od kamery) rysujemy siatkę bliską.
const NEAR_DIST := 40.0
## Histereza: na dalszą siatkę przechodzimy dopiero za NEAR_DIST + HYSTERESIS.
const HYSTERESIS := 3.0
## Czas przenikania siatek (s).
const FADE_TIME := 0.3
## Zapas ekranu: jednostki do 25% poza krawędzią widoku są jeszcze rysowane.
const VIEW_MARGIN := 1.25
## Promień zapasu wokół jednostki (m): lanca, chorągiew, skrzydła.
const UNIT_RADIUS := 3.0
## Zakres kąta ramienia z bronią zapisywany w danych instancji (rad, symetrycznie).
const ANG_RANGE := 3.0


## Zasięg siatki bliskiej zależny od liczby żołnierzy: mała potyczka – szczegółowe postacie
## daleko, wielka bitwa – szczegół tylko blisko kamery. cfg: ref_units, near_base, min, max.
static func near_for_count(n: int, cfg: Dictionary) -> float:
	var base := float(cfg.get("near_base", NEAR_DIST))
	var ref := float(cfg.get("ref_units", 120.0))
	return clampf(base * sqrt(ref / maxf(float(n), 1.0)), float(cfg.get("min", 22.0)), float(cfg.get("max", 140.0)))


## Czy jednostka ma być w siatce bliskiej? Z histerezą: bliska zostaje bliską
## aż do near_dist + hyst, daleka wraca do bliskiej dopiero poniżej near_dist.
static func wants_near(dist: float, was_near: bool, near_dist := NEAR_DIST, hyst := HYSTERESIS) -> bool:
	return dist < near_dist + (hyst if was_near else 0.0)


## Krok przenikania: f = udział siatki bliskiej (0..1), dąży do 1 albo 0.
static func step_fade(f: float, near: bool, dt: float, fade_time := FADE_TIME) -> float:
	var target := 1.0 if near else 0.0
	var step := dt / maxf(fade_time, 0.001)
	return move_toward(f, target, step)


## Pokrycie (0..1) siatki: bliska rysuje ułamek f pikseli, daleka dopełnienie.
static func cover(f: float, far: bool) -> float:
	return 1.0 - f if far else f


## Czy punkt (w układzie kamery, przód = -Z) jest w widoku powiększonym o zapas.
static func in_view(local: Vector3, tan_half_h: float, aspect: float, margin := VIEW_MARGIN,
		radius := UNIT_RADIUS, far_plane := 500.0) -> bool:
	var depth := -local.z
	if depth < -radius or depth > far_plane + radius:
		return false
	var d := maxf(depth, 0.0)
	var hh := d * tan_half_h * margin + radius
	var hw := d * tan_half_h * aspect * margin + radius
	return absf(local.x) <= hw and absf(local.y) <= hh


## Zakres odchylenia ramienia z bronią zapisywany w danych instancji (rad, symetrycznie).
const SIDE_RANGE := 0.7
## Pokrycie przenikania ma tyle stopni (wzór Bayera 4x4 daje 16 poziomów).
const COVER_STEPS := 16


## Dane instancji dla shadera. Każdy kanał to liczba całkowita < 2048, więc jest
## dokładna nawet jako float16 (część sterowników trzyma dane MultiMesh w połówkach):
##   x = faza kroku (rad, zawinięta do 0..2π)
##   y = kąt ramienia (7 bitów, -3..3 rad) * 16 + odchylenie (4 bity, -0.7..0.7)
##   z = amplituda chodu (5 bitów) * 64 + błysk trafienia (6 bitów)
##   w = maść * 64 + 32 * (siatka daleka) + pokrycie (0..16)
static func custom(phase: float, amp: float, flash: float, ang: float, side: float, coat: int, cov: float, far: bool) -> Color:
	var a := int(clampf((ang + ANG_RANGE) / (2.0 * ANG_RANGE), 0.0, 1.0) * 126.0 + 0.5)
	var s := int(clampf((side + SIDE_RANGE) / (2.0 * SIDE_RANGE), 0.0, 1.0) * 15.0 + 0.5)
	var am := int(clampf(amp, 0.0, 1.0) * 31.0 + 0.5)
	var fl := int(clampf(flash, 0.0, 1.0) * 63.0 + 0.5)
	var cv := int(clampf(cov, 0.0, 1.0) * float(COVER_STEPS) + 0.5)
	return Color(fposmod(phase, TAU), float(a * 16 + s), float(am * 64 + fl), float(coat * 64 + (32 if far else 0) + cv))


## Odwrotność custom(): [faza, amp, błysk, kąt, odchylenie, maść, daleka, pokrycie] (do testów).
static func decode(c: Color) -> Array:
	var yi := int(c.g)
	var zi := int(c.b)
	var wi := int(c.a)
	var coat := wi / 64
	var rest := wi - coat * 64
	var far := rest >= 32
	var cv := rest - (32 if far else 0)
	return [c.r, float(zi / 64) / 31.0, float(zi % 64) / 63.0, float(yi / 16) / 126.0 * 2.0 * ANG_RANGE - ANG_RANGE,
		float(yi % 16) / 15.0 * 2.0 * SIDE_RANGE - SIDE_RANGE, coat, far, float(cv) / float(COVER_STEPS)]


## Liczba trójkątów siatki (do szacunków wydajności).
static func triangles(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var idx = arrays[Mesh.ARRAY_INDEX]
		if idx is PackedInt32Array and idx.size() > 0:
			n += idx.size() / 3
		else:
			n += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n

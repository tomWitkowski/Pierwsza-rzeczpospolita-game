class_name BattleTiming
extends RefCounted
## Czysta logika czasu bitwy: podział klatki na kroki symulacji (prędkość gry
## niezależna od FPS), spowolnienie przy rozkazach z limitem czasu, wykrywanie
## słabego telefonu oraz decyzja "palec przesunął się = przewijanie, nie klik".


## Plan kroków symulacji na jedną klatkę. Czas gry = rzeczywisty * scale, dzielony
## na równe kroki <= max_step (do max_substeps). Klatki dłuższe niż max_frame
## (zawieszenie, pauza aplikacji) są obcinane, żeby gra nie "przeskakiwała".
## Zwraca { steps: int, dt: float }; steps * dt to czas gry do przeliczenia.
static func plan(delta: float, scale: float, max_step: float, max_substeps: int, max_frame: float) -> Dictionary:
	var total := minf(maxf(delta, 0.0), max_frame) * scale
	total = minf(total, max_step * max_substeps)
	if total <= 0.0:
		return { "steps": 0, "dt": 0.0 }
	var n := clampi(ceili(total / max_step - 0.0001), 1, max_substeps)
	return { "steps": n, "dt": total / n }


## Mnożnik czasu: spowolnienie tylko, gdy ustawienie włączone i zostało czasu.
static func slow_scale(enabled: bool, slow_left: float, slow_factor: float) -> float:
	return slow_factor if (enabled and slow_left > 0.0) else 1.0


## Ile rzeczywistych sekund spowolnienia zostało po klatce.
static func tick_slow(slow_left: float, real_delta: float) -> float:
	return maxf(0.0, slow_left - maxf(real_delta, 0.0))


## Nowy zapas spowolnienia po zmianie zaznaczenia: zaznaczenie uzbraja (limit),
## odznaczenie lub rozkaz kończy.
static func slow_after_selection(prev_left: float, selected_count: int, enabled: bool, max_s: float) -> float:
	if selected_count <= 0 or not enabled:
		return 0.0
	return max_s


## Średnie FPS z próbek czasu klatek (sekundy).
static func avg_fps(samples: Array) -> float:
	if samples.is_empty():
		return 60.0
	var s := 0.0
	for d in samples:
		s += float(d)
	return samples.size() / maxf(s, 0.0001)


## Czy po pierwszych check_s sekundach bitwy FPS są za niskie (jednorazowa podpowiedź).
static func low_fps_detected(elapsed: float, samples: Array, check_s: float, threshold: float) -> bool:
	return elapsed >= check_s and samples.size() >= 30 and avg_fps(samples) < threshold


## Czy ruch palca (px) od dotknięcia anuluje kliknięcie (to przewijanie).
static func drag_cancels_press(moved_px: float, threshold_px: float) -> bool:
	return moved_px > threshold_px

extends GutTest
## Testy czystej logiki UX: krokowanie symulacji niezależne od FPS, spowolnienie
## z limitem czasu, wykrywanie słabego FPS, anulowanie kliknięcia przy przeciąganiu.

const STEP := 0.05
const SUB := 4
const MAXF := 0.2


func _total(fps: float, seconds: float, scale := 1.0) -> float:
	var sim := 0.0
	var t := 0.0
	var d := 1.0 / fps
	while t < seconds:
		var p := BattleTiming.plan(d, scale, STEP, SUB, MAXF)
		sim += float(p.steps) * float(p.dt)
		t += d
	return sim


func test_sim_time_matches_real_time_at_any_fps() -> void:
	for fps in [120.0, 60.0, 30.0, 20.0, 12.0, 8.0]:
		assert_almost_eq(_total(fps, 10.0), 10.0, 0.25, "fps %s" % fps)


func test_steps_never_exceed_cap_and_dt_bounded() -> void:
	for d in [0.001, 0.016, 0.05, 0.1, 0.2, 0.5, 3.0]:
		var p := BattleTiming.plan(d, 1.0, STEP, SUB, MAXF)
		assert_true(int(p.steps) <= SUB)
		assert_true(float(p.dt) <= STEP + 0.0001)


func test_long_hitch_is_dropped_not_replayed() -> void:
	var p := BattleTiming.plan(5.0, 1.0, STEP, SUB, MAXF)
	assert_almost_eq(float(p.steps) * float(p.dt), 0.2, 0.001)


func test_zero_delta_no_steps() -> void:
	assert_eq(int(BattleTiming.plan(0.0, 1.0, STEP, SUB, MAXF).steps), 0)


func test_slowmo_scales_game_time() -> void:
	assert_almost_eq(_total(60.0, 10.0, 0.5), 5.0, 0.2)


func test_slow_scale_and_timeout() -> void:
	assert_eq(BattleTiming.slow_scale(true, 2.0, 0.5), 0.5)
	assert_eq(BattleTiming.slow_scale(true, 0.0, 0.5), 1.0)
	assert_eq(BattleTiming.slow_scale(false, 2.0, 0.5), 1.0)
	var left := 4.0
	var real := 0.0
	while BattleTiming.slow_scale(true, left, 0.5) < 1.0:
		left = BattleTiming.tick_slow(left, 1.0 / 60.0)
		real += 1.0 / 60.0
		assert_true(real < 10.0)
	assert_almost_eq(real, 4.0, 0.05)


func test_slow_after_selection() -> void:
	assert_eq(BattleTiming.slow_after_selection(0.0, 1, true, 4.0), 4.0)
	assert_eq(BattleTiming.slow_after_selection(3.0, 0, true, 4.0), 0.0)   # odznaczenie / rozkaz
	assert_eq(BattleTiming.slow_after_selection(0.0, 2, false, 4.0), 0.0)  # wyłączone w ustawieniach


func test_low_fps_detection() -> void:
	var slow := []
	var fast := []
	for i in 200:
		slow.append(1.0 / 15.0)
		fast.append(1.0 / 60.0)
	assert_true(BattleTiming.low_fps_detected(5.0, slow, 5.0, 25.0))
	assert_false(BattleTiming.low_fps_detected(5.0, fast, 5.0, 25.0))
	assert_false(BattleTiming.low_fps_detected(2.0, slow, 5.0, 25.0), "za wcześnie")
	assert_almost_eq(BattleTiming.avg_fps(slow), 15.0, 0.01)


func test_drag_cancels_press() -> void:
	assert_false(BattleTiming.drag_cancels_press(6.0, 14.0))
	assert_true(BattleTiming.drag_cancels_press(20.0, 14.0))

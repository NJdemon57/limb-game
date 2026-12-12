extends TestCase

func test_starts_full() -> void:
	var s := Stamina.new()
	assert_near(s.value, 100.0)
	assert_true(s.can_use())

func test_running_empties_in_about_5s() -> void:
	var s := Stamina.new()
	for i in 240: s.drain(Stamina.RUN_DRAIN / 60.0); s.tick(1.0 / 60.0)  # 4 s
	assert_false(s.exhausted, "still going at 4 s")
	for i in 70: s.drain(Stamina.RUN_DRAIN / 60.0); s.tick(1.0 / 60.0)
	assert_true(s.exhausted, "out of breath by ~5 s")
	assert_near(s.value, 0.0)

func test_exhausted_until_30() -> void:
	var s := Stamina.new()
	s.drain(200.0)
	assert_true(s.exhausted)
	assert_false(s.can_use())
	for i in 60 + 110: s.tick(1.0 / 60.0)  # 1 s wait + ~1.83 s refill = 27.5
	assert_false(s.can_use(), "%f" % s.value)
	for i in 20: s.tick(1.0 / 60.0)
	assert_true(s.can_use(), "%f" % s.value)

func test_refill_waits_one_second() -> void:
	var s := Stamina.new()
	s.drain(50.0)
	for i in 55: s.tick(1.0 / 60.0)
	assert_near(s.value, 50.0)
	for i in 65: s.tick(1.0 / 60.0)
	assert_true(s.value > 50.0)

func test_refills_to_full_and_stops() -> void:
	var s := Stamina.new()
	s.drain(200.0)
	for i in 60 * 9: s.tick(1.0 / 60.0)
	assert_near(s.value, 100.0)

func test_eight_hops_empty_it() -> void:
	var s := Stamina.new()
	var hops := 0
	while s.can_use() and hops < 20:
		s.spend(Stamina.HOP_COST)
		hops += 1
	assert_eq(hops, 8)
	assert_true(s.exhausted)

func test_reset_refills() -> void:
	var s := Stamina.new()
	s.drain(200.0)
	s.reset()
	assert_near(s.value, 100.0)
	assert_false(s.exhausted)

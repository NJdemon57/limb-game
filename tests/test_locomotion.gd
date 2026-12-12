extends TestCase

func test_mode_for() -> void:
	assert_eq(Locomotion.mode_for(2, 2), Locomotion.Mode.WALK)
	assert_eq(Locomotion.mode_for(1, 0), Locomotion.Mode.HOP)
	assert_eq(Locomotion.mode_for(0, 1), Locomotion.Mode.CRAWL)
	assert_eq(Locomotion.mode_for(0, 0), Locomotion.Mode.WRIGGLE)

func test_profiles_slow_down() -> void:
	var s := []
	for m in [Locomotion.Mode.WALK, Locomotion.Mode.HOP, Locomotion.Mode.CRAWL, Locomotion.Mode.WRIGGLE]:
		s.append(Locomotion.profile(m).speed)
	assert_true(s[0] > s[1] and s[1] > s[2] and s[2] > s[3] and s[3] > 0.0, str(s))

func test_only_legs_jump() -> void:
	assert_true(Locomotion.profile(Locomotion.Mode.WALK).jump_velocity > Locomotion.profile(Locomotion.Mode.HOP).jump_velocity)
	assert_eq(Locomotion.profile(Locomotion.Mode.CRAWL).jump_velocity, 0.0)
	assert_true(Locomotion.profile(Locomotion.Mode.HOP).hop_interval > 0.0)

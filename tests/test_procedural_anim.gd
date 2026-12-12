extends TestCase

const DT := 1.0 / 60.0
const ALL := {"head": true, "torso": true, "arm_l": true, "arm_r": true, "leg_l": true, "leg_r": true}

func _run(a: ProceduralAnim, seconds: float, mode: int, speed: float, has := ALL) -> Dictionary:
	var pose := {}
	for i in int(seconds * 60):
		pose = a.update(DT, mode, speed, true, has)
	return pose

func test_idle_pose_is_still() -> void:
	var a := ProceduralAnim.new()
	_run(a, 1.0, Locomotion.Mode.WALK, 5.0)
	var pose := _run(a, 1.0, Locomotion.Mode.WALK, 0.0)
	assert_near(pose.leg_l.x, 0.0, 0.05)
	assert_near(pose.leg_r.x, 0.0, 0.05)

func test_walk_legs_opposite() -> void:
	var a := ProceduralAnim.new()
	var pose := _run(a, 1.13, Locomotion.Mode.WALK, 5.0)
	assert_true(absf(pose.leg_l.x) > 0.1, "legs actually swing: %f" % pose.leg_l.x)
	assert_near(pose.leg_l.x, -pose.leg_r.x, 0.05)

func test_phase_advances_with_speed() -> void:
	var slow := ProceduralAnim.new(); _run(slow, 1.0, Locomotion.Mode.WALK, 1.0)
	var fast := ProceduralAnim.new(); _run(fast, 1.0, Locomotion.Mode.WALK, 5.0)
	assert_true(fast.phase > slow.phase * 2.0, "%f vs %f" % [fast.phase, slow.phase])

func test_hop_leans_to_missing_side() -> void:
	var has := ALL.duplicate(); has.leg_r = false
	var pose := _run(ProceduralAnim.new(), 1.0, Locomotion.Mode.HOP, 2.0, has)
	assert_true(pose.torso.z < -0.1, "leans right: %f" % pose.torso.z)
	has = ALL.duplicate(); has.leg_l = false
	pose = _run(ProceduralAnim.new(), 1.0, Locomotion.Mode.HOP, 2.0, has)
	assert_true(pose.torso.z > 0.1, "leans left: %f" % pose.torso.z)

func test_crawl_body_is_low() -> void:
	var has := ALL.duplicate(); has.leg_l = false; has.leg_r = false
	var pose := _run(ProceduralAnim.new(), 1.5, Locomotion.Mode.CRAWL, 1.0, has)
	assert_true(pose.root_offset.y < -0.4, str(pose.root_offset))
	assert_true(pose.torso.x < -1.0, str(pose.torso))

func test_crawl_arms_alternate() -> void:
	var has := ALL.duplicate(); has.leg_l = false; has.leg_r = false
	var a := ProceduralAnim.new()
	var p1 := _run(a, 1.5, Locomotion.Mode.CRAWL, 1.2, has)
	var seen := 0.0
	for i in 120:
		var p := a.update(DT, Locomotion.Mode.CRAWL, 1.2, true, has)
		seen = maxf(seen, absf(p.arm_l.x - p.arm_r.x))
	assert_true(seen > 0.4, "arms out of phase: %f" % seen)

func test_wriggle_rolls() -> void:
	var has := {"head": true, "torso": true, "arm_l": false, "arm_r": false, "leg_l": false, "leg_r": false}
	var a := ProceduralAnim.new()
	_run(a, 1.0, Locomotion.Mode.WRIGGLE, 0.5, has)
	var lo := 9.0; var hi := -9.0
	for i in 240:
		var p := a.update(DT, Locomotion.Mode.WRIGGLE, 0.5, true, has)
		lo = minf(lo, p.torso.z); hi = maxf(hi, p.torso.z)
	assert_true(hi - lo > 0.4, "roll range %f" % (hi - lo))

func test_missing_limbs_not_in_pose() -> void:
	var has := ALL.duplicate(); has.arm_l = false
	var pose := _run(ProceduralAnim.new(), 0.5, Locomotion.Mode.WALK, 5.0, has)
	assert_false(pose.has("arm_l"))
	assert_true(pose.has("arm_r"))

func test_pose_is_smooth() -> void:
	var a := ProceduralAnim.new()
	var last := _run(a, 1.0, Locomotion.Mode.WALK, 5.0)
	var has := ALL.duplicate(); has.leg_l = false; has.leg_r = false
	for i in 120:
		var p := a.update(DT, Locomotion.Mode.CRAWL, 1.0, true, has)
		for k in ["torso", "arm_l", "arm_r", "head"]:
			var d: Vector3 = p[k] - last[k]
			assert_true(d.abs()[d.abs().max_axis_index()] < 0.3, "jump in %s at frame %d: %s" % [k, i, d])
		last = p

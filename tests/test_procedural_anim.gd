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

# --- knees and elbows ---

## Samples a steady walk/run: returns [pose, thigh swing speed] per frame for leg_l.
func _cycle(running: bool, speed := 5.0) -> Array:
	var a := ProceduralAnim.new()
	for i in 60: a.update(DT, Locomotion.Mode.WALK, speed, true, ALL, 0.8, running)
	var out := []
	var last := 0.0
	for i in 120:
		var p := a.update(DT, Locomotion.Mode.WALK, speed, true, ALL, 0.8, running)
		out.append([p, (p.leg_l.x - last) / DT])
		last = p.leg_l.x
	return out

func test_walk_knee_bends_on_forward_swing() -> void:
	var most := 0.0
	var stance := 0.0
	var n := 0
	for f in _cycle(false):
		var p: Dictionary = f[0]
		if f[1] > 0.5: most = minf(most, p.knee_l.x)  # thigh swinging forward
		if f[1] < -0.5:  # thigh swinging back: the leg carries the weight
			stance += p.knee_l.x
			n += 1
	assert_true(most < -0.6, "knee lifts the foot on the forward swing: %f" % most)
	assert_true(stance / n > -0.25, "carrying weight: knee near straight on average, got %f" % (stance / n))

func test_knees_never_bend_forward() -> void:
	for f in _cycle(true):
		assert_true(f[0].knee_l.x <= 0.0 and f[0].knee_r.x <= 0.0, "knee forward: %s" % f[0].knee_l)

func test_run_bends_more_than_walk() -> void:
	var walk := 0.0
	var run := 0.0
	for f in _cycle(false): walk = minf(walk, f[0].knee_l.x)
	for f in _cycle(true, 8.0): run = minf(run, f[0].knee_l.x)
	assert_true(run < walk - 0.2, "run %f vs walk %f" % [run, walk])

func test_elbows_bent_walking() -> void:
	for f in _cycle(false):
		assert_true(f[0].elbow_l.x > 0.1 and f[0].elbow_l.x < 1.0, "elbow %f" % f[0].elbow_l.x)

func test_run_elbows_near_right_angle() -> void:
	var lo := 9.0
	for f in _cycle(true, 8.0): lo = minf(lo, f[0].elbow_r.x)
	assert_true(lo > 1.0, "running elbows stay bent: %f" % lo)

func test_standing_knees_soft() -> void:
	var a := ProceduralAnim.new()
	var p := _run(a, 2.0, Locomotion.Mode.WALK, 0.0)
	assert_true(p.knee_l.x < -0.02 and p.knee_l.x > -0.25, "soft knee: %f" % p.knee_l.x)

func test_airborne_knees_tucked() -> void:
	var a := ProceduralAnim.new()
	var p := {}
	for i in 60: p = a.update(DT, Locomotion.Mode.WALK, 3.0, false, ALL)
	assert_true(p.knee_l.x < -0.6 and p.knee_r.x < -0.6, "tucked: %f %f" % [p.knee_l.x, p.knee_r.x])

func test_joint_keys_skip_missing_limbs() -> void:
	var has := ALL.duplicate(); has.leg_r = false; has.arm_l = false
	var pose := _run(ProceduralAnim.new(), 0.5, Locomotion.Mode.HOP, 2.0, has)
	assert_false(pose.has("knee_r"))
	assert_false(pose.has("elbow_l"))
	assert_true(pose.has("knee_l"))

func test_hop_knee_flexes_on_ground() -> void:
	var has := ALL.duplicate(); has.leg_r = false
	var a := ProceduralAnim.new()
	var lo := 0.0
	for i in 120: lo = minf(lo, a.update(DT, Locomotion.Mode.HOP, 2.0, true, has).knee_l.x)
	assert_true(lo < -0.3, "standing knee bends to push off: %f" % lo)

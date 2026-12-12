extends TestCase

func _scene() -> CharacterBody3D:
	var f := StaticBody3D.new()
	var fs := CollisionShape3D.new(); var fb := BoxShape3D.new(); fb.size = Vector3(60, 1, 60); fs.shape = fb
	f.add_child(fs)
	add_node(f)
	f.global_position = Vector3(0, -0.5, 0)
	var cb := CharacterBody3D.new()
	var cs := CollisionShape3D.new(); var cap := CapsuleShape3D.new(); cap.radius = 0.3; cap.height = 1.8; cs.shape = cap
	cs.position = Vector3(0, 0.9, 0)
	cb.add_child(cs)
	add_node(cb)
	cb.global_position = Vector3(0, 0.05, 0)
	return cb

func _count_hops(wait_mult: float) -> int:
	var cb := _scene()
	var m := LimbMover.new()
	await frames(5)
	var hops := 0
	for i in 360:  # 6 s
		m.step(cb, 1.0 / 60.0, Locomotion.Mode.HOP, Vector3.FORWARD, false, 0.0, 1.0, wait_mult)
		if m.hopped: hops += 1
		await tree.physics_frame
	cleanup()
	return hops

func test_fast_hops_come_more_often() -> void:
	var slow := await _count_hops(1.0)
	var fast := await _count_hops(0.5)
	# each hop is ~0.33 s in the air plus the ground wait; halving the wait makes the rhythm ~25-30% faster
	assert_true(slow >= 6, "slow %d" % slow)
	assert_true(fast >= slow + 2, "fast %d vs slow %d" % [fast, slow])

func test_hopped_only_on_takeoff() -> void:
	var cb := _scene()
	var m := LimbMover.new()
	await frames(5)
	for i in 60:  # settle onto the floor (is_on_floor is only known after a move)
		m.step(cb, 1.0 / 60.0, Locomotion.Mode.HOP, Vector3.ZERO, false, 0.0)
		await tree.physics_frame
		if cb.is_on_floor(): break
	m.step(cb, 1.0 / 60.0, Locomotion.Mode.HOP, Vector3.FORWARD, false, 0.0)
	assert_true(m.hopped, "a step on the ground takes off")
	await tree.physics_frame
	m.step(cb, 1.0 / 60.0, Locomotion.Mode.HOP, Vector3.FORWARD, false, 0.0)
	assert_false(m.hopped, "in the air: no new hop")

func test_tired_hops_are_slow() -> void:
	var normal := await _count_hops(1.0)
	var tired := await _count_hops(3.0)
	# a hop is ~0.33 s in the air + the wait (0.35 s normal, 1.05 s tired): ~9 vs ~4-5 hops in 6 s
	assert_true(tired < normal * 0.65, "tired %d vs normal %d" % [tired, normal])

## A body (capsule r, h) on the floor walking +Z toward a box step of the given height at z=1.5.
func _walk_at_step(step_h: float, mode: int, r := 0.35, h := 1.8, seconds := 2.0) -> CharacterBody3D:
	var cb := _scene()
	var cap: CapsuleShape3D = cb.get_child(0).shape
	cap.radius = r; cap.height = h
	cb.get_child(0).position = Vector3(0, h / 2.0, 0)
	cb.floor_snap_length = 0.3
	var s := StaticBody3D.new()
	var ss := CollisionShape3D.new(); var sb := BoxShape3D.new(); sb.size = Vector3(4, step_h, 20); ss.shape = sb
	s.add_child(ss)
	add_node(s)
	s.global_position = Vector3(0, step_h / 2.0, 11.5)  # front edge at z = 1.5
	var m := LimbMover.new()
	await frames(5)
	for i in int(seconds * 60):
		m.step(cb, 1.0 / 60.0, mode, Vector3.BACK, false, float(i) * 0.1)
		await tree.physics_frame
	return cb

func test_walks_up_small_step() -> void:
	var cb := await _walk_at_step(0.2, Locomotion.Mode.WALK)
	assert_true(cb.global_position.y > 0.15, "on the step: y %f" % cb.global_position.y)
	assert_true(cb.global_position.z > 2.0, "past the edge: z %f" % cb.global_position.z)

func test_walks_up_step_at_limit() -> void:
	var cb := await _walk_at_step(0.33, Locomotion.Mode.WALK)
	assert_true(cb.global_position.y > 0.3, "y %f" % cb.global_position.y)

func test_blocked_by_crate() -> void:
	var cb := await _walk_at_step(0.8, Locomotion.Mode.WALK)
	assert_true(cb.global_position.y < 0.1, "stayed on the floor: y %f" % cb.global_position.y)
	assert_true(cb.global_position.z < 1.5, "stopped at the crate: z %f" % cb.global_position.z)

func test_crawler_climbs_low_step() -> void:
	var cb := await _walk_at_step(0.1, Locomotion.Mode.CRAWL, 0.3, 0.6, 4.0)
	assert_true(cb.global_position.y > 0.07, "y %f" % cb.global_position.y)

func test_crawler_blocked_by_higher_step() -> void:
	var cb := await _walk_at_step(0.25, Locomotion.Mode.CRAWL, 0.3, 0.6, 4.0)
	assert_true(cb.global_position.y < 0.1, "y %f" % cb.global_position.y)

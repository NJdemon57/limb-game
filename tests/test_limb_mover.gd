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

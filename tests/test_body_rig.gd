extends TestCase

func _make() -> Array:
	var holder := Node3D.new()
	add_node(holder)
	var rig := BodyRig.new()
	holder.add_child(rig)
	var body := LimbBody.new()
	rig.build(body)
	return [body, rig]

func _debris(type_name: String) -> Array:
	return tree.get_nodes_in_group("debris").filter(func(n): return n.is_class(type_name) and not n.is_queued_for_deletion())

func test_build_creates_all_parts() -> void:
	var p := _make()
	for l in LimbBody.LIMBS:
		assert_true(p[1].part(l) != null, l)

func test_hitboxes_have_limb_meta() -> void:
	var p := _make()
	var found := {}
	for a in p[1].find_children("*", "Area3D", true, false):
		assert_eq(a.collision_layer, 8, "hitbox layer 4")
		assert_true(a.get_meta("owner_body") == p[0])
		found[a.get_meta("limb")] = true
	assert_eq(found.size(), 6)

func test_detach_spawns_rigidbody_and_removes_part() -> void:
	var p := _make()
	p[0].remove_limb("arm_l")
	await frames(1)
	assert_eq(p[1].part("arm_l"), null)
	assert_eq(_debris("RigidBody3D").size(), 1)
	assert_true(p[1].part("arm_r") != null)

func test_ragdoll_has_joints() -> void:
	var p := _make()
	p[0].kill()
	await frames(1)
	assert_eq(_debris("RigidBody3D").size(), 6)
	assert_eq(_debris("Joint3D").size(), 5)
	assert_false(p[1].is_live_visible())

func test_ragdoll_with_missing_leg() -> void:
	var p := _make()
	p[0].remove_limb("leg_r")
	p[0].kill()
	await frames(1)
	assert_eq(_debris("RigidBody3D").size(), 6, "5 ragdoll + 1 severed leg")
	assert_eq(_debris("Joint3D").size(), 4)

func test_head_loss_detaches_head_then_ragdolls() -> void:
	var p := _make()
	p[0].damage("head", 999)
	await frames(1)
	assert_eq(_debris("RigidBody3D").size(), 6, "5 ragdoll + flying head")
	assert_eq(_debris("Joint3D").size(), 4)

func test_ragdoll_falls() -> void:
	var p := _make()
	p[0].kill()
	await frames(1)
	var torso: RigidBody3D = _debris("RigidBody3D").filter(func(b): return b.get_meta("limb") == "torso")[0]
	var y0 := torso.global_position.y
	await frames(60)
	assert_true(torso.global_position.y < y0 - 0.5, "%f -> %f" % [y0, torso.global_position.y])

func test_rebuild_restores_live_rig() -> void:
	var p := _make()
	p[0].kill()
	await frames(1)
	p[0].reset()
	p[1].build(p[0])
	await frames(1)
	assert_true(p[1].is_live_visible())
	for l in LimbBody.LIMBS:
		assert_true(p[1].part(l) != null, l)

func test_pose_rotates_part() -> void:
	var p := _make()
	p[1].set_animation_pose({"leg_l": Vector3(0.5, 0, 0), "root_offset": Vector3(0, -0.2, 0)})
	assert_near(p[1].part("leg_l").rotation.x, 0.5)

func _floor() -> void:
	var f := StaticBody3D.new()
	var cs := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(30, 1, 30); cs.shape = b
	f.add_child(cs)
	add_node(f)
	f.global_position = Vector3(0, -0.5, 0)

func test_full_ragdoll_collapses_on_floor() -> void:
	for attempt in 8:  # random fall direction: must never stay standing (torso at 1.15 when standing; slumped sitting is fine)
		_floor()
		var p := _make()
		await frames(2)
		if attempt % 2 == 0: p[0].kill()
		else: p[0].damage("head", 999)  # beheaded: the case seen standing in the web build
		await frames(150)
		var torso: RigidBody3D = _debris("RigidBody3D").filter(func(b): return b.get_meta("limb") == "torso")[0]
		assert_true(torso.global_position.y < 0.8, "attempt %d: torso still at %f" % [attempt, torso.global_position.y])
		cleanup()
		await frames(2)

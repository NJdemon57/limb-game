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

# --- voxel parts ---

func _limb_debris(l: String) -> Array:
	return _debris("RigidBody3D").filter(func(b): return b.get_meta("limb") == l)

## World point on the front (-Z) surface of a part, `cells_up` voxels above its centre
## and `cells_side` voxels to the side.
func _front(rig: BodyRig, l: String, cells_up := 0.0, cells_side := 0.0) -> Vector3:
	var vp: VoxelPart = rig.voxel_part(l)
	var half_z := vp.grid.size.z * BodyRig.VOXEL / 2.0
	return vp.global_transform * Vector3(cells_side * BodyRig.VOXEL, cells_up * BodyRig.VOXEL, -half_z)

func test_parts_are_voxel() -> void:
	var p := _make()
	assert_eq(p[1].voxel_part("arm_l").grid.count(), 224)
	assert_eq(p[1].voxel_part("leg_l").grid.size, Vector3i(5, 16, 5))
	assert_eq(p[1].voxel_part("head").grid.anchor, VoxelGrid.Anchor.BOTTOM)

func test_three_knife_slashes_sever_leg() -> void:
	var p := _make()
	var rig: BodyRig = p[1]
	for i in 3:
		rig.apply_wound("leg_r", _front(rig, "leg_r", 0.5), Vector3(0, 0, 1), Wound.Kind.KNIFE)
	assert_eq(p[0].state("leg_r"), LimbBody.State.STUMP)
	assert_eq(p[0].leg_count(), 1)
	assert_eq(_limb_debris("leg_r").size(), 1)
	assert_true(rig.part("leg_r") != null, "stump stays")

func test_two_slashes_only_wound() -> void:
	var p := _make()
	var rig: BodyRig = p[1]
	for i in 2:
		rig.apply_wound("leg_r", _front(rig, "leg_r", 0.5), Vector3(0, 0, 1), Wound.Kind.KNIFE)
	assert_eq(p[0].state("leg_r"), LimbBody.State.PRESENT)
	assert_eq(rig.voxel_part("leg_r").grid.count(), 400 - 20)

func test_off_centre_cut_keeps_leg() -> void:
	var p := _make()
	var rig: BodyRig = p[1]
	for i in 3:
		rig.apply_wound("leg_r", _front(rig, "leg_r", 0.5, 2.0), Vector3(0, 0, 1), Wound.Kind.KNIFE)
	assert_eq(p[0].state("leg_r"), LimbBody.State.PRESENT)
	assert_eq(_limb_debris("leg_r").size(), 0)

func test_cut_at_hip_removes_leg() -> void:
	var p := _make()
	var rig: BodyRig = p[1]
	for i in 2:
		rig.apply_wound("leg_l", _front(rig, "leg_l", 7.5), Vector3(0, 0, 1), Wound.Kind.SWORD)
	assert_eq(p[0].state("leg_l"), LimbBody.State.GONE)
	assert_eq(rig.part("leg_l"), null)
	assert_eq(_limb_debris("leg_l").size(), 1)

func test_neck_cut_kills() -> void:
	var p := _make()
	var rig: BodyRig = p[1]
	for i in 4:
		if not p[0].alive: break
		rig.apply_wound("head", _front(rig, "head", -3.5), Vector3(0, 0, 1), Wound.Kind.SWORD)
	assert_false(p[0].alive)
	assert_eq(_limb_debris("head").size(), 1)

# --- dead bodies and loose pieces ---

func _part_of(rb: RigidBody3D) -> VoxelPart:
	return rb.get_node("Voxels") as VoxelPart

func test_severed_leg_can_be_cut() -> void:
	_floor()
	var p := _make()
	p[0].remove_limb("leg_l")
	await frames(30)
	var leg: RigidBody3D = _limb_debris("leg_l")[0]
	# lay it flat and hold it still: the fall spins it randomly, and this test is about the cut
	leg.freeze = true
	leg.global_transform = Transform3D(Basis(Vector3.FORWARD, PI / 2), Vector3(0, 0.15, 0))
	await frames(1)
	var c := _part_of(leg).global_position
	for i in 2:
		Attack.melee(leg, c + Vector3(0, 1, 0), Vector3.DOWN, 2.0, Wound.Kind.SWORD, 0.0, null)
	assert_true(_limb_debris("leg_l").size() >= 2, "cut in two: %d pieces" % _limb_debris("leg_l").size())

func test_ragdoll_forearm_drops() -> void:
	_floor()
	var p := _make()
	p[0].kill()
	await frames(30)
	var arm: RigidBody3D = _limb_debris("arm_l")[0]
	var vp := _part_of(arm)
	var before := _limb_debris("arm_l").size()
	for i in 2:
		BodyRig.carve_debris(vp, vp.from_grid(Vector3(2, 3.5, -1)), vp.global_basis * Vector3(0, 0, 1), Wound.Kind.SWORD)
	assert_eq(_limb_debris("arm_l").size(), before + 1, "forearm came off")
	assert_eq(vp.grid.count(), 160, "upper arm stays on the joint")
	assert_false(p[0].alive)

func test_dead_hit_keeps_state() -> void:
	var p := _make()
	p[0].kill()
	await frames(2)
	var torso: RigidBody3D = _limb_debris("torso")[0]
	var vp := _part_of(torso)
	var before := vp.grid.count()
	var hit := Attack.melee(torso, vp.global_position + Vector3(0, 0, 2), Vector3.FORWARD, 3.0, Wound.Kind.KNIFE, 50.0, null)
	assert_eq(hit, "torso")
	assert_true(vp.grid.count() < before, "corpse carved")
	assert_false(p[0].alive)
	assert_near(p[0].hp("torso"), 100.0)

func test_tiny_piece_removed() -> void:
	var holder := Node3D.new()
	add_node(holder)
	var rb := BodyRig.spawn_piece(holder, VoxelGrid.new(Vector3i(2, 2, 2)), Transform3D(), "arm_l", Color.WHITE, holder)
	assert_true(rb != null)
	var vp := _part_of(rb)
	BodyRig.carve_debris(vp, vp.from_grid(Vector3(0, 0, -1)), Vector3(0, 0, 1), Wound.Kind.BITE)
	assert_true(rb.is_queued_for_deletion(), "dust is removed")
	assert_eq(BodyRig.spawn_piece(holder, VoxelGrid.new(Vector3i(1, 1, 3)), Transform3D(), "arm_l", Color.WHITE, holder), null)

func test_ragdoll_part_cut_to_nothing() -> void:
	_floor()
	var p := _make()
	p[0].kill()
	await frames(10)
	var arm: RigidBody3D = _limb_debris("arm_l")[0]
	var vp := _part_of(arm)
	# carve every cell away
	var all := []
	for x in vp.grid.size.x:
		for y in vp.grid.size.y:
			for z in vp.grid.size.z:
				all.append(Vector3i(x, y, z))
	vp.grid.carve(all.slice(0, all.size() - 2))
	BodyRig.carve_debris(vp, vp.from_grid(Vector3(0, 13.5, -1)), vp.global_basis * Vector3(0, 0, 1), Wound.Kind.SWORD)
	await frames(30)
	assert_false(is_instance_valid(arm), "freed")
	assert_true(_limb_debris("torso").size() == 1, "rest of the corpse is fine")

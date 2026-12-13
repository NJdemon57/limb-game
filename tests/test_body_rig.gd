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
	assert_eq(_debris("RigidBody3D").size(), 10, "torso, head, 4 upper + 4 lower segments")
	assert_eq(_debris("Joint3D").size(), 9, "5 body joints + 2 knees + 2 elbows")
	assert_eq(_debris("HingeJoint3D").size(), 4)
	assert_false(p[1].is_live_visible())

func test_ragdoll_with_missing_leg() -> void:
	var p := _make()
	p[0].remove_limb("leg_r")
	p[0].kill()
	await frames(1)
	assert_eq(_debris("RigidBody3D").size(), 9, "8 ragdoll + 1 severed leg (thigh and shin together)")
	assert_eq(_debris("Joint3D").size(), 7)

func test_head_loss_detaches_head_then_ragdolls() -> void:
	var p := _make()
	p[0].damage("head", 999)
	await frames(1)
	assert_eq(_debris("RigidBody3D").size(), 10, "9 ragdoll + flying head")
	assert_eq(_debris("Joint3D").size(), 8)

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
	assert_eq(p[1].voxel_part("arm_l").grid.count(), 112, "upper arm")
	assert_eq(p[1].voxel_part("leg_l").grid.size, Vector3i(5, 8, 5), "thigh")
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
	assert_eq(rig.voxel_part("leg_r").grid.count(), 200 - 20)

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
		rig.apply_wound("leg_l", _front(rig, "leg_l", 3.5), Vector3(0, 0, 1), Wound.Kind.SWORD)
	assert_eq(p[0].state("leg_l"), LimbBody.State.GONE)
	assert_eq(rig.part("leg_l"), null)
	var legs := _limb_debris("leg_l").filter(func(b): return _voxel_parts(b).size() >= 3)
	assert_eq(legs.size(), 1, "thigh, knee block and shin fall as one (the cut hip block falls in pieces beside it)")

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
	assert_eq(_limb_debris("arm_l").size(), before + 1, "lower half of the upper arm came off")
	assert_eq(vp.grid.count(), 48, "top of the upper arm stays on the shoulder")
	assert_eq(_debris("HingeJoint3D").size(), 3, "the elbow let go of the forearm")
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
	BodyRig.carve_debris(vp, vp.from_grid(Vector3(0, 6.5, -1)), vp.global_basis * Vector3(0, 0, 1), Wound.Kind.SWORD)
	await frames(30)
	assert_false(is_instance_valid(vp), "upper arm freed")
	assert_true(is_instance_valid(arm), "its shoulder block keeps the body")
	assert_eq(_voxel_parts(arm).map(func(v): return v.segment), ["joint"])
	assert_true(_limb_debris("torso").size() == 1, "rest of the corpse is fine")

# --- two-segment limbs (knees and elbows) ---

func _voxel_parts(rb: Node) -> Array:
	return rb.get_children().filter(func(c): return c is VoxelPart)

func test_limbs_have_two_segments() -> void:
	var p := _make()
	var rig: BodyRig = p[1]
	for l in ["arm_l", "arm_r", "leg_l", "leg_r"]:
		assert_true(rig.voxel_part(l) != null and rig.lower_voxel_part(l) != null, l)
		assert_eq(rig.lower_voxel_part(l).limb, l)
		assert_eq(rig.lower_voxel_part(l).segment, "lower")
	assert_eq(rig.voxel_part("leg_l").grid.size.y + rig.lower_voxel_part("leg_l").grid.size.y, 16)
	assert_eq(rig.voxel_part("arm_l").grid.size.y + rig.lower_voxel_part("arm_l").grid.size.y, 14)
	assert_eq(rig.lower_voxel_part("head"), null)

func test_knee_pose_bends_lower() -> void:
	var p := _make()
	var rig: BodyRig = p[1]
	rig.set_animation_pose({"knee_l": Vector3(-1, 0, 0), "elbow_r": Vector3(0.7, 0, 0)})
	assert_near(rig.lower("leg_l").rotation.x, -1.0)
	assert_near(rig.part("leg_l").rotation.x, 0.0)
	assert_near(rig.lower("arm_r").rotation.x, 0.7)

func test_hand_point_is_end_of_forearm() -> void:
	var p := _make()
	var rig: BodyRig = p[1]
	var shoulder := rig.part("arm_r").global_position
	assert_true(rig.hand_point("arm_r").distance_to(shoulder + Vector3(0, -0.65, 0)) < 0.051, str(rig.hand_point("arm_r")))
	assert_true(rig.hand_point("leg_l").distance_to(Vector3(rig.part("leg_l").global_position.x, 0, 0)) < 0.051)
	rig.set_animation_pose({"elbow_r": Vector3(PI / 2, 0, 0)})
	assert_true(rig.hand_point("arm_r").z < shoulder.z - 0.3, "bent elbow brings the hand forward")

func test_wholeness_counts_lower() -> void:
	var p := _make()
	var rig: BodyRig = p[1]
	var w := rig.wholeness()
	var vp := rig.lower_voxel_part("leg_l")
	rig.apply_wound_part(vp, vp.from_grid(Vector3(2.5, 4, -1)), Vector3(0, 0, 1), Wound.Kind.ARROW)
	assert_true(rig.wholeness() < w)

func test_severed_arm_keeps_forearm() -> void:
	var p := _make()
	p[0].remove_limb("arm_l")
	await frames(1)
	var rbs := _limb_debris("arm_l")
	assert_eq(rbs.size(), 1)
	assert_eq(_voxel_parts(rbs[0]).size(), 4, "upper arm and forearm fall together, with their joint blocks")

func test_shin_hit_carves_shin() -> void:
	var p := _make()
	var rig: BodyRig = p[1]
	var holder: Node3D = rig.get_parent()
	await frames(2)
	var hit := Attack.melee(holder, Vector3(0.165, 0.2, 1), Vector3.FORWARD, 3.0, Wound.Kind.BLUNT, 10.0, null)
	assert_eq(hit, "leg_r")
	assert_true(rig.lower_voxel_part("leg_r").grid.count() < 200, "shin carved")
	assert_eq(rig.voxel_part("leg_r").grid.count(), 200, "thigh untouched")

func test_cut_through_shin_makes_stump() -> void:
	var p := _make()
	var rig: BodyRig = p[1]
	var vp := rig.lower_voxel_part("leg_r")
	for i in 3:
		rig.apply_wound_part(vp, vp.from_grid(Vector3(2.5, 4, -0.5)), Vector3(0, 0, 1), Wound.Kind.KNIFE)
	assert_eq(p[0].state("leg_r"), LimbBody.State.STUMP)
	assert_true(rig.lower("leg_r") != null, "rest of the shin stays")
	assert_eq(_limb_debris("leg_r").size(), 1, "the foot end fell")

func test_thigh_nick_near_knee_keeps_leg() -> void:
	var p := _make()
	var rig: BodyRig = p[1]
	var vp := rig.voxel_part("leg_r")
	rig.apply_wound_part(vp, vp.from_grid(Vector3(2.5, 0.5, -0.5)), Vector3(0, 0, 1), Wound.Kind.KNIFE)
	assert_eq(p[0].state("leg_r"), LimbBody.State.PRESENT)
	assert_true(rig.lower("leg_r") != null)

func test_cut_through_thigh_drops_shin_with_it() -> void:
	var p := _make()
	var rig: BodyRig = p[1]
	for i in 3:
		rig.apply_wound("leg_r", _front(rig, "leg_r", 0.5), Vector3(0, 0, 1), Wound.Kind.KNIFE)
	assert_eq(p[0].state("leg_r"), LimbBody.State.STUMP)
	assert_eq(rig.lower("leg_r"), null)
	var rbs := _limb_debris("leg_r")
	assert_eq(rbs.size(), 1)
	assert_eq(_voxel_parts(rbs[0]).size(), 3, "lower thigh, knee block and shin fall as one piece")

func test_ragdoll_after_lower_lost() -> void:
	var p := _make()
	var rig: BodyRig = p[1]
	var vp := rig.lower_voxel_part("arm_r")
	var all := []
	for x in vp.grid.size.x:
		for y in vp.grid.size.y:
			for z in vp.grid.size.z:
				all.append(Vector3i(x, y, z))
	vp.grid.carve(all.slice(0, all.size() - 1))  # left: the back top corner cell (3, 6, 3)
	var g := vp.grid.size
	rig.apply_wound_part(vp, vp.from_grid(Vector3(g.x - 0.5, g.y - 0.5, -1)), vp.global_basis * Vector3(0, 0, 1), Wound.Kind.SWORD)
	assert_eq(rig.lower("arm_r"), null, "forearm gone")
	assert_eq(p[0].state("arm_r"), LimbBody.State.STUMP)
	p[0].kill()
	await frames(2)
	assert_eq(_debris("HingeJoint3D").size(), 3)

func test_compound_piece_survives_shin_dust() -> void:
	_floor()
	var p := _make()
	p[0].remove_limb("leg_l")
	await frames(5)
	var rb: RigidBody3D = _limb_debris("leg_l")[0]
	var shin: VoxelPart = _voxel_parts(rb).filter(func(v): return v.segment == "lower")[0]
	var all := []
	for x in shin.grid.size.x:
		for y in shin.grid.size.y:
			for z in shin.grid.size.z:
				all.append(Vector3i(x, y, z))
	shin.grid.carve(all.slice(0, all.size() - 2))
	BodyRig.carve_debris(shin, shin.global_position, Vector3(0, 0, 1), Wound.Kind.SWORD)
	await frames(2)
	assert_true(is_instance_valid(rb) and not rb.is_queued_for_deletion(), "thigh still there")
	assert_eq(_voxel_parts(rb).filter(func(v): return not v.is_queued_for_deletion()).size(), 3, "thigh, hip and knee blocks")

func test_knee_only_bends_backward_in_ragdoll() -> void:
	var p := _make()
	p[0].kill()
	await frames(1)
	var thigh: RigidBody3D = null
	var shin: RigidBody3D = null
	for rb in _limb_debris("leg_l"):
		if _voxel_parts(rb)[0].segment == "lower": shin = rb
		else: thigh = rb
	for rb in _debris("RigidBody3D"): rb.freeze = rb != shin
	shin.gravity_scale = 0.0
	# drive the shin forward (the wrong way for a knee): ~1 rad if nothing stopped it
	for f in 30:
		shin.angular_velocity = thigh.global_basis.x * 2.0
		await frames(1)
	var rel := (thigh.global_basis.inverse() * shin.global_basis).get_euler()
	assert_true(rel.x < 0.3, "knee hyperextended forward: %f" % rel.x)
	# and backward, the natural way
	for f in 30:
		shin.angular_velocity = thigh.global_basis.x * -3.0
		await frames(1)
	rel = (thigh.global_basis.inverse() * shin.global_basis).get_euler()
	assert_true(rel.x < -0.8, "knee bends back: %f" % rel.x)

## Applies a reach pose straight onto the pivots (as set_animation_pose would).
func _apply_reach(rig: BodyRig, l: String, target: Vector3) -> void:
	var r := rig.reach(l, target)
	rig.part(l).rotation = r.limb
	rig.lower(l).rotation = r.joint

func test_reach_puts_the_hand_on_targets() -> void:
	var p := _make()
	var rig: BodyRig = p[1]
	await frames(1)
	var s := rig.part("arm_r").global_position
	for off in [Vector3(0, 0, -0.4), Vector3(-0.3, 0.25, -0.3), Vector3(0.1, -0.2, -0.35), Vector3(-0.35, 0.4, -0.2), Vector3(0, 0.5, -0.1)]:
		_apply_reach(rig, "arm_r", s + off)
		var d := rig.hand_point("arm_r").distance_to(s + off)
		assert_true(d < 0.02, "hand on %s: off by %f" % [off, d])

func test_reach_bends_the_elbow_the_right_way() -> void:
	var p := _make()
	var rig: BodyRig = p[1]
	await frames(1)
	var r := rig.reach("arm_l", rig.part("arm_l").global_position + Vector3(0.1, 0.1, -0.3))
	assert_true(r.joint.x > 0.3, "elbow bent: %s" % r.joint)
	assert_true(r.joint.x <= deg_to_rad(BodyRig.ELBOW_RANGE.y), "within the elbow range")

func test_reach_too_far_points_the_arm_straight_at_it() -> void:
	var p := _make()
	var rig: BodyRig = p[1]
	await frames(1)
	var s := rig.part("arm_r").global_position
	var target := s + Vector3(0, 0, -3)
	_apply_reach(rig, "arm_r", target)
	var dir := (rig.hand_point("arm_r") - s).normalized()
	assert_true(dir.dot(Vector3(0, 0, -1)) > 0.99, "arm straight toward it: %s" % dir)

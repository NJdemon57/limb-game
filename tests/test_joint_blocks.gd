extends TestCase
## Joint blocks: voxel cubes at shoulders, elbows, hips and knees that fill the gap when a
## joint bends and take wounds like the rest of the body.

const NAMES := {
	"shoulder_l": "arm_l", "shoulder_r": "arm_r", "elbow_l": "arm_l", "elbow_r": "arm_r",
	"hip_l": "leg_l", "hip_r": "leg_r", "knee_l": "leg_l", "knee_r": "leg_r",
}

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

func _voxel_parts(rb: Node) -> Array:
	return rb.get_children().filter(func(c): return c is VoxelPart and not c.is_queued_for_deletion())

## True if world point p lies inside vp's box.
func _inside(vp: VoxelPart, p: Vector3) -> bool:
	var g := vp.to_grid(p)
	var s := Vector3(vp.grid.size)
	return g.x >= -0.001 and g.y >= -0.001 and g.z >= -0.001 and g.x <= s.x + 0.001 and g.y <= s.y + 0.001 and g.z <= s.z + 0.001

func _solid_at(vp: VoxelPart, p: Vector3) -> bool:
	var g := vp.to_grid(p)
	return vp.grid.is_solid(Vector3i(floor(g.x), floor(g.y), floor(g.z)))

## World point on the front (-Z) face of a part, at height `y` (metres) above its centre.
func _front_of(vp: VoxelPart, y: float, x := 0.0) -> Vector3:
	return vp.global_transform * Vector3(x, y, -vp.grid.size.z * BodyRig.VOXEL / 2.0)

func test_eight_blocks_built() -> void:
	var rig: BodyRig = _make()[1]
	for n in NAMES:
		var b := rig.joint_block(n)
		assert_true(b != null, n)
		if b == null: continue
		assert_eq(b.segment, "joint", n)
		assert_eq(b.limb, NAMES[n], n)
		assert_eq(b.grid.anchor, VoxelGrid.Anchor.NONE, n)
	assert_eq(rig.joint_block("elbow_l").grid.size, Vector3i(4, 4, 4))
	assert_eq(rig.joint_block("shoulder_r").grid.size, Vector3i(4, 4, 4))
	assert_eq(rig.joint_block("knee_r").grid.size, Vector3i(5, 5, 5))
	assert_eq(rig.joint_block("hip_l").grid.size, Vector3i(5, 5, 5))
	assert_eq(rig.joint_block("neck"), null)

func test_blocks_hidden_inside_straight_limbs() -> void:
	var rig: BodyRig = _make()[1]
	for n in NAMES:
		var l: String = NAMES[n]
		var b := rig.joint_block(n)
		var around: Array = [rig.voxel_part(l), rig.lower_voxel_part(l)]
		if n.begins_with("hip") or n.begins_with("shoulder"):
			around.append(rig.voxel_part("torso"))  # their top halves tuck into the torso
		var s := Vector3(b.grid.size) * BodyRig.VOXEL * 0.98 / 2.0
		for i in 8:
			var corner := b.global_transform * Vector3(s.x if i & 1 else -s.x, s.y if i & 2 else -s.y, s.z if i & 4 else -s.z)
			assert_true(around.any(func(vp): return _inside(vp, corner)), "%s corner %d sticks out" % [n, i])

func test_block_mesh_drawn_slightly_smaller() -> void:
	var rig: BodyRig = _make()[1]
	assert_near(rig.joint_block("elbow_r").mesh_instance.scale.x, 0.98)
	assert_near(rig.voxel_part("arm_r").mesh_instance.scale.x, 1.0)

func test_blocks_turn_half_the_joint_angle() -> void:
	var rig: BodyRig = _make()[1]
	rig.set_animation_pose({"elbow_r": Vector3(1.0, 0, 0), "knee_l": Vector3(-1.2, 0, 0), "arm_l": Vector3(0.8, 0, 0)})
	var rel := func(n: String, ref: Node3D) -> Vector3:
		return (ref.global_basis.orthonormalized().inverse() * rig.joint_block(n).global_basis.orthonormalized()).get_euler()
	assert_near(rel.call("elbow_r", rig.part("arm_r")).x, 0.5)
	assert_near(rel.call("knee_l", rig.part("leg_l")).x, -0.6)
	assert_near(rel.call("shoulder_l", rig.part("torso")).x, 0.4)
	assert_near(rel.call("hip_r", rig.part("torso")).x, 0.0)

func test_bent_elbow_block_fills_the_gap() -> void:
	var rig: BodyRig = _make()[1]
	rig.set_animation_pose({"elbow_r": Vector3(PI / 2, 0, 0)})
	# behind and below the elbow: outside the upper arm and the forearm, in the open wedge
	var p := (rig.lower("arm_r").get_parent() as Node3D).to_global(rig.lower("arm_r").position + Vector3(0, -0.06, 0.06))
	assert_false(_inside(rig.voxel_part("arm_r"), p), "not in the upper arm")
	assert_false(_inside(rig.lower_voxel_part("arm_r"), p), "not in the forearm")
	assert_true(_solid_at(rig.joint_block("elbow_r"), p), "the elbow block fills it")

func test_carve_near_ignores_far_hits() -> void:
	var rig: BodyRig = _make()[1]
	var b := rig.joint_block("elbow_r")
	var n := b.grid.count()
	var pieces := b.carve_near(rig.hand_point("arm_r"), Vector3(0, 0, 1), Wound.Kind.SWORD)
	assert_eq(pieces.size(), 0)
	assert_eq(b.grid.count(), n)

func test_carve_near_cuts_the_overlap() -> void:
	var rig: BodyRig = _make()[1]
	var b := rig.joint_block("elbow_r")
	var n := b.grid.count()
	b.carve_near(_front_of(b, 0.025), Vector3(0, 0, 1), Wound.Kind.BULLET)
	assert_true(b.grid.count() < n)

func test_hit_near_elbow_also_carves_the_block() -> void:
	var rig: BodyRig = _make()[1]
	var up := rig.voxel_part("arm_r")
	var b := rig.joint_block("elbow_r")
	var n := b.grid.count()
	var bottom := -up.grid.size.y * BodyRig.VOXEL / 2.0 + 0.025
	rig.apply_wound_part(up, _front_of(up, bottom), Vector3(0, 0, 1), Wound.Kind.BULLET)
	assert_eq(b.grid.count(), n - 4, "the bullet goes through the block too")

func test_hit_mid_upper_arm_leaves_blocks_alone() -> void:
	var rig: BodyRig = _make()[1]
	var up := rig.voxel_part("arm_r")
	# row 2 of the 7-row upper arm: above the elbow block (rows 0-1), below the shoulder (3-6)
	rig.apply_wound_part(up, _front_of(up, -0.05), Vector3(0, 0, 1), Wound.Kind.BULLET)
	assert_eq(up.grid.count(), 112 - 4)
	assert_eq(rig.joint_block("elbow_r").grid.count(), 64)
	assert_eq(rig.joint_block("shoulder_r").grid.count(), 64)

func test_block_hit_also_carves_both_segments() -> void:
	var rig: BodyRig = _make()[1]
	var b := rig.joint_block("knee_l")
	var up := rig.voxel_part("leg_l")
	var low := rig.lower_voxel_part("leg_l")
	var nu := up.grid.count()
	var nl := low.grid.count()
	rig.apply_wound_part(b, _front_of(b, 0.0, 0.0), Vector3(0, 0, 1), Wound.Kind.BLUNT)
	assert_true(b.grid.count() < 125, "block carved")
	assert_true(up.grid.count() < nu, "thigh carved")
	assert_true(low.grid.count() < nl, "shin carved")

func test_cut_through_elbow_drops_forearm_with_its_block() -> void:
	var p := _make()
	var rig: BodyRig = p[1]
	var b := rig.joint_block("elbow_r")
	for i in 2:
		if rig.joint_block("elbow_r") == null: break
		rig.apply_wound_part(b, _front_of(b, 0.025), Vector3(0, 0, 1), Wound.Kind.SWORD)
	assert_eq(p[0].state("arm_r"), LimbBody.State.STUMP)
	assert_eq(rig.lower("arm_r"), null)
	assert_eq(rig.joint_block("elbow_r"), null)
	var holders := _debris("RigidBody3D").filter(func(rb): return _voxel_parts(rb).any(func(v): return v.segment == "joint"))
	assert_eq(holders.size(), 1, "the elbow block fell with the forearm")
	assert_true(_voxel_parts(holders[0]).any(func(v): return v.segment == "lower"))

func test_severed_arm_takes_its_blocks() -> void:
	var p := _make()
	p[0].remove_limb("arm_l")
	await frames(1)
	var rbs := _debris("RigidBody3D").filter(func(b): return b.get_meta("limb") == "arm_l")
	assert_eq(rbs.size(), 1)
	assert_eq(_voxel_parts(rbs[0]).size(), 4, "upper arm, forearm, shoulder and elbow blocks")
	assert_eq(p[1].joint_block("shoulder_l"), null)

func test_ragdoll_keeps_all_blocks() -> void:
	var p := _make()
	p[0].kill()
	await frames(1)
	var blocks := 0
	for rb in _debris("RigidBody3D"):
		blocks += _voxel_parts(rb).filter(func(v): return v.segment == "joint").size()
	assert_eq(blocks, 8)

func test_ragdoll_cut_carves_the_block_in_the_same_body() -> void:
	var p := _make()
	p[0].kill()
	await frames(2)
	var rb: RigidBody3D = _debris("RigidBody3D").filter(func(b): return b.get_meta("limb") == "arm_r" and _voxel_parts(b).any(func(v): return v.segment == "lower"))[0]
	var low: VoxelPart = _voxel_parts(rb).filter(func(v): return v.segment == "lower")[0]
	var b: VoxelPart = _voxel_parts(rb).filter(func(v): return v.segment == "joint")[0]
	var g := low.grid.size
	BodyRig.carve_debris(low, low.from_grid(Vector3(g.x / 2.0, g.y - 0.5, -1)), low.global_basis * Vector3(0, 0, 1), Wound.Kind.BULLET)
	assert_true(b.grid.count() < 64, "elbow block carved with the forearm")

func test_torso_hit_low_carves_hip_block() -> void:
	var rig: BodyRig = _make()[1]
	var t := rig.voxel_part("torso")
	var hip := rig.joint_block("hip_l")
	var x := t.to_local(hip.global_position).x
	rig.apply_wound_part(t, _front_of(t, -t.grid.size.y * BodyRig.VOXEL / 2.0 + 0.025, x), Vector3(0, 0, 1), Wound.Kind.BULLET)
	assert_true(hip.grid.count() < 125)

func test_thigh_hit_never_hurts_torso() -> void:
	var p := _make()
	var rig: BodyRig = p[1]
	var b := rig.joint_block("hip_l")
	var n := rig.voxel_part("torso").grid.count()
	rig.apply_wound_part(b, _front_of(b, 0.05), Vector3(0, 0, 1), Wound.Kind.BULLET)
	assert_eq(rig.voxel_part("torso").grid.count(), n)
	assert_near(p[0].hp("torso"), 100.0)

func test_block_hit_flinches_the_elbow() -> void:
	var rig: BodyRig = _make()[1]
	var b := rig.joint_block("elbow_r")
	rig.react(b, _front_of(b, -0.05), Vector3(0, 0, 1), Wound.Kind.SWORD)
	rig.reaction.update(1.0 / 60.0)
	assert_true(rig.reaction.offset("elbow_r").length() > 0.0)

func test_wholeness_counts_blocks() -> void:
	var rig: BodyRig = _make()[1]
	var w := rig.wholeness()
	rig.joint_block("knee_r").grid.carve([Vector3i(0, 0, 0)])
	assert_near(rig.wholeness(), w - 1.0)

func test_shin_cut_at_the_top_falls_with_its_knee_block() -> void:
	var p := _make()
	var rig: BodyRig = p[1]
	var low := rig.lower_voxel_part("leg_l")
	var top := low.grid.size.y * BodyRig.VOXEL / 2.0 - 0.025
	for i in 3:
		if rig.lower("leg_l") == null: break
		rig.apply_wound_part(low, _front_of(low, top), Vector3(0, 0, 1), Wound.Kind.KNIFE)
	assert_eq(rig.lower("leg_l"), null)
	var shin := _debris("RigidBody3D").filter(func(rb): return _voxel_parts(rb).any(func(v): return v.grid.count() >= 150))
	assert_eq(shin.size(), 1)
	assert_true(_voxel_parts(shin[0]).any(func(v): return v.segment == "joint"), "knee block rides with the shin")

func test_blocks_add_no_weight_to_a_severed_limb() -> void:
	var p := _make()
	p[0].remove_limb("arm_l")
	await frames(1)
	var rb: RigidBody3D = _debris("RigidBody3D").filter(func(b): return b.get_meta("limb") == "arm_l")[0]
	assert_near(rb.mass, (112 + 112) / 300.0, 0.001)

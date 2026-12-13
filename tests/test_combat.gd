extends TestCase

func _target(pos: Vector3) -> Array:
	var holder := Node3D.new()
	add_node(holder)
	holder.global_position = pos
	var rig := BodyRig.new()
	holder.add_child(rig)
	var body := LimbBody.new()
	rig.build(body)
	return [body, rig, holder]

func test_melee_hits_named_limb() -> void:
	var t := _target(Vector3(0, 0, -1))
	await frames(2)
	var hit := Attack.melee(t[2], Vector3(0.16, 0.6, 1), Vector3.FORWARD, 3.0, Wound.Kind.BLUNT, 10.0, null)
	assert_eq(hit, "leg_r")
	assert_true(t[1].voxel_part("leg_r").grid.count() < 200, "thigh carved")
	assert_eq(t[1].voxel_part("leg_l").grid.count(), 200)

func test_melee_misses_beyond_reach() -> void:
	var t := _target(Vector3(0, 0, -5))
	await frames(2)
	var whole: int = t[1].voxel_part("torso").grid.count()
	assert_eq(Attack.melee(t[2], Vector3(0, 1.1, 0), Vector3.FORWARD, 2.0, Wound.Kind.BLUNT, 10.0, null), "")
	assert_near(t[0].hp("torso"), 100.0)
	assert_eq(t[1].voxel_part("torso").grid.count(), whole)

func test_melee_ignores_self() -> void:
	var me := _target(Vector3(0, 0, 0))
	var t := _target(Vector3(0, 0, -1.5))
	await frames(2)
	var whole: int = me[1].voxel_part("torso").grid.count()
	var hit := Attack.melee(me[2], Vector3(0, 1.1, 0.5), Vector3.FORWARD, 3.0, Wound.Kind.BLUNT, 10.0, me[0])
	assert_eq(hit, "torso")
	assert_near(me[0].hp("torso"), 100.0)
	assert_eq(me[1].voxel_part("torso").grid.count(), whole)
	assert_near(t[0].hp("torso"), 90.0)

func test_arrow_damages_limb() -> void:
	var t := _target(Vector3(0, 0, -1))
	await frames(2)
	Arrow.fire(t[2], Vector3(0, 1.15, 4), Vector3.FORWARD, null)
	await frames(30)
	assert_near(t[0].hp("torso"), 65.0)

func test_repeated_hits_sever_limb() -> void:
	var t := _target(Vector3(0, 0, -1))
	await frames(2)
	for i in 5:
		if not t[0].has_limb("leg_l"): break
		Attack.melee(t[2], Vector3(-0.15, 0.4, 1), Vector3.FORWARD, 3.0, Wound.Kind.KNIFE, 0.0, null)
		await frames(1)
	assert_false(t[0].has_limb("leg_l"))
	assert_eq(t[0].state("leg_l"), LimbBody.State.STUMP)
	await frames(1)
	# the shin with its knee block, and the chip of the knee block the cut went through
	assert_eq(tree.get_nodes_in_group("debris").size(), 2)

func test_wall_blocks_melee() -> void:
	var t := _target(Vector3(0, 0, -2))
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(3, 3, 0.2); cs.shape = b
	wall.add_child(cs)
	add_node(wall)
	wall.global_position = Vector3(0, 1, -1)
	await frames(2)
	assert_eq(Attack.melee(t[2], Vector3(0, 1.1, 0), Vector3.FORWARD, 3.0, Wound.Kind.BLUNT, 10.0, null), "")

func test_arrow_falls_when_it_empties_part() -> void:
	var t := _target(Vector3(0, 0, -1))
	await frames(2)
	var vp: VoxelPart = t[1].voxel_part("arm_r")
	# the arm hangs from its top layer: leave one voxel there, so the arrow's hit cuts the arm off
	var cells := []
	for x in 4:
		for z in 4:
			if Vector3i(x, 6, z) != Vector3i(1, 6, 3): cells.append(Vector3i(x, 6, z))
	vp.grid.carve(cells)
	vp.rebuild()
	var aim := vp.from_grid(Vector3(1.5, 6.5, 3.5))
	var arrow := Arrow.fire(t[2], aim + Vector3(0, 0, 1), Vector3.FORWARD, null)  # close: gravity drops ~1 voxel over 4 m
	await frames(20)
	assert_eq(t[0].state("arm_r"), LimbBody.State.GONE, "arm cut off")
	var y0 := arrow.global_position.y
	await frames(30)
	assert_true(is_instance_valid(arrow) and arrow.global_position.y < y0 - 0.2, "arrow falls instead of hanging in the air")

func test_arrow_through_hole_passes() -> void:
	var t := _target(Vector3(0, 0, -1))
	await frames(2)
	var vp: VoxelPart = t[1].voxel_part("arm_l")
	var aim := vp.from_grid(Vector3(1.5, 3.5, 4.0))  # back face of the upper arm, mid height
	t[1].apply_wound("arm_l", aim, Vector3.FORWARD, Wound.Kind.ARROW)  # tunnel straight through
	var before := vp.grid.count()
	assert_eq(before, 112 - 4)
	var arrow := Arrow.fire(t[2], aim + Vector3(0, 0, 1), Vector3.FORWARD, null)  # close: gravity drops ~1 voxel over 4 m
	await frames(30)
	assert_eq(vp.grid.count(), before, "arrow went through the hole")
	assert_true(is_instance_valid(arrow) and arrow.get_parent() != vp, "not stuck in the arm")

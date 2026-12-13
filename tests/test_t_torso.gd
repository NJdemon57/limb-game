extends TestCase
## T-shaped torso: a shoulder bar the arms hang from, with rounded outer edges.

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

func test_torso_is_t_shaped() -> void:
	var g: VoxelGrid = _make()[1].voxel_part("torso").grid
	assert_eq(g.size, Vector3i(20, 14, 7), "12 wide body + a 4-voxel shoulder each side")
	assert_false(g.is_solid(Vector3i(1, 5, 3)), "under the bar, where the arm hangs")
	assert_false(g.is_solid(Vector3i(3, 11, 3)))
	assert_true(g.is_solid(Vector3i(1, 12, 3)), "shoulder bar (rows 12-13)")
	assert_true(g.is_solid(Vector3i(4, 5, 3)), "body")
	assert_true(g.is_solid(Vector3i(15, 11, 3)))

func test_torso_outer_edges_are_rounded() -> void:
	var g: VoxelGrid = _make()[1].voxel_part("torso").grid
	assert_false(g.is_solid(Vector3i(0, 13, 3)), "top outer edge of the shoulder")
	assert_false(g.is_solid(Vector3i(10, 13, 0)), "top front edge")
	assert_false(g.is_solid(Vector3i(0, 12, 0)), "outer front corner of the shoulder")
	assert_false(g.is_solid(Vector3i(10, 0, 6)), "bottom back edge")
	assert_true(g.is_solid(Vector3i(10, 13, 3)), "top middle")
	assert_true(g.is_solid(Vector3i(0, 12, 3)), "underside of the shoulder stays: the arm sits there")
	assert_true(g.is_solid(Vector3i(4, 5, 0)), "front edge beside the arm stays")

func test_rounded_torso_shows_no_wound_faces() -> void:
	var t: VoxelPart = _make()[1].voxel_part("torso")
	var cut := t.color.darkened(0.45)
	for c in t.mesh_instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
		assert_false(absf(c.r - cut.r) < 0.006 and absf(c.g - cut.g) < 0.006 and absf(c.b - cut.b) < 0.006, "wound colour on an uncut torso")
		if absf(c.r - cut.r) < 0.006: break

func test_arms_hang_flush_under_the_shoulders() -> void:
	var rig: BodyRig = _make()[1]
	var t := rig.voxel_part("torso")
	var shoulder_under := t.global_position.y + t.grid.size.y * BodyRig.VOXEL / 2.0 - 2 * BodyRig.VOXEL
	for side: int in [-1, 1]:
		var arm := rig.voxel_part("arm_r" if side > 0 else "arm_l")
		var top := arm.global_position.y + arm.grid.size.y * BodyRig.VOXEL / 2.0
		assert_near(top, shoulder_under, 0.001, "arm top touches the bar")
		var inner := arm.global_position.x * side - arm.grid.size.x * BodyRig.VOXEL / 2.0
		assert_near(inner, 0.3, 0.001, "arm touches the body's side")
		assert_near(rig.part("arm_r" if side > 0 else "arm_l").global_position.y, top, 0.001, "shoulder turns at the arm's top")

func test_shoulder_block_hides_in_bar_and_arm() -> void:
	var rig: BodyRig = _make()[1]
	var b := rig.joint_block("shoulder_r")
	var s := Vector3(b.grid.size) * BodyRig.VOXEL * 0.98 / 2.0
	for i in 8:
		var corner := b.global_transform * Vector3(s.x if i & 1 else -s.x, s.y if i & 2 else -s.y, s.z if i & 4 else -s.z)
		var solid := [rig.voxel_part("torso"), rig.voxel_part("arm_r")].any(func(vp):
			var g: Vector3 = vp.to_grid(corner)
			return vp.grid.is_solid(Vector3i(floori(g.x), floori(g.y), floori(g.z))))
		assert_true(solid, "shoulder block corner %d shows" % i)

func test_ragdoll_torso_collider_follows_the_t() -> void:
	var p := _make()
	p[0].kill()
	await frames(1)
	var rb: RigidBody3D = _debris("RigidBody3D").filter(func(b): return b.get_meta("limb") == "torso")[0]
	var shapes := rb.get_children().filter(func(c): return c is CollisionShape3D)
	assert_eq(shapes.size(), 2, "body box and shoulder bar box")

func test_torso_hit_under_the_shoulder_passes_to_the_arm() -> void:
	var p := _make()
	var rig: BodyRig = p[1]
	await frames(2)
	var arm := rig.voxel_part("arm_r")
	var hit := Attack.melee(rig.get_parent(), arm.global_position + Vector3(0, 0, 1), Vector3.FORWARD, 3.0, Wound.Kind.BULLET, 10.0, null)
	assert_eq(hit, "arm_r")

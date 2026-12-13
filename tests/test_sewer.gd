extends TestCase
## The sewer atmosphere map: it builds, it can be walked, and the walking camera works.

func _level() -> Node3D:
	var root := Node3D.new()
	add_node(root)
	SewerBuilder.build(root)
	await frames(2)
	return root

func _ray(root: Node3D, from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, BodyRig.LAYER_WORLD)
	return root.get_world_3d().direct_space_state.intersect_ray(q)

func test_spawn_stands_on_the_street() -> void:
	var root := await _level()
	var hit := _ray(root, SewerBuilder.SPAWN + Vector3(0, 1, 0), SewerBuilder.SPAWN + Vector3(0, -2, 0))
	assert_false(hit.is_empty(), "floor under spawn")
	if not hit.is_empty():
		assert_near(hit.position.y, SewerBuilder.STREET_Y, 0.05, "street level")

func test_every_point_of_interest_has_floor_under_it() -> void:
	var root := await _level()
	for p: Vector3 in SewerBuilder.POIS:
		var hit := _ray(root, p + Vector3(0, 0.5, 0), p + Vector3(0, -3, 0))
		assert_false(hit.is_empty(), "floor under %s" % p)
		if not hit.is_empty():
			assert_true(absf(hit.position.y - p.y) < 0.2, "floor right under %s (hit %s)" % [p, hit.position])

func test_manhole_shaft_is_open_down_to_the_shaft_room() -> void:
	var root := await _level()
	var top := SewerBuilder.MANHOLE + Vector3(0, 1, 0)
	var hit := _ray(root, top, Vector3(top.x, -1, top.z))
	assert_false(hit.is_empty(), "something at the bottom")
	if not hit.is_empty():
		assert_near(hit.position.y, 0.0, 0.05, "falls straight to the sewer floor")

func test_doorways_are_open() -> void:
	var root := await _level()
	assert_true(SewerBuilder.DOORS.size() >= 8, "plenty of doorways")
	for d: Dictionary in SewerBuilder.DOORS:
		var c: Vector3 = d.pos + Vector3(0, 1.0, 0)
		var n: Vector3 = d.normal
		var hit := _ray(root, c - n * 0.8, c + n * 0.8)
		assert_true(hit.is_empty(), "doorway at %s is blocked by %s" % [d.pos, hit.get("position")])

func test_tunnel_walls_block_and_water_sits_below_walkways() -> void:
	var root := await _level()
	var p := Vector3(10, 1.0, -1.5)
	var hit := _ray(root, p, p + Vector3(0, 0, -3))
	assert_false(hit.is_empty(), "north wall of tunnel A")
	var waters := root.find_children("Water*", "MeshInstance3D", true, false)
	assert_true(waters.size() >= 3, "water in both tunnels and the basin")
	for w: MeshInstance3D in waters:
		assert_true(w.global_position.y < -0.1, "water below the walkway")

func test_has_three_labs() -> void:
	var root := await _level()
	var labs := 0
	for n in root.get_children():
		if n.name.begins_with("Lab"):
			labs += 1
	assert_true(labs >= 3, "labs: %d" % labs)

func test_no_chunk_is_lit_by_more_lights_than_the_renderer_allows() -> void:
	var root := await _level()
	var lights := root.find_children("*", "OmniLight3D", true, false)
	var limit: int = ProjectSettings.get_setting("rendering/limits/opengl/max_lights_per_object") - 1  # room for the flashlight
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = mi.global_transform * mi.get_aabb()
		var n := 0
		for l: OmniLight3D in lights:
			if box.grow(l.omni_range).has_point(l.global_position):
				n += 1
		assert_true(n <= limit, "%s lit by %d lights" % [mi.name, n])

func _cam(root: Node3D, at: Vector3, yaw := 0.0) -> WalkCam:
	var cam := WalkCam.new()
	cam.position = at
	cam.rotation.y = yaw
	root.add_child(cam)
	return cam

func test_walk_cam_walks_forward() -> void:
	var root := await _level()
	var cam := _cam(root, Vector3(10, 0.05, 1.5), -PI / 2)  # facing east, along the tunnel
	await frames(5)
	var start := cam.global_position
	cam.move_input = Vector2(0, -1)  # forward
	await frames(30)
	assert_true(cam.global_position.x > start.x + 1.0, "moved forward: %s -> %s" % [start, cam.global_position])
	assert_near(cam.global_position.y, 0.0, 0.1, "stays on the walkway")

func test_walk_cam_climbs_the_ladder() -> void:
	var root := await _level()
	var cam := _cam(root, SewerBuilder.LADDER_BOTTOM, PI)  # facing the ladder (south)
	await frames(5)
	cam.move_input = Vector2(0, -1)
	await frames(60)
	assert_true(cam.global_position.y > 1.5, "climbed: y %f" % cam.global_position.y)

func test_flashlight_toggles() -> void:
	var root := await _level()
	var cam := _cam(root, Vector3(10, 0.05, 1.5))
	await frames(1)
	var was := cam.flashlight.visible
	cam.toggle_flashlight()
	assert_true(cam.flashlight.visible != was)

func test_teleport_moves_to_point_of_interest() -> void:
	var root := await _level()
	var cam := _cam(root, Vector3(10, 0.05, 1.5))
	await frames(1)
	cam.teleport(SewerBuilder.POIS[3])
	assert_true(cam.global_position.distance_to(SewerBuilder.POIS[3]) < 0.01)

func test_sewer_scene_loads() -> void:
	var scene: PackedScene = load("res://scenes/sewer.tscn")
	var lvl: Node = scene.instantiate()
	add_node(lvl)
	await frames(3)
	assert_true(lvl.find_child("WalkCam", true, false) != null, "camera spawned")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

# ---- the voxel grid

func _grid(root: Node3D) -> VoxelWorld:
	return root.get_meta("voxels")

func test_grid_is_solid_in_walls_and_vault_and_empty_in_the_tunnel() -> void:
	var root := await _level()
	var g := _grid(root)
	assert_true(g != null, "level keeps its voxel grid")
	assert_true(g.is_solid(Vector3(10.05, 1.05, -2.35)), "north wall of tunnel A")
	assert_true(g.is_solid(Vector3(10.05, 1.05, 2.35)), "south wall of tunnel A")
	assert_true(g.is_solid(Vector3(10.05, 4.75, 0.05)), "top of the vault")
	assert_false(g.is_solid(Vector3(10.05, 1.05, 1.55)), "air above the walkway")
	assert_false(g.is_solid(Vector3(10.05, 4.45, 0.05)), "air under the vault top")
	assert_false(g.is_solid(Vector3(10.05, -0.25, 0.05)), "the water channel is open")
	assert_true(g.is_solid(Vector3(10.05, -0.05, 1.55)), "walkway")
	# the vault is a stepped curve, not a flat ceiling: at the side it is lower than in the middle
	assert_true(g.is_solid(Vector3(10.05, 3.75, -2.05)), "vault comes down at the side")
	assert_false(g.is_solid(Vector3(10.05, 3.75, 0.05)), "but is high in the middle")

func test_doorway_cells_are_empty_and_their_sides_solid() -> void:
	var root := await _level()
	var g := _grid(root)
	for d: Dictionary in SewerBuilder.DOORS:
		var c: Vector3 = d.pos + Vector3(0, 1.05, 0)
		var side: Vector3 = d.normal.cross(Vector3.UP)
		assert_false(g.is_solid(c), "doorway at %s is empty" % d.pos)
		assert_true(g.is_solid(c + side * 0.75), "wall beside doorway at %s" % d.pos)
		assert_true(g.is_solid(c - side * 0.75), "wall beside doorway at %s" % d.pos)
		assert_true(g.is_solid(d.pos + Vector3(0, 2.15, 0)), "lintel over doorway at %s" % d.pos)

func test_every_snapped_collider_sits_in_solid_voxels() -> void:
	var root := await _level()
	var g := _grid(root)
	var n := 0
	for cs: CollisionShape3D in root.find_children("*", "CollisionShape3D", true, false):
		if cs.has_meta("snapped"):
			n += 1
			if not g.is_solid(cs.global_position):
				_fail("collider at %s is not in the grid" % cs.global_position)
				return
	assert_true(n > 100, "snapped colliders: %d" % n)

func test_voxel_meshes_lie_on_the_grid() -> void:
	var root := await _level()
	var checked := 0
	for mi: MeshInstance3D in root.find_children("*_vox*", "MeshInstance3D", true, false):
		var verts: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i in range(0, verts.size(), 97):
			var v := mi.global_transform * verts[i]
			var off := (v * 10.0 - (v * 10.0).round()).abs()
			if off.x > 0.001 or off.y > 0.001 or off.z > 0.001:
				_fail("%s vertex %s is off the 10 cm grid" % [mi.name, v])
				return
			checked += 1
	assert_true(checked > 500, "vertices checked: %d" % checked)

func test_build_fits_the_time_budget() -> void:
	var root := Node3D.new()
	add_node(root)
	var t := Time.get_ticks_msec()
	SewerBuilder.build(root)
	var ms := Time.get_ticks_msec() - t
	print("    sewer build: %d ms, %d cells" % [ms, _grid(root).solid_cells()])
	assert_true(ms < 4000, "build took %d ms" % ms)

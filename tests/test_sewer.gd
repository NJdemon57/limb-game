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

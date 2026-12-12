extends TestCase

func test_carve_rebuild_under_2ms() -> void:
	var holder := Node3D.new()
	add_node(holder)
	var parts := []
	for i in 50:
		var vp := VoxelPart.new()
		vp.setup(VoxelGrid.new(Vector3i(12, 14, 7)), "torso", Color.GRAY, null, null)
		holder.add_child(vp)
		parts.append(vp)
	var t0 := Time.get_ticks_usec()
	for vp in parts:
		vp.carve_world(vp.global_position + Vector3(0, 0, -0.3), Vector3(0, 0, 1), Wound.Kind.KNIFE)
	var avg_ms := (Time.get_ticks_usec() - t0) / 1000.0 / parts.size()
	print("    carve+rebuild torso avg: %.3f ms" % avg_ms)
	assert_true(avg_ms < 2.0, "avg %.3f ms" % avg_ms)

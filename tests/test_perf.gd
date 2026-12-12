extends TestCase

## Speed limit for one hit on the biggest part. Timed in 3 batches and the fastest batch is
## used, so a busy machine (other processes) doesn't fail it; a real slowdown still does.
func test_carve_rebuild_under_2ms() -> void:
	var holder := Node3D.new()
	add_node(holder)
	var best := INF
	for batch in 3:
		var parts := []
		for i in 20:
			var vp := VoxelPart.new()
			vp.setup(VoxelGrid.new(Vector3i(12, 14, 7)), "torso", Color.GRAY, null, null)
			holder.add_child(vp)
			parts.append(vp)
		var t0 := Time.get_ticks_usec()
		for vp in parts:
			vp.carve_world(vp.global_position + Vector3(0, 0, -0.3), Vector3(0, 0, 1), Wound.Kind.KNIFE)
		best = minf(best, (Time.get_ticks_usec() - t0) / 1000.0 / parts.size())
	print("    carve+rebuild torso, best batch avg: %.3f ms" % best)
	assert_true(best < 2.0, "avg %.3f ms" % best)

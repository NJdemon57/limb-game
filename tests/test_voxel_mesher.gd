extends TestCase

const C := Color(0.5, 0.6, 0.7)

func test_cube_has_24_faces() -> void:
	var m := VoxelMesher.build(VoxelGrid.new(Vector3i(2, 2, 2)), C, 0.05)
	assert_eq(VoxelMesher.face_count(m), 24)

func test_carved_corner_faces() -> void:
	var g := VoxelGrid.new(Vector3i(2, 2, 2))
	g.carve([Vector3i(0, 0, 0)])
	assert_eq(VoxelMesher.face_count(VoxelMesher.build(g, C, 0.05)), 24)

func test_cut_faces_are_dark() -> void:
	var g := VoxelGrid.new(Vector3i(3, 3, 3))
	var m := VoxelMesher.build(g, C, 0.05)
	assert_false(_has_color(m, C.darkened(0.45)), "uncut grid has no cut faces")
	g.carve([Vector3i(1, 1, 0)])
	assert_true(_has_color(VoxelMesher.build(g, C, 0.05), C.darkened(0.45)))

func test_mesh_is_centred() -> void:
	var m := VoxelMesher.build(VoxelGrid.new(Vector3i(4, 2, 2)), C, 0.05)
	var aabb := m.get_aabb()
	assert_near(aabb.position.x, -0.1)
	assert_near(aabb.size.x, 0.2)

func test_empty_grid_mesh() -> void:
	var g := VoxelGrid.new(Vector3i(1, 1, 1))
	g.carve([Vector3i(0, 0, 0)])
	assert_eq(VoxelMesher.build(g, C, 0.05).get_surface_count(), 0)

func _has_color(m: ArrayMesh, c: Color) -> bool:
	if m.get_surface_count() == 0:
		return false
	for v in m.surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
		if absf(v.r - c.r) < 0.006 and absf(v.g - c.g) < 0.006 and absf(v.b - c.b) < 0.006:
			return true
	return false

func test_faces_wind_clockwise_from_outside() -> void:
	# Godot draws the side whose corners run clockwise as seen by the viewer; the outside must be that side
	var m := VoxelMesher.build(VoxelGrid.new(Vector3i(1, 1, 1)), C, 0.05)
	var a: Array = m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	for t in v.size() / 3:
		var cross := (v[t * 3 + 1] - v[t * 3]).cross(v[t * 3 + 2] - v[t * 3])
		assert_true(cross.dot(n[t * 3]) < 0.0, "triangle %d faces inward" % t)

func test_trimmed_cells_leave_skin_not_cuts() -> void:
	var g := VoxelGrid.new(Vector3i(3, 3, 3))
	g.trim([Vector3i(1, 2, 1), Vector3i(0, 2, 0)])
	assert_false(_has_color(VoxelMesher.build(g, C, 0.05), C.darkened(0.45)))

func test_wound_beside_a_trim_is_still_dark() -> void:
	var g := VoxelGrid.new(Vector3i(3, 3, 3))
	g.trim([Vector3i(0, 2, 0)])
	g.carve([Vector3i(1, 2, 1)])
	assert_true(_has_color(VoxelMesher.build(g, C, 0.05), C.darkened(0.45)))

extends TestCase

func _layer(g: VoxelGrid, y: int, skip := Vector3i(-1, -1, -1)) -> Array:
	var out := []
	for x in g.size.x:
		for z in g.size.z:
			var c := Vector3i(x, y, z)
			if c != skip:
				out.append(c)
	return out

func test_full_grid_count() -> void:
	assert_eq(VoxelGrid.new(Vector3i(4, 14, 4)).count(), 224)

func test_carve_counts_only_solid() -> void:
	var g := VoxelGrid.new(Vector3i(2, 2, 2))
	assert_eq(g.carve([Vector3i(0, 0, 0)]), 1)
	assert_eq(g.carve([Vector3i(0, 0, 0)]), 0)
	assert_eq(g.carve([Vector3i(9, 9, 9)]), 0, "out of bounds")
	assert_eq(g.count(), 7)

func test_split_drops_part_below_cut() -> void:
	var g := VoxelGrid.new(Vector3i(4, 14, 4), VoxelGrid.Anchor.TOP)
	g.carve(_layer(g, 5))
	var pieces := g.split_disconnected()
	assert_eq(pieces.size(), 1)
	var p: VoxelGrid = pieces[0]
	assert_eq(p.size, Vector3i(4, 5, 4))
	assert_eq(p.offset, Vector3i(0, 0, 0))
	assert_eq(p.count(), 80)
	assert_eq(p.anchor, VoxelGrid.Anchor.NONE)
	assert_eq(g.count(), 128)
	assert_false(g.end_attached())

func test_partial_cut_keeps_limb() -> void:
	var g := VoxelGrid.new(Vector3i(4, 14, 4), VoxelGrid.Anchor.TOP)
	g.carve(_layer(g, 5, Vector3i(2, 5, 1)))
	assert_eq(g.split_disconnected().size(), 0)
	assert_true(g.end_attached())

func test_bottom_anchor() -> void:
	var g := VoxelGrid.new(Vector3i(3, 6, 3), VoxelGrid.Anchor.BOTTOM)
	g.carve(_layer(g, 2))
	var pieces := g.split_disconnected()
	assert_eq(pieces.size(), 1)
	assert_eq((pieces[0] as VoxelGrid).offset, Vector3i(0, 3, 0))
	assert_eq(g.count(), 18)

func test_none_anchor_keeps_largest() -> void:
	var g := VoxelGrid.new(Vector3i(2, 10, 2))
	g.carve(_layer(g, 2))
	var pieces := g.split_disconnected()
	assert_eq(pieces.size(), 1)
	assert_eq((pieces[0] as VoxelGrid).size, Vector3i(2, 2, 2))
	assert_eq(g.count(), 28)
	assert_true(g.end_attached())

func test_split_piece_offsets_accumulate() -> void:
	var g := VoxelGrid.new(Vector3i(2, 10, 2))
	g.carve(_layer(g, 6))
	var p: VoxelGrid = g.split_disconnected()[0]  # y 7..9 is smaller
	assert_eq(p.offset, Vector3i(0, 7, 0))
	assert_eq(p.root_size, Vector3i(2, 10, 2))
	p.carve(_layer(p, 1))
	var q: VoxelGrid = p.split_disconnected()[0]
	assert_true(q.offset.y == 7 or q.offset.y == 9)

func test_raycast_hits_first_solid() -> void:
	var g := VoxelGrid.new(Vector3i(4, 14, 4))
	var h := g.raycast(Vector3(-1, 7.5, 2.5), Vector3(1, 0, 0), 100.0)
	assert_eq(h.get("cell"), Vector3i(0, 7, 2))
	assert_eq(h.get("normal"), Vector3i(-1, 0, 0))
	assert_near(h.get("t", -1.0), 1.0)

func test_raycast_passes_through_hole() -> void:
	var g := VoxelGrid.new(Vector3i(4, 14, 4))
	g.carve([Vector3i(0, 7, 2), Vector3i(1, 7, 2), Vector3i(2, 7, 2), Vector3i(3, 7, 2)])
	assert_true(g.raycast(Vector3(-1, 7.5, 2.5), Vector3(1, 0, 0), 100.0).is_empty())

func test_raycast_inside_hole_hits_wall() -> void:
	var g := VoxelGrid.new(Vector3i(4, 4, 4))
	g.carve([Vector3i(0, 1, 1), Vector3i(1, 1, 1)])
	var h := g.raycast(Vector3(-1, 1.5, 1.5), Vector3(1, 0, 0), 100.0)
	assert_eq(h.get("cell"), Vector3i(2, 1, 1))

func test_raycast_respects_max_t() -> void:
	var g := VoxelGrid.new(Vector3i(4, 4, 4))
	assert_true(g.raycast(Vector3(-5, 1.5, 1.5), Vector3(1, 0, 0), 2.0).is_empty())

func test_skin_face() -> void:
	var g := VoxelGrid.new(Vector3i(3, 3, 3))
	assert_true(g.is_skin_face(Vector3i(0, 0, 0), Vector3i(-1, 0, 0)))
	assert_false(g.is_skin_face(Vector3i(1, 0, 0), Vector3i(-1, 0, 0)))

func test_trim_removes_cells_from_the_shape() -> void:
	var g := VoxelGrid.new(Vector3i(3, 3, 3))
	g.trim([Vector3i(0, 2, 0)])
	assert_eq(g.count(), 26)
	assert_false(g.is_solid(Vector3i(0, 2, 0)))
	assert_eq(g.shape_row(2, 0), 0b110, "trimmed cell is not part of the shape")
	assert_eq(g.shape_row(1, 0), 0b111)
	assert_eq(g.shape_row(3, 0), 0, "outside the part")

func test_untrimmed_shape_is_the_full_box() -> void:
	var g := VoxelGrid.new(Vector3i(4, 2, 2))
	assert_eq(g.shape_row(1, 1), 0b1111)
	assert_eq(g.shape_row(-1, 0), 0)

func test_split_pieces_keep_the_shape() -> void:
	var g := VoxelGrid.new(Vector3i(5, 1, 1))
	g.trim([Vector3i(0, 0, 0)])
	g.carve([Vector3i(2, 0, 0)])
	var pieces := g.split_disconnected()
	assert_eq(pieces.size(), 1)
	assert_eq(pieces[0].shape_row(0, 0), 0b11110)

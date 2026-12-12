extends TestCase

func _ys(cells: Array) -> Dictionary:
	var d := {}
	for c in cells: d[c.y] = true
	return d

func test_knife_cells() -> void:
	var cells := Wound.cells(Wound.Kind.KNIFE, Vector3i(0, 7, 2), Vector3(1, 0, 0), Vector3i(5, 16, 5))
	assert_eq(cells.size(), 10)
	for c in cells:
		assert_true(c.y == 7 and c.x >= 0 and c.x <= 1 and c.z >= 0 and c.z <= 4, str(c))

func test_depth_follows_direction_sign() -> void:
	var cells := Wound.cells(Wound.Kind.KNIFE, Vector3i(4, 7, 2), Vector3(-1, 0, 0.2), Vector3i(5, 16, 5))
	for c in cells:
		assert_true(c.x == 4 or c.x == 3, str(c))

func test_claw_three_lines() -> void:
	var cells := Wound.cells(Wound.Kind.CLAW, Vector3i(0, 7, 2), Vector3(1, 0, 0), Vector3i(5, 16, 5))
	assert_eq(_ys(cells).keys().size(), 3)
	assert_true(_ys(cells).has(5) and _ys(cells).has(7) and _ys(cells).has(9))
	assert_eq(cells.size(), 30)

func test_arrow_depth() -> void:
	var cells := Wound.cells(Wound.Kind.ARROW, Vector3i(2, 7, 0), Vector3(0, 0, 1), Vector3i(5, 16, 5))
	assert_eq(cells.size(), 5)
	for c in cells:
		assert_true(c.x == 2 and c.y == 7)

func test_slash_from_above_runs_along_x() -> void:
	var cells := Wound.cells(Wound.Kind.KNIFE, Vector3i(2, 15, 2), Vector3(0, -1, 0), Vector3i(5, 16, 5))
	assert_eq(cells.size(), 10)
	for c in cells:
		assert_true(c.z == 2 and (c.y == 15 or c.y == 14))

func test_blunt_is_shallow_disc() -> void:
	var cells := Wound.cells(Wound.Kind.BLUNT, Vector3i(0, 7, 2), Vector3(1, 0, 0), Vector3i(5, 16, 5))
	for c in cells:
		assert_eq(c.x, 0)
	assert_eq(cells.size(), 13)

func test_cells_clipped() -> void:
	var size := Vector3i(4, 14, 4)
	for c in Wound.cells(Wound.Kind.SWORD, Vector3i(0, 7, 0), Vector3(1, 0, 0), size):
		assert_true(c.x >= 0 and c.z >= 0 and c.x < 4 and c.z < 4 and c.y < 14, str(c))

func test_bullet_wound_is_deep_narrow() -> void:
	var cells := Wound.cells(Wound.Kind.BULLET, Vector3i(5, 5, 0), Vector3(0, 0, 1), Vector3i(10, 10, 10))
	assert_eq(cells.size(), 6)
	for c in cells:
		assert_true(c.x == 5 and c.y == 5, str(c))

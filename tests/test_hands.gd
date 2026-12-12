extends TestCase

var drops: Array = []

func _make() -> Array:
	var b := LimbBody.new()
	var h := Hands.new(b)
	h.dropped.connect(func(i): drops.append(i))
	return [b, h]

func test_two_arms_can_hold_bow() -> void:
	var p := _make()
	assert_true(p[1].pick_up(ItemData.bow()))
	assert_eq(p[1].held.id, "bow")

func test_one_arm_cannot_pick_bow() -> void:
	var p := _make(); p[0].remove_limb("arm_l")
	assert_false(p[1].pick_up(ItemData.bow()))
	assert_eq(p[1].held, null)

func test_one_arm_can_hold_stick() -> void:
	var p := _make(); p[0].remove_limb("arm_r")
	assert_true(p[1].pick_up(ItemData.stick()))

func test_no_arms_holds_nothing() -> void:
	var p := _make(); p[0].remove_limb("arm_r"); p[0].remove_limb("arm_l")
	assert_false(p[1].pick_up(ItemData.stick()))

func test_losing_arm_drops_bow() -> void:
	var p := _make(); p[1].pick_up(ItemData.bow())
	p[0].remove_limb("arm_l")
	assert_eq(p[1].held, null)
	assert_eq(drops.size(), 1)
	assert_eq(drops[0].id, "bow")

func test_losing_one_arm_keeps_stick() -> void:
	var p := _make(); p[1].pick_up(ItemData.stick())
	p[0].remove_limb("arm_l")
	assert_eq(p[1].held.id, "stick")
	p[0].remove_limb("arm_r")
	assert_eq(p[1].held, null)
	assert_eq(drops.size(), 1)

func test_dead_cannot_pick_up() -> void:
	var p := _make(); p[0].kill()
	assert_false(p[1].pick_up(ItemData.stick()))

func test_pick_up_replaces_by_dropping() -> void:
	var p := _make(); p[1].pick_up(ItemData.stick())
	assert_true(p[1].pick_up(ItemData.bow()))
	assert_eq(drops.size(), 1)
	assert_eq(drops[0].id, "stick")

func test_drop_returns_item() -> void:
	var p := _make(); p[1].pick_up(ItemData.stick())
	assert_eq(p[1].drop().id, "stick")
	assert_eq(p[1].drop(), null)

func test_death_drops_item() -> void:
	var p := _make(); p[1].pick_up(ItemData.stick())
	p[0].kill()
	assert_eq(p[1].held, null)
	assert_eq(drops.size(), 1)

func test_stump_arm_drops_bow() -> void:
	var p := _make()
	p[1].pick_up(ItemData.bow())
	p[0].disable_limb("arm_l")
	assert_eq(p[1].held, null)
	assert_eq(drops.size(), 1)

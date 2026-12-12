extends TestCase

var lost: Array[String] = []
var deaths := 0

func _make() -> LimbBody:
	var b := LimbBody.new()
	b.limb_lost.connect(func(l): lost.append(l))
	b.died.connect(func(): deaths += 1)
	return b

func test_full_body_walks() -> void:
	assert_eq(_make().locomotion_mode(), Locomotion.Mode.WALK)

func test_one_leg_hops() -> void:
	var b := _make(); b.remove_limb("leg_l")
	assert_eq(b.locomotion_mode(), Locomotion.Mode.HOP)

func test_no_legs_crawls() -> void:
	var b := _make(); b.remove_limb("leg_l"); b.remove_limb("leg_r")
	assert_eq(b.locomotion_mode(), Locomotion.Mode.CRAWL)

func test_no_limbs_wriggles() -> void:
	var b := _make()
	for l in ["leg_l", "leg_r", "arm_l", "arm_r"]: b.remove_limb(l)
	assert_eq(b.locomotion_mode(), Locomotion.Mode.WRIGGLE)
	assert_true(b.alive)

func test_damage_removes_limb_at_zero() -> void:
	var b := _make()
	b.damage("leg_l", 20)
	assert_true(b.has_limb("leg_l"))
	assert_near(b.hp("leg_l"), 30.0)
	b.damage("leg_l", 30)
	assert_false(b.has_limb("leg_l"))
	assert_eq(lost, ["leg_l"] as Array[String])

func test_remove_twice_is_noop() -> void:
	var b := _make()
	assert_true(b.remove_limb("arm_r"))
	assert_false(b.remove_limb("arm_r"))
	b.damage("arm_r", 100)
	assert_eq(lost.size(), 1)

func test_head_loss_kills() -> void:
	var b := _make()
	b.damage("head", 30)
	assert_false(b.alive)
	assert_eq(deaths, 1)

func test_torso_loss_kills() -> void:
	var b := _make()
	b.damage("torso", 100)
	assert_false(b.alive)
	assert_eq(deaths, 1)

func test_dead_ignores_damage() -> void:
	var b := _make()
	b.kill()
	b.damage("arm_l", 100)
	assert_false(b.remove_limb("leg_l"))
	b.kill()
	assert_true(b.has_limb("arm_l"))
	assert_eq(lost.size(), 0)
	assert_eq(deaths, 1)

func test_reset_restores_all() -> void:
	var b := _make()
	b.remove_limb("leg_l"); b.damage("arm_l", 10); b.kill()
	b.reset()
	assert_true(b.alive)
	for l in LimbBody.LIMBS:
		assert_true(b.has_limb(l), l)
		assert_near(b.hp(l), LimbBody.MAX_HP[l])

func test_counts() -> void:
	var b := _make(); b.remove_limb("arm_l"); b.remove_limb("leg_r")
	assert_eq(b.arm_count(), 1)
	assert_eq(b.leg_count(), 1)

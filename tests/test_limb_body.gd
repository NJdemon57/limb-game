extends TestCase

var lost: Array[String] = []
var disabled: Array[String] = []
var deaths := 0

func _make() -> LimbBody:
	var b := LimbBody.new()
	b.limb_lost.connect(func(l): lost.append(l))
	b.limb_disabled.connect(func(l): disabled.append(l))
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

func test_limb_damage_ignored() -> void:
	var b := _make()
	b.damage("leg_l", 999)
	assert_true(b.has_limb("leg_l"))
	assert_eq(lost.size(), 0)

func test_disable_makes_stump() -> void:
	var b := _make()
	assert_true(b.disable_limb("leg_l"))
	assert_eq(b.state("leg_l"), LimbBody.State.STUMP)
	assert_false(b.has_limb("leg_l"))
	assert_true(b.is_attached("leg_l"))
	assert_eq(b.locomotion_mode(), Locomotion.Mode.HOP)
	assert_eq(disabled, ["leg_l"] as Array[String])
	assert_false(b.disable_limb("leg_l"), "already a stump")
	assert_eq(lost.size(), 0)

func test_remove_stump_emits_lost_only() -> void:
	var b := _make()
	b.disable_limb("arm_l")
	assert_true(b.remove_limb("arm_l"))
	assert_eq(b.state("arm_l"), LimbBody.State.GONE)
	assert_eq(disabled, ["arm_l"] as Array[String])
	assert_eq(lost, ["arm_l"] as Array[String])

func test_remove_present_emits_both() -> void:
	var b := _make()
	b.remove_limb("leg_r")
	assert_eq(disabled, ["leg_r"] as Array[String])
	assert_eq(lost, ["leg_r"] as Array[String])

func test_vital_kept_on_ragdoll() -> void:
	var b := _make()
	b.kill()
	assert_true(b.has_limb("head"), "killed, not beheaded")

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
	b.remove_limb("leg_l"); b.disable_limb("arm_l"); b.damage("torso", 10); b.kill()
	b.reset()
	assert_true(b.alive)
	for l in LimbBody.LIMBS:
		assert_true(b.has_limb(l), l)
		assert_eq(b.state(l), LimbBody.State.PRESENT)
	for l in LimbBody.VITAL_HP:
		assert_near(b.hp(l), LimbBody.VITAL_HP[l])

func test_counts() -> void:
	var b := _make(); b.remove_limb("arm_l"); b.remove_limb("leg_r")
	assert_eq(b.arm_count(), 1)
	assert_eq(b.leg_count(), 1)

func test_custom_max_hp() -> void:
	var b := LimbBody.new()
	b.max_hp = {"head": 90.0, "torso": 300.0}
	b.reset()
	assert_near(b.hp("torso"), 300.0)
	b.damage("torso", 299.0)
	assert_true(b.alive)
	b.damage("torso", 1.0)
	assert_false(b.alive)

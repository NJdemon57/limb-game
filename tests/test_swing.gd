extends TestCase

var player: Player
var creature: Creature
var hits := 0

## The player in first person with a still creature right in front (1.4 m ahead).
func _setup(item: ItemData) -> void:
	var world := Node3D.new()
	add_node(world)
	RoomBuilder.build(world)
	player = Player.new()
	player.position = Vector3(0, 0.05, 6)
	world.add_child(player)
	creature = Creature.new()
	creature.position = Vector3(0, 0.05, 4.6)
	world.add_child(creature)
	hits = 0
	creature.rig.reacted.connect(func(_p, _d, _s): hits += 1)
	if item: player.hands.pick_up(item)
	player.set_first_person(true)
	player.set_look(0.0, -0.35)  # look down at the creature's chest
	await frames(20)

func test_knife_lands_at_the_strike_not_the_click() -> void:
	await _setup(ItemData.knife())
	player.begin_attack()
	await frames(1)
	assert_eq(hits, 0, "nothing on the click")
	await frames(9)  # ~0.17 s
	assert_eq(hits, 1, "knife strike landed")

func test_sword_winds_up_longer() -> void:
	await _setup(ItemData.sword())
	player.begin_attack()
	await frames(9)  # 0.15 s: still winding up
	assert_eq(hits, 0, "sword still winding up")
	await frames(10)  # ~0.32 s
	assert_eq(hits, 1, "sword strike landed")

func test_one_swing_at_a_time() -> void:
	await _setup(ItemData.sword())
	player.begin_attack()
	await frames(3)
	player.begin_attack()
	await frames(30)
	assert_eq(hits, 1, "the second click mid-swing did nothing")

## Records the working arm's sweep (rotation about the vertical) over one swing.
func _sweep() -> Array:
	var ys := []
	player.begin_attack()
	for i in 36:
		await frames(1)
		ys.append(player.rig.part("arm_r").rotation.y)
	return ys

func test_slash_sweeps_across_and_alternates() -> void:
	await _setup(ItemData.sword())
	var first := await _sweep()
	assert_true(first.min() < -0.5 and first.max() > 0.5, "wide arc: %f..%f" % [first.min(), first.max()])
	assert_true(first.find(first.min()) < first.find(first.max()), "first slash goes from the right to the left")
	await frames(10)
	var second := await _sweep()
	assert_true(second.find(second.max()) < second.find(second.min()), "next slash comes back the other way")

func test_sword_twists_the_torso() -> void:
	await _setup(ItemData.sword())
	var most := 0.0
	player.begin_attack()
	for i in 36:
		await frames(1)
		most = maxf(most, absf(player.rig.part("torso").rotation.y))
	assert_true(most > 0.2, "torso turns into the slash: %f" % most)

func test_hand_sweeps_across_the_view_in_first_person() -> void:
	await _setup(ItemData.sword())
	var xs := []
	var seen := false
	player.begin_attack()
	for i in 36:
		await frames(1)
		var l := player.camera().to_local(player.rig.hand_point("arm_r"))
		xs.append(l.x)
		if l.z < 0.0 and absf(l.x) < 0.3: seen = true
	assert_true(xs.max() > 0.15 and xs.min() < -0.15, "hand crosses the screen: %f..%f" % [xs.min(), xs.max()])
	assert_true(seen, "hand passes in front of the eyes")

func test_punch_straightens_the_elbow() -> void:
	await _setup(null)
	var most := 0.0
	var least := 9.0
	player.begin_attack()
	for i in 24:
		await frames(1)
		var e: float = player.rig.lower("arm_r").rotation.x
		most = maxf(most, e)
		least = minf(least, e)
	assert_true(most > 1.2, "fist pulled back with a bent elbow: %f" % most)
	assert_true(least < 0.3, "arm straightens into the punch: %f" % least)

func test_bow_still_fires_on_the_click() -> void:
	await _setup(ItemData.bow())
	var before := tree.get_nodes_in_group("arrows").size()
	player.begin_attack()
	assert_eq(tree.get_nodes_in_group("arrows").size(), before + 1, "arrow out at once")

func test_blade_lines_up_with_the_arm_in_a_slash() -> void:
	await _setup(ItemData.sword())
	player.begin_attack()
	await frames(13)  # ~0.22 s: the strike
	var blade := -player.held_visual().global_basis.z.normalized()
	assert_true(absf(blade.y) < 0.5, "blade sweeps flat, not standing up: %s" % blade)
	assert_true(blade.dot(-player.camera().global_basis.z) > 0.5, "blade points ahead at the strike: %s" % blade)

func test_blade_crosses_the_middle_of_the_view_at_the_strike() -> void:
	await _setup(ItemData.sword())
	player.set_look(0.0, 0.0)
	player.begin_attack()
	await frames(13)  # ~0.22 s: the strike
	var v := player.held_visual()
	var tip := player.camera().to_local(v.global_position - v.global_basis.z.normalized() * 0.5)
	var down := rad_to_deg(atan2(-tip.y, -tip.z))
	var side := rad_to_deg(atan2(absf(tip.x), -tip.z))
	assert_true(tip.z < 0.0 and down < 12.0 and side < 25.0, "tip near the centre: %.0f deg down, %.0f sideways" % [down, side])

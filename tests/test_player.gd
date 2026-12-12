extends TestCase

var main: Node3D
var player: Player

func _setup() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.spawn_creature = false
	add_node(main)
	player = main.player
	await frames(20) # settle on floor

func _hold(action: String, seconds: float) -> void:
	Input.action_press(action)
	await frames(int(seconds * 60))
	Input.action_release(action)

func _tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)
	await frames(1)

func _dist_walked(seconds: float) -> float:
	var p0 := player.global_position
	await _hold("move_forward", seconds)
	var d := player.global_position - p0
	d.y = 0
	return d.length()

func test_walk_moves_forward() -> void:
	await _setup()
	var z0 := player.global_position.z
	await _hold("move_forward", 1.0)
	assert_true(player.global_position.z < z0 - 2.0, "%f -> %f" % [z0, player.global_position.z])

func test_one_leg_slower_than_two() -> void:
	await _setup()
	var two := await _dist_walked(2.0)
	await _tap("reset"); await frames(10)
	await _tap("cut_leg_l"); await frames(10)
	var one := await _dist_walked(2.0)
	assert_true(one > 1.0, "still moves: %f" % one)
	assert_true(one < two * 0.75, "one leg %f vs two %f" % [one, two])

func test_no_legs_body_low() -> void:
	await _setup()
	await _tap("cut_leg_l"); await _tap("cut_leg_r")
	await frames(30)
	assert_true(player.capsule_height() < 0.8, str(player.capsule_height()))
	assert_true(player.camera_height() < 1.0, str(player.camera_height()))
	var moved := await _dist_walked(2.0)
	assert_true(moved > 0.5 and moved < 3.5, "crawl distance %f" % moved)

func test_kill_becomes_ragdoll() -> void:
	await _setup()
	await _tap("kill")
	assert_false(player.rig.is_live_visible())
	var bodies := tree.get_nodes_in_group("debris").filter(func(n): return n is RigidBody3D)
	assert_true(bodies.size() >= 1)

func test_dead_player_ignores_input() -> void:
	await _setup()
	await _tap("kill")
	var p0 := player.global_position
	await _hold("move_forward", 1.0)
	await _tap("cut_arm_l")
	assert_true(player.global_position.distance_to(p0) < 0.05)

func test_reset_restores_body() -> void:
	await _setup()
	await _tap("cut_leg_l"); await _tap("kill")
	await frames(5)
	await _tap("reset"); await frames(5)
	assert_eq(tree.get_nodes_in_group("debris").filter(func(n): return not n.is_queued_for_deletion()).size(), 0)
	assert_true(player.body.alive)
	for l in LimbBody.LIMBS: assert_true(player.rig.part(l) != null, l)
	var d := await _dist_walked(1.0)
	assert_true(d > 2.0, "walks after reset: %f" % d)

func test_player_pushes_debris() -> void:
	await _setup()
	await _tap("cut_arm_l")
	await frames(90)
	var limb: RigidBody3D = tree.get_nodes_in_group("debris")[0]
	# put the severed arm right in front of the player
	limb.global_position = player.global_position + Vector3(0, 0.3, -1.2)
	limb.linear_velocity = Vector3.ZERO
	await frames(30)
	var p0 := limb.global_position
	await _hold("move_forward", 1.0)
	assert_true(limb.global_position.distance_to(p0) > 0.3, "pushed %f" % limb.global_position.distance_to(p0))

func test_pickup_bow_and_lose_arm_drops_it() -> void:
	await _setup()
	var bow: Node3D = main.find_pickup("bow")
	player.global_position = bow.global_position + Vector3(0, 0.2, 0.6)
	await frames(10)
	await _tap("pickup")
	assert_eq(player.hands.held.id, "bow")
	await _tap("cut_arm_r")
	assert_eq(player.hands.held, null)
	await frames(5)
	assert_true(main.find_pickup("bow") != null, "bow back on the floor")

var _last_rig: BodyRig

func _target_ahead(dist: float) -> LimbBody:
	var holder := Node3D.new()
	add_node(holder)
	holder.global_position = player.global_position + Vector3(0, 0, -dist)
	var rig := BodyRig.new()
	holder.add_child(rig)
	var b := LimbBody.new()
	rig.build(b)
	_last_rig = rig
	return b

func _total_hp(b: LimbBody) -> float:
	return b.hp("head") + b.hp("torso")  # only head and torso have health

func test_player_punch_damages_target() -> void:
	await _setup()
	var b := _target_ahead(1.2)
	await frames(2)
	await _tap("attack")
	await frames(12)  # the blow lands at the swing's strike moment
	assert_near(_total_hp(b), 130.0 - 10.0)

func test_stick_hits_harder() -> void:
	await _setup()
	player.hands.pick_up(ItemData.stick())
	var b := _target_ahead(1.6)
	await frames(2)
	await _tap("attack")
	await frames(12)  # the blow lands at the swing's strike moment
	assert_near(_total_hp(b), 130.0 - 25.0)

func test_bow_shoots_arrow() -> void:
	await _setup()
	player.hands.pick_up(ItemData.bow())
	var b := _target_ahead(6.0)
	var rig: BodyRig = _last_rig
	await frames(2)
	var full := rig.wholeness()
	await _tap("attack")
	await frames(30)
	assert_eq(tree.get_nodes_in_group("arrows").size(), 1)
	assert_true(rig.wholeness() < full, "the arrow carved the target")
	assert_true(b.alive)

func test_attack_has_cooldown() -> void:
	await _setup()
	var b := _target_ahead(1.2)
	await frames(2)
	await _tap("attack")
	await _tap("attack")
	await frames(30)
	assert_near(_total_hp(b), 120.0)

func _torso_y() -> float:
	for d in tree.get_nodes_in_group("debris"):
		if d is RigidBody3D and d.get_meta("limb") == "torso": return d.global_position.y
	return -1.0

func test_beheaded_player_collapses() -> void:
	await _setup()
	await _tap("cut_head")
	await frames(150)
	assert_true(_torso_y() < 0.8 and _torso_y() > -0.5, "torso at %f" % _torso_y())

func test_killed_player_collapses() -> void:
	await _setup()
	await _tap("kill")
	await frames(150)
	assert_true(_torso_y() < 0.8 and _torso_y() > -0.5, "torso at %f" % _torso_y())

func test_reset_keeps_held_bow_in_world() -> void:
	await _setup()
	var bow: Pickup = main.find_pickup("bow")
	player.global_position = bow.global_position + Vector3(0, 0.2, 0.6)
	await frames(10)
	await _tap("pickup")
	assert_eq(player.hands.held.id, "bow")
	await _tap("reset")
	await frames(5)
	assert_true(main.find_pickup("bow") != null, "bow still exists after reset")
	assert_eq(player.hands.held, null)


func test_reset_returns_items_to_start() -> void:
	await _setup()
	var bow: Pickup = main.find_pickup("bow")
	var start: Vector3 = bow.global_position
	bow.global_position = Vector3(-6, 1, 6)
	player.hands.pick_up(ItemData.stick())
	main.find_pickup("stick").queue_free()
	await frames(10)
	await _tap("reset")
	await frames(30)
	var bows := tree.get_nodes_in_group("pickups").filter(func(p): return p.item.id == "bow" and not p.is_queued_for_deletion())
	var sticks := tree.get_nodes_in_group("pickups").filter(func(p): return p.item.id == "stick" and not p.is_queued_for_deletion())
	assert_eq(bows.size(), 1, "one bow")
	assert_eq(sticks.size(), 1, "one stick")
	var d: Vector3 = bows[0].global_position - start
	d.y = 0
	assert_true(d.length() < 0.5, "bow back at start, off by %f" % d.length())

func test_reset_returns_creature() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_node(main)
	player = main.player
	await frames(10)
	var start: Vector3 = main.creature.global_position
	main.creature.body.remove_limb("leg_l")
	main.creature.global_position = Vector3(3, 0.05, 3)
	main.creature.dormant = false
	await frames(5)
	await _tap("reset")
	await frames(5)
	var c: Creature = main.creature
	assert_true(is_instance_valid(c) and c.body.alive)
	for l in LimbBody.LIMBS: assert_true(c.rig.part(l) != null, l)
	assert_true(c.dormant, "asleep again")
	assert_true(c.global_position.distance_to(start) < 0.3, "back at start")
	assert_eq(tree.get_nodes_in_group("debris").filter(func(n): return not n.is_queued_for_deletion()).size(), 0, "no leftover limbs")

func test_reset_after_creature_died() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_node(main)
	player = main.player
	await frames(10)
	main.creature.body.kill()
	await frames(5)
	await _tap("reset")
	await frames(5)
	assert_true(main.creature.body.alive)
	assert_true(main.creature.rig.is_live_visible())

func test_hops_are_short() -> void:
	await _setup()
	await _tap("cut_leg_l"); await frames(20)
	Input.action_press("move_forward")
	# measure the longest single hop: from take-off to landing
	var longest := 0.0
	var takeoff := Vector3.ZERO
	var airborne := false
	for i in 180:
		await tree.physics_frame
		if not player.is_on_floor() and not airborne:
			airborne = true; takeoff = player.global_position
		elif player.is_on_floor() and airborne:
			airborne = false
			var d := player.global_position - takeoff; d.y = 0
			longest = maxf(longest, d.length())
	Input.action_release("move_forward")
	assert_true(longest > 0.3, "still hops forward: %f" % longest)
	assert_true(longest < 1.45, "hop length %f m (was 1.75 before shortening)" % longest)
	assert_true(longest > 0.8, "not too short: %f m" % longest)

# --- knife and sword ---

func test_knife_and_sword_in_level() -> void:
	await _setup()
	assert_true(main.find_pickup("knife") != null, "knife")
	assert_true(main.find_pickup("sword") != null, "sword")
	assert_eq(ItemData.knife().hands_required, 1)
	assert_eq(ItemData.sword().hands_required, 1)

func test_reset_returns_blades() -> void:
	await _setup()
	for id in ["knife", "sword"]:
		main.find_pickup(id).global_position = Vector3(-6, 1, 6)
	await frames(5)
	await _tap("reset")
	await frames(30)
	for id in ["knife", "sword"]:
		var all := tree.get_nodes_in_group("pickups").filter(func(p): return p.item.id == id and not p.is_queued_for_deletion())
		assert_eq(all.size(), 1, id)
		var d: Vector3 = all[0].global_position - main.ITEM_STARTS[id]
		d.y = 0
		assert_true(d.length() < 0.5, "%s back at start, off by %f" % [id, d.length()])

func test_sword_cuts_target_leg() -> void:
	await _setup()
	player.hands.pick_up(ItemData.sword())
	var b := _target_ahead(2.0)
	await frames(2)
	var leg := _last_rig.voxel_part("leg_r").global_position
	for i in 2:
		assert_eq(player.strike(leg + Vector3(0, 0, 1.5), Vector3.FORWARD), "leg_r")
	assert_eq(b.state("leg_r"), LimbBody.State.STUMP)

func test_knife_needs_three_cuts() -> void:
	await _setup()
	player.hands.pick_up(ItemData.knife())
	var b := _target_ahead(2.0)
	await frames(2)
	var leg := _last_rig.voxel_part("leg_r").global_position
	for i in 2:
		player.strike(leg + Vector3(0, 0, 1.2), Vector3.FORWARD)
	assert_eq(b.state("leg_r"), LimbBody.State.PRESENT)
	player.strike(leg + Vector3(0, 0, 1.2), Vector3.FORWARD)
	assert_eq(b.state("leg_r"), LimbBody.State.STUMP)

func test_loose_objects_are_not_platforms() -> void:
	# standing on a pushed item or severed limb must not carry the character along with it
	await _setup()
	assert_eq(player.platform_floor_layers, BodyRig.LAYER_WORLD)
	assert_eq(player.platform_on_leave, CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING)
	var c := Creature.new()
	add_node(c)
	await frames(1)
	assert_eq(c.platform_floor_layers, BodyRig.LAYER_WORLD)
	assert_eq(c.platform_on_leave, CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING)

# --- running and stamina ---

func _run_dist(seconds: float) -> float:
	Input.action_press("sprint")
	var d := await _dist_walked(seconds)
	Input.action_release("sprint")
	return d

func test_sprint_is_faster() -> void:
	await _setup()
	var walk := await _dist_walked(1.0)
	main.reset_level(); await frames(20)
	var run := await _run_dist(1.0)
	assert_true(run > walk * 1.25, "run %f vs walk %f" % [run, walk])
	assert_true(player.stamina.value < Stamina.MAX)

func test_run_top_speed_is_7() -> void:
	await _setup()
	Input.action_press("sprint")
	Input.action_press("move_forward")
	await frames(60)
	var v := Vector2(player.velocity.x, player.velocity.z).length()
	Input.action_release("move_forward")
	Input.action_release("sprint")
	assert_near(v, 7.0, 0.1, "running speed")

func test_sprint_runs_out() -> void:
	await _setup()
	Input.action_press("sprint")
	Input.action_press("move_forward")
	var was_exhausted := false
	for i in 360:  # 6 s
		await tree.physics_frame
		was_exhausted = was_exhausted or player.stamina.exhausted
	var p0 := player.global_position
	await frames(30)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	assert_true(was_exhausted, "ran out of breath")
	var v := (player.global_position - p0) * 2.0  # m/s over the last 0.5 s
	v.y = 0
	assert_true(v.length() < 5.6, "back to walking speed: %f" % v.length())

func test_one_leg_hops_cost_stamina() -> void:
	await _setup()
	await _tap("cut_leg_l"); await frames(20)
	Input.action_press("move_forward")
	var paid := 0
	var last := player.stamina.value
	var hop_frames: Array[int] = []   # take-off frames while out of breath
	var exhausted_at := -1
	for i in 60 * 7:
		await tree.physics_frame
		var v := player.stamina.value
		if v < last - 1.0 and exhausted_at < 0:
			paid += 1
		last = v
		if exhausted_at < 0 and player.stamina.exhausted:
			exhausted_at = i
		elif player.stamina.exhausted and player.mover.hopped:
			hop_frames.append(i)
	Input.action_release("move_forward")
	assert_eq(paid, 8, "8 hops empty the stamina")
	assert_true(exhausted_at > 0, "ran out")
	assert_true(hop_frames.size() >= 1, "still hops when out of breath")
	for k in range(1, hop_frames.size()):
		var gap := (hop_frames[k] - hop_frames[k - 1]) / 60.0
		assert_true(gap > 1.2, "out of breath: %.2f s between hops (3x slower wait)" % gap)

func test_reset_refills_stamina() -> void:
	await _setup()
	player.stamina.drain(80.0)
	await _tap("reset")
	await frames(2)
	assert_near(player.stamina.value, Stamina.MAX)

func test_tired_space_spam_is_slow_too() -> void:
	await _setup()
	await _tap("cut_leg_l"); await frames(20)
	player.stamina.drain(200.0)
	var takeoffs: Array[int] = []
	for i in 60 * 2:
		if i % 6 == 0: Input.action_press("jump")
		elif i % 6 == 2: Input.action_release("jump")
		await tree.physics_frame
		if player.mover.hopped: takeoffs.append(i)
	Input.action_release("jump")
	assert_true(takeoffs.size() <= 2, "tapping Space can't beat the tired wait: %d hops in 2 s" % takeoffs.size())

func test_walks_up_ramp_to_platform_without_jumping() -> void:
	await _setup()
	player.global_position = Vector3(6, 0.05, -1.0)
	await frames(5)
	await _hold("move_forward", 3.0)
	assert_true(player.global_position.y > 1.4, "on the platform: %s" % player.global_position)

func test_ramp_has_no_lip() -> void:
	await _setup()
	var space := player.get_world_3d().direct_space_state
	for probe in [[-2.95, 0.0], [-7.45, 1.5]]:
		var q := PhysicsRayQueryParameters3D.create(Vector3(6, 3, probe[0]), Vector3(6, -1, probe[0]), BodyRig.LAYER_WORLD)
		var hit := space.intersect_ray(q)
		assert_near(hit.position.y, probe[1], 0.04, "surface at z %f" % probe[0])

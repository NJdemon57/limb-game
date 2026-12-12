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

func _target_ahead(dist: float) -> LimbBody:
	var holder := Node3D.new()
	add_node(holder)
	holder.global_position = player.global_position + Vector3(0, 0, -dist)
	var rig := BodyRig.new()
	holder.add_child(rig)
	var b := LimbBody.new()
	rig.build(b)
	return b

func _total_hp(b: LimbBody) -> float:
	var t := 0.0
	for l in LimbBody.LIMBS: t += b.hp(l)
	return t

func test_player_punch_damages_target() -> void:
	await _setup()
	var b := _target_ahead(1.2)
	await frames(2)
	await _tap("attack")
	assert_near(_total_hp(b), 310.0 - 10.0)

func test_stick_hits_harder() -> void:
	await _setup()
	player.hands.pick_up(ItemData.stick())
	var b := _target_ahead(1.6)
	await frames(2)
	await _tap("attack")
	assert_near(_total_hp(b), 310.0 - 25.0)

func test_bow_shoots_arrow() -> void:
	await _setup()
	player.hands.pick_up(ItemData.bow())
	var b := _target_ahead(6.0)
	await frames(2)
	await _tap("attack")
	await frames(30)
	assert_near(_total_hp(b), 310.0 - 35.0)

func test_attack_has_cooldown() -> void:
	await _setup()
	var b := _target_ahead(1.2)
	await frames(2)
	await _tap("attack")
	await _tap("attack")
	assert_near(_total_hp(b), 300.0)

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

func test_reset_leaves_creature_debris() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_node(main)
	player = main.player
	await frames(10)
	main.creature.body.kill()
	await frames(5)
	var owned := func(): return tree.get_nodes_in_group("debris").filter(func(n): return not n.is_queued_for_deletion() and n.get_meta("owner", main) == main.creature).size()
	var before: int = owned.call()
	assert_true(before >= 6, "creature ragdoll exists: %d" % before)
	await _tap("reset")
	await frames(5)
	assert_eq(owned.call(), before, "creature ragdoll untouched by player reset")

extends TestCase

var player: Player
var creature: Creature

func _setup(creature_pos := Vector3(0, 0.05, -4), dormant := false) -> void:
	var world := Node3D.new()
	add_node(world)
	RoomBuilder.build(world)
	player = Player.new()
	player.position = Vector3(0, 0.05, 4)
	world.add_child(player)
	creature = Creature.new()
	creature.position = creature_pos
	creature.target = player
	creature.dormant = dormant
	world.add_child(creature)
	await frames(10)

func _flat_dist() -> float:
	var d := creature.global_position - player.global_position
	d.y = 0
	return d.length()

func _wholeness(r: BodyRig) -> float:
	return r.wholeness()

func test_creature_approaches_player() -> void:
	await _setup()
	var d0 := _flat_dist()
	await frames(90)
	assert_true(_flat_dist() < d0 - 3.0, "%f -> %f" % [d0, _flat_dist()])

func test_creature_slower_without_legs() -> void:
	await _setup()
	var d0 := _flat_dist()
	await frames(60)
	var full := d0 - _flat_dist()
	cleanup(); await frames(2)
	await _setup()
	creature.body.remove_limb("leg_l"); creature.body.remove_limb("leg_r")
	d0 = _flat_dist()
	await frames(60)
	var crawl := d0 - _flat_dist()
	assert_true(crawl > 0.2, "crawler still moves: %f" % crawl)
	assert_true(crawl < full * 0.5, "crawl %f vs full %f" % [crawl, full])

func test_wriggle_creature_still_approaches() -> void:
	await _setup()
	for l in ["arm_l", "arm_r", "leg_l", "leg_r"]: creature.body.remove_limb(l)
	var d0 := _flat_dist()
	for i in 240:
		await tree.physics_frame
		assert_true(absf(creature.global_position.y) < 0.5, "y=%f" % creature.global_position.y)
		if not failures.is_empty(): return
	assert_true(_flat_dist() < d0 - 0.5, "%f -> %f" % [d0, _flat_dist()])

func test_creature_damages_player_limb() -> void:
	await _setup(Vector3(0, 0.05, 2.8))
	var full := _wholeness(player.rig)
	await frames(150)
	assert_true(_wholeness(player.rig) < full, "%f < %f" % [_wholeness(player.rig), full])

func test_creature_dies_to_ragdoll() -> void:
	await _setup()
	creature.body.kill()
	await frames(2)
	assert_false(creature.rig.is_live_visible())
	assert_true(tree.get_nodes_in_group("debris").size() >= 6)

func test_creature_stops_on_dead_target() -> void:
	await _setup()
	player.body.kill()
	await frames(60)
	var v := creature.velocity
	v.y = 0
	assert_true(v.length() < 0.2, str(v))

func test_player_can_sever_creature_limb() -> void:
	await _setup(Vector3(0, 0.05, 2.5))
	creature.target = null
	await frames(5)
	var hit := ""
	for i in 2:
		hit = Attack.melee(player, Vector3(-0.15, 0.4, 3.5), Vector3.FORWARD, 2.0, Wound.Kind.SWORD, 0.0, player.body)
	assert_true(hit.begins_with("leg"), hit)
	assert_eq(creature.body.leg_count(), 1)

func test_creature_is_hunched() -> void:
	await _setup()
	creature.target = null
	await frames(60)
	assert_true(creature.rig.part("torso").rotation.x < -0.3, str(creature.rig.part("torso").rotation))

func test_main_spawns_creature_hunting_player() -> void:
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	add_node(main)
	await frames(2)
	assert_true(main.creature != null)
	assert_true(main.creature.target == main.player)

func test_dormant_creature_waits_until_player_close() -> void:
	await _setup(Vector3(0, 0.05, -5), true)
	var p0 := creature.global_position
	await frames(60)
	assert_true(creature.global_position.distance_to(p0) < 0.1, "stayed asleep")
	player.global_position = Vector3(0, 0.05, -0.5)
	await frames(60)
	assert_false(creature.dormant)
	assert_true(creature.global_position.distance_to(p0) > 1.0, "woke and chased")

func test_dormant_creature_wakes_when_hit() -> void:
	await _setup(Vector3(0, 0.05, -5), true)
	assert_true(creature.dormant)
	creature.rig.apply_wound("arm_l", creature.rig.voxel_part("arm_l").global_position, Vector3.FORWARD, Wound.Kind.BLUNT)
	await frames(30)
	Input.action_release("crouch")
	assert_false(creature.dormant)

func test_creature_has_triple_health() -> void:
	await _setup()
	assert_near(creature.body.hp("torso"), 300.0, 0.01, "creature torso")
	assert_near(creature.body.hp("head"), 90.0, 0.01, "creature head")
	assert_near(player.body.hp("torso"), 100.0, 0.01, "player torso unchanged")
	assert_near(player.body.hp("head"), 30.0, 0.01, "player head unchanged")

func test_creature_survives_what_kills_a_player() -> void:
	await _setup()
	creature.body.damage("torso", 150.0)
	assert_true(creature.body.alive)

func test_crouching_sneaks_past_sleeping_creature() -> void:
	await _setup(Vector3(0, 0.05, -5), true)
	Input.action_press("crouch")
	await frames(5)
	player.global_position = Vector3(0, 0.05, -0.5)  # 4.5 m away: would wake it standing
	await frames(30)
	assert_true(creature.dormant, "still asleep")
	player.global_position = Vector3(0, 0.05, -2.0)  # 3 m away: too close even crouched
	await frames(30)
	assert_false(creature.dormant)

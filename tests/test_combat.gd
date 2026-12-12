extends TestCase

func _target(pos: Vector3) -> Array:
	var holder := Node3D.new()
	add_node(holder)
	holder.global_position = pos
	var rig := BodyRig.new()
	holder.add_child(rig)
	var body := LimbBody.new()
	rig.build(body)
	return [body, rig, holder]

func test_melee_hits_named_limb() -> void:
	var t := _target(Vector3(0, 0, -1))
	await frames(2)
	var hit := Attack.melee(t[2], Vector3(0.16, 0.4, 1), Vector3.FORWARD, 3.0, 10.0, null)
	assert_eq(hit, "leg_r")
	assert_near(t[0].hp("leg_r"), 40.0)

func test_melee_misses_beyond_reach() -> void:
	var t := _target(Vector3(0, 0, -5))
	await frames(2)
	assert_eq(Attack.melee(t[2], Vector3(0, 1.1, 0), Vector3.FORWARD, 2.0, 10.0, null), "")
	assert_near(t[0].hp("torso"), 100.0)

func test_melee_ignores_self() -> void:
	var me := _target(Vector3(0, 0, 0))
	var t := _target(Vector3(0, 0, -1.5))
	await frames(2)
	var hit := Attack.melee(me[2], Vector3(0, 1.1, 0.5), Vector3.FORWARD, 3.0, 10.0, me[0])
	assert_eq(hit, "torso")
	assert_near(me[0].hp("torso"), 100.0)
	assert_near(t[0].hp("torso"), 90.0)

func test_arrow_damages_limb() -> void:
	var t := _target(Vector3(0, 0, -1))
	await frames(2)
	Arrow.fire(t[2], Vector3(0, 1.15, 4), Vector3.FORWARD, null)
	await frames(30)
	assert_near(t[0].hp("torso"), 65.0)

func test_repeated_hits_sever_limb() -> void:
	var t := _target(Vector3(0, 0, -1))
	await frames(2)
	for i in 5:
		if not t[0].has_limb("leg_l"): break
		Attack.melee(t[2], Vector3(-0.16, 0.4, 1), Vector3.FORWARD, 3.0, 25.0, null)
		await frames(1)
	assert_false(t[0].has_limb("leg_l"))
	await frames(1)
	assert_eq(tree.get_nodes_in_group("debris").size(), 1)

func test_wall_blocks_melee() -> void:
	var t := _target(Vector3(0, 0, -2))
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(3, 3, 0.2); cs.shape = b
	wall.add_child(cs)
	add_node(wall)
	wall.global_position = Vector3(0, 1, -1)
	await frames(2)
	assert_eq(Attack.melee(t[2], Vector3(0, 1.1, 0), Vector3.FORWARD, 3.0, 10.0, null), "")

func test_arrow_falls_when_it_severs_limb() -> void:
	var t := _target(Vector3(0, 0, -1))
	await frames(2)
	t[0].damage("arm_r", 30)  # 10 hp left: the arrow severs it
	var arm_pos: Vector3 = t[1].part("arm_r").get_node("Hitbox").get_child(0).global_position
	var arrow := Arrow.fire(t[2], arm_pos + Vector3(0, 0, 4), Vector3.FORWARD, null)
	await frames(20)
	assert_false(t[0].has_limb("arm_r"), "arm severed")
	var y0 := arrow.global_position.y
	await frames(30)
	assert_true(is_instance_valid(arrow) and arrow.global_position.y < y0 - 0.2, "arrow falls instead of hanging in the air")

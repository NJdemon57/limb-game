extends TestCase

var player: Player
var creature: Creature

## A still creature (no target) in the room, the player far away.
func _setup() -> void:
	var world := Node3D.new()
	add_node(world)
	RoomBuilder.build(world)
	player = Player.new()
	player.position = Vector3(0, 0.05, 6)
	world.add_child(player)
	creature = Creature.new()
	creature.position = Vector3(0, 0.05, -2)
	world.add_child(creature)
	await frames(20)

## Hits a live part at `offset` from its centre (world space), along dir. No health damage.
func _hit(vp: VoxelPart, offset: Vector3, dir: Vector3, kind: int) -> Vector3:
	var p := vp.global_position + offset
	Attack.apply_hit({"part": vp, "position": p}, dir, kind, 0.0)
	return p

## How far the spot that was hit has moved along dir, `n` frames later.
func _moved_along(node: Node3D, point: Vector3, dir: Vector3, n: int) -> float:
	var local := node.to_local(point)
	var best := 0.0
	for i in n:
		await frames(1)
		best = maxf(best, (node.to_global(local) - point).dot(dir))
	return best

func test_chest_shot_pushes_torso_back() -> void:
	await _setup()
	var torso := creature.rig.part("torso")
	var p := _hit(creature.rig.voxel_part("torso"), Vector3(0, 0.25, 0), Vector3.FORWARD, Wound.Kind.SWORD)
	var moved := await _moved_along(torso, p, Vector3.FORWARD, 12)
	assert_true(moved > 0.04, "chest pushed back by the hit: %f" % moved)

func test_side_hit_twists_that_side_back() -> void:
	for side in [-1.0, 1.0]:
		await _setup()
		var torso := creature.rig.part("torso")
		var p := _hit(creature.rig.voxel_part("torso"), Vector3(0.3 * side, 0, 0), Vector3.FORWARD, Wound.Kind.SWORD)
		var moved := await _moved_along(torso, p, Vector3.FORWARD, 12)
		assert_true(moved > 0.03, "side %d twists back: %f" % [side, moved])
		cleanup()

func test_head_shot_snaps_head_back() -> void:
	await _setup()
	var head := creature.rig.part("head")
	var p := _hit(creature.rig.voxel_part("head"), Vector3(0, 0.1, 0), Vector3.FORWARD, Wound.Kind.BULLET)
	var moved := await _moved_along(head, p, Vector3.FORWARD, 10)
	assert_true(moved > 0.02, "head snaps back: %f" % moved)

func test_leg_hit_kicks_leg_back() -> void:
	await _setup()
	var leg := creature.rig.part("leg_l")
	var p := _hit(creature.rig.voxel_part("leg_l"), Vector3(0, -0.1, 0), Vector3.FORWARD, Wound.Kind.BLUNT)
	var moved := await _moved_along(leg, p, Vector3.FORWARD, 12)
	assert_true(moved > 0.02, "leg kicked back: %f" % moved)

func test_reaction_settles() -> void:
	await _setup()
	var torso := creature.rig.part("torso")
	var before := torso.rotation
	_hit(creature.rig.voxel_part("torso"), Vector3(0.2, 0.2, 0), Vector3.FORWARD, Wound.Kind.SWORD)
	await frames(90)
	assert_true((torso.rotation - before).length() < 0.03, "back to the pose: %s vs %s" % [torso.rotation, before])

func test_sword_knocks_body_back_and_staggers() -> void:
	await _setup()
	var z0 := creature.global_position.z
	_hit(creature.rig.voxel_part("torso"), Vector3.ZERO, Vector3.FORWARD, Wound.Kind.SWORD)
	assert_true(creature.mover.stagger > 0.25, "staggered: %f" % creature.mover.stagger)
	await frames(30)
	assert_true(creature.global_position.z < z0 - 0.2, "pushed back: %f -> %f" % [z0, creature.global_position.z])

func test_bullet_is_a_short_jolt() -> void:
	await _setup()
	_hit(creature.rig.voxel_part("torso"), Vector3.ZERO, Vector3.FORWARD, Wound.Kind.BULLET)
	assert_true(creature.mover.stagger > 0.0 and creature.mover.stagger <= 0.1, "short: %f" % creature.mover.stagger)

func test_stronger_weapons_shove_harder() -> void:
	var f := Wound.FEEL
	assert_true(f[Wound.Kind.BULLET].knock < f[Wound.Kind.KNIFE].knock)
	assert_true(f[Wound.Kind.KNIFE].knock < f[Wound.Kind.BLUNT].knock)
	assert_true(f[Wound.Kind.BLUNT].knock < f[Wound.Kind.CLAW].knock)
	assert_true(f[Wound.Kind.CLAW].knock < f[Wound.Kind.SWORD].knock)

func test_staggered_creature_stops_chasing() -> void:
	await _setup()
	creature.target = player
	await frames(30)  # running at the player now
	_hit(creature.rig.voxel_part("torso"), Vector3.ZERO, Vector3.FORWARD, Wound.Kind.SWORD)
	var z0 := creature.global_position.z
	await frames(10)
	assert_true(creature.global_position.z <= z0 + 0.01, "no ground gained while staggered")

func test_player_camera_jolts_when_hit() -> void:
	await _setup()
	assert_near(player.camera_jolt(), 0.0, 0.001)
	_hit(player.rig.voxel_part("torso"), Vector3(0, 0.2, 0), Vector3.BACK, Wound.Kind.CLAW)
	await frames(2)
	assert_true(player.camera_jolt() > 0.02, "jolt %f" % player.camera_jolt())
	await frames(60)
	assert_true(player.camera_jolt() < 0.005, "settles: %f" % player.camera_jolt())

func test_corpse_gets_pushed() -> void:
	await _setup()
	seed(7)  # the ragdoll falls a random way: fix it, so the push is measured the same each run
	creature.body.kill()
	await frames(240)  # let the ragdoll come to rest
	var rb: RigidBody3D = null
	for d in tree.get_nodes_in_group("debris"):
		if d is RigidBody3D and d.get_meta("limb") == "torso": rb = d
	var vp: VoxelPart = rb.get_node("Voxels")
	var v0 := rb.linear_velocity
	Attack.apply_hit({"part": vp, "position": vp.global_position}, Vector3.FORWARD, Wound.Kind.SWORD, 0.0)
	await frames(1)
	assert_true((rb.linear_velocity - v0).dot(Vector3.FORWARD) > 0.15, "corpse shoved: %s" % rb.linear_velocity)

extends TestCase

var main: Node3D
var player: Player
var _rig: BodyRig

func _setup() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.spawn_creature = false
	add_node(main)
	player = main.player
	await frames(20)
	player.hands.pick_up(ItemData.rifle())
	player.set_look(0.0, 0.0)

func _hold(action: String, seconds: float) -> void:
	Input.action_press(action)
	await frames(int(seconds * 60))
	Input.action_release(action)

func _tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)
	await frames(1)

## A standing body straight ahead of the player, at camera height for the torso.
func _target_ahead(dist: float) -> LimbBody:
	var holder := Node3D.new()
	add_node(holder)
	holder.global_position = player.global_position + Vector3(0, 0, -dist)
	_rig = BodyRig.new()
	holder.add_child(_rig)
	var b := LimbBody.new()
	_rig.build(b)
	return b

func test_rifle_item() -> void:
	var r := ItemData.rifle()
	assert_eq(r.id, "rifle")
	assert_eq(r.hands_required, 1)
	assert_eq(r.ammo, 30)
	assert_eq(ItemData.by_id("rifle").id, "rifle")

func test_rifle_lies_in_the_room() -> void:
	await _setup()
	assert_true(main.find_pickup("rifle") != null)

func test_rifle_auto_fires_while_held() -> void:
	await _setup()
	await _hold("attack", 1.0)
	var fired := 30 - player.hands.held.ammo
	assert_true(fired >= 8 and fired <= 11, "about 10 shots in a second: %d" % fired)

func test_other_weapons_need_a_click_each() -> void:
	await _setup()
	player.hands.pick_up(ItemData.knife())
	var b := _target_ahead(1.2)
	await frames(2)
	var w := _rig.wholeness()
	await _hold("attack", 1.0)
	# one swing for one press, however long it is held
	assert_true(_rig.wholeness() > w - 60.0, "only one knife cut: %f -> %f" % [w, _rig.wholeness()])

func test_rifle_holes_target() -> void:
	await _setup()
	player.set_first_person(true)  # the third-person camera sits off to the right of the body
	var b := _target_ahead(4.0)
	await frames(2)
	var w := _rig.wholeness()
	for i in 5:
		player.gun.spread = 0.0  # about holes, not about aim
		player.fire_gun()
	assert_true(_rig.wholeness() < w, "shots landed: %f -> %f" % [w, _rig.wholeness()])

func test_rifle_damages_vital() -> void:
	await _setup()
	var b := _target_ahead(4.0)
	await frames(2)
	var torso := _rig.voxel_part("torso").global_position
	var hit := player.shoot_at(torso, 0.0)
	assert_eq(hit, "torso")
	assert_near(b.hp("torso"), 100.0 - 12.0, 0.01)

func test_walls_stop_bullets() -> void:
	await _setup()
	var b := _target_ahead(4.0)
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new(); var box := BoxShape3D.new(); box.size = Vector3(3, 3, 0.2); cs.shape = box
	wall.add_child(cs)
	add_node(wall)
	wall.global_position = player.global_position + Vector3(0, 1, -2)
	await frames(2)
	assert_eq(player.shoot_at(_rig.voxel_part("torso").global_position, 0.0), "")

func test_empty_rifle_reloads_by_itself() -> void:
	await _setup()
	player.hands.held.ammo = 0
	await _hold("attack", 0.2)
	assert_eq(player.hands.held.ammo, 0)
	assert_true(player.gun.reloading > 0.0, "reload started")
	await frames(int(2.1 * 60))
	assert_eq(player.hands.held.ammo, 30)

func test_no_shots_while_reloading() -> void:
	await _setup()
	player.hands.held.ammo = 10
	await _tap("reload")
	assert_true(player.gun.reloading > 0.0)
	await _hold("attack", 0.5)
	assert_eq(player.hands.held.ammo, 10)
	await frames(int(1.6 * 60))
	assert_eq(player.hands.held.ammo, 30)

func test_full_rifle_does_not_reload() -> void:
	await _setup()
	await _tap("reload")
	assert_near(player.gun.reloading, 0.0)

func test_recoil_raises_view_and_settles() -> void:
	await _setup()
	var p0 := player.pitch()
	await _hold("attack", 0.5)
	assert_true(player.pitch() > p0 + 0.025, "kicks up: %f -> %f" % [p0, player.pitch()])
	await frames(60)
	assert_near(player.pitch(), p0, 0.02, "settles back")

func test_spread_grows_and_shrinks() -> void:
	await _setup()
	var g := GunData.by_id("rifle")
	assert_near(player.gun.spread, g.spread_min, 0.01)
	await _hold("attack", 1.0)
	assert_true(player.gun.spread > g.spread_min + 2.0 and player.gun.spread <= g.spread_max, "grows: %f" % player.gun.spread)
	await frames(60)
	assert_near(player.gun.spread, g.spread_min, 0.05)

func test_ammo_kept_on_drop_and_pickup() -> void:
	await _setup()
	player.hands.held.ammo = 17
	await _tap("drop")
	await frames(30)
	var p: Pickup = main.find_pickup("rifle")
	player.global_position = p.global_position + Vector3(0, -0.2, 0.5)
	await frames(5)
	# the dropped one may land near the start one: take the one with 17 rounds
	for pk in tree.get_nodes_in_group("pickups"):
		if pk.item.id == "rifle" and pk.item.ammo == 17: player.global_position = pk.global_position + Vector3(0, -0.2, 0.3)
	await frames(5)
	await _tap("pickup")
	assert_eq(player.hands.held.id, "rifle")
	assert_eq(player.hands.held.ammo, 17)

func test_muzzle_flash_on_shot() -> void:
	await _setup()
	player.fire_gun()
	assert_true(player.gun.flash_light().visible)
	await frames(10)
	assert_false(player.gun.flash_light().visible)

func test_no_fire_when_dead() -> void:
	await _setup()
	player.body.kill()
	await _hold("attack", 0.5)
	await frames(2)
	assert_true(player.hands.held == null or player.hands.held.ammo == 30)

func test_hud_shows_ammo() -> void:
	await _setup()
	await frames(2)
	assert_true(main.hud._status.text.contains("Rifle 30/30"), main.hud._status.text)
	player.hands.held.ammo = 0
	await _tap("reload")
	await frames(2)
	assert_true(main.hud._status.text.contains("reloading"), main.hud._status.text)

func test_third_person_holds_rifle_up_while_firing() -> void:
	await _setup()
	await _hold("attack", 0.4)
	assert_true(player.rig.part("arm_r").rotation.x > 1.2, "arm raised to aim: %f" % player.rig.part("arm_r").rotation.x)

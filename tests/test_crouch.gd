extends TestCase

var main: Node3D
var player: Player

func _setup() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.spawn_creature = false
	add_node(main)
	player = main.player
	await frames(20)

func _flat_speed() -> float:
	return Vector2(player.velocity.x, player.velocity.z).length()

func test_hold_c_to_crouch() -> void:
	await _setup()
	Input.action_press("crouch")
	await frames(5)
	assert_true(player.crouching)
	assert_near(player.capsule_height(), 1.25, 0.01)
	Input.action_release("crouch")
	await frames(5)
	assert_false(player.crouching)
	assert_near(player.capsule_height(), 1.8, 0.01)

func test_crouch_walk_speed() -> void:
	await _setup()
	Input.action_press("crouch")
	Input.action_press("move_forward")
	await frames(60)
	var v := _flat_speed()
	Input.action_release("move_forward")
	Input.action_release("crouch")
	assert_near(v, 2.5, 0.1, "crouched speed")

func test_no_running_while_crouched() -> void:
	await _setup()
	Input.action_press("crouch")
	Input.action_press("sprint")
	Input.action_press("move_forward")
	await frames(60)
	var v := _flat_speed()
	Input.action_release("move_forward")
	Input.action_release("sprint")
	Input.action_release("crouch")
	assert_near(v, 2.5, 0.1, "still crouch speed")
	assert_near(player.stamina.value, Stamina.MAX, 0.01, "no stamina used")

func test_crouch_lowers_body_and_camera() -> void:
	await _setup()
	var head := player.rig.part("head").global_position.y
	var cam := player.camera_height()
	Input.action_press("crouch")
	await frames(40)
	assert_true(player.rig.part("head").global_position.y < head - 0.4, "head lower: %f -> %f" % [head, player.rig.part("head").global_position.y])
	assert_true(player.camera_height() < cam - 0.3, "camera lower: %f -> %f" % [cam, player.camera_height()])
	Input.action_release("crouch")

func test_head_stays_inside_crouched_body() -> void:
	await _setup()
	Input.action_press("crouch")
	await frames(40)
	var top := player.rig.part("head").to_global(Vector3(0, 0.42, 0)).y - player.global_position.y
	Input.action_release("crouch")
	assert_true(top < 1.35, "head top %f fits the 1.25 m body" % top)

func test_first_person_eyes_drop() -> void:
	await _setup()
	player.set_first_person(true)
	await frames(5)
	var eye := player.camera().global_position.y
	Input.action_press("crouch")
	await frames(40)
	assert_true(player.camera().global_position.y < eye - 0.35, "%f -> %f" % [eye, player.camera().global_position.y])
	Input.action_release("crouch")

func test_cannot_stand_under_low_ceiling() -> void:
	await _setup()
	Input.action_press("crouch")
	await frames(10)
	var lid := StaticBody3D.new()
	var cs := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(3, 0.2, 3); cs.shape = b
	lid.add_child(cs)
	add_node(lid)
	lid.global_position = player.global_position + Vector3(0, 1.45, 0)
	await frames(2)
	Input.action_release("crouch")
	await frames(10)
	assert_true(player.crouching, "stays crouched under the low ceiling")
	lid.queue_free()
	await frames(10)
	assert_false(player.crouching, "stands once there is room")

func test_crouch_only_on_two_legs() -> void:
	await _setup()
	player.body.remove_limb("leg_l")
	Input.action_press("crouch")
	await frames(5)
	assert_false(player.crouching)
	Input.action_release("crouch")

func test_ctrl_crouches_outside_the_browser() -> void:
	await _setup()
	var ctrl := false
	for e in InputMap.action_get_events("crouch"):
		if e is InputEventKey and e.physical_keycode == KEY_CTRL: ctrl = true
	assert_true(ctrl, "Ctrl bound in a desktop build")

func test_hud_says_crouching() -> void:
	await _setup()
	Input.action_press("crouch")
	await frames(5)
	assert_true(main.hud._status.text.begins_with("Crouching"), main.hud._status.text)
	Input.action_release("crouch")

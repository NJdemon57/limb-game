extends TestCase

var main: Node3D
var player: Player

func _setup() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.spawn_creature = false
	add_node(main)
	player = main.player
	await frames(20) # settle on floor

func _tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)
	await frames(1)

func _head_mesh() -> MeshInstance3D:
	return player.rig.voxel_part("head").mesh_instance

## True when a point shows on a 16:9 screen (vertical fov 70, so about +-51 deg sideways).
func _on_screen(p: Vector3) -> bool:
	var l := player.camera().to_local(p)
	if l.z >= 0.0: return false
	var up := rad_to_deg(atan2(absf(l.y), -l.z))
	var side := rad_to_deg(atan2(absf(l.x), -l.z))
	return up < 34.0 and side < 50.0

## Front (toe side) of a foot, in world space.
func _toe(leg: String) -> Vector3:
	return player.rig.lower(leg).to_global(Vector3(0, -player.rig.segment_length(leg, true) + 0.05, -0.12))

func test_starts_in_third_person_and_v_toggles() -> void:
	await _setup()
	assert_false(player.first_person, "starts third person")
	await _tap("toggle_view")
	assert_true(player.first_person, "V -> first person")
	await _tap("toggle_view")
	assert_false(player.first_person, "V again -> third person")

func test_first_person_camera_is_at_the_eyes() -> void:
	await _setup()
	player.set_first_person(true)
	player.set_look(0.0, 0.0)
	await frames(3)
	var head := player.rig.part("head").global_position
	var cam := player.camera().global_position
	assert_true(cam.y > head.y + 0.15 and cam.y < head.y + 0.4, "eye height %f vs neck %f" % [cam.y, head.y])
	var flat := Vector2(cam.x - head.x, cam.z - head.z).length()
	assert_true(flat < 0.25, "camera over the head, off by %f" % flat)

func test_head_hidden_but_casts_shadow_in_first_person() -> void:
	await _setup()
	assert_eq(_head_mesh().cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "third person head visible")
	player.set_first_person(true)
	await frames(2)
	assert_eq(_head_mesh().cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "fp head shadow only")
	player.set_first_person(false)
	await frames(2)
	assert_eq(_head_mesh().cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "back to visible")

func test_body_faces_where_you_look_in_first_person() -> void:
	await _setup()
	player.set_first_person(true)
	player.set_look(1.0, 0.0)
	await frames(3)
	assert_near(wrapf(player.rig.rotation.y - 1.0, -PI, PI), 0.0, 0.05, "rig yaw %f" % player.rig.rotation.y)

func test_looking_down_leans_camera_forward() -> void:
	await _setup()
	player.set_first_person(true)
	player.set_look(0.0, 0.0)
	await frames(3)
	var level := player.camera().global_position
	player.set_look(0.0, -1.4)
	await frames(3)
	var down := player.camera().global_position
	assert_true(down.z < level.z - 0.2, "leans forward (-Z): %f -> %f" % [level.z, down.z])
	assert_true(down.y < level.y, "and a little down: %f -> %f" % [level.y, down.y])

func test_can_see_own_feet_when_looking_down() -> void:
	await _setup()
	player.set_first_person(true)
	player.set_look(0.0, -1.45)
	await frames(3)
	var cam := player.camera()
	var torso := player.rig.voxel_part("torso")
	for leg in ["leg_l", "leg_r"]:
		var toe := _toe(leg)
		assert_true(_on_screen(toe), "%s toe in view %s" % [leg, cam.to_local(toe)])
		assert_true(torso.ray_world(cam.global_position, toe).is_empty(), "torso blocks %s" % leg)

func test_can_look_further_down_in_first_person_only() -> void:
	await _setup()
	player.set_look(0.0, -3.0)
	assert_near(player.pitch(), -1.2, 0.001, "third person clamp")
	player.set_first_person(true)
	player.set_look(0.0, -3.0)
	assert_near(player.pitch(), -1.45, 0.001, "first person clamp")

func test_arm_held_forward_in_view() -> void:
	await _setup()
	player.set_first_person(true)
	player.set_look(0.0, 0.0)
	await frames(10)
	var hand := player.rig.hand_point("arm_r")
	assert_true(_on_screen(hand), "right hand in view %s" % player.camera().to_local(hand))
	var cam_local := player.camera().to_local(hand)
	assert_true(cam_local.x > 0.0, "on the right side %s" % cam_local)

func test_left_arm_used_when_right_is_gone() -> void:
	await _setup()
	player.body.remove_limb("arm_r")
	player.set_first_person(true)
	player.set_look(0.0, 0.0)
	await frames(10)
	var hand := player.rig.hand_point("arm_l")
	assert_true(_on_screen(hand), "left hand in view %s" % player.camera().to_local(hand))

func test_first_person_camera_drops_when_crawling() -> void:
	await _setup()
	player.set_first_person(true)
	await frames(3)
	var standing := player.camera_height()
	player.body.remove_limb("leg_l")
	player.body.remove_limb("leg_r")
	await frames(30)
	assert_true(player.camera_height() < standing - 0.5, "crawl eye %f vs %f" % [player.camera_height(), standing])

func test_death_shows_head_again() -> void:
	await _setup()
	player.set_first_person(true)
	await frames(2)
	var mesh := _head_mesh()
	player.body.kill()
	await frames(3)
	assert_eq(mesh.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "corpse head visible")

func test_first_person_forearm_points_forward() -> void:
	await _setup()
	player.set_first_person(true)
	player.set_look(0.0, 0.0)
	await frames(15)
	var elbow := player.rig.lower("arm_r").global_position
	var fore := player.camera().global_basis.inverse() * (player.rig.hand_point("arm_r") - elbow)
	assert_true(-fore.z > 0.8 * fore.length(), "forearm points ahead: %s" % fore)
	var upper_dir := (elbow - player.rig.part("arm_r").global_position).normalized()
	var fore_dir := (player.rig.hand_point("arm_r") - elbow).normalized()
	assert_true(upper_dir.dot(fore_dir) < cos(0.3), "elbow is bent: %f" % upper_dir.dot(fore_dir))

func test_arm_follows_view_up() -> void:
	await _setup()
	player.set_first_person(true)
	player.set_look(0.0, 0.4)
	await frames(20)
	assert_true(_on_screen(player.rig.hand_point("arm_r")), "hand still in view looking up: %s" % player.camera().to_local(player.rig.hand_point("arm_r")))

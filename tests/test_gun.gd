extends TestCase

var main: Node3D
var player: Player
var _rig: BodyRig

func _setup(fp := false) -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.spawn_creature = false
	add_node(main)
	player = main.player
	await frames(20)
	player.hands.pick_up(ItemData.rifle())
	player.set_first_person(fp)
	player.set_look(0.0, 0.0)
	await frames(3)

func _hold(action: String, seconds: float) -> void:
	Input.action_press(action)
	await frames(int(seconds * 60))
	Input.action_release(action)

func _tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)
	await frames(1)

func _target_at(pos: Vector3) -> LimbBody:
	var holder := Node3D.new()
	add_node(holder)
	holder.global_position = pos
	_rig = BodyRig.new()
	holder.add_child(_rig)
	var b := LimbBody.new()
	_rig.build(b)
	return b

## Angle (deg) between the camera's view axis and the line to point p.
func _off_axis(p: Vector3) -> float:
	var l := player.camera().to_local(p)
	return rad_to_deg(Vector2(l.x, l.y).length() / maxf(-l.z, 0.001))

# --- data and model ---

func test_rifle_is_gun_data() -> void:
	var g := GunData.by_id("rifle")
	assert_true(g != null)
	assert_eq(g.mag, 30)
	assert_true(g.automatic)
	assert_near(g.fire_interval, 0.1)
	assert_true(GunData.is_gun("rifle"))
	assert_false(GunData.is_gun("sword"))
	assert_eq(ItemData.by_id("rifle").ammo, 30)

func test_gun_model_marks_muzzle_and_sights() -> void:
	var v := Pickup.make_visual(ItemData.rifle())
	var m: Node3D = v.get_node("Muzzle")
	var r: Node3D = v.get_node("SightRear")
	var f: Node3D = v.get_node("SightFront")
	var front := 0.0
	for c in v.get_children():
		if c is MeshInstance3D:
			front = minf(front, c.position.z - (c.mesh as BoxMesh).size.z / 2.0)
	assert_near(m.position.z, front, 0.02, "muzzle at the barrel tip")
	assert_true(f.position.z < r.position.z - 0.3, "front sight well ahead of the rear")
	assert_near(f.position.y, r.position.y, 0.005, "sight line runs straight along the gun")
	v.free()

func test_rifle_model_is_detailed() -> void:
	var v := Pickup.make_visual(ItemData.rifle())
	var boxes := 0
	var angled := 0
	var g := GunData.by_id("rifle")
	for c in v.get_children():
		if c is MeshInstance3D:
			boxes += 1
			if c.rotation.length() > 0.05: angled += 1
			var half: Vector3 = (c.mesh as BoxMesh).size / 2.0
			for axis in 3:
				assert_true(absf(c.position[axis]) + half[axis] * 0.8 <= g.pickup_size[axis] / 2.0 + 0.01, "%s inside the pickup box" % c.position)
	assert_true(boxes >= 25, "detailed: %d pieces" % boxes)
	assert_true(angled >= 2, "angled grip and magazine: %d" % angled)
	v.free()

# --- spread: long range needs the sights ---

## Sideways miss (m) at `dist` for a shot off by `deg`.
func _miss(deg: float, dist: float) -> float:
	return tan(deg_to_rad(deg)) * dist

func test_hip_fire_is_too_wide_for_long_range() -> void:
	var g := GunData.by_id("rifle")
	# a torso is ~0.4 m wide: at 25 m a typical hip shot (half the cone) lands outside it
	assert_true(_miss(g.spread_min / 2.0, 25.0) > 0.25, "hip at 25 m: %f m" % _miss(g.spread_min / 2.0, 25.0))
	# close up hip fire still works
	assert_true(_miss(g.spread_min / 2.0, 5.0) < 0.15, "hip at 5 m: %f m" % _miss(g.spread_min / 2.0, 5.0))

func test_aimed_shots_reach_long_range() -> void:
	var g := GunData.by_id("rifle")
	var worst := _miss(g.spread_min * g.ads_spread, 25.0)
	assert_true(worst < 0.15, "aimed first shot at 25 m: within %f m" % worst)
	assert_true(_miss(g.spread_max * g.ads_spread, 25.0) < 0.3, "aimed, sustained")

# --- flash and bullets ---

func test_flash_at_the_muzzle_third_person() -> void:
	await _setup(false)
	player.fire_gun()
	var m: Node3D = player.held_visual().get_node("Muzzle")
	assert_true(player.gun.flash_light().visible)
	assert_true(player.gun.flash_light().global_position.distance_to(m.global_position) < 0.06, "flash at the muzzle")

func test_flash_at_the_muzzle_first_person() -> void:
	await _setup(true)
	player.fire_gun()
	var m: Node3D = player.held_visual().get_node("Muzzle")
	assert_true(player.gun.flash_light().global_position.distance_to(m.global_position) < 0.06, "flash at the muzzle")
	assert_true(player.gun.flash_mesh().visible, "a visible flash too")
	await frames(10)
	assert_false(player.gun.flash_mesh().visible)

func test_bullet_goes_through_the_crosshair_in_third_person() -> void:
	await _setup(false)
	var cam := player.camera()
	var fwd := -cam.global_basis.z
	# a body whose chest sits right on the camera's centre line, 6 m ahead of the camera
	var chest_at := cam.global_position + fwd * 6.0
	var b := _target_at(chest_at - Vector3(0, 1.25, 0))
	await frames(2)
	var torso_c := _rig.voxel_part("torso").global_position
	_rig.get_parent().global_position += chest_at - torso_c
	await frames(2)
	player.gun.spread = 0.0
	assert_eq(player.fire_gun(), "torso")

# --- aim down sights ---

func test_aim_zooms_in_and_back_out() -> void:
	await _setup(true)
	Input.action_press("aim")
	await frames(30)
	assert_near(player.camera().fov, GunData.by_id("rifle").ads_fov, 1.0, "zoomed")
	Input.action_release("aim")
	await frames(30)
	assert_near(player.camera().fov, 70.0, 1.0, "back to normal")

func test_first_person_aim_lines_up_the_sights() -> void:
	await _setup(true)
	Input.action_press("aim")
	await frames(30)
	var v := player.held_visual()
	var r: Vector3 = v.get_node("SightRear").global_position
	var f: Vector3 = v.get_node("SightFront").global_position
	Input.action_release("aim")
	assert_true(player.camera().to_local(r).z < -0.1, "rear sight in front of the eye")
	assert_true(_off_axis(r) < 0.5 and _off_axis(f) < 0.5, "notch and post on the screen centre: %f %f" % [_off_axis(r), _off_axis(f)])

func test_sights_stay_lined_up_while_looking_around() -> void:
	await _setup(true)
	Input.action_press("aim")
	await frames(30)
	player.set_look(0.7, 0.35)
	await frames(2)
	var v := player.held_visual()
	var f: Vector3 = v.get_node("SightFront").global_position
	Input.action_release("aim")
	assert_true(_off_axis(f) < 0.5, "post on centre: %f" % _off_axis(f))

func test_hand_stays_near_the_gun_when_aiming() -> void:
	await _setup(true)
	player.set_look(0.0, 0.3)
	Input.action_press("aim")
	await frames(30)
	var grip: Vector3 = player.held_visual().get_node("Grip").global_position
	var d := player.rig.hand_point("arm_r").distance_to(grip)
	Input.action_release("aim")
	assert_true(d < 0.05, "hand on the grip: %f" % d)

func test_crosshair_hides_when_aiming_in_first_person_only() -> void:
	await _setup(true)
	assert_true(main.hud.crosshair().visible)
	Input.action_press("aim")
	await frames(30)
	assert_false(main.hud.crosshair().visible, "sights replace the crosshair")
	player.set_first_person(false)
	await frames(30)
	assert_true(main.hud.crosshair().visible, "third person keeps it")
	Input.action_release("aim")

func test_third_person_aim_brings_the_camera_in() -> void:
	await _setup(false)
	var d0 := player.camera().global_position.distance_to(player.global_position)
	Input.action_press("aim")
	await frames(30)
	var d1 := player.camera().global_position.distance_to(player.global_position)
	Input.action_release("aim")
	assert_true(d1 < d0 - 1.0, "over the shoulder: %f -> %f" % [d0, d1])
	var half := (70.0 + GunData.by_id("rifle").ads_fov) / 2.0
	assert_near(player.camera().fov, half, 1.0, "zooms half as much as through the sights")
	assert_true(player.rig.part("arm_r").rotation.x > 1.2, "gun shouldered")

func test_aiming_tightens_spread() -> void:
	await _setup(true)
	var hip := player.gun.current_spread()
	Input.action_press("aim")
	await frames(30)
	var ads := player.gun.current_spread()
	Input.action_release("aim")
	assert_true(ads < hip * 0.5, "spread %f -> %f" % [hip, ads])

func test_aiming_softens_recoil() -> void:
	await _setup(true)
	var p0 := player.pitch()
	await _hold("attack", 0.5)
	var hip := player.pitch() - p0
	await frames(120)
	player.set_look(0.0, 0.0)
	player.hands.held.ammo = 30
	Input.action_press("aim")
	await frames(30)
	p0 = player.pitch()
	await _hold("attack", 0.5)
	var ads := player.pitch() - p0
	Input.action_release("aim")
	assert_true(ads < hip * 0.8, "climb %f -> %f" % [hip, ads])

func test_aiming_slows_walking_and_stops_running() -> void:
	await _setup(true)
	Input.action_press("aim")
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await frames(60)
	var v := Vector2(player.velocity.x, player.velocity.z).length()
	Input.action_release("sprint")
	Input.action_release("move_forward")
	Input.action_release("aim")
	assert_true(v < 3.3, "careful walk while aiming: %f" % v)
	assert_true(v > 2.0, "still moving: %f" % v)

func test_reloading_drops_the_aim() -> void:
	await _setup(true)
	player.hands.held.ammo = 5
	Input.action_press("aim")
	await frames(30)
	await _tap("reload")
	await frames(20)
	var fov := player.camera().fov
	Input.action_release("aim")
	assert_true(fov > 65.0, "zoom gone while reloading: %f" % fov)

func test_melee_weapons_do_not_aim() -> void:
	await _setup(true)
	player.hands.pick_up(ItemData.sword())
	Input.action_press("aim")
	await frames(30)
	Input.action_release("aim")
	assert_near(player.camera().fov, 70.0, 0.5)

# --- a new gun is just data ---

func _pistol() -> GunData:
	var g := GunData.new()
	g.id = "testpistol"
	g.display_name = "Pistol"
	g.mag = 7
	g.automatic = false
	g.fire_interval = 0.15
	g.parts = [[Vector3(0.04, 0.1, 0.22), Vector3(0, 0, -0.05), "gun"]]
	g.muzzle = Vector3(0, 0.02, -0.16)
	g.sight_rear = Vector3(0, 0.06, 0.05)
	g.sight_front = Vector3(0, 0.06, -0.15)
	g.grip = Vector3(0, -0.05, 0.03)
	return g

func test_a_new_gun_is_just_data() -> void:
	GunData.register(_pistol())
	await _setup(false)
	player.hands.drop()
	player.hands.pick_up(ItemData.by_id("testpistol"))
	await frames(2)
	assert_eq(player.hands.held.ammo, 7)
	await _hold("attack", 1.0)
	assert_eq(player.hands.held.ammo, 6, "semi-auto: one shot per click")
	await frames(2)
	await _tap("attack")
	await frames(10)
	assert_eq(player.hands.held.ammo, 5)
	assert_true(main.hud._status.text.contains("Pistol 5/7"), main.hud._status.text)
	assert_true(player.held_visual().has_node("Muzzle"))
	GunData.unregister("testpistol")

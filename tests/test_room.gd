extends TestCase

func test_room_has_three_lamps() -> void:
	var root := Node3D.new()
	add_node(root)
	RoomBuilder.build(root)
	var lamps := root.find_children("*", "OmniLight3D", true, false)
	assert_eq(lamps.size(), 3, "omni lamps")
	var suns := root.find_children("*", "DirectionalLight3D", true, false)
	assert_eq(suns.size(), 1, "one main light remains")

func test_hud_shows_fps() -> void:
	var hud := Hud.new()
	add_node(hud)
	await frames(2)
	assert_true(hud.fps_label != null and hud.fps_label.text.begins_with("FPS"), "fps label")

func _hud_with_player() -> Array:
	var p := Player.new()
	add_node(p)
	var hud := Hud.new()
	hud.target = p
	add_node(hud)
	await frames(2)
	return [p, hud]

func test_hud_whole_limb_light() -> void:
	var ph := await _hud_with_player()
	assert_true(ph[1].limb_color("leg_l").is_equal_approx(Color(0.85, 0.85, 0.85, 0.85)))

func test_hud_stump_orange() -> void:
	var ph := await _hud_with_player()
	ph[0].body.disable_limb("leg_l")
	assert_true(ph[1].limb_color("leg_l").is_equal_approx(Hud.STUMP_COLOR))

func test_hud_gone_red() -> void:
	var ph := await _hud_with_player()
	ph[0].body.remove_limb("arm_r")
	assert_true(ph[1].limb_color("arm_r").is_equal_approx(Hud.GONE_COLOR))

func test_hud_wounded_tint() -> void:
	var ph := await _hud_with_player()
	var rig: BodyRig = ph[0].rig
	rig.apply_wound("leg_l", rig.voxel_part("leg_l").global_position + Vector3(0, 0, -0.2), Vector3(0, 0, 1), Wound.Kind.SWORD)
	var c: Color = ph[1].limb_color("leg_l")
	assert_true(c.g < 0.85 and c.r > c.g, str(c))

func test_stamina_bar_hidden_when_full() -> void:
	var ph := await _hud_with_player()
	assert_false(ph[1].stamina_bar.visible)

func test_stamina_bar_shows_when_used() -> void:
	var ph := await _hud_with_player()
	ph[0].stamina.drain(40.0)
	await frames(2)
	assert_true(ph[1].stamina_bar.visible)
	assert_near(ph[1].stamina_fill.size.x / ph[1].stamina_bar.size.x, 0.6, 0.05)
	assert_true(ph[1].stamina_fill.color.is_equal_approx(Hud.STAMINA_COLOR))

func test_stamina_bar_orange_when_exhausted() -> void:
	var ph := await _hud_with_player()
	ph[0].stamina.drain(200.0)
	await frames(2)
	assert_true(ph[1].stamina_fill.color.is_equal_approx(Hud.EXHAUSTED_COLOR))

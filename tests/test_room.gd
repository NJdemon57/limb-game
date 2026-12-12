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

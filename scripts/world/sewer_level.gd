extends Node3D
## The sewer atmosphere map: builds the level and drops a body-less walking camera at the street.

var cam: WalkCam

func _ready() -> void:
	var t := Time.get_ticks_msec()
	SewerBuilder.build(self)
	print("sewer build: %d ms, %d voxels" % [Time.get_ticks_msec() - t, (get_meta("voxels") as VoxelWorld).solid_cells()])
	cam = WalkCam.new()
	cam.position = SewerBuilder.SPAWN + Vector3(0, 0.05, 0)
	cam.rotation.y = SewerBuilder.SPAWN_YAW
	cam.pois = SewerBuilder.POIS
	cam.poi_yaws = SewerBuilder.POI_YAWS
	add_child(cam)
	var ui := CanvasLayer.new()
	add_child(ui)
	var help := Label.new()
	help.position = Vector2(12, 10)
	help.add_theme_font_size_override("font_size", 14)
	help.modulate = Color(1, 1, 1, 0.55)
	help.text = "Click to look around   WASD move   Shift run   C crouch   Space jump\nF flashlight   N fly   1-9 jump to places   Esc free mouse"
	ui.add_child(help)
	_fps = Label.new()
	_fps.add_theme_font_size_override("font_size", 14)
	_fps.modulate = Color(1, 1, 1, 0.55)
	_fps.anchor_left = 1.0
	_fps.anchor_right = 1.0
	_fps.offset_left = -90
	_fps.offset_top = 10
	ui.add_child(_fps)

var _fps: Label

func _process(_delta: float) -> void:
	_fps.text = "FPS %d" % Engine.get_frames_per_second()

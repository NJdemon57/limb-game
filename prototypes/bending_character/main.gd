extends Node3D
## Bending-limb test viewer: our character alone, posed by short loops or by hand.
## Drag to orbit, wheel to zoom. Separate from the game: nothing here is used by it.

const BendBody := preload("res://bend_body.gd")

var body: Node3D
var cam: Camera3D
var yaw := PI + 0.5   # start looking at the character's front, a bit from the side
var pitch := -0.15
var dist := 3.2
var mode := "walk"
var t := 0.0
var paused := false
var sliders := {}
var _dragging := false

func _ready() -> void:
	_world()
	body = BendBody.new()
	add_child(body)
	cam = Camera3D.new()
	cam.fov = 50
	add_child(cam)
	_ui()

func _world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.06, 0.08)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.38, 0.45)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(215), 0)  # from in front of the character
	sun.light_energy = 0.45
	sun.shadow_enabled = true
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(deg_to_rad(-20), deg_to_rad(20), 0)
	fill.light_energy = 0.35
	fill.light_color = Color(0.7, 0.8, 1.0)
	add_child(fill)
	# voxel-look floor, like the game's
	var img := Image.create(16, 16, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	for x in 16:
		for y in 16:
			var v := rng.randf_range(0.78, 1.0)
			img.set_pixel(x, y, Color(v, v, v))
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.2, 0.22)
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE / (16.0 * 0.1)
	var floor_mesh := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(12, 12)
	floor_mesh.mesh = pm
	floor_mesh.material_override = mat
	add_child(floor_mesh)

# --- UI ---

func _ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(12, 12)
	layer.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var title := Label.new()
	title.text = "Bending limbs test (T torso)\nDrag to turn the camera, wheel to zoom"
	box.add_child(title)
	var row := HBoxContainer.new()
	box.add_child(row)
	for m in [["walk", "Walk"], ["side", "Shoulders up"], ["forward", "Arms forward"], ["crouch", "Crouch"], ["wave", "Wave"], ["manual", "Sliders"]]:
		var b := Button.new()
		b.text = m[1]
		b.pressed.connect(func(): mode = m[0])
		row.add_child(b)
	var pause := CheckBox.new()
	pause.text = "Pause"
	pause.toggled.connect(func(on: bool): paused = on)
	box.add_child(pause)
	box.add_child(_slider("softness", "Bend softness (voxels)", 1, 6, 3, 1))
	box.add_child(_slider("pivot", "Shoulder pivot (voxels up)", 0, 6, BendBody.SHOULDER_ROWS, 1))
	var hint := Label.new()
	hint.text = "Sliders (pick \"Sliders\" above):"
	box.add_child(hint)
	box.add_child(_slider("arm_fwd", "Shoulder forward", -1.5, 3.0, 0.8, 0.01))
	box.add_child(_slider("arm_out", "Shoulder out", 0.0, BendBody.SHOULDER_OUT_MAX, 0.0, 0.01))
	box.add_child(_slider("elbow", "Elbow", 0.0, 2.5, 1.2, 0.01))
	box.add_child(_slider("leg", "Hip forward", -1.0, 1.8, 0.6, 0.01))
	box.add_child(_slider("knee", "Knee", 0.0, 2.5, 1.0, 0.01))
	box.add_child(_slider("lean", "Torso lean", -0.5, 0.8, 0.0, 0.01))

func _slider(key: String, text: String, lo: float, hi: float, val: float, step: float) -> Control:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(190, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = val
	s.custom_minimum_size = Vector2(180, 0)
	row.add_child(s)
	sliders[key] = s
	if key == "softness":
		s.value_changed.connect(func(v: float):
			body.softness = v * BendBody.VOXEL
			body.build_meshes())
	elif key == "pivot":
		s.value_changed.connect(func(v: float): body.set_shoulder_pivot(v * BendBody.VOXEL))
	return row

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			_dragging = e.pressed
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			dist = maxf(1.2, dist * 0.9)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			dist = minf(8.0, dist * 1.1)
	elif e is InputEventMouseMotion and _dragging:
		yaw -= e.relative.x * 0.008
		pitch = clampf(pitch - e.relative.y * 0.006, -1.2, 0.6)

# --- poses ---

func _process(delta: float) -> void:
	if not paused:
		t += delta
	body.set_pose(_pose())
	var target := Vector3(0, 1.0, 0)
	cam.position = target + Basis.from_euler(Vector3(pitch, yaw, 0)) * Vector3(0, 0, dist)
	cam.look_at(target)

## Sine between 0 and 1.
func _wave01(speed: float, offset := 0.0) -> float:
	return 0.5 + 0.5 * sin(t * speed + offset)

func _pose() -> Dictionary:
	var p := {}
	match mode:
		"walk":
			var ph := t * TAU * 0.9
			var s := sin(ph)
			p.leg_l = Vector3(0.55 * s, 0, 0)
			p.leg_r = Vector3(-0.55 * s, 0, 0)
			p.knee_l = Vector3(-1.1 * maxf(0.0, sin(ph + 1.3)) - 0.1, 0, 0)
			p.knee_r = Vector3(-1.1 * maxf(0.0, sin(ph + PI + 1.3)) - 0.1, 0, 0)
			p.arm_l = Vector3(-0.6 * s, 0, -0.06)
			p.arm_r = Vector3(0.6 * s, 0, 0.06)
			p.elbow_l = Vector3(0.35 + 0.35 * maxf(0.0, -s), 0, 0)
			p.elbow_r = Vector3(0.35 + 0.35 * maxf(0.0, s), 0, 0)
			p.drop = 0.03 * absf(cos(ph))
		"side":
			var k := _wave01(1.6)
			p.arm_l = Vector3(0, 0, -BendBody.SHOULDER_OUT_MAX * k)
			p.arm_r = Vector3(0, 0, BendBody.SHOULDER_OUT_MAX * k)
			p.elbow_l = Vector3(0.6 * k, 0, 0)
			p.elbow_r = Vector3(0.6 * k, 0, 0)
		"forward":
			var k := _wave01(1.4)
			p.arm_l = Vector3(0.3 + 1.3 * k, 0, 0)
			p.arm_r = Vector3(0.3 + 1.3 * k, 0, 0)
			p.elbow_l = Vector3(2.2 * (1.0 - k) + 0.1, 0, 0)
			p.elbow_r = Vector3(2.2 * (1.0 - k) + 0.1, 0, 0)
		"crouch":
			var k := _wave01(1.2)
			var a := 1.15 * k
			p.leg_l = Vector3(a, 0, 0)
			p.leg_r = Vector3(a, 0, 0)
			p.knee_l = Vector3(-2.0 * a, 0, 0)
			p.knee_r = Vector3(-2.0 * a, 0, 0)
			p.torso = Vector3(0.45 * k, 0, 0)
			p.arm_l = Vector3(0.9 * k, 0, 0)
			p.arm_r = Vector3(0.9 * k, 0, 0)
			p.elbow_l = Vector3(0.6 * k, 0, 0)
			p.elbow_r = Vector3(0.6 * k, 0, 0)
			p.drop = 0.8 * (1.0 - cos(a))
		"wave":
			var k := _wave01(5.0)
			p.arm_r = Vector3(2.8, 0, BendBody.SHOULDER_OUT_MAX)
			p.elbow_r = Vector3(0.2 + 1.2 * k, 0, 0)
			p.arm_l = Vector3(0.1, 0, -0.05)
		"manual":
			var fwd: float = sliders.arm_fwd.value
			var out: float = sliders.arm_out.value
			p.arm_l = Vector3(fwd, 0, -out)
			p.arm_r = Vector3(fwd, 0, out)
			p.elbow_l = Vector3(sliders.elbow.value, 0, 0)
			p.elbow_r = Vector3(sliders.elbow.value, 0, 0)
			p.leg_l = Vector3(sliders.leg.value, 0, 0)
			p.leg_r = Vector3(-0.2, 0, 0)
			p.knee_l = Vector3(-sliders.knee.value, 0, 0)
			p.knee_r = Vector3(-0.2, 0, 0)
			p.torso = Vector3(sliders.lean.value, 0, 0)
	return p

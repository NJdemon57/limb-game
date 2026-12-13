class_name WalkCam
extends CharacterBody3D
## A body-less walking camera for exploring maps: WASD, Shift run, C crouch, Space jump,
## mouse look (click to capture, Esc to release), F flashlight, N noclip fly,
## 1–9 teleport to `pois`. Inside a ladder area (group "ladders") W climbs and S goes down.

const WALK := 5.0
const RUN := 7.0
const CROUCH := 2.5
const CLIMB := 2.5
const FLY := 9.0
const JUMP := 4.5
const GRAVITY := 9.8
const EYE := 1.6
const EYE_CROUCH := 0.95
const MOUSE_SENS := 0.0025

## Teleport points (Vector3) and the direction to face at each (yaw, radians).
var pois: Array = []
var poi_yaws: Array = []
## Set by tests (x = strafe, y = forward/back like the input vector); ignored when zero.
var move_input := Vector2.ZERO
var noclip := false
var camera: Camera3D
var flashlight: SpotLight3D
var yaw := 0.0
var pitch := 0.0
var _eye := EYE
var _bob := 0.0
var _ladders := 0
var _shape: CollisionShape3D

func _ready() -> void:
	name = "WalkCam"
	collision_layer = 0
	collision_mask = BodyRig.LAYER_WORLD
	floor_snap_length = 0.3
	_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.75
	_shape.shape = cap
	_shape.position.y = 0.875
	add_child(_shape)
	camera = Camera3D.new()
	camera.fov = 75.0
	camera.near = 0.03
	camera.position.y = EYE
	add_child(camera)
	camera.make_current()
	flashlight = SpotLight3D.new()
	flashlight.spot_range = 22.0
	flashlight.spot_angle = 28.0
	flashlight.spot_attenuation = 1.2
	flashlight.spot_angle_attenuation = 0.9
	flashlight.light_energy = 3.0
	flashlight.light_color = Color(1.0, 0.95, 0.85)
	flashlight.shadow_enabled = true
	flashlight.position = Vector3(0.18, -0.15, 0.0)
	flashlight.visible = false
	camera.add_child(flashlight)
	# ladder volumes: count overlaps with a small sensor
	var sensor := Area3D.new()
	sensor.collision_layer = 0
	sensor.collision_mask = BodyRig.LAYER_WORLD
	sensor.monitorable = false
	var scs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.35
	scs.shape = sph
	scs.position.y = 0.9
	sensor.add_child(scs)
	add_child(sensor)
	sensor.area_entered.connect(func(a: Area3D) -> void: if a.is_in_group("ladders"): _ladders += 1)
	sensor.area_exited.connect(func(a: Area3D) -> void: if a.is_in_group("ladders"): _ladders -= 1)
	yaw = rotation.y
	rotation = Vector3.ZERO

func toggle_flashlight() -> void:
	flashlight.visible = not flashlight.visible

func teleport(p: Vector3, look_yaw := NAN) -> void:
	global_position = p
	velocity = Vector3.ZERO
	if not is_nan(look_yaw):
		yaw = look_yaw

func on_ladder() -> bool:
	return _ladders > 0

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * MOUSE_SENS
		pitch = clampf(pitch - event.relative.y * MOUSE_SENS, -1.5, 1.5)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			KEY_F:
				toggle_flashlight()
			KEY_N:
				noclip = not noclip
				_shape.disabled = noclip
				velocity = Vector3.ZERO
			_:
				var i: int = event.physical_keycode - KEY_1
				if i >= 0 and i < mini(pois.size(), 9):
					teleport(pois[i], poi_yaws[i] if i < poi_yaws.size() else NAN)

func _input_vector() -> Vector2:
	if move_input != Vector2.ZERO:
		return move_input
	return Input.get_vector("move_left", "move_right", "move_forward", "move_back")

func _physics_process(delta: float) -> void:
	camera.rotation = Vector3(pitch, yaw, 0.0)
	var inp := _input_vector()
	var basis_y := Basis(Vector3.UP, yaw)
	if noclip:
		var dir := camera.global_transform.basis * Vector3(inp.x, 0.0, inp.y)
		var up := (1.0 if Input.is_action_pressed("jump") else 0.0) - (1.0 if Input.is_action_pressed("crouch") else 0.0)
		global_position += (dir + Vector3.UP * up) * FLY * (2.0 if Input.is_action_pressed("sprint") else 1.0) * delta
		return
	var crouching := Input.is_action_pressed("crouch")
	var speed := CROUCH if crouching else (RUN if Input.is_action_pressed("sprint") else WALK)
	var wish := basis_y * Vector3(inp.x, 0.0, inp.y)
	if on_ladder():
		# W climbs, S descends; you can still step off sideways
		velocity = Vector3(wish.x * 0.75, -inp.y * CLIMB, wish.z * 0.75)
	else:
		var target := wish * speed
		var accel := 12.0 if is_on_floor() else 3.0
		velocity.x = move_toward(velocity.x, target.x, accel * speed * delta)
		velocity.z = move_toward(velocity.z, target.z, accel * speed * delta)
		if is_on_floor():
			if Input.is_action_just_pressed("jump"):
				velocity.y = JUMP
		else:
			velocity.y -= GRAVITY * delta
	move_and_slide()
	# eye height and a little walking bob
	_eye = move_toward(_eye, EYE_CROUCH if crouching else EYE, 4.0 * delta)
	var hs := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and hs > 0.5:
		_bob += delta * hs * 1.9
	else:
		_bob = move_toward(_bob, roundf(_bob / PI) * PI, delta * 3.0)
	camera.position = Vector3(0.0, _eye + absf(sin(_bob)) * 0.035, 0.0)

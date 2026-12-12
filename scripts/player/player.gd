class_name Player
extends CharacterBody3D
## Third-person player whose movement and actions depend on which limbs it still has.

const MOUSE_SENS := 0.003
## Running speed by movement mode: two legs 5 -> 7 m/s, crawling x1.5. Hopping has its own
## fast hops (paid per hop) and wriggling can't run.
const RUN_MULT := {Locomotion.Mode.WALK: 1.4, Locomotion.Mode.CRAWL: 1.5}
const HOP_WAIT_FRESH := 0.5  # one-leg hops wait half as long while there is stamina
const HOP_WAIT_TIRED := 3.0  # and three times as long when out of breath
const CROUCH_MULT := 0.5      # crouched walking: 2.5 m/s
const CROUCH_HEIGHT := 1.25
const STAND_HEIGHT := 1.8
const PITCH_MIN_THIRD := -1.2
const PITCH_MIN_FIRST := -1.45  # in first person you can look down at your own feet
const PITCH_MAX := 0.6
const EYE := Vector3(0, 0.27, -0.12)  # eyes, from the neck pivot, in head space
const NECK_LEAN := Vector3(0, -0.12, -0.32)  # how far the eyes move when looking straight down
const FOV := 70.0
const BOOM := 3.2              # third-person camera distance
const BOOM_SIDE := 0.45        # and how far right of the head
const ADS_BOOM := 1.9          # over the shoulder while aiming
const ADS_BOOM_SIDE := 0.75

var body := LimbBody.new()
var hands := Hands.new(body)
var rig: BodyRig
var anim := ProceduralAnim.new()
var mover := LimbMover.new()
var stamina := Stamina.new()
var spawn_point := Vector3.ZERO
## First-person view (V). Uses the real body: own arm and feet show, head is shadow-only.
var first_person := false
## Holding C (Ctrl outside the browser) on two legs: slow, low, quiet.
var crouching := false

var _shape: CollisionShape3D
var _capsule: CapsuleShape3D
var _cam_pivot: Node3D
var _cam: Camera3D
var _spring: SpringArm3D
var _hidden_head: MeshInstance3D  # head mesh made shadow-only by first person
var _yaw := 0.0
var _pitch := -0.2
var _held_visual: Node3D
var _held_visual_key := ""
var _attack_cd := 0.0
var _swing_t := 0.0  # bow/rifle draw pose timer
var swing := Swing.new()  # the melee swing in progress
var _swing_dir := 0.0  # sweep direction of the next slash (0: not yet chosen)
var _running := false
## Fires, reloads and aims whatever gun is in hand (all guns share it; numbers in GunData).
var gun := Gun.new()
var _jolt := HitReaction.new()  # camera kick when this player gets hit
var _held_rest := Transform3D.IDENTITY  # the held model's place in the hand

func _ready() -> void:
	collision_layer = BodyRig.LAYER_CHARACTERS
	collision_mask = BodyRig.LAYER_WORLD | BodyRig.LAYER_CHARACTERS | BodyRig.LAYER_DEBRIS
	# only the level is ground that carries you; items and body parts are not moving platforms
	platform_floor_layers = BodyRig.LAYER_WORLD
	platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING
	floor_snap_length = 0.3
	_capsule = CapsuleShape3D.new()
	_shape = CollisionShape3D.new()
	_shape.shape = _capsule
	add_child(_shape)
	rig = BodyRig.new()
	rig.name = "Rig"
	add_child(rig)
	rig.build(body)
	_set_capsule(0.35, 1.8)
	_cam_pivot = Node3D.new()
	_cam_pivot.top_level = true
	add_child(_cam_pivot)
	_spring = SpringArm3D.new()
	_spring.collision_mask = BodyRig.LAYER_WORLD
	_spring.margin = 0.2
	_cam_pivot.add_child(_spring)
	_cam = Camera3D.new()
	_cam.current = true
	_cam.fov = FOV
	_cam.near = 0.03
	_spring.add_child(_cam)
	_apply_view()
	gun.name = "Gun"
	gun.shooter = self
	gun.exclude = body
	add_child(gun)
	gun.kicked.connect(func(d: float): set_look(_yaw, _pitch + d))
	rig.reacted.connect(_on_hit)
	hands.dropped.connect(_spawn_dropped)
	hands.changed.connect(gun.equip)
	body.died.connect(_on_died)
	spawn_point = global_position
	_cam_pivot.global_position = global_position + Vector3(0, 1.5, 0)
	_bind_ctrl_crouch()

## Ctrl crouches too, except in the browser, where Ctrl+W would close the tab.
static func _bind_ctrl_crouch() -> void:
	if OS.has_feature("web") or not InputMap.has_action("crouch"):
		return
	for e in InputMap.action_get_events("crouch"):
		if e is InputEventKey and e.physical_keycode == KEY_CTRL:
			return
	var ctrl := InputEventKey.new()
	ctrl.physical_keycode = KEY_CTRL
	InputMap.action_add_event("crouch", ctrl)

## Something above the crouched body that standing up would hit.
func _room_to_stand() -> bool:
	return not test_move(global_transform, Vector3.UP * (STAND_HEIGHT - CROUCH_HEIGHT))

func _set_capsule(radius: float, height: float) -> void:
	_capsule.radius = radius
	_capsule.height = height
	_shape.position = Vector3(0, height / 2.0, 0)

func capsule_height() -> float:
	return _capsule.height

func camera_height() -> float:
	return _cam_pivot.global_position.y - global_position.y

func camera() -> Camera3D:
	return _cam

## Size of the current camera kick from being hit (rad).
func camera_jolt() -> float:
	return _jolt.offset("cam").length()

func _on_hit(_point: Vector3, _dir: Vector3, strength: float) -> void:
	_jolt.push("cam", Vector3(strength * 0.6, randf_range(-0.4, 0.4) * strength, randf_range(-0.3, 0.3) * strength))

func pitch() -> float:
	return _pitch

func set_look(yaw: float, p: float) -> void:
	_yaw = yaw
	_pitch = clampf(p, PITCH_MIN_FIRST if first_person else PITCH_MIN_THIRD, PITCH_MAX)

func set_first_person(on: bool) -> void:
	first_person = on
	set_look(_yaw, _pitch)
	_apply_view()

## First person only while alive: a dead player watches their body fall from behind.
func _fp_active() -> bool:
	return first_person and body.alive

## Camera boom and head visibility for the current view.
func _apply_view() -> void:
	var fp := _fp_active()
	var a := _ads()
	_spring.spring_length = 0.0 if fp else lerpf(BOOM, ADS_BOOM, a)
	_spring.position = Vector3.ZERO if fp else Vector3(lerpf(BOOM_SIDE, ADS_BOOM_SIDE, a), 0, 0)
	# third person zooms half as much: the body is in the picture too
	_cam.fov = lerpf(FOV, gun.data.ads_fov, a * (1.0 if fp else 0.5)) if gun.holding() else FOV
	var head := rig.voxel_part("head") if rig and fp else null
	var want: MeshInstance3D = head.mesh_instance if head else null
	if want == _hidden_head:
		return
	# the head may have become a ragdoll piece by now, so restore the mesh we hid, wherever it is
	if is_instance_valid(_hidden_head):
		_hidden_head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_hidden_head = want
	if want:
		want.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

## Where the eyes are: on the head, leaning forward and down as you look down (a neck bend)
## so your own chest doesn't block the view of your feet.
func _eye_position() -> Vector3:
	var head := rig.part("head")
	var base := head.global_position + rig.global_basis * EYE if head else global_position + Vector3(0, 1.5, 0)
	var down := clampf(-_pitch / -PITCH_MIN_FIRST, 0.0, 1.0)
	return base + Basis(Vector3.UP, _yaw) * NECK_LEAN * down

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * MOUSE_SENS
		set_look(_yaw, _pitch - event.relative.y * MOUSE_SENS)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _physics_process(delta: float) -> void:
	_jolt.update(delta)
	_cam.rotation = _jolt.offset("cam")
	if Input.is_action_just_pressed("toggle_view"):
		set_first_person(not first_person)
	_apply_view()
	_cam_pivot.rotation = Vector3(_pitch, _yaw, 0)
	if not body.alive:
		velocity = Vector3.ZERO
		_follow_camera(_ragdoll_torso_pos() + Vector3(0, 0.8, 0), delta)
		return
	_debug_keys()
	if Input.is_action_just_pressed("pickup"):
		_try_pickup()
	if Input.is_action_just_pressed("drop"):
		var it := hands.drop()
		if it: _spawn_dropped(it)
	_attack_cd -= delta
	_swing_t -= delta
	gun.equip(hands.held)
	if gun.holding() and Input.is_action_just_pressed("reload"):
		gun.start_reload()
	gun.tick(delta, Input.is_action_pressed("attack"), Input.is_action_pressed("aim"), _cam.global_position, -_cam.global_basis.z)
	if gun.holding():
		if gun.since_shot == 0.0 or gun.ads > 0.0:
			if not _fp_active(): rig.rotation.y = _yaw  # face where you shoot
	elif Input.is_action_just_pressed("attack"):
		begin_attack()
	if swing.advance(delta):
		_land_swing()
	_move(delta)
	_update_held_visual()

func _debug_keys() -> void:
	for pair in [["cut_arm_l", "arm_l"], ["cut_arm_r", "arm_r"], ["cut_leg_l", "leg_l"], ["cut_leg_r", "leg_r"], ["cut_head", "head"]]:
		if Input.is_action_just_pressed(pair[0]):
			body.remove_limb(pair[1])
	if Input.is_action_just_pressed("kill"):
		body.kill()

## Running (Shift): faster on two legs or crawling, while stamina lasts. Drains stamina.
func _run_mult(mode: int, dir: Vector3, delta: float) -> float:
	if not Input.is_action_pressed("sprint") or dir.length() < 0.1 or not stamina.can_use():
		return 1.0
	var mult: float = RUN_MULT.get(mode, 1.0)
	if mult > 1.0:
		stamina.drain(Stamina.RUN_DRAIN * delta)
	return mult

func _move(delta: float) -> void:
	var mode := body.locomotion_mode()
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (Basis(Vector3.UP, _yaw) * Vector3(input.x, 0, input.y))
	dir.y = 0
	if dir.length() > 1.0: dir = dir.normalized()
	# on one leg: quick hops that cost breath; out of breath, slow free hops (wait 3x longer)
	var hop_wait := HOP_WAIT_FRESH if stamina.can_use() else HOP_WAIT_TIRED
	if Input.is_action_pressed("crouch") and mode == Locomotion.Mode.WALK:
		crouching = true
	elif crouching and (mode != Locomotion.Mode.WALK or _room_to_stand()):
		crouching = false
	var run_mult := CROUCH_MULT if crouching else _run_mult(mode, dir, delta)
	if gun.ads > 0.0:  # aiming: a careful walk, no running
		run_mult = minf(run_mult if run_mult <= 1.0 else 1.0, lerpf(1.0, gun.data.ads_move, _ads()))
	_running = run_mult > 1.0
	var horiz := mover.step(self, delta, mode, dir, Input.is_action_just_pressed("jump"), anim.phase, run_mult, hop_wait)
	if mode == Locomotion.Mode.HOP and mover.hopped and stamina.can_use():
		stamina.spend(Stamina.HOP_COST)
	stamina.tick(delta)
	# first person: the body faces where you look; third person: where you move
	if _fp_active():
		rig.rotation.y = _yaw
	elif horiz.length() > 0.2:
		var target_yaw := atan2(-horiz.x, -horiz.z)
		rig.rotation.y = lerp_angle(rig.rotation.y, target_yaw, 1.0 - exp(-10.0 * delta))
	# body shape and camera height follow posture
	if crouching:
		_set_capsule(0.35, CROUCH_HEIGHT)
	elif mode == Locomotion.Mode.WALK or mode == Locomotion.Mode.HOP:
		_set_capsule(0.35, STAND_HEIGHT)
	else:
		_set_capsule(0.3, 0.6)
	var has := {}
	for l in LimbBody.LIMBS: has[l] = body.has_limb(l)
	var pose := anim.update(delta, mode, horiz.length(), is_on_floor(), has, rig.hip_height(), _running, crouching)
	var arm := "arm_r" if has.arm_r else "arm_l"
	var elbow := "elbow_r" if arm == "arm_r" else "elbow_l"
	var inward := -1.0 if arm == "arm_r" else 1.0
	var upright := mode <= Locomotion.Mode.HOP
	if swing.active():
		swing.pose(pose, arm, elbow, _pitch if upright else 0.0, not upright)
	elif _swing_t > 0.0:
		if pose.has(arm):
			# strike: the arm swings up and the elbow straightens into the blow
			if not upright:
				pose[arm] = Vector3(2.9, 0, 0)
			elif _fp_active():
				pose[arm] = Vector3(1.9, 0, -0.3 * inward)  # already up: thrust higher and across
			else:
				pose[arm] = Vector3(1.5, 0, 0)
			pose[elbow] = Vector3(0.15, 0, 0)
	elif _fp_active() and gun.ads > 0.0 and pose.has(arm):
		# aiming: the hand reaches up onto the gun's grip under the eye
		var a := _ads()
		var r := rig.reach(arm, _ads_transform() * gun.data.grip)
		pose[arm] = pose[arm].lerp(r.limb, a)
		pose[elbow] = pose.get(elbow, Vector3.ZERO).lerp(r.joint, a)
	elif gun.holding() and (gun.since_shot < 0.6 or gun.ads > 0.0) and upright and pose.has(arm) and not _fp_active():
		# shouldering the rifle: arm straight out toward the aim, raised with the view
		pose[arm] = Vector3(PI / 2 + _pitch, 0, 0.1 * inward)
		pose[elbow] = Vector3(0.1, 0, 0)
	elif _fp_active() and upright and pose.has(arm) and has[arm]:
		# hold the working arm like a real one: upper arm down-forward, forearm pointing ahead,
		# so the hand shows at the lower side of the view
		# it follows the view up (aiming), but not down past hanging forward (to see your feet)
		pose[arm] = Vector3(1.4 + maxf(_pitch, -0.4), 0, 0.05 * inward)
		pose[elbow] = Vector3(0.4, 0, 0)
	rig.set_animation_pose(pose)
	if _fp_active():
		_cam_pivot.global_position = _eye_position()  # no lag, or the eyes would trail into the body
	else:
		var cam_h := (1.0 if crouching else 1.5) if upright else 0.7
		_follow_camera(global_position + Vector3(0, cam_h, 0), delta)

func _follow_camera(target: Vector3, delta: float) -> void:
	_cam_pivot.global_position = _cam_pivot.global_position.lerp(target, 1.0 - exp(-12.0 * delta))

func _ragdoll_torso_pos() -> Vector3:
	for d in get_tree().get_nodes_in_group("debris"):
		if d is RigidBody3D and d.get_meta("limb", "") == "torso" and d.get_meta("owner", null) == self:
			return d.global_position
	return global_position

## Click: melee weapons start a swing (the blow lands at its strike moment); the bow shoots now.
func begin_attack() -> void:
	if _attack_cd > 0.0 or swing.active():
		return
	var kind := attack_kind()
	_attack_cd = ATTACKS[kind].cooldown
	var aim := _aim_dir()
	rig.rotation.y = atan2(-aim.x, -aim.z)
	if Swing.has_profile(kind):
		# slashes start on the working arm's outer side, then alternate
		var outward := 1.0 if body.has_limb("arm_r") else -1.0
		if _swing_dir == 0.0: _swing_dir = outward
		swing.start(kind, _swing_dir)
		_swing_dir = -_swing_dir
		return
	_swing_t = 0.25
	strike(_chest(), aim)

func _land_swing() -> void:
	var aim := _aim_dir()
	if not _fp_active():
		rig.rotation.y = atan2(-aim.x, -aim.z)
	strike(_chest(), aim)

func _chest() -> Vector3:
	return global_position + Vector3(0, 1.3 if body.leg_count() > 0 else 0.35, 0)

## From the chest toward where the crosshair points right now.
func _aim_dir() -> Vector3:
	var from := _cam.global_position
	var fwd := -_cam.global_basis.z
	var q := PhysicsRayQueryParameters3D.create(from, from + fwd * 60.0, Attack.MASK)
	q.collide_with_areas = true
	var aim := from + fwd * 60.0
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit and not (hit.collider is Area3D and hit.collider.get_meta("owner_body") == body):
		aim = hit.position
	return (aim - _chest()).normalized()

## What an attack does with each item (or bare-handed). Reach in m, cooldown in s,
## damage only counts against head and torso.
const ATTACKS := {
	"bow": {"reach": 0.0, "cooldown": 0.6, "wound": Wound.Kind.ARROW, "damage": 35.0},
	"knife": {"reach": 1.8, "cooldown": 0.35, "wound": Wound.Kind.KNIFE, "damage": 15.0},
	"sword": {"reach": 2.4, "cooldown": 0.6, "wound": Wound.Kind.SWORD, "damage": 30.0},
	"stick": {"reach": 2.2, "cooldown": 0.4, "wound": Wound.Kind.BLUNT, "damage": 25.0},
	"fist": {"reach": 1.7, "cooldown": 0.4, "wound": Wound.Kind.BLUNT, "damage": 10.0},
	"headbutt": {"reach": 1.0, "cooldown": 0.4, "wound": Wound.Kind.BLUNT, "damage": 8.0},
}

# --- guns: shots come from the camera through the crosshair (see Gun) ---

## One shot through the crosshair now (ignores the fire rate). Returns the limb hit.
func fire_gun() -> String:
	return gun.fire(_cam.global_position, -_cam.global_basis.z)

## A bullet from the camera toward `point`, off by up to `spread_deg` degrees.
func shoot_at(point: Vector3, spread_deg: float) -> String:
	if not gun.holding():
		gun.equip(hands.held)
	return gun.shoot(_cam.global_position, point, spread_deg)

## How far the sights are up, eased (0 hip .. 1 aimed).
func _ads() -> float:
	return smoothstep(0.0, 1.0, gun.ads)

func attack_kind() -> String:
	if hands.held:
		return hands.held.id
	return "fist" if body.arm_count() > 0 else "headbutt"

## One attack from origin along dir with whatever is held. Returns the limb hit ("" if none).
func strike(origin: Vector3, dir: Vector3) -> String:
	var kind := attack_kind()
	if kind == "bow":
		Arrow.fire(self, origin + dir.normalized() * 0.5, dir, body)
		return ""
	var a: Dictionary = ATTACKS[kind]
	return Attack.melee(self, origin, dir, a.reach, a.wound, a.damage, body)

func _try_pickup() -> void:
	var best: Pickup
	var best_d := 2.0
	for p in get_tree().get_nodes_in_group("pickups"):
		var d: float = p.global_position.distance_to(global_position + Vector3(0, 0.5, 0))
		if d < best_d and hands.can_hold(p.item):
			best = p
			best_d = d
	if best and hands.pick_up(best.item):
		best.remove_from_group("pickups")
		best.queue_free()

func _spawn_dropped(item: ItemData) -> void:
	var fwd := rig.global_basis * Vector3.FORWARD
	Pickup.spawn.call_deferred(get_parent(), item, global_position + fwd * 0.6 + Vector3(0, 1.0, 0))

## The item model in the hand (null when empty-handed).
func held_visual() -> Node3D:
	return _held_visual

func _update_held_visual() -> void:
	# held in the hand: at the end of the working forearm
	var side := "arm_r" if body.has_limb("arm_r") else "arm_l" if body.has_limb("arm_l") else ""
	var arm := rig.lower(side) if side != "" else null
	var key := ""
	if hands.held and arm:
		key = hands.held.id + str(arm.get_instance_id())
	if key != _held_visual_key:
		_held_visual_key = key
		_make_held_visual(side, arm)
	_place_held_visual()

func _make_held_visual(side: String, arm: Node3D) -> void:
	if _held_visual and is_instance_valid(_held_visual):
		_held_visual.queue_free()
	_held_visual = null
	gun.muzzle = null
	if arm and hands.held:
		_held_visual = Pickup.make_visual(hands.held)
		arm.add_child(_held_visual)
		var hand := Vector3(0, -rig.segment_length(side, true) + 0.03, 0)
		var turn := Basis.IDENTITY if hands.held.id == "bow" else Basis(Vector3.RIGHT, -PI / 2)
		var g := GunData.by_id(hands.held.id)
		# guns sit with their grip in the fist
		_held_rest = Transform3D(turn, hand - turn * (g.grip if g else Vector3.ZERO))
		_held_visual.transform = _held_rest
		gun.muzzle = _held_visual.get_node_or_null("Muzzle")

## In first person, aiming slides the gun from the hand up to the eye, its sight line on the
## view axis: rear notch `eye_relief` ahead of the eye, front post straight beyond it.
func _place_held_visual() -> void:
	if _held_visual == null or not is_instance_valid(_held_visual):
		return
	var a := _ads() if _fp_active() and gun.holding() else 0.0
	if a <= 0.0:
		_held_visual.transform = _held_rest
		return
	var hip := (_held_visual.get_parent() as Node3D).global_transform * _held_rest
	_held_visual.global_transform = hip.interpolate_with(_ads_transform(), a)

## Where the gun sits when fully aimed: along the view, rear notch `eye_relief` ahead of the eye.
func _ads_transform() -> Transform3D:
	var cb := _cam.global_basis.orthonormalized()
	return Transform3D(cb, _cam.global_position + cb * (Vector3(0, 0, -gun.data.eye_relief) - gun.data.sight_rear))

func reset_player() -> void:
	# only this player's severed limbs and ragdoll; a creature's corpse stays where it fell
	for d in get_tree().get_nodes_in_group("debris"):
		if d.has_meta("owner") and d.get_meta("owner") == self:
			d.queue_free()
	hands.drop()  # the level reset puts every item back at its start
	body.reset()
	stamina.reset()
	crouching = false
	rig.build(body)
	rig.rotation = Vector3.ZERO
	anim = ProceduralAnim.new()
	velocity = Vector3.ZERO
	global_position = spawn_point
	_set_capsule(0.35, 1.8)
	_shape.disabled = false
	_held_visual_key = "x"  # force refresh
	_apply_view()

func _on_died() -> void:
	_shape.disabled = true

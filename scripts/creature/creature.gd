class_name Creature
extends CharacterBody3D
## A hunched, long-armed creature with the same limb system as the player.
## Chases its target and tears at a random limb; loses mobility as it loses limbs.

const ATTACK_RANGE := 1.4   # horizontal distance at which it strikes
const ATTACK_RAY := 2.4     # length of the strike ray from its chest
const ATTACK_DAMAGE := 15.0
const ATTACK_COOLDOWN := 1.2
const SPEED_MULT := 0.9
const HUNCH := -0.4
const WAKE_RADIUS := 7.0
const HEALTH := {"head": 90.0, "torso": 300.0}  # three times a player's

var body := LimbBody.new()
var rig: BodyRig
var anim := ProceduralAnim.new()
var mover := LimbMover.new()
var target: Node3D
## Asleep creatures stand still until the target comes within WAKE_RADIUS or they get hurt.
var dormant := false

var _shape: CollisionShape3D
var _capsule: CapsuleShape3D
var _cd := 0.6
var _swing_t := 0.0
var _last_hp := -1.0

func _ready() -> void:
	body.max_hp = HEALTH.duplicate()
	body.reset()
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
	_set_capsule(0.38, 1.8)
	rig = BodyRig.new()
	rig.name = "Rig"
	rig.color = Color(0.32, 0.2, 0.2)
	rig.proportions = {
		"torso": Vector3(0.7, 0.75, 0.45),
		"head": Vector3(0.4, 0.35, 0.5),
		"arm": Vector3(0.2, 1.1, 0.2),
		"leg": Vector3(0.25, 0.75, 0.25),
	}
	add_child(rig)
	rig.build(body)
	body.died.connect(func(): _shape.disabled = true)

func _set_capsule(radius: float, height: float) -> void:
	_capsule.radius = radius
	_capsule.height = height
	_shape.position = Vector3(0, height / 2.0, 0)

func _target_alive() -> bool:
	if target == null or not is_instance_valid(target):
		return false
	return not ("body" in target) or target.body.alive

func _physics_process(delta: float) -> void:
	if not body.alive:
		velocity = Vector3.ZERO
		return
	_cd -= delta
	_swing_t -= delta
	var mode := body.locomotion_mode()
	var dir := Vector3.ZERO
	var to_target := Vector3.ZERO
	var hp := rig.wholeness()
	if dormant and _last_hp >= 0.0 and hp < _last_hp:
		dormant = false
	_last_hp = hp
	# a crouching target sneaks closer before it notices
	var wake := WAKE_RADIUS * (0.5 if _target_alive() and target.get("crouching") else 1.0)
	if dormant and _target_alive() and global_position.distance_to(target.global_position) < wake:
		dormant = false
	if _target_alive() and not dormant:
		to_target = target.global_position - global_position
		to_target.y = 0
		if to_target.length() > ATTACK_RANGE * 0.8:
			dir = to_target.normalized()
		elif _cd <= 0.0:
			_strike()
	var horiz := mover.step(self, delta, mode, dir, false, anim.phase, SPEED_MULT)
	# face where it's going, or its prey when standing still
	var face := horiz if horiz.length() > 0.2 else to_target
	if face.length() > 0.05:
		rig.rotation.y = lerp_angle(rig.rotation.y, atan2(-face.x, -face.z), 1.0 - exp(-8.0 * delta))
	if mode <= Locomotion.Mode.HOP:
		_set_capsule(0.38, 1.8)
	else:
		_set_capsule(0.3, 0.6)
	var has := {}
	for l in LimbBody.LIMBS: has[l] = body.has_limb(l)
	var pose := anim.update(delta, mode, horiz.length(), is_on_floor(), has, rig.hip_height())
	if mode <= Locomotion.Mode.HOP:
		if pose.has("torso"): pose.torso.x += HUNCH
		if pose.has("head"): pose.head.x -= HUNCH * 0.8
		for a in ["arm_l", "arm_r"]:
			if pose.has(a): pose[a].x += 0.35  # arms hang forward
		for e in ["elbow_l", "elbow_r"]:
			if pose.has(e): pose[e].x += 0.35  # long forearms curl in, claws ready
		# crouched, predatory stance: knees stay bent
		for k in ["knee_l", "knee_r"]:
			if pose.has(k): pose[k].x -= 0.3
		for l in ["leg_l", "leg_r"]:
			if pose.has(l): pose[l].x += 0.15
	if _swing_t > 0.0:
		for a in ["arm_l", "arm_r"]:
			if pose.has(a): pose[a] = Vector3(2.0 if mode <= Locomotion.Mode.HOP else 3.0, 0, 0)
		for e in ["elbow_l", "elbow_r"]:
			if pose.has(e): pose[e] = Vector3(0.1, 0, 0)  # the arm lashes out straight
	rig.set_animation_pose(pose)

## Picks a random limb the target still has and rakes at it.
func _strike() -> void:
	_cd = ATTACK_COOLDOWN
	var can_use_arms := body.arm_count() > 0
	_swing_t = 0.3
	var limbs: Array = []
	var trig: BodyRig = target.rig if "rig" in target else null
	if trig:
		for l in LimbBody.LIMBS:
			if trig.part(l): limbs.append(l)
	var aim := target.global_position + Vector3(0, 1.0, 0)
	if not limbs.is_empty():
		aim = trig.voxel_part(limbs.pick_random()).global_position
	var chest := global_position + Vector3(0, 1.2 if body.leg_count() > 0 else 0.35, 0)
	if can_use_arms:
		Attack.melee(self, chest, aim - chest, ATTACK_RAY, Wound.Kind.CLAW, ATTACK_DAMAGE, body)
	else:
		Attack.melee(self, chest, aim - chest, ATTACK_RAY, Wound.Kind.BITE, ATTACK_DAMAGE * 0.5, body)  # bite only

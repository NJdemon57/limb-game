class_name ProceduralAnim
extends RefCounted
## Code-driven animation for a living body. Produces a pose dictionary
## {limb: Vector3 euler radians, "root_offset": Vector3} for BodyRig.set_animation_pose.
## Rotation conventions (rig faces -Z): +x on a leg/arm swings it forward,
## -x on the torso leans it forward, -z on the torso leans it to the right.
## Joint keys bend the lower segments: knee_l/knee_r -x (shin back), elbow_l/elbow_r +x
## (forearm forward).

const SMOOTH := 12.0      # how fast the pose follows its target (higher = snappier)
const WALK_SPEED := 5.0
const MAX_RATE := 10.0    # rad/s cap so big pose changes (standing -> crawling) take a moment
const JOINT_RATE := 18.0  # knees/elbows move faster than whole limbs

var phase := 0.0
var _t := 0.0
var _pose := {}

func update(delta: float, mode: int, horizontal_speed: float, on_floor: bool, has: Dictionary, hip := 0.8, running := false, crouching := false) -> Dictionary:
	_t += delta
	var target := {}
	match mode:
		Locomotion.Mode.WALK:
			target = _walk(delta, horizontal_speed, on_floor, running)
			if crouching and on_floor:
				_crouch(target, hip)
		Locomotion.Mode.HOP: target = _hop(delta, horizontal_speed, on_floor, has)
		Locomotion.Mode.CRAWL: target = _crawl(delta, horizontal_speed, hip)
		_: target = _wriggle(delta, horizontal_speed, hip)
	var k := 1.0 - exp(-SMOOTH * delta)
	var out := {}
	for key in target:
		var limb: String = BodyRig.JOINTS.get(key, key)
		if key != "root_offset" and not has.get(limb, false):
			continue
		var cur: Vector3 = _pose.get(key, target[key])
		var step: Vector3 = (target[key] - cur) * k
		var cap := (JOINT_RATE if BodyRig.JOINTS.has(key) else MAX_RATE) * delta
		_pose[key] = cur + step.clamp(Vector3.ONE * -cap, Vector3.ONE * cap)
		out[key] = _pose[key]
	return out

func _breath() -> float:
	return sin(_t * 1.8) * 0.02

## Walk/run cycle. Each thigh swings sin(phase); its knee bends while the thigh swings
## forward (foot clears the ground) and is nearly straight while it carries the weight.
## Arms swing against the legs with bent elbows, more bent on the forward swing.
func _walk(delta: float, speed: float, on_floor: bool, running: bool) -> Dictionary:
	var r := clampf(speed / WALK_SPEED, 0.0, 1.0)
	var run := 1.0 if running and r > 0.5 else 0.0
	phase += delta * (2.0 + speed * 1.6) * (1.0 if r > 0.02 else 0.0)
	var s := sin(phase)
	var c := cos(phase)  # > 0: leg_l swinging forward, leg_r carrying weight
	var amp := (0.6 + 0.3 * run) * r
	var lift := (1.0 + 0.6 * run) * r  # extra knee bend at mid-swing
	var soft := 0.08                   # knees never lock straight
	var idle := 1.0 - r
	var sway := sin(_t * 0.7) * 0.02 * idle
	var elbow := 0.15 + 0.15 * r + 1.15 * run
	var p := {
		"leg_l": Vector3(amp * s, 0, 0),
		"leg_r": Vector3(-amp * s, 0, 0),
		"knee_l": Vector3(-(soft + lift * maxf(c, 0.0) + 0.12 * r * maxf(-s, 0.0)), 0, 0),
		"knee_r": Vector3(-(soft + lift * maxf(-c, 0.0) + 0.12 * r * maxf(s, 0.0)), 0, 0),
		"arm_l": Vector3(-amp * 0.8 * s, 0, -0.08),
		"arm_r": Vector3(amp * 0.8 * s, 0, 0.08),
		"elbow_l": Vector3(elbow + 0.3 * r * maxf(-s, 0.0), 0, 0),
		"elbow_r": Vector3(elbow + 0.3 * r * maxf(s, 0.0), 0, 0),
		"torso": Vector3(-(0.08 + 0.17 * run) * r + _breath(), 0.06 * s * r, 0.04 * s * r + sway),
		"head": Vector3((0.05 + 0.12 * run) * r, -0.05 * s * r, -sway),
		# body lowest when both feet are down (legs crossing), highest mid-stride
		"root_offset": Vector3(0, -0.02 - 0.05 * absf(s) * r - 0.03 * run, 0),
	}
	if not on_floor:
		p.leg_l = Vector3(0.7, 0, 0); p.leg_r = Vector3(0.1, 0, 0)
		p.knee_l = Vector3(-1.2, 0, 0); p.knee_r = Vector3(-0.9, 0, 0)
		p.arm_l = Vector3(0.3, 0, -0.5); p.arm_r = Vector3(0.3, 0, 0.5)
		p.elbow_l = Vector3(0.6, 0, 0); p.elbow_r = Vector3(0.6, 0, 0)
	return p

## Deep squat over the walk cycle: thighs forward, knees bent hard, back hunched, so the
## whole body fits a 1.25 m height. Steps stay small.
func _crouch(p: Dictionary, hip: float) -> void:
	var squat := 1.1  # thigh forward from vertical; the shin goes back the same amount
	for side in ["l", "r"]:
		var leg: Vector3 = p["leg_" + side]
		p["leg_" + side] = Vector3(squat + leg.x * 0.4, 0, 0)
		var knee: Vector3 = p["knee_" + side]
		p["knee_" + side] = Vector3(-2.0 * squat + knee.x * 0.3, 0, 0)
		p["arm_" + side] = Vector3(0.5 + p["arm_" + side].x * 0.4, 0, p["arm_" + side].z)
		p["elbow_" + side] = Vector3(0.7, 0, 0)
	p.torso = Vector3(-0.75 + _breath(), p.torso.y * 0.5, p.torso.z * 0.5)
	p.head = Vector3(0.55, p.head.y, 0)
	# hips drop to where the bent legs reach the ground
	p.root_offset = Vector3(0, -(hip - hip * cos(squat)) + 0.02, 0)

func _hop(delta: float, speed: float, on_floor: bool, has: Dictionary) -> Dictionary:
	phase += delta * 6.0
	var side := -1.0 if not has.get("leg_r", false) else 1.0   # -1: leaning right
	var flail := sin(phase * 1.7) * 0.35
	var leg := Vector3(0.35 if not on_floor else -0.15 + 0.1 * sin(phase), 0, 0)
	# on the ground the standing knee sinks and springs back (push-off); in the air it tucks
	var knee := Vector3(-0.6 if not on_floor else -0.35 + 0.25 * sin(phase), 0, 0)
	return {
		"leg_l": leg, "leg_r": leg,
		"knee_l": knee, "knee_r": knee,
		"elbow_l": Vector3(0.5 + flail * 0.4, 0, 0), "elbow_r": Vector3(0.5 - flail * 0.4, 0, 0),
		"arm_l": Vector3(0.2 + flail * 0.5, 0, -0.9 - flail),
		"arm_r": Vector3(0.2 - flail * 0.5, 0, 0.9 + flail),
		"torso": Vector3(-0.15 + _breath(), 0, 0.22 * side + 0.05 * sin(phase * 1.3)),
		"head": Vector3(0.1, 0, -0.12 * side),
		"root_offset": Vector3(0, -0.08 if on_floor else 0.0, 0),
	}

func _crawl(delta: float, speed: float, hip: float) -> Dictionary:
	var r := clampf(speed / 1.2, 0.0, 1.0)
	phase += delta * (1.0 + 4.0 * r)
	var s := sin(phase)
	return {
		"arm_l": Vector3(2.5 + 0.45 * s * r, 0, -0.25),
		"arm_r": Vector3(2.5 - 0.45 * s * r, 0, 0.25),
		# an arm reaching out straightens; pulling the body along bends the elbow
		"elbow_l": Vector3(0.25 + 0.7 * maxf(-s, 0.0) * r, 0, 0),
		"elbow_r": Vector3(0.25 + 0.7 * maxf(s, 0.0) * r, 0, 0),
		"torso": Vector3(-1.32 + 0.04 * s, 0, 0.1 * s * r),
		"head": Vector3(0.9, 0.1 * s, 0),
		"root_offset": Vector3(0, -(hip - 0.2) + 0.03 * absf(s) * r, 0),
	}

func _wriggle(delta: float, speed: float, hip: float) -> Dictionary:
	phase += delta * 2.5
	var s := sin(phase)
	return {
		"torso": Vector3(-1.45, 0.1 * s, 0.4 * s),
		"head": Vector3(0.9 + 0.15 * absf(s), 0.2 * s, 0),
		"root_offset": Vector3(0, -(hip - 0.18), 0),
	}

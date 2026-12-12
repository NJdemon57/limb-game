class_name ProceduralAnim
extends RefCounted
## Code-driven animation for a living body. Produces a pose dictionary
## {limb: Vector3 euler radians, "root_offset": Vector3} for BodyRig.set_animation_pose.
## Rotation conventions (rig faces -Z): +x on a leg/arm swings it forward,
## -x on the torso leans it forward, -z on the torso leans it to the right.

const SMOOTH := 12.0      # how fast the pose follows its target (higher = snappier)
const WALK_SPEED := 5.0
const MAX_RATE := 10.0    # rad/s cap so big pose changes (standing -> crawling) take a moment

var phase := 0.0
var _t := 0.0
var _pose := {}

func update(delta: float, mode: int, horizontal_speed: float, on_floor: bool, has: Dictionary, hip := 0.8) -> Dictionary:
	_t += delta
	var target := {}
	match mode:
		Locomotion.Mode.WALK: target = _walk(delta, horizontal_speed, on_floor)
		Locomotion.Mode.HOP: target = _hop(delta, horizontal_speed, on_floor, has)
		Locomotion.Mode.CRAWL: target = _crawl(delta, horizontal_speed, hip)
		_: target = _wriggle(delta, horizontal_speed, hip)
	var k := 1.0 - exp(-SMOOTH * delta)
	var out := {}
	for key in target:
		if key != "root_offset" and not has.get(key, false):
			continue
		var cur: Vector3 = _pose.get(key, target[key])
		var step: Vector3 = (target[key] - cur) * k
		var cap := MAX_RATE * delta
		_pose[key] = cur + step.clamp(Vector3.ONE * -cap, Vector3.ONE * cap)
		out[key] = _pose[key]
	return out

func _breath() -> float:
	return sin(_t * 1.8) * 0.02

func _walk(delta: float, speed: float, on_floor: bool) -> Dictionary:
	var r := clampf(speed / WALK_SPEED, 0.0, 1.0)
	phase += delta * (2.0 + speed * 1.6) * (1.0 if r > 0.02 else 0.0)
	var s := sin(phase)
	var amp := 0.6 * r
	var p := {
		"leg_l": Vector3(amp * s, 0, 0),
		"leg_r": Vector3(-amp * s, 0, 0),
		"arm_l": Vector3(-amp * 0.8 * s, 0, -0.08),
		"arm_r": Vector3(amp * 0.8 * s, 0, 0.08),
		"torso": Vector3(-0.08 * r + _breath(), 0.06 * s * r, 0.04 * s * r),
		"head": Vector3(0.05 * r, -0.05 * s * r, 0),
		"root_offset": Vector3(0, -0.05 * absf(s) * r, 0),
	}
	if not on_floor:
		p.leg_l = Vector3(0.5, 0, 0); p.leg_r = Vector3(-0.25, 0, 0)
		p.arm_l = Vector3(0.3, 0, -0.5); p.arm_r = Vector3(0.3, 0, 0.5)
	return p

func _hop(delta: float, speed: float, on_floor: bool, has: Dictionary) -> Dictionary:
	phase += delta * 6.0
	var side := -1.0 if not has.get("leg_r", false) else 1.0   # -1: leaning right
	var flail := sin(phase * 1.7) * 0.35
	var leg := Vector3(0.35 if not on_floor else -0.15 + 0.1 * sin(phase), 0, 0)
	return {
		"leg_l": leg, "leg_r": leg,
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

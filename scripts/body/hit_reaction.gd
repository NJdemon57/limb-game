class_name HitReaction
extends RefCounted
## Flinches on top of the procedural pose: one damped spring per pose key (torso, head,
## arm_l, knee_r, ...). A hit pushes the spring (an angular velocity, in the part's parent
## frame); it swings away, wobbles a little and settles back to the animated pose.

const STIFF := 180.0  # spring stiffness: ~13 rad/s natural frequency
const DAMP := 16.0    # a little under critical: one small overshoot
const MAX := 0.9      # rad, cap on any offset

var _off := {}
var _vel := {}

func push(key: String, ang_vel: Vector3) -> void:
	_vel[key] = _vel.get(key, Vector3.ZERO) + ang_vel
	if not _off.has(key):
		_off[key] = Vector3.ZERO

func update(delta: float) -> void:
	for key in _vel.keys():
		var o: Vector3 = _off[key]
		var v: Vector3 = _vel[key]
		v += (-STIFF * o - DAMP * v) * delta
		o = (o + v * delta).clamp(Vector3.ONE * -MAX, Vector3.ONE * MAX)
		if o.length() < 0.0005 and v.length() < 0.005:
			_off.erase(key)
			_vel.erase(key)
		else:
			_off[key] = o
			_vel[key] = v

func offset(key: String) -> Vector3:
	return _off.get(key, Vector3.ZERO)

## Adds the current flinch to a pose (only keys the pose already has).
func apply(pose: Dictionary) -> void:
	for key in _off:
		if pose.has(key):
			pose[key] += _off[key]

func clear() -> void:
	_off.clear()
	_vel.clear()

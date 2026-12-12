class_name LimbBody
extends RefCounted
## Health and presence of each body part. Shared by players and creatures.

signal limb_lost(limb: String)
signal died

const LIMBS := ["head", "torso", "arm_l", "arm_r", "leg_l", "leg_r"]
const MAX_HP := {"head": 30.0, "torso": 100.0, "arm_l": 40.0, "arm_r": 40.0, "leg_l": 50.0, "leg_r": 50.0}
const VITAL := ["head", "torso"]

var alive := true
var _hp := {}

func _init() -> void:
	reset()

func reset() -> void:
	alive = true
	_hp = MAX_HP.duplicate()

func has_limb(l: String) -> bool:
	return _hp.get(l, 0.0) > 0.0

func hp(l: String) -> float:
	return _hp.get(l, 0.0)

func damage(l: String, amount: float) -> void:
	if not alive or not has_limb(l):
		return
	_hp[l] = maxf(_hp[l] - amount, 0.0)
	if _hp[l] <= 0.0:
		_lose(l)

func remove_limb(l: String) -> bool:
	if not alive or not has_limb(l):
		return false
	_hp[l] = 0.0
	_lose(l)
	return true

func _lose(l: String) -> void:
	if l in VITAL:
		kill()
	else:
		limb_lost.emit(l)

func kill() -> void:
	if not alive:
		return
	alive = false
	died.emit()

func leg_count() -> int:
	return int(has_limb("leg_l")) + int(has_limb("leg_r"))

func arm_count() -> int:
	return int(has_limb("arm_l")) + int(has_limb("arm_r"))

func locomotion_mode() -> int:
	return Locomotion.mode_for(leg_count(), arm_count())

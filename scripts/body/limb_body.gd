class_name LimbBody
extends RefCounted
## Which body parts a character has and whether they still work. Shared by players and creatures.
## Arms and legs have no health: the voxels decide. They are PRESENT (working), a STUMP
## (attached but the hand/foot is gone) or GONE. Head and torso keep health and cause death.

signal limb_disabled(limb: String)  # stopped working (stump or gone)
signal limb_lost(limb: String)      # nothing of it is left attached
signal died

enum State { PRESENT, STUMP, GONE }

const LIMBS := ["head", "torso", "arm_l", "arm_r", "leg_l", "leg_r"]
const VITAL := ["head", "torso"]
const VITAL_HP := {"head": 30.0, "torso": 100.0}

var alive := true
## Starting health of head and torso. Creatures set their own, then call reset().
var max_hp := VITAL_HP.duplicate()
var _hp := {}
var _state := {}

func _init() -> void:
	reset()

func reset() -> void:
	alive = true
	_hp = max_hp.duplicate()
	for l in LIMBS:
		_state[l] = State.PRESENT

func state(l: String) -> int:
	return _state.get(l, State.GONE)

## Arms/legs: still working. Head/torso: still on the body (true on an intact corpse).
func has_limb(l: String) -> bool:
	if l in VITAL:
		return _hp.get(l, 0.0) > 0.0
	return state(l) == State.PRESENT

func is_attached(l: String) -> bool:
	return state(l) != State.GONE

func hp(l: String) -> float:
	return _hp.get(l, 0.0)

## Only head and torso take health damage.
func damage(l: String, amount: float) -> void:
	if not alive or not l in VITAL or not has_limb(l):
		return
	_hp[l] = maxf(_hp[l] - amount, 0.0)
	if _hp[l] <= 0.0:
		kill()

func disable_limb(l: String) -> bool:
	if not alive or l in VITAL or state(l) != State.PRESENT:
		return false
	_state[l] = State.STUMP
	limb_disabled.emit(l)
	return true

func remove_limb(l: String) -> bool:
	if not alive:
		return false
	if l in VITAL:
		if not has_limb(l):
			return false
		_hp[l] = 0.0
		_state[l] = State.GONE
		kill()
		return true
	if state(l) == State.GONE:
		return false
	var was_working := state(l) == State.PRESENT
	_state[l] = State.GONE
	if was_working:
		limb_disabled.emit(l)
	limb_lost.emit(l)
	return true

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

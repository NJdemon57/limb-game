class_name Stamina
extends RefCounted
## Breath for running and one-leg hopping. Refills after a short rest; once it hits zero
## you are out of breath until it is back to RECOVER_AT.

const MAX := 100.0
const RUN_DRAIN := 20.0      # per second while running (~5 s from full)
const HOP_COST := 12.5       # per forward hop on one leg (8 hops from full)
const REGEN := 15.0          # per second while resting
const REGEN_DELAY := 1.0     # seconds after the last spend before refilling starts
const RECOVER_AT := 30.0     # out of breath until stamina is back to this

var value := MAX
var exhausted := false
var _rest := 0.0

func reset() -> void:
	value = MAX
	exhausted = false
	_rest = 0.0

func can_use() -> bool:
	return not exhausted and value > 0.0

func drain(amount: float) -> void:
	value = maxf(value - amount, 0.0)
	_rest = REGEN_DELAY
	if value <= 0.0:
		exhausted = true

func spend(amount: float) -> void:
	drain(amount)

func tick(delta: float) -> void:
	if _rest > 0.0:
		_rest -= delta
		return
	value = minf(value + REGEN * delta, MAX)
	if exhausted and value >= RECOVER_AT:
		exhausted = false

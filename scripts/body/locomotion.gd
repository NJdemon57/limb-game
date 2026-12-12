class_name Locomotion
extends RefCounted
## How a body moves given its remaining legs/arms.

enum Mode { WALK, HOP, CRAWL, WRIGGLE }

const PROFILES := {
	Mode.WALK:    {"speed": 5.0, "jump_velocity": 5.0, "hop_interval": 0.0,  "body_height": 1.0},
	Mode.HOP:     {"speed": 2.6, "jump_velocity": 3.2, "hop_interval": 0.35, "body_height": 1.0},
	Mode.CRAWL:   {"speed": 1.2, "jump_velocity": 0.0, "hop_interval": 0.0,  "body_height": 0.35},
	Mode.WRIGGLE: {"speed": 0.5, "jump_velocity": 0.0, "hop_interval": 0.0,  "body_height": 0.25},
}

static func mode_for(legs: int, arms: int) -> int:
	if legs >= 2: return Mode.WALK
	if legs == 1: return Mode.HOP
	if arms >= 1: return Mode.CRAWL
	return Mode.WRIGGLE

static func profile(mode: int) -> Dictionary:
	return PROFILES[mode]

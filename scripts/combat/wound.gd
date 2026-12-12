class_name Wound
extends RefCounted
## The shape a weapon cuts out of a voxel grid, in cells, relative to the first cell hit.
## Depth runs into the grid along the attack's main axis; slashes run across it, horizontally.

enum Kind { KNIFE, SWORD, CLAW, BITE, ARROW, BLUNT, BULLET }

## kind -> {form, length, depth, ...}. The balance settings live here.
const SHAPES := {
	Kind.KNIFE: {"form": "slash", "length": 5, "depth": 2},
	Kind.SWORD: {"form": "slash", "length": 9, "depth": 3},
	Kind.CLAW: {"form": "claw", "length": 5, "depth": 2, "spacing": 2},
	Kind.BITE: {"form": "hole", "width": 2, "depth": 2},
	Kind.ARROW: {"form": "hole", "width": 1, "depth": 5},
	Kind.BLUNT: {"form": "disc", "radius": 2, "depth": 1},
	Kind.BULLET: {"form": "hole", "width": 1, "depth": 6},
}

## How a hit feels, by kind: twitch = how hard the hit part flinches, knock = push on the
## whole body (m/s), stagger = seconds it can't steer. Ordered weakest to strongest.
const FEEL := {
	Kind.BULLET: {"twitch": 1.0, "knock": 0.6, "stagger": 0.06},
	Kind.KNIFE: {"twitch": 1.2, "knock": 0.8, "stagger": 0.1},
	Kind.ARROW: {"twitch": 1.6, "knock": 1.0, "stagger": 0.15},
	Kind.BITE: {"twitch": 1.6, "knock": 1.2, "stagger": 0.2},
	Kind.BLUNT: {"twitch": 2.0, "knock": 1.8, "stagger": 0.25},
	Kind.CLAW: {"twitch": 2.2, "knock": 2.2, "stagger": 0.3},
	Kind.SWORD: {"twitch": 2.5, "knock": 2.5, "stagger": 0.35},
}

static func _dominant(v: Vector3) -> int:
	var a := 0
	if absf(v.y) > absf(v[a]): a = 1
	if absf(v.z) > absf(v[a]): a = 2
	return a

static func cells(kind: int, hit: Vector3i, dir: Vector3, size: Vector3i) -> Array:
	var s: Dictionary = SHAPES[kind]
	var d := _dominant(dir)
	var step := 1 if dir[d] >= 0.0 else -1
	# slash axis: the remaining axis that is not Y (or X when depth runs along Y)
	var slash := 0 if d == 1 else (2 if d == 0 else 0)
	var other := 3 - d - slash   # the third axis (Y unless depth is along Y)
	var plane := []   # offsets across the face, as [along slash, along other]
	match s.form:
		"slash", "claw":
			var lines := [0]
			if s.form == "claw":
				lines = [-s.spacing, 0, s.spacing]
			for o in lines:
				for i in range(-(s.length / 2), s.length - s.length / 2):
					plane.append([i, o])
		"hole":
			for i in s.width:
				for j in s.width:
					plane.append([i, j])
		"disc":
			for i in range(-s.radius, s.radius + 1):
				for j in range(-s.radius, s.radius + 1):
					if i * i + j * j <= s.radius * s.radius:
						plane.append([i, j])
	var out := []
	for k in s.depth:
		for p in plane:
			var c := hit
			c[d] += k * step
			c[slash] += p[0]
			c[other] += p[1]
			if c.x >= 0 and c.y >= 0 and c.z >= 0 and c.x < size.x and c.y < size.y and c.z < size.z:
				out.append(c)
	return out

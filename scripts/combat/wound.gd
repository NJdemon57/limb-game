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

class_name Attack
extends RefCounted
## Limb-targeted hit detection: a ray against hitboxes (and walls, which block it).

const MASK := BodyRig.LAYER_WORLD | BodyRig.LAYER_HITBOX

## Casts a ray and damages the first limb hit. Skips the attacker's own hitboxes.
## Returns the limb name hit, or "" if nothing (or a wall) was hit.
static func ray_limb(from: Node3D, origin: Vector3, to: Vector3, exclude: LimbBody, hit_out := {}) -> String:
	var space := from.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, to, MASK)
	q.collide_with_areas = true
	var skip: Array[RID] = []
	for i in 8:
		q.exclude = skip
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return ""
		var c: Object = hit.collider
		if c is Area3D and c.has_meta("limb"):
			if c.get_meta("owner_body") == exclude:
				skip.append(hit.rid)
				continue
			hit_out.merge(hit)
			return c.get_meta("limb")
		hit_out.merge(hit)
		return ""  # wall or other solid
	return ""

static func melee(from: Node3D, origin: Vector3, dir: Vector3, reach: float, damage: float, exclude: LimbBody) -> String:
	var hit := {}
	var limb := ray_limb(from, origin, origin + dir.normalized() * reach, exclude, hit)
	if limb != "":
		(hit.collider.get_meta("owner_body") as LimbBody).damage(limb, damage)
	return limb

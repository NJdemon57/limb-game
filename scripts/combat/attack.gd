class_name Attack
extends RefCounted
## Hit detection against voxel body parts (walls block it), and applying wounds.

const MASK := BodyRig.LAYER_WORLD | BodyRig.LAYER_HITBOX

## Casts a ray and returns the limb whose first real voxel it meets, skipping the attacker's
## own parts and passing through holes. Fills hit_out with position, normal, collider, part.
## Returns "" if nothing (or a wall) was hit.
static func ray_limb(from: Node3D, origin: Vector3, to: Vector3, exclude: LimbBody, hit_out := {}) -> String:
	var space := from.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, to, MASK)
	q.collide_with_areas = true
	var skip: Array[RID] = []
	for i in 24:
		q.exclude = skip
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return ""
		var c: Object = hit.collider
		if c is Area3D and c.has_meta("voxel_part"):
			var vp: VoxelPart = c.get_meta("voxel_part")
			if exclude != null and c.get_meta("owner_body") == exclude:
				skip.append(hit.rid)
				continue
			var vh := vp.ray_world(origin, to)
			if vh.is_empty():
				skip.append(hit.rid)  # went through a hole: keep going
				continue
			hit_out.merge({"collider": c, "position": vh.position, "normal": vh.normal, "part": vp}, true)
			return vp.limb
		hit_out.merge(hit, true)
		return ""  # wall or other solid
	return ""

## Cuts the wound into whatever was hit: a live body (plus health damage to head/torso),
## or a dead body's part / loose piece.
const CORPSE_PUSH := 1.2  # knock (m/s) -> impulse on a dead piece (N*s)

static func apply_hit(hit: Dictionary, dir: Vector3, kind: int, vital_damage: float) -> void:
	var vp: VoxelPart = hit.get("part")
	if vp == null or not is_instance_valid(vp):
		return
	if vp.debris == null and vp.rig and is_instance_valid(vp.rig):
		var body: LimbBody = vp.owner_body
		var limb := vp.limb
		var rig: BodyRig = vp.rig
		rig.react(vp, hit.position, dir, kind)
		rig.apply_wound_part(vp, hit.position, dir, kind)
		if limb in LimbBody.VITAL:
			body.damage(limb, vital_damage)
	else:
		# dead bodies and loose pieces just get shoved
		var rb := vp.debris
		if is_instance_valid(rb) and not rb.is_queued_for_deletion():
			var feel: Dictionary = Wound.FEEL.get(kind, Wound.FEEL[Wound.Kind.BLUNT])
			rb.apply_impulse(dir.normalized() * feel.knock * CORPSE_PUSH, hit.position - rb.global_position)
		BodyRig.carve_debris(vp, hit.position, dir, kind)

static func melee(from: Node3D, origin: Vector3, dir: Vector3, reach: float, kind: int, vital_damage: float, exclude: LimbBody) -> String:
	var hit := {}
	var limb := ray_limb(from, origin, origin + dir.normalized() * reach, exclude, hit)
	if limb != "":
		apply_hit(hit, dir, kind, vital_damage)
	return limb

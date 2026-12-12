class_name Arrow
extends RigidBody3D
## Fast projectile. Sweeps a ray each physics step so it never tunnels through a limb.

const SPEED := 30.0
const DAMAGE := 35.0

var shooter: LimbBody
var _stuck := false
var _life := 5.0

static func fire(parent: Node, origin: Vector3, dir: Vector3, shooter_body: LimbBody) -> Arrow:
	var a := Arrow.new()
	a.shooter = shooter_body
	a.add_to_group("arrows")
	a.collision_layer = 0
	a.collision_mask = 0          # movement is handled by our own ray sweep
	a.gravity_scale = 0.4
	a.continuous_cd = true
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.04, 0.04, 0.7)
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.8, 0.75, 0.6)
	mi.material_override = mat
	a.add_child(mi)
	var cs := CollisionShape3D.new()
	var s := BoxShape3D.new(); s.size = bm.size
	cs.shape = s
	a.add_child(cs)
	(parent.get_tree().current_scene if parent.get_tree().current_scene else parent.get_tree().root).add_child(a)
	a.global_position = origin
	a.look_at(origin + dir, Vector3.UP if absf(dir.normalized().y) < 0.99 else Vector3.RIGHT)
	a.linear_velocity = dir.normalized() * SPEED
	return a

func _physics_process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()
		return
	if _stuck:
		return
	var from := global_position
	var to := from + linear_velocity * delta * 1.05
	var hit := {}
	var limb := Attack.ray_limb(self, from, to, shooter, hit)
	if hit.is_empty():
		if linear_velocity.length() > 1.0:
			look_at(global_position + linear_velocity, Vector3.UP if absf(linear_velocity.normalized().y) < 0.99 else Vector3.RIGHT)
		return
	_stuck = true
	var anchor: VoxelPart = null
	if limb != "":
		anchor = hit.part
		Attack.apply_hit(hit, linear_velocity, Wound.Kind.ARROW, DAMAGE)
	if limb != "" and (not is_instance_valid(anchor) or anchor.is_queued_for_deletion() or anchor.grid.count() == 0 or not anchor.is_inside_tree()):
		# the hit severed the limb (or killed the body): nothing to stick into, so drop to the floor
		collision_mask = BodyRig.LAYER_WORLD | BodyRig.LAYER_DEBRIS
		linear_velocity = linear_velocity * 0.1
		gravity_scale = 1.0
		return
	freeze = true
	linear_velocity = Vector3.ZERO
	var xf := global_transform
	xf.origin = hit.position
	if anchor:
		reparent.call_deferred(anchor)
	set_deferred("global_transform", xf)

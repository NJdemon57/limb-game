class_name BodyRig
extends Node3D
## Builds a body from voxel parts, poses it, carves wounds into it, drops severed pieces as
## physics objects and turns the whole body into a jointed ragdoll on death.
##
## Layout (local space, feet at y=0, facing -Z):
##   root ─┬─ torso (pivot at hips) ─┬─ head (pivot at neck)
##         │                         ├─ arm_l / arm_r (pivot at shoulders)
##         └─ leg_l / leg_r (pivot at hips)

const LAYER_WORLD := 1
const LAYER_CHARACTERS := 2
const LAYER_DEBRIS := 4
const LAYER_HITBOX := 8
const VOXEL := 0.05
const MIN_PIECE := 4  # loose pieces smaller than this many voxels are dropped as dust

@export var color := Color(0.55, 0.6, 0.65)
## Part sizes. Override keys to change proportions (creature uses this).
@export var proportions := {
	"torso": Vector3(0.6, 0.7, 0.35),
	"head": Vector3(0.4, 0.4, 0.4),
	"arm": Vector3(0.2, 0.7, 0.2),
	"leg": Vector3(0.25, 0.8, 0.25),
}

var body: LimbBody
var _root: Node3D
var _parts := {}        # limb -> pivot Node3D
var _mesh_offset := {}  # limb -> Vector3 offset of the mesh from its pivot

func _size(key: String) -> Vector3:
	return proportions[key]

func _kind(limb: String) -> String:
	return limb.substr(0, 3) if limb.begins_with("arm") or limb.begins_with("leg") else limb

func hip_height() -> float:
	return _size("leg").y

func build(b: LimbBody) -> void:
	if body and body.limb_lost.is_connected(_on_limb_lost):
		body.limb_lost.disconnect(_on_limb_lost)
		body.died.disconnect(_on_died)
	body = b
	body.limb_lost.connect(_on_limb_lost)
	body.died.connect(_on_died)
	if _root:
		_root.queue_free()
	_parts.clear()
	_root = Node3D.new()
	_root.name = "Root"
	add_child(_root)
	var hip := hip_height()
	var torso := _size("torso")
	var arm := _size("arm")
	var leg := _size("leg")
	# torso pivot at hips, mesh above it
	_add_part("torso", _root, Vector3(0, hip, 0), Vector3(0, torso.y / 2, 0), torso)
	var t: Node3D = _parts["torso"]
	_add_part("head", t, Vector3(0, torso.y, 0), Vector3(0, _size("head").y / 2 + 0.02, 0), _size("head"))
	var sx := torso.x / 2 + arm.x / 2 + 0.02
	_add_part("arm_l", t, Vector3(-sx, torso.y - 0.05, 0), Vector3(0, -arm.y / 2 + 0.05, 0), arm)
	_add_part("arm_r", t, Vector3(sx, torso.y - 0.05, 0), Vector3(0, -arm.y / 2 + 0.05, 0), arm)
	var lx := leg.x / 2 + 0.04
	_add_part("leg_l", _root, Vector3(-lx, hip, 0), Vector3(0, -leg.y / 2, 0), leg)
	_add_part("leg_r", _root, Vector3(lx, hip, 0), Vector3(0, -leg.y / 2, 0), leg)
	for l in LimbBody.LIMBS:
		if not body.has_limb(l):
			_parts[l].queue_free()
			_parts.erase(l)

func _add_part(limb: String, parent: Node3D, pivot_pos: Vector3, mesh_off: Vector3, size: Vector3) -> void:
	var pivot := Node3D.new()
	pivot.name = limb
	pivot.position = pivot_pos
	parent.add_child(pivot)
	var cells := Vector3i((size / VOXEL).round())
	var anchor := VoxelGrid.Anchor.NONE
	if limb == "head":
		anchor = VoxelGrid.Anchor.BOTTOM
	elif limb != "torso":
		anchor = VoxelGrid.Anchor.TOP
	var vp := VoxelPart.new()
	vp.setup(VoxelGrid.new(cells, anchor), limb, _part_color(limb), body, self)
	vp.position = mesh_off
	pivot.add_child(vp)
	_parts[limb] = pivot
	_mesh_offset[limb] = mesh_off

func _part_color(limb: String) -> Color:
	return color.lightened(0.15) if limb == "head" else color

## Voxel-look texture for plain boxes (the room's crates): per-voxel brightness noise, mapped in object space with nearest filtering.
static func _make_material(c: Color) -> StandardMaterial3D:
	var img := Image.create(16, 16, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	for x in 16:
		for y in 16:
			var v := rng.randf_range(0.78, 1.0)
			img.set_pixel(x, y, Color(v, v, v))
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE / (16.0 * 0.1)
	mat.roughness = 0.9
	return mat

func part(l: String) -> Node3D:
	var p = _parts.get(l)
	return p if p and is_instance_valid(p) and not p.is_queued_for_deletion() else null

func voxel_part(l: String) -> VoxelPart:
	var p := part(l)
	return p.get_node_or_null("Voxels") as VoxelPart if p else null

## Carves a wound into a live part. Loose pieces fall as debris; the body learns if the
## limb stopped working (hand/foot gone) or is gone entirely. Returns voxels removed.
func apply_wound(l: String, point: Vector3, dir: Vector3, kind: int) -> int:
	var vp := voxel_part(l)
	if vp == null or not body.alive:
		return 0
	var before := vp.grid.count()
	var pieces := vp.carve_world(point, dir, kind)
	for piece in pieces:
		var rb := spawn_piece(_spawn_parent(), piece, vp.piece_transform(piece), l, vp.color, get_parent())
		if rb:
			rb.linear_velocity = _owner_velocity()
			rb.apply_central_impulse(dir.normalized() * 0.6)
	var removed := before - vp.grid.count()
	if vp.grid.count() == 0:
		part(l).queue_free()
		_parts.erase(l)
		body.remove_limb(l)
	elif not l in LimbBody.VITAL and not vp.grid.end_attached():
		body.disable_limb(l)
	return removed

## How much of the body is left: live voxels plus head and torso health. Drops on any hit.
func wholeness() -> float:
	var t := body.hp("head") + body.hp("torso")
	for l in _parts:
		var vp := voxel_part(l)
		if vp: t += vp.grid.count()
	return t

## Carves a dead body's part or a loose piece. Pieces that come loose fall on their own;
## a piece left with too few voxels is removed. Never changes the dead body's state.
static func carve_debris(vp: VoxelPart, point: Vector3, dir: Vector3, kind: int) -> void:
	if vp == null or not is_instance_valid(vp) or vp.debris == null:
		return
	var rb := vp.debris
	if not is_instance_valid(rb) or rb.is_queued_for_deletion():
		return
	var pieces := vp.carve_world(point, dir, kind)
	for piece in pieces:
		var np := spawn_piece(rb.get_parent(), piece, vp.piece_transform(piece), vp.limb, vp.color, rb.get_meta("owner", null))
		if np:
			np.linear_velocity = rb.linear_velocity
			np.apply_central_impulse(dir.normalized() * 0.4)
	if vp.grid.count() < MIN_PIECE:
		rb.queue_free()

## A loose voxel piece as a physics object. Returns null for dust (too few voxels).
static func spawn_piece(parent: Node, g: VoxelGrid, xform: Transform3D, l: String, c: Color, owner_node: Node) -> RigidBody3D:
	if g.count() < MIN_PIECE:
		return null
	var rb := _debris_body(l, owner_node, g.count())
	var vp := VoxelPart.new()
	vp.setup(g, l, c, null, null)
	vp.debris = rb
	vp.hitbox.set_meta("owner_body", null)
	rb.add_child(vp)
	_add_box_collider(rb, g, Vector3.ZERO)
	parent.add_child(rb)
	rb.global_transform = xform
	return rb

static func _debris_body(l: String, owner_node: Node, cells: int) -> RigidBody3D:
	var rb := RigidBody3D.new()
	rb.name = "Debris_" + l
	rb.collision_layer = LAYER_DEBRIS
	rb.collision_mask = LAYER_WORLD | LAYER_CHARACTERS | LAYER_DEBRIS
	rb.mass = clampf(cells / 300.0, 0.2, 3.0)
	rb.set_meta("limb", l)
	rb.set_meta("owner", owner_node)
	rb.add_to_group("debris")
	return rb

static func _add_box_collider(rb: RigidBody3D, g: VoxelGrid, at: Vector3) -> void:
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var shape := BoxShape3D.new()
	shape.size = Vector3(g.size) * VOXEL
	cs.shape = shape
	cs.position = at
	rb.add_child(cs)

func is_live_visible() -> bool:
	return _root != null and is_instance_valid(_root) and _root.visible and not _root.is_queued_for_deletion()

func set_animation_pose(pose: Dictionary) -> void:
	if not is_live_visible():
		return
	_root.position = pose.get("root_offset", Vector3.ZERO)
	for l in pose:
		var p := part(l)
		if p:
			p.rotation = pose[l]

func _spawn_parent() -> Node:
	var t := get_tree()
	return t.current_scene if t.current_scene else t.root

func _owner_velocity() -> Vector3:
	var o := get_parent()
	return o.velocity if o is CharacterBody3D else Vector3.ZERO

## Turns a live part into a free RigidBody3D in the world, keeping its carved voxels. Returns it.
func _to_rigid(l: String) -> RigidBody3D:
	var p := part(l)
	var vp := voxel_part(l)
	if p == null or vp == null:
		return null
	var rb := _debris_body(l, get_parent(), vp.grid.count())
	if l == "torso":
		rb.mass = 3.0
	var xf := p.global_transform
	vp.get_parent().remove_child(vp)
	vp.rig = null
	vp.debris = rb
	vp.hitbox.set_meta("rig", null)
	vp.position = _mesh_offset[l]
	rb.add_child(vp)
	_add_box_collider(rb, vp.grid, _mesh_offset[l])
	_spawn_parent().add_child(rb)
	rb.global_transform = xf
	rb.linear_velocity = _owner_velocity()
	return rb

func detach(l: String) -> RigidBody3D:
	var rb := _to_rigid(l)
	if rb == null:
		return null
	var p := part(l)
	var outward := (p.global_position - global_position)
	outward.y = 0
	outward = outward.normalized() if outward.length() > 0.01 else Vector3.UP
	rb.apply_central_impulse(outward * 1.5 + Vector3.UP * 1.5)
	rb.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
	p.queue_free()
	_parts.erase(l)
	return rb

func go_ragdoll() -> Array[RigidBody3D]:
	var out: Array[RigidBody3D] = []
	if not is_live_visible():
		return out
	# vital part already gone (e.g. head cut off): it flies off on its own
	for l in LimbBody.LIMBS:
		if part(l) and not body.has_limb(l) and l != "torso":
			detach(l)
	var torso_rb := _to_rigid("torso")
	if torso_rb == null:
		return out
	out.append(torso_rb)
	for l in LimbBody.LIMBS:
		if l == "torso" or part(l) == null:
			continue
		var p := part(l)
		var rb := _to_rigid(l)
		out.append(rb)
		var j := ConeTwistJoint3D.new()
		j.add_to_group("debris")
		j.set_meta("owner", get_parent())
		_spawn_parent().add_child(j)
		# joint X axis is the twist axis: point it along the limb (down for arms/legs, up for head)
		var axis := Vector3.UP if l == "head" else Vector3.DOWN
		var basis := Basis(Quaternion(Vector3.RIGHT, p.global_basis * axis))
		j.global_transform = Transform3D(basis, p.global_position)
		j.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, deg_to_rad(50.0 if l == "head" else 80.0))
		j.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, deg_to_rad(30.0))
		j.set_param(ConeTwistJoint3D.PARAM_SOFTNESS, 0.8)
		j.node_a = j.get_path_to(torso_rb)
		j.node_b = j.get_path_to(rb)
	# Make it collapse: topple the upper body one way and kick the feet out the other,
	# otherwise a body with both legs balances on its flat feet like a statue.
	var fall_dir := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
	torso_rb.apply_impulse(fall_dir * 2.5, Vector3(0, 0.5, 0))
	for rb in out:
		var l: String = rb.get_meta("limb")
		if l.begins_with("leg"):
			rb.apply_impulse(-fall_dir * 0.9, Vector3(0, -0.35, 0))
	_root.queue_free()
	_parts.clear()
	return out

func _on_limb_lost(l: String) -> void:
	detach(l)

func _on_died() -> void:
	go_ragdoll()

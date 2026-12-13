class_name BodyRig
extends Node3D
## Builds a body from voxel parts, poses it, carves wounds into it, drops severed pieces as
## physics objects and turns the whole body into a jointed ragdoll on death.
##
## Layout (local space, feet at y=0, facing -Z):
##   root ─┬─ torso (pivot at hips) ─┬─ head (pivot at neck)
##         │                         └─ arm_l / arm_r (pivot at shoulders) ── elbow ── forearm
##         └─ leg_l / leg_r (pivot at hips) ── knee ── shin
## Each arm/leg is two voxel segments; gameplay (LimbBody) still sees one limb.

const LAYER_WORLD := 1
const LAYER_CHARACTERS := 2
const LAYER_DEBRIS := 4
const LAYER_HITBOX := 8
const VOXEL := 0.05
const MIN_PIECE := 4  # loose pieces smaller than this many voxels are dropped as dust
## Pose keys for the middle joints -> the limb whose lower segment they bend.
## Knees bend with -x (shin goes back), elbows with +x (forearm comes forward).
const JOINTS := {"elbow_l": "arm_l", "elbow_r": "arm_r", "knee_l": "leg_l", "knee_r": "leg_r"}
const KNEE_RANGE := Vector2(-140.0, 0.0)  # ragdoll hinge limits, degrees
const ELBOW_RANGE := Vector2(0.0, 140.0)
## Joint blocks: a voxel cube at each shoulder, elbow, hip and knee that fills the gap when
## the joint bends. Drawn this much smaller so it never flickers against straight limbs.
const JOINT_SHRINK := 0.98
## The torso is a T: its top rows reach out over the arms as shoulders, and the arms hang
## from under them, touching the body's sides. Its outer edges are rounded off.
const SHOULDER_ROWS := 2

@export var color := Color(0.55, 0.6, 0.65)
## Part sizes. Override keys to change proportions (creature uses this).
@export var proportions := {
	"torso": Vector3(0.6, 0.7, 0.35),
	"head": Vector3(0.4, 0.4, 0.4),
	"arm": Vector3(0.2, 0.7, 0.2),
	"leg": Vector3(0.25, 0.8, 0.25),
}

signal reacted(point: Vector3, dir: Vector3, strength: float)  # a live hit landed

const FLINCH := 5.0        # hit torque -> flinch speed
const TORSO_SHARE := 0.3   # how much of a limb/head hit also moves the torso

var body: LimbBody
var reaction := HitReaction.new()
var _root: Node3D
var _parts := {}        # limb -> pivot Node3D
var _mesh_offset := {}  # limb -> Vector3 offset of the mesh from its pivot
var _lower := {}        # arm/leg -> elbow/knee pivot Node3D (child of the limb's pivot)
var _lower_offset := {} # arm/leg -> offset of the lower segment's mesh from its pivot
var _seg_len := {}      # arm/leg -> [upper length, lower length] in metres
var _blocks := {}       # joint name (shoulder_l, elbow_l, hip_l, knee_l, ...) -> its VoxelPart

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
	_lower.clear()
	_blocks.clear()
	reaction.clear()
	_root = Node3D.new()
	_root.name = "Root"
	add_child(_root)
	var hip := hip_height()
	var torso := _size("torso")
	var arm := _size("arm")
	var leg := _size("leg")
	# torso pivot at hips, mesh above it; as wide as body plus both shoulders
	_add_part("torso", _root, Vector3(0, hip, 0), Vector3(0, torso.y / 2, 0), Vector3(torso.x + 2 * arm.x, torso.y, torso.z))
	_shape_torso(voxel_part("torso"), int(round(arm.x / VOXEL)))
	var t: Node3D = _parts["torso"]
	_add_part("head", t, Vector3(0, torso.y, 0), Vector3(0, _size("head").y / 2 + 0.02, 0), _size("head"))
	# arms hang from the underside of the shoulders, touching the body
	var sx := torso.x / 2 + arm.x / 2
	var shoulder_y := torso.y - SHOULDER_ROWS * VOXEL
	_add_limb("arm_l", t, Vector3(-sx, shoulder_y, 0), arm, 0.0)
	_add_limb("arm_r", t, Vector3(sx, shoulder_y, 0), arm, 0.0)
	var lx := leg.x / 2 + 0.04
	_add_limb("leg_l", _root, Vector3(-lx, hip, 0), leg, 0.0)
	_add_limb("leg_r", _root, Vector3(lx, hip, 0), leg, 0.0)
	for l in LimbBody.LIMBS:
		if not body.has_limb(l):
			_parts[l].queue_free()
			_parts.erase(l)
			_lower.erase(l)
			_blocks.erase(_root_joint(l))
			_blocks.erase(_mid_joint(l))

## An arm or leg: an upper segment hanging from pivot_pos and a lower one hanging from the
## elbow/knee at its end. Splits the limb's voxels in half (the lower gets any odd one).
## top_ext: how far the upper segment reaches above its pivot (shoulders sit a bit low).
func _add_limb(l: String, parent: Node3D, pivot_pos: Vector3, size: Vector3, top_ext: float) -> void:
	var cells := Vector3i((size / VOXEL).round())
	var up_cells := cells.y / 2
	var up_len := up_cells * VOXEL
	var low_len := (cells.y - up_cells) * VOXEL
	_add_part(l, parent, pivot_pos, Vector3(0, -up_len / 2 + top_ext, 0), Vector3(size.x, up_len, size.z))
	var joint := Node3D.new()
	joint.name = l + "_lower"
	joint.position = Vector3(0, -up_len + top_ext, 0)
	_parts[l].add_child(joint)
	var vp := VoxelPart.new()
	vp.setup(VoxelGrid.new(Vector3i(cells.x, cells.y - up_cells, cells.z), VoxelGrid.Anchor.TOP), l, _part_color(l), body, self)
	vp.segment = "lower"
	vp.position = Vector3(0, -low_len / 2, 0)
	joint.add_child(vp)
	_lower[l] = joint
	_lower_offset[l] = vp.position
	_seg_len[l] = [up_len, low_len]
	# joint blocks, as wide as the limb. Shoulders and hips sit on their pivot, their top half
	# hidden in the torso; a shoulder sits one voxel lower so it never fills the rounded edge.
	var block := Vector3i(cells.x, cells.x, cells.z)
	var root_y := -VOXEL if l.begins_with("arm") else 0.0
	_add_block(_root_joint(l), l, _parts[l], root_y, block)
	_add_block(_mid_joint(l), l, joint, 0.0, block)

## shoulder_l / hip_r ... for an arm/leg.
static func _root_joint(l: String) -> String:
	return ("shoulder_" if l.begins_with("arm") else "hip_") + l.substr(4)

## elbow_l / knee_r ... for an arm/leg.
static func _mid_joint(l: String) -> String:
	return ("elbow_" if l.begins_with("arm") else "knee_") + l.substr(4)

## A joint block on `pivot`: a holder node there (turned by half the pivot's pose, the other
## way, see _turn_blocks) holding the block's voxels `y` below it.
func _add_block(jname: String, l: String, pivot: Node3D, y: float, cells: Vector3i) -> void:
	var holder := Node3D.new()
	holder.name = jname
	pivot.add_child(holder)
	var vp := VoxelPart.new()
	vp.setup(VoxelGrid.new(cells, VoxelGrid.Anchor.NONE), l, _part_color(l), body, self)
	vp.segment = "joint"
	vp.set_meta("joint", jname)
	vp.position = Vector3(0, y, 0)
	vp.mesh_instance.scale = Vector3.ONE * JOINT_SHRINK
	holder.add_child(vp)
	_blocks[jname] = vp

## Each joint block sits halfway between the two pieces it joins.
func _turn_blocks() -> void:
	for n in _blocks:
		var b := joint_block(n)
		if b == null:
			continue
		var holder := b.get_parent() as Node3D
		var pivot := holder.get_parent() as Node3D
		holder.quaternion = Quaternion.IDENTITY.slerp(pivot.quaternion, 0.5).inverse()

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

## Cuts the torso grid into a T (shoulder rows full width, the body below only between the
## arms, `arm_cells` wide on each side) and rounds it: every cell on two of the box's outer
## faces goes, so edges and corners are bevelled (not under the shoulders, where arms sit).
## Sets its collision boxes to the body and the shoulder bar.
static func _shape_torso(vp: VoxelPart, arm_cells: int) -> void:
	var g := vp.grid
	var s := g.size
	var bar_y := s.y - SHOULDER_ROWS
	var out := []
	for x in s.x:
		for y in s.y:
			for z in s.z:
				var under_shoulder := y < bar_y and (x < arm_cells or x >= s.x - arm_cells)
				var faces := int(x == 0 or x == s.x - 1) + int(y == 0 or y == s.y - 1) + int(z == 0 or z == s.z - 1)
				if under_shoulder or faces >= 2:
					out.append(Vector3i(x, y, z))
	g.trim(out)
	vp.rebuild()
	var v := VOXEL
	var full := Vector3(s) * v
	var body := Vector3(s.x - 2 * arm_cells, bar_y, s.z) * v
	vp.set_boxes([
		AABB(Vector3(-body.x / 2.0, -full.y / 2.0, -full.z / 2.0), body),
		AABB(Vector3(-full.x / 2.0, full.y / 2.0 - SHOULDER_ROWS * v, -full.z / 2.0), Vector3(full.x, SHOULDER_ROWS * v, full.z)),
	])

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

## The upper segment for arms/legs (the whole part for head and torso).
func voxel_part(l: String) -> VoxelPart:
	var p := part(l)
	return p.get_node_or_null("Voxels") as VoxelPart if p else null

## A live joint block by name (shoulder_l, elbow_r, hip_l, knee_r, ...), or null.
func joint_block(jname: String) -> VoxelPart:
	var vp = _blocks.get(jname)
	if vp == null or not is_instance_valid(vp) or vp.is_queued_for_deletion() or vp.rig != self:
		return null
	if (lower(vp.limb) if JOINTS.has(jname) else part(vp.limb)) == null:
		return null
	return vp

## Elbow/knee pivot of an arm/leg, or null (no such joint, or the lower segment is gone).
func lower(l: String) -> Node3D:
	var p = _lower.get(l)
	return p if p and is_instance_valid(p) and not p.is_queued_for_deletion() else null

## Forearm/shin, or null.
func lower_voxel_part(l: String) -> VoxelPart:
	var p := lower(l)
	return p.get_node_or_null("Voxels") as VoxelPart if p else null

func segment_length(l: String, lower_seg: bool) -> float:
	return _seg_len[l][1 if lower_seg else 0] if _seg_len.has(l) else 0.0

## Pose that puts an arm's hand on `target` (world): {"limb": shoulder rotation, "joint": elbow
## rotation}, for set_animation_pose (keys arm_x / elbow_x). Two-bone reach: the arm turns toward
## the target, the elbow bends so the hand lands on it, elbow kept low. Out of reach: the arm
## points straight at it. Uses the body's current torso placement.
func reach(l: String, target: Vector3) -> Dictionary:
	var up := part(l)
	var lp := lower(l)
	if up == null or lp == null:
		return {"limb": Vector3.ZERO, "joint": Vector3.ZERO}
	var v := (up.get_parent() as Node3D).global_basis.orthonormalized().inverse() * (target - up.global_position)
	var l1 := lp.position.length()
	var l2 := segment_length(l, true)
	var d := clampf(v.length(), absf(l1 - l2) + 0.001, l1 + l2 - 0.0001)
	var bend := PI - acos(clampf((l1 * l1 + l2 * l2 - d * d) / (2.0 * l1 * l2), -1.0, 1.0))
	bend = minf(bend, deg_to_rad(ELBOW_RANGE.y))
	var alpha := acos(clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0))
	var yaw := atan2(-v.x, -v.z)
	var elevation := atan2(Vector2(v.x, v.z).length(), -v.y)  # 0 straight down, PI/2 level
	return {"limb": Vector3(elevation - alpha, yaw, 0), "joint": Vector3(bend, 0, 0)}

## World position of the far end of an arm/leg: the hand or foot, or the stump's end.
func hand_point(l: String) -> Vector3:
	var lp := lower(l)
	if lp:
		return lp.to_global(Vector3(0, -segment_length(l, true), 0))
	var p := part(l)
	if p == null:
		return Vector3.ZERO
	var top_ext: float = _mesh_offset[l].y + segment_length(l, false) / 2.0
	return p.to_global(Vector3(0, -segment_length(l, false) + top_ext, 0))

## Carves a wound into a live limb's upper segment (the whole head/torso). See apply_wound_part.
func apply_wound(l: String, point: Vector3, dir: Vector3, kind: int) -> int:
	return apply_wound_part(voxel_part(l), point, dir, kind)

## Carves a wound into the live segment that was hit, and the same wound into the parts
## next to it that it overlaps (joint blocks and the segments they join; torso -> hips).
## Loose pieces fall as debris; the body learns if the limb stopped working (hand/foot gone,
## or cut through above the elbow/knee) or is gone entirely. A cut that frees the elbow/knee
## drops the lower segment (and its block) together with the piece it hangs from.
## Returns voxels removed.
func apply_wound_part(vp: VoxelPart, point: Vector3, dir: Vector3, kind: int) -> int:
	if vp == null or not is_instance_valid(vp) or vp.rig != self or not body.alive:
		return 0
	var parts: Array = [vp]
	parts.append_array(_wound_neighbours(vp))
	var before := {}
	for p in parts:
		before[p] = p.grid.count()
	var pieces := {vp: vp.carve_world(point, dir, kind)}
	for p in parts.slice(1):
		pieces[p] = p.carve_near(vp.last_hit, dir, kind)
	# blocks first, then forearms/shins, then the rest: an upper segment may drop its lower
	var order := {"joint": 0, "lower": 1}
	parts.sort_custom(func(a, b): return order.get(a.segment, 2) < order.get(b.segment, 2))
	var removed := 0
	for p in parts:
		removed += before[p] - p.grid.count()
		if is_instance_valid(p) and p.rig == self:
			_after_wound(p, pieces[p], dir)
	return removed

## The parts a wound on vp spills into.
func _wound_neighbours(vp: VoxelPart) -> Array:
	var l := vp.limb
	var out := []
	match vp.segment:
		"joint":
			out = [voxel_part(l)]
			if JOINTS.has(vp.get_meta("joint")):
				out.append(lower_voxel_part(l))
		"lower":
			out = [joint_block(_mid_joint(l))]
		_:
			if l == "torso":
				out = [joint_block("hip_l"), joint_block("hip_r")]
			elif l != "head":
				out = [joint_block(_root_joint(l)), joint_block(_mid_joint(l))]
	return out.filter(func(p): return p != null)

## Spawns a carved part's loose pieces and applies what the cut means for the limb.
func _after_wound(vp: VoxelPart, pieces: Array, dir: Vector3) -> void:
	var l := vp.limb
	var knee_piece: RigidBody3D = null  # the loose piece the elbow/knee hangs from
	var biggest: RigidBody3D = null     # the largest loose piece
	var most := 0
	for piece in pieces:
		var rb := spawn_piece(_spawn_parent(), piece, vp.piece_transform(piece), l, vp.color, get_parent())
		if rb:
			rb.linear_velocity = _owner_velocity()
			rb.apply_central_impulse(dir.normalized() * 0.6)
			if _holds_bottom(piece):
				knee_piece = rb
			if piece.count() > most:
				biggest = rb
				most = piece.count()
	if vp.segment == "joint":
		if vp.grid.count() == 0:
			vp.queue_free()
		return
	if vp.segment == "lower":
		if vp.grid.count() == 0:
			_drop_lower(l, biggest)  # the elbow/knee block goes with the falling forearm/shin
			body.disable_limb(l)
		elif not vp.grid.end_attached():
			body.disable_limb(l)
		return
	if lower(l) and not vp.grid.end_attached(1):
		_drop_lower(l, knee_piece)
	if vp.grid.count() == 0:
		_drop_parts(l, [joint_block(_root_joint(l))], null)
		part(l).queue_free()
		_parts.erase(l)
		_lower.erase(l)
		body.remove_limb(l)
	elif not l in LimbBody.VITAL and lower(l) == null:
		body.disable_limb(l)

## True if a loose piece holds voxels from its part's bottom row (the elbow/knee row).
static func _holds_bottom(piece: VoxelGrid) -> bool:
	if piece.offset.y != 0:
		return false
	for z in piece.size.z:
		if piece.row(0, z) != 0:
			return true
	return false

## The forearm/shin comes off with its elbow/knee block: they join the loose piece they hang
## from, or fall on their own.
func _drop_lower(l: String, into: RigidBody3D) -> void:
	_drop_parts(l, [lower_voxel_part(l), joint_block(_mid_joint(l))], into)
	lower(l).queue_free()
	_lower.erase(l)

## Moves the live parts in vps that still have voxels into `into`, or into a new debris body
## made where the first one is. Returns the body (null if nothing moved).
func _drop_parts(l: String, vps: Array, into: RigidBody3D) -> RigidBody3D:
	for v in vps:
		if v == null or not is_instance_valid(v) or v.is_queued_for_deletion() or v.grid.count() == 0:
			continue
		if into == null or not is_instance_valid(into):
			into = _debris_body(l, get_parent(), 0)
			_spawn_parent().add_child(into)
			into.global_transform = v.global_transform
			into.linear_velocity = _owner_velocity()
		_move_into(v, into)
	return into

## Moves a voxel part into a debris body, where it is now, with its own box collider.
static func _move_into(vp: VoxelPart, rb: RigidBody3D) -> void:
	var xf := vp.global_transform
	vp.get_parent().remove_child(vp)
	vp.rig = null
	vp.debris = rb
	vp.hitbox.set_meta("rig", null)
	rb.add_child(vp)
	vp.global_transform = xf
	_add_box_collider(rb, vp, vp.transform)
	if vp.segment != "joint":  # a joint block mostly overlaps its limb: no extra weight
		rb.mass = clampf(rb.mass + vp.grid.count() / 300.0, 0.2, 3.0)

## How much of the body is left: live voxels plus head and torso health. Drops on any hit.
func wholeness() -> float:
	var t := body.hp("head") + body.hp("torso")
	for l in _parts:
		var vp := voxel_part(l)
		if vp: t += vp.grid.count()
		var lvp := lower_voxel_part(l)
		if lvp: t += lvp.grid.count()
	for n in _blocks:
		var b := joint_block(n)
		if b: t += b.grid.count()
	return t

## Carves a dead body's part or a loose piece. Pieces that come loose fall on their own;
## a piece left with too few voxels is removed. A ragdoll upper arm/thigh cut through at the
## elbow/knee lets go of its forearm/shin. Never changes the dead body's state.
## The same wound also cuts the other voxel parts of the same body where it overlaps them
## (near: carve only the overlap, see VoxelPart.carve_near).
static func carve_debris(vp: VoxelPart, point: Vector3, dir: Vector3, kind: int, near := false) -> void:
	if vp == null or not is_instance_valid(vp) or vp.debris == null:
		return
	var rb := vp.debris
	if not is_instance_valid(rb) or rb.is_queued_for_deletion():
		return
	var siblings := [] if near else rb.get_children().filter(func(c): return c is VoxelPart and c != vp and not c.is_queued_for_deletion())
	var pieces := vp.carve_near(point, dir, kind) if near else vp.carve_world(point, dir, kind)
	for s in siblings:
		carve_debris(s, vp.last_hit, dir, kind, true)
	for piece in pieces:
		var np := spawn_piece(rb.get_parent(), piece, vp.piece_transform(piece), vp.limb, vp.color, rb.get_meta("owner", null))
		if np:
			np.linear_velocity = rb.linear_velocity
			np.apply_central_impulse(dir.normalized() * 0.4)
	if vp.segment == "upper" and rb.has_meta("lower_hinge") and not vp.grid.end_attached(1):
		_release_hinge(rb)
	if vp.grid.count() >= MIN_PIECE:
		return
	# a body holding two segments keeps going while the other one is still there
	var others := rb.get_children().filter(func(c): return c is VoxelPart and c != vp and not c.is_queued_for_deletion() and c.grid.count() >= MIN_PIECE)
	if others.is_empty():
		_release_hinge(rb)
		rb.queue_free()
	else:
		for cs in vp.get_meta("colliders", []):
			if is_instance_valid(cs): cs.queue_free()
		vp.queue_free()

static func _release_hinge(rb: RigidBody3D) -> void:
	if not rb.has_meta("lower_hinge"):
		return
	var j = rb.get_meta("lower_hinge")
	if j and is_instance_valid(j): j.queue_free()
	rb.remove_meta("lower_hinge")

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
	_add_box_collider(rb, vp, Transform3D())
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

static func _add_box_collider(rb: RigidBody3D, vp: VoxelPart, at: Transform3D) -> void:
	var made := []
	for b in vp.collision_boxes():
		var cs := CollisionShape3D.new()
		cs.name = "Shape"
		var shape := BoxShape3D.new()
		shape.size = b.size
		cs.shape = shape
		cs.transform = at * Transform3D(Basis(), b.get_center())
		rb.add_child(cs)
		made.append(cs)
	vp.set_meta("colliders", made)

func is_live_visible() -> bool:
	return _root != null and is_instance_valid(_root) and _root.visible and not _root.is_queued_for_deletion()

func _physics_process(delta: float) -> void:
	reaction.update(delta)

## Flinch and knock-back from a live hit on segment `vp` at `point`, travelling along `dir`.
## The hit turns the part about its joint the way a shove there would (torque = r x F);
## hits on limbs and the head also rock the torso a little.
func react(vp: VoxelPart, point: Vector3, dir: Vector3, kind: int) -> void:
	if not body.alive or vp == null or not is_instance_valid(vp):
		return
	var feel: Dictionary = Wound.FEEL.get(kind, Wound.FEEL[Wound.Kind.BLUNT])
	var d := dir.normalized()
	var l := vp.limb
	if vp.segment == "lower" or (vp.segment == "joint" and JOINTS.has(vp.get_meta("joint"))):
		var jkey := ""
		for k in JOINTS:
			if JOINTS[k] == l: jkey = k
		_flinch(jkey, lower(l), point, d, feel.twitch, true)
		_flinch(l, part(l), point, d, feel.twitch * 0.5, false)
	else:
		_flinch(l, part(l), point, d, feel.twitch, false)
	if l != "torso":
		_flinch("torso", part("torso"), point, d, feel.twitch * TORSO_SHARE, false)
	var owner_body := get_parent()
	if owner_body is CharacterBody3D and "mover" in owner_body:
		var push := Vector3(d.x, 0, d.z)
		if push.length() > 0.01:
			owner_body.mover.knock(owner_body, push.normalized() * feel.knock, feel.stagger)
	reacted.emit(point, d, feel.twitch)

func _flinch(key: String, pivot: Node3D, point: Vector3, d: Vector3, twitch: float, hinge: bool) -> void:
	if key == "" or pivot == null:
		return
	var torque := (point - pivot.global_position).cross(d) * twitch * FLINCH
	var parent := pivot.get_parent() as Node3D
	var local := parent.global_basis.orthonormalized().inverse() * torque
	if hinge:
		local = Vector3(local.x, 0, 0)  # knees and elbows only bend one way
	reaction.push(key, local)

func set_animation_pose(pose: Dictionary) -> void:
	if not is_live_visible():
		return
	reaction.apply(pose)
	_root.position = pose.get("root_offset", Vector3.ZERO)
	for l in pose:
		var p := lower(JOINTS[l]) if JOINTS.has(l) else part(l)
		if p:
			p.rotation = pose[l]
	_turn_blocks()

func _spawn_parent() -> Node:
	var t := get_tree()
	return t.current_scene if t.current_scene else t.root

func _owner_velocity() -> Vector3:
	var o := get_parent()
	return o.velocity if o is CharacterBody3D else Vector3.ZERO

## Turns a live part into a free RigidBody3D in the world, keeping its carved voxels. Returns it.
## with_lower: an arm/leg's forearm/shin goes into the same body (a severed limb), else it
## stays on its pivot (the ragdoll gives it its own body).
func _to_rigid(l: String, with_lower := true) -> RigidBody3D:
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
	_add_box_collider(rb, vp, Transform3D(Basis(), _mesh_offset[l]))
	_spawn_parent().add_child(rb)
	rb.global_transform = xf
	rb.linear_velocity = _owner_velocity()
	var root_block := joint_block(_root_joint(l)) if _seg_len.has(l) else null
	if root_block:
		_move_into(root_block, rb)
	var lvp := lower_voxel_part(l)
	if with_lower and lvp:
		var mid_block := joint_block(_mid_joint(l))
		_move_into(lvp, rb)
		if mid_block:
			_move_into(mid_block, rb)
	return rb

## The ragdoll's forearm/shin as its own body, hinged to its upper segment at the elbow/knee.
func _lower_to_rigid(l: String, upper_rb: RigidBody3D) -> RigidBody3D:
	var lp := lower(l)
	var lvp := lower_voxel_part(l)
	if lp == null or lvp == null:
		return null
	var rb := _debris_body(l, get_parent(), 0)
	_spawn_parent().add_child(rb)
	rb.global_transform = lp.global_transform
	rb.linear_velocity = _owner_velocity()
	var mid_block := joint_block(_mid_joint(l))
	_move_into(lvp, rb)
	if mid_block:
		_move_into(mid_block, rb)
	var j := HingeJoint3D.new()
	j.add_to_group("debris")
	j.set_meta("owner", get_parent())
	_spawn_parent().add_child(j)
	# the hinge turns around its local Z: line that up with the limb's sideways (X) axis
	var x := lp.global_basis.x.normalized()
	j.global_transform = Transform3D(Basis(Quaternion(Vector3.BACK, x)), lp.global_position)
	var r: Vector2 = KNEE_RANGE if l.begins_with("leg") else ELBOW_RANGE
	j.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
	# the hinge measures its angle the opposite way to our pose rotation about X: mirror it
	j.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, deg_to_rad(-r.y))
	j.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, deg_to_rad(-r.x))
	j.node_a = j.get_path_to(upper_rb)
	j.node_b = j.get_path_to(rb)
	upper_rb.set_meta("lower_hinge", j)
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
	_lower.erase(l)
	return rb

func go_ragdoll() -> Array[RigidBody3D]:
	var out: Array[RigidBody3D] = []
	if not is_live_visible():
		return out
	# vital part already gone (e.g. head cut off): it flies off on its own
	for l in LimbBody.LIMBS:
		if part(l) and not body.has_limb(l) and l != "torso":
			detach(l)
	var torso_rb := _to_rigid("torso", false)
	if torso_rb == null:
		return out
	out.append(torso_rb)
	for l in LimbBody.LIMBS:
		if l == "torso" or part(l) == null:
			continue
		var p := part(l)
		var rb := _to_rigid(l, false)
		out.append(rb)
		var lrb := _lower_to_rigid(l, rb)
		if lrb:
			out.append(lrb)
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
	_lower.clear()
	return out

func _on_limb_lost(l: String) -> void:
	detach(l)

func _on_died() -> void:
	go_ragdoll()

extends Node3D
## Our character (T torso, same sizes as the game) with bending limbs instead of hinged boxes.
## Each part is one voxel mesh skinned to a skeleton. Near a joint the voxels follow both bones
## (blended over `softness` metres), so an arm or leg bends like rubber instead of hinging,
## and the top of each arm/leg stays fixed to the torso, so the seam never opens.
##
## Layout (metres, feet at y=0, facing -Z): hips at 0.8, torso 0.8..1.55 with a 3-voxel
## shoulder bar, arms hang from its underside (1.4) touching the body, head on top.

const VOXEL := 0.05
const COLOR := Color(0.55, 0.6, 0.65)
const TORSO := Vector3i(12, 15, 7)   # the body between the arms, in voxels
const ARM := Vector3i(4, 14, 4)
const LEG := Vector3i(5, 16, 5)
const HEAD := Vector3i(8, 8, 8)
const SHOULDER_ROWS := 3
const HIP := 0.8
const NECK_GAP := 0.02
## The shoulder cap (the shoulder bar's end over each arm, top to bottom) moves with its arm;
## the bend is across the bar towards the neck and down the body's side, over `softness`.
## The shoulder turns `shoulder_pivot` metres above the bar's underside: at the bar's top by
## default, so a raised arm lifts its shoulder up beside the head.

var skel: Skeleton3D
## "Shoulder out" lifts the whole shoulder (the bar from beside the neck to its end, with the
## arm hanging from it) around a point beside the neck, from flat up to SHOULDER_OUT_MAX
## radians, and no further. The arm itself only swings forward/back at the shoulder.
const COLLAR_X := 2 * VOXEL        # the lift's pivot, this far from the middle
const SHOULDER_OUT_MAX := 0.42     # about 24 degrees

var softness := 0.15  # length of the bend zone at each joint, metres
var shoulder_pivot := SHOULDER_ROWS * VOXEL
var bones := {}       # bone name -> index
var _parts: Array[MeshInstance3D] = []
var _material: StandardMaterial3D

func _ready() -> void:
	_material = StandardMaterial3D.new()
	_material.vertex_color_use_as_albedo = true
	_material.vertex_color_is_srgb = true
	_material.roughness = 0.9
	skel = Skeleton3D.new()
	skel.name = "Skeleton"
	add_child(skel)
	var arm_x := TORSO.x * VOXEL / 2.0 + ARM.x * VOXEL / 2.0
	var shoulder_y := TORSO.y * VOXEL - SHOULDER_ROWS * VOXEL  # above the hips
	var leg_x := LEG.x * VOXEL / 2.0 + 0.04
	_bone("hips", "", Vector3(0, HIP, 0))
	_bone("torso", "hips", Vector3.ZERO)
	_bone("head", "torso", Vector3(0, TORSO.y * VOXEL, 0))
	for side in ["l", "r"]:
		var sx := -1.0 if side == "l" else 1.0
		var collar_y := shoulder_y + SHOULDER_ROWS * VOXEL / 2.0  # the bar's middle
		_bone("collar_" + side, "torso", Vector3(sx * COLLAR_X, collar_y, 0))
		_bone("arm_" + side, "collar_" + side, Vector3(sx * (arm_x - COLLAR_X), shoulder_y + shoulder_pivot - collar_y, 0))
		_bone("fore_" + side, "arm_" + side, Vector3(0, -ARM.y * VOXEL / 2.0 - shoulder_pivot, 0))
		_bone("thigh_" + side, "hips", Vector3(sx * leg_x, 0, 0))
		_bone("shin_" + side, "thigh_" + side, Vector3(0, -LEG.y * VOXEL / 2.0, 0))
	skel.reset_bone_poses()
	build_meshes()

## Moves the shoulder's turning point to `h` metres above the shoulder bar's underside.
func set_shoulder_pivot(h: float) -> void:
	shoulder_pivot = h
	for side in ["l", "r"]:
		var arm: int = bones["arm_" + side]
		var x := skel.get_bone_rest(arm).origin.x
		skel.set_bone_rest(arm, Transform3D(Basis(), Vector3(x, h - SHOULDER_ROWS * VOXEL / 2.0, 0)))
		skel.set_bone_rest(bones["fore_" + side], Transform3D(Basis(), Vector3(0, -ARM.y * VOXEL / 2.0 - h, 0)))
	build_meshes()

func _bone(bname: String, parent: String, pos: Vector3) -> void:
	var i := skel.get_bone_count()
	skel.add_bone(bname)
	if parent != "":
		skel.set_bone_parent(i, bones[parent])
	skel.set_bone_rest(i, Transform3D(Basis(), pos))
	bones[bname] = i

## (Re)builds every part's mesh with weights for the current softness.
func build_meshes() -> void:
	for m in _parts:
		m.queue_free()
	_parts.clear()
	var v := VOXEL
	var full_w := (TORSO.x + 2 * ARM.x)
	var torso_min := Vector3(-full_w * v / 2.0, HIP, -TORSO.z * v / 2.0)
	_add_part(Vector3i(full_w, TORSO.y, TORSO.z), _torso_solid.bind(Vector3i(full_w, TORSO.y, TORSO.z)), torso_min, COLOR, _w_torso)
	var head_min := Vector3(-HEAD.x * v / 2.0, HIP + TORSO.y * v + NECK_GAP, -HEAD.z * v / 2.0)
	_add_part(HEAD, _box_solid, head_min, COLOR.lightened(0.15), _w_head)
	var shoulder_y := HIP + TORSO.y * v - SHOULDER_ROWS * v
	var leg_x := LEG.x * v / 2.0 + 0.04
	for side in ["l", "r"]:
		var sx := -1.0 if side == "l" else 1.0
		var arm_cx := sx * (TORSO.x * v / 2.0 + ARM.x * v / 2.0)
		_add_part(ARM, _box_solid, Vector3(arm_cx - ARM.x * v / 2.0, shoulder_y - ARM.y * v, -ARM.z * v / 2.0), COLOR, _w_limb.bind(shoulder_y, ARM.y * v / 2.0, false, "torso", "arm_" + side, "fore_" + side))
		_add_part(LEG, _box_solid, Vector3(sx * leg_x - LEG.x * v / 2.0, 0, -LEG.z * v / 2.0), COLOR, _w_limb.bind(HIP, LEG.y * v / 2.0, true, "hips", "thigh_" + side, "shin_" + side))

# --- shapes ---

func _box_solid(_c: Vector3i) -> bool:
	return true

## The game's T torso: shoulder rows full width, the body only between the arms below them,
## and every cell on two of the box's outer faces removed (rounded edges).
func _torso_solid(c: Vector3i, s: Vector3i) -> bool:
	var bar_y := s.y - SHOULDER_ROWS
	if c.y < bar_y and (c.x < ARM.x or c.x >= s.x - ARM.x):
		return false
	var faces := int(c.x == 0 or c.x == s.x - 1) + int(c.y == 0 or c.y == s.y - 1) + int(c.z == 0 or c.z == s.z - 1)
	return faces < 2

# --- weights: which bones a vertex at rest position p follows ---

func _w_head(_p: Vector3) -> Dictionary:
	return {bones.head: 1.0}

## The torso: its bottom follows the hips (where the legs are pinned), the rest the torso,
## except the shoulders. Each shoulder cap (over the arm) moves wholly with its arm; the bar
## from beside the neck to the cap lifts with the collar. Both fade into the torso down the
## body's side over `softness`.
func _w_torso(p: Vector3) -> Dictionary:
	var s := HIP + TORSO.y * VOXEL - SHOULDER_ROWS * VOXEL - p.y  # below the shoulder bar
	var body_half := TORSO.x * VOXEL / 2.0
	var down := 1.0 - smoothstep(0.0, softness, s)
	var arm_w := smoothstep(body_half - softness, body_half, absf(p.x)) * down
	var collar_w := (1.0 - arm_w) * smoothstep(COLLAR_X, COLLAR_X + softness, absf(p.x)) * down
	var rest := 1.0 - arm_w - collar_w
	var t := smoothstep(0.0, softness, p.y - HIP)
	var left := p.x < 0.0
	return {bones.hips: rest * (1.0 - t), bones.torso: rest * t,
		bones.collar_l if left else bones.collar_r: collar_w, bones.arm_l if left else bones.arm_r: arm_w}

## An arm or leg hanging from `top_y`. A leg (`pinned`) has its top fixed to the parent
## (`root`) and blends into the upper bone over `softness`; an arm follows its upper bone all
## the way up (its shoulder cap moves with it). Then upper to lower bone around the
## elbow/knee, `upper_len` below the top.
func _w_limb(p: Vector3, top_y: float, upper_len: float, pinned: bool, root: String, upper: String, lower: String) -> Dictionary:
	var s := top_y - p.y
	var t1 := smoothstep(0.0, softness, s) if pinned else 1.0
	var t2 := smoothstep(upper_len - softness / 2.0, upper_len + softness / 2.0, s)
	return {bones[root]: 1.0 - t1, bones[upper]: t1 * (1.0 - t2), bones[lower]: t1 * t2}

# --- mesh building ---

## Unit-cube faces: normal and 4 corners (same table and winding as the game's VoxelMesher).
const FACES := [
	[Vector3i(1, 0, 0), [Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(1, 1, 1), Vector3(1, 0, 1)]],
	[Vector3i(-1, 0, 0), [Vector3(0, 0, 1), Vector3(0, 1, 1), Vector3(0, 1, 0), Vector3(0, 0, 0)]],
	[Vector3i(0, 1, 0), [Vector3(0, 1, 0), Vector3(0, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, 0)]],
	[Vector3i(0, -1, 0), [Vector3(0, 0, 1), Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 1)]],
	[Vector3i(0, 0, 1), [Vector3(1, 0, 1), Vector3(1, 1, 1), Vector3(0, 1, 1), Vector3(0, 0, 1)]],
	[Vector3i(0, 0, -1), [Vector3(0, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, 0, 0)]],
]

static func _shade(c: Vector3i) -> float:
	var h := (c.x * 73856093) ^ (c.y * 19349663) ^ (c.z * 83492791)
	return 0.85 + 0.15 * float(absi(h) % 1000) / 999.0

func _add_part(size: Vector3i, solid: Callable, origin: Vector3, color: Color, weigh: Callable) -> void:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var bone_ids := PackedInt32Array()
	var weights := PackedFloat32Array()
	var idx := PackedInt32Array()
	var is_solid := func(c: Vector3i) -> bool:
		return c.x >= 0 and c.y >= 0 and c.z >= 0 and c.x < size.x and c.y < size.y and c.z < size.z and solid.call(c)
	for x in size.x:
		for y in size.y:
			for z in size.z:
				var c := Vector3i(x, y, z)
				if not is_solid.call(c):
					continue
				var b := _shade(c)
				var col := Color(color.r * b, color.g * b, color.b * b)
				for f in FACES:
					if is_solid.call(c + f[0]):
						continue
					var n := Vector3(f[0])
					var first := verts.size()
					for corner in f[1]:
						var p: Vector3 = origin + (Vector3(c) + corner) * VOXEL
						verts.append(p)
						norms.append(n)
						cols.append(col)
						var w: Dictionary = weigh.call(p)
						var k := 0
						for bi in w:
							bone_ids.append(bi)
							weights.append(w[bi])
							k += 1
						for i in range(k, 4):
							bone_ids.append(0)
							weights.append(0.0)
					idx.append_array([first, first + 2, first + 1, first, first + 3, first + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_BONES] = bone_ids
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _material
	skel.add_child(mi)
	mi.skeleton = mi.get_path_to(skel)
	mi.skin = skel.create_skin_from_rest_transforms()
	_parts.append(mi)

# --- posing ---

## Rotations (Euler, the game's pose keys and signs): arm_l/r +x forward, +z (right arm)
## outward, which lifts the shoulder (clamped to SHOULDER_OUT_MAX) instead of swinging the arm; elbow_l/r +x bends; leg_l/r +x forward; knee_l/r -x bends back; torso, head.
## "drop" lowers the hips (crouching).
func set_pose(pose: Dictionary) -> void:
	var map := {"torso": "torso", "head": "head", "arm_l": "arm_l", "arm_r": "arm_r", "elbow_l": "fore_l",
		"elbow_r": "fore_r", "leg_l": "thigh_l", "leg_r": "thigh_r", "knee_l": "shin_l", "knee_r": "shin_r"}
	for k in map:
		var r: Vector3 = pose.get(k, Vector3.ZERO)
		if k == "arm_l" or k == "arm_r":
			var out := clampf(r.z, 0.0, SHOULDER_OUT_MAX) if k == "arm_r" else clampf(r.z, -SHOULDER_OUT_MAX, 0.0)
			skel.set_bone_pose_rotation(bones["collar_" + k.right(1)], Quaternion.from_euler(Vector3(0, 0, out)))
			r.z = 0.0
		skel.set_bone_pose_rotation(bones[map[k]], Quaternion.from_euler(r))
	skel.set_bone_pose_position(bones.hips, Vector3(0, HIP - pose.get("drop", 0.0), 0))

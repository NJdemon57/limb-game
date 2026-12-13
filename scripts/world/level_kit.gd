class_name LevelKit
extends RefCounted
## Turns level pieces into 10 cm voxels: every box, cylinder, sphere, tire or prism added is
## rasterised into `voxels` (a VoxelWorld) and drawn as grid-aligned boxes. The boxes of one
## piece are merged greedily, and everything added until flush() becomes one mesh per material
## (one "chunk"), which keeps draw calls and the per-object light count low.
## Paper-thin pieces (under 2 cm) stay smooth and off the grid. Collision boxes all go into one
## StaticBody3D on the world layer.

const THIN := 0.02  # thinner than this stays a smooth decal, off the grid

var parent: Node3D
var body: StaticBody3D
var voxels := VoxelWorld.new()
var _ids := {}       # Material -> material id in the grid
var _vox := {}       # Material -> Array of [lo, hi] cell boxes, meshed at flush()
var _decor := {}     # Material -> SurfaceTool
var _unit_v: PackedVector3Array
var _unit_n: PackedVector3Array
var _unit_i: PackedInt32Array

func _init(p: Node3D) -> void:
	parent = p
	body = StaticBody3D.new()
	body.name = "LevelCollision"
	body.collision_layer = BodyRig.LAYER_WORLD
	body.collision_mask = 0
	parent.add_child(body)
	var arrays := BoxMesh.new().get_mesh_arrays()
	_unit_v = arrays[Mesh.ARRAY_VERTEX]
	_unit_n = arrays[Mesh.ARRAY_NORMAL]
	_unit_i = arrays[Mesh.ARRAY_INDEX]

func material_id(mat: Material) -> int:
	if not _ids.has(mat):
		_ids[mat] = _ids.size() + 1
	return _ids[mat]

# ---------------------------------------------------------------- pieces

## A box of `size` placed by `xf` (its centre). Collides unless told not to.
func box(mat: Material, size: Vector3, xf: Transform3D, collide := true) -> void:
	if minf(size.x, minf(size.y, size.z)) < THIN:
		var bm := BoxMesh.new()
		bm.size = size
		_decor_mesh(mat, bm, xf)
		return
	if _axis_aligned(xf.basis):
		var lo_hi := _snap(xf * AABB(-size * 0.5, size))
		_fill_draw(mat, lo_hi[0], lo_hi[1])
		if collide:
			var lo: Vector3 = Vector3(lo_hi[0]) * VoxelWorld.SIZE
			var hi: Vector3 = Vector3(lo_hi[1]) * VoxelWorld.SIZE
			collider(hi - lo, Transform3D(Basis(), (lo + hi) * 0.5), true)
		return
	var h := size * 0.5 + Vector3.ONE * 0.0001
	var inv := xf.affine_inverse()
	_raster(mat, xf * AABB(-size * 0.5, size), func(p: Vector3) -> bool:
		var l := inv * p
		return absf(l.x) <= h.x and absf(l.y) <= h.y and absf(l.z) <= h.z, xf.origin)
	if collide:
		collider(size, xf)

## Axis-aligned box from its min and max corners.
func block(mat: Material, a: Vector3, b: Vector3, collide := true) -> void:
	var lo := a.min(b)
	var hi := a.max(b)
	box(mat, hi - lo, Transform3D(Basis(), (lo + hi) * 0.5), collide)

## A primitive mesh, rasterised by its shape (box, cylinder, sphere, tire); other meshes stay smooth.
func mesh(mat: Material, m: Mesh, xf: Transform3D) -> void:
	var inv := xf.affine_inverse()
	var aabb := xf * m.get_aabb()
	if m is BoxMesh:
		box(mat, m.size, xf, false)
	elif m is CylinderMesh and minf(m.top_radius, m.height) >= THIN:
		var r2: float = m.top_radius * m.top_radius
		var hh: float = m.height * 0.5
		_raster(mat, aabb, func(p: Vector3) -> bool:
			var l := inv * p
			return l.x * l.x + l.z * l.z <= r2 and absf(l.y) <= hh, xf.origin)
	elif m is SphereMesh:
		var r: float = m.radius
		var hh: float = m.height * 0.5
		_raster(mat, aabb, func(p: Vector3) -> bool:
			var l := inv * p
			return (l.x * l.x + l.z * l.z) / (r * r) + (l.y * l.y) / (hh * hh) <= 1.0, xf.origin)
	elif m is TorusMesh:
		var ring: float = (m.inner_radius + m.outer_radius) * 0.5
		var tube: float = (m.outer_radius - m.inner_radius) * 0.5
		_raster(mat, aabb, func(p: Vector3) -> bool:
			var l := inv * p
			var d := Vector2(l.x, l.z).length() - ring
			return d * d + l.y * l.y <= tube * tube, xf.origin)
	else:
		_decor_mesh(mat, m, xf)

## A prism along a frame's x axis (frame: x along, y up, z across; an axis-aligned frame), from
## u0 to u1, solid where profile(y, v) is true in the frame's cross-section (y in y0..y1, v in v0..v1).
func prism(mat: Material, frame: Transform3D, u0: float, u1: float, y0: float, y1: float, v0: float, v1: float, profile: Callable) -> void:
	var world := frame * AABB(Vector3(u0, y0, v0), Vector3(u1 - u0, y1 - y0, v1 - v0))
	var lo_hi := _snap(world)
	var lo: Vector3i = lo_hi[0]
	var hi: Vector3i = lo_hi[1]
	var inv := frame.affine_inverse()
	var along_x := absf(frame.basis.x.x) > 0.5
	var runs := {}
	if along_x:
		for z in range(lo.z, hi.z):
			for y in range(lo.y, hi.y):
				var l := inv * Vector3((lo.x + 0.5) * VoxelWorld.SIZE, (y + 0.5) * VoxelWorld.SIZE, (z + 0.5) * VoxelWorld.SIZE)
				if profile.call(l.y, l.z):
					runs[Vector2i(y, z)] = [Vector2i(lo.x, hi.x)]
	else:
		for x in range(lo.x, hi.x):
			for y in range(lo.y, hi.y):
				var l := inv * Vector3((x + 0.5) * VoxelWorld.SIZE, (y + 0.5) * VoxelWorld.SIZE, (lo.z + 0.5) * VoxelWorld.SIZE)
				if profile.call(l.y, l.z):
					for z in range(lo.z, hi.z):
						var key := Vector2i(y, z)
						if not runs.has(key):
							runs[key] = []
						runs[key].append(Vector2i(x, x + 1))
		for key in runs:
			runs[key] = _join(runs[key])
	_emit_runs(mat, runs)

func collider(size: Vector3, xf: Transform3D, snapped := false) -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.transform = xf
	if snapped:
		cs.set_meta("snapped", true)
	body.add_child(cs)

## Turns everything added since the last flush into MeshInstance3Ds under `into` (default: parent):
## "<name>_vox<i>" for voxel meshes, "<name>_decor<i>" for smooth decals.
func flush(chunk_name: String, into: Node3D = null) -> void:
	var target := into if into else parent
	var i := 0
	for mat: Material in _vox:
		var mi := MeshInstance3D.new()
		mi.name = "%s_vox%d" % [chunk_name, i]
		mi.mesh = _box_mesh(_vox[mat])
		mi.material_override = mat
		mi.visibility_range_end = 60.0
		target.add_child(mi)
		i += 1
	for mat: Material in _decor:
		var mi := MeshInstance3D.new()
		mi.name = "%s_decor%d" % [chunk_name, i]
		mi.mesh = _decor[mat].commit()
		mi.material_override = mat
		mi.visibility_range_end = 40.0
		target.add_child(mi)
		i += 1
	_vox.clear()
	_decor.clear()

# ---------------------------------------------------------------- internals

static func _axis_aligned(b: Basis) -> bool:
	for v in [b.x, b.y, b.z]:
		var a: Vector3 = v.abs()
		if a.max_axis_index() >= 0 and a[a.max_axis_index()] < 0.9999:
			return false
	return true

## Grid cells covered by an AABB: boundaries round to the nearest grid line; anything thinner
## than a cell keeps one cell, the one holding its centre.
static func _snap(b: AABB) -> Array:
	var lo := Vector3i()
	var hi := Vector3i()
	for k in 3:
		var a := roundi(b.position[k] * VoxelWorld.INV)
		var e := roundi(b.end[k] * VoxelWorld.INV)
		if e <= a:
			a = floori((b.position[k] + b.size[k] * 0.5) * VoxelWorld.INV)
			e = a + 1
		lo[k] = a
		hi[k] = e
	return [lo, hi]

## Fills the cells whose centres pass `inside`, scanning the AABB.
func _raster(mat: Material, aabb: AABB, inside: Callable, centre: Vector3) -> void:
	var lo := Vector3i(floori(aabb.position.x * VoxelWorld.INV), floori(aabb.position.y * VoxelWorld.INV), floori(aabb.position.z * VoxelWorld.INV))
	var hi := Vector3i(ceili(aabb.end.x * VoxelWorld.INV), ceili(aabb.end.y * VoxelWorld.INV), ceili(aabb.end.z * VoxelWorld.INV))
	var runs := {}
	for z in range(lo.z, hi.z):
		for y in range(lo.y, hi.y):
			var row: Array = []
			var start := -1
			for x in range(lo.x, hi.x + 1):
				var solid: bool = x < hi.x and inside.call(Vector3((x + 0.5) * VoxelWorld.SIZE, (y + 0.5) * VoxelWorld.SIZE, (z + 0.5) * VoxelWorld.SIZE))
				if solid and start < 0:
					start = x
				elif not solid and start >= 0:
					row.append(Vector2i(start, x))
					start = -1
			if not row.is_empty():
				runs[Vector2i(y, z)] = row
	if runs.is_empty():
		var c := VoxelWorld.cell_of(centre)
		runs[Vector2i(c.y, c.z)] = [Vector2i(c.x, c.x + 1)]
	_emit_runs(mat, runs)

static func _join(spans: Array) -> Array:
	spans.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
	var out: Array = []
	for s: Vector2i in spans:
		if not out.is_empty() and out[-1].y >= s.x:
			out[-1] = Vector2i(out[-1].x, maxi(out[-1].y, s.y))
		else:
			out.append(s)
	return out

## Merges runs (Vector2i(y, z) -> [Vector2i(x0, x1)]) into boxes: same span stacked up in y,
## then the same column of spans repeated along z.
func _emit_runs(mat: Material, runs: Dictionary) -> void:
	var used := {}
	var keys := runs.keys()
	keys.sort()
	for k: Vector2i in keys:
		for r: Vector2i in runs[k]:
			if used.has(Vector4i(r.x, r.y, k.x, k.y)):
				continue
			used[Vector4i(r.x, r.y, k.x, k.y)] = true
			var y1 := k.x + 1
			while _free(runs, used, r, y1, k.y):
				used[Vector4i(r.x, r.y, y1, k.y)] = true
				y1 += 1
			var z1 := k.y + 1
			while true:
				var ok := true
				for yy in range(k.x, y1):
					if not _free(runs, used, r, yy, z1):
						ok = false
						break
				if not ok:
					break
				for yy in range(k.x, y1):
					used[Vector4i(r.x, r.y, yy, z1)] = true
				z1 += 1
			_fill_draw(mat, Vector3i(r.x, k.x, k.y), Vector3i(r.y, y1, z1))

static func _free(runs: Dictionary, used: Dictionary, r: Vector2i, y: int, z: int) -> bool:
	if used.has(Vector4i(r.x, r.y, y, z)):
		return false
	var row = runs.get(Vector2i(y, z))
	return row != null and (row as Array).has(r)

func _fill_draw(mat: Material, lo: Vector3i, hi: Vector3i) -> void:
	voxels.fill(lo, hi, material_id(mat))
	if not _vox.has(mat):
		_vox[mat] = []
	_vox[mat].append([lo, hi])

## One mesh of all the boxes ([lo, hi] cells) gathered for a material.
func _box_mesh(boxes: Array) -> ArrayMesh:
	var nv := _unit_v.size()
	var ni := _unit_i.size()
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	verts.resize(nv * boxes.size())
	norms.resize(nv * boxes.size())
	idx.resize(ni * boxes.size())
	var b := 0
	for lh in boxes:
		var size := Vector3(lh[1] - lh[0]) * VoxelWorld.SIZE
		var centre := Vector3(lh[0] + lh[1]) * 0.5 * VoxelWorld.SIZE
		var vb := b * nv
		for k in nv:
			verts[vb + k] = centre + _unit_v[k] * size
			norms[vb + k] = _unit_n[k]
		var ib := b * ni
		for k in ni:
			idx[ib + k] = vb + _unit_i[k]
		b += 1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am

func _decor_mesh(mat: Material, m: Mesh, xf: Transform3D) -> void:
	var st: SurfaceTool = _decor.get(mat)
	if st == null:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_decor[mat] = st
	st.append_from(m, 0, xf)

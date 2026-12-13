class_name VoxelMesher
extends RefCounted
## Builds one mesh from a VoxelGrid, with only the faces you can see.
## Outer (skin) faces get a small per-voxel brightness change; faces opened by a cut are darker.

## Per face: normal, then its 6 triangle corners on a unit cube (two triangles, clockwise from outside).
static var _FACES: Array = _make_faces()

static func _make_faces() -> Array:
	var quads := [
		[Vector3(1, 0, 0), [Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(1, 1, 1), Vector3(1, 0, 1)]],
		[Vector3(-1, 0, 0), [Vector3(0, 0, 1), Vector3(0, 1, 1), Vector3(0, 1, 0), Vector3(0, 0, 0)]],
		[Vector3(0, 1, 0), [Vector3(0, 1, 0), Vector3(0, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, 0)]],
		[Vector3(0, -1, 0), [Vector3(0, 0, 1), Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 1)]],
		[Vector3(0, 0, 1), [Vector3(1, 0, 1), Vector3(1, 1, 1), Vector3(0, 1, 1), Vector3(0, 0, 1)]],
		[Vector3(0, 0, -1), [Vector3(0, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, 0, 0)]],
	]
	var out := []
	for q in quads:
		var c: Array = q[1]
		out.append([q[0], PackedVector3Array([c[0], c[2], c[1], c[0], c[3], c[2]])])  # clockwise from outside: Godot's front side
	return out

static func _shade(rx: int, ry: int, rz: int) -> float:
	var h := (rx * 73856093) ^ (ry * 19349663) ^ (rz * 83492791)
	return 0.85 + 0.15 * float(absi(h) % 1000) / 999.0

static func build(g: VoxelGrid, color: Color, voxel: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var sx := g.size.x
	var sy := g.size.y
	var sz := g.size.z
	var half := Vector3(g.size) / 2.0
	var cut := color.darkened(0.45)
	var o := g.offset
	var corners := []
	for f in _FACES:
		var scaled := PackedVector3Array()
		for v in f[1]:
			scaled.append(v * voxel)
		corners.append(scaled)
	for z in sz:
		for y in sy:
			var r := g.row(y, z)
			if r == 0:
				continue
			var up := g.row(y + 1, z) if y + 1 < sy else 0
			var down := g.row(y - 1, z) if y > 0 else 0
			var front := g.row(y, z + 1) if z + 1 < sz else 0
			var back := g.row(y, z - 1) if z > 0 else 0
			# cells with all six neighbours solid are buried: skip them as a whole row
			var exposed := r & ~(r & (r << 1) & (r >> 1) & up & down & front & back)
			if exposed == 0:
				continue
			# the original shape around this row: a face is skin where the shape had no cell
			var ry := o.y + y
			var rz := o.z + z
			var s_here := g.shape_row(ry, rz)
			var s_up := g.shape_row(ry + 1, rz)
			var s_down := g.shape_row(ry - 1, rz)
			var s_front := g.shape_row(ry, rz + 1)
			var s_back := g.shape_row(ry, rz - 1)
			for x in sx:
				if (exposed >> x) & 1 == 0:
					continue
				var o0 := (r >> (x + 1)) & 1 == 0
				var o1 := x == 0 or (r >> (x - 1)) & 1 == 0
				var o2 := (up >> x) & 1 == 0
				var o3 := (down >> x) & 1 == 0
				var o4 := (front >> x) & 1 == 0
				var o5 := (back >> x) & 1 == 0
				var rx := o.x + x
				var b := _shade(rx, ry, rz)
				var skin_col := Color(color.r * b, color.g * b, color.b * b, color.a)
				var base := (Vector3(x, y, z) - half) * voxel
				# a face is original skin if the cell beyond it was never part of the shape
				if o0: _emit(verts, norms, cols, base, 0, corners, skin_col if (s_here >> (rx + 1)) & 1 == 0 else cut)
				if o1: _emit(verts, norms, cols, base, 1, corners, skin_col if rx == 0 or (s_here >> (rx - 1)) & 1 == 0 else cut)
				if o2: _emit(verts, norms, cols, base, 2, corners, skin_col if (s_up >> rx) & 1 == 0 else cut)
				if o3: _emit(verts, norms, cols, base, 3, corners, skin_col if (s_down >> rx) & 1 == 0 else cut)
				if o4: _emit(verts, norms, cols, base, 4, corners, skin_col if (s_front >> rx) & 1 == 0 else cut)
				if o5: _emit(verts, norms, cols, base, 5, corners, skin_col if (s_back >> rx) & 1 == 0 else cut)
	var mesh := ArrayMesh.new()
	if verts.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

static func _emit(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, base: Vector3, k: int, corners: Array, col: Color) -> void:
	var n: Vector3 = _FACES[k][0]
	for v in corners[k]:
		verts.append(base + v)
		norms.append(n)
		cols.append(col)

static func face_count(mesh: ArrayMesh) -> int:
	if mesh.get_surface_count() == 0:
		return 0
	return mesh.surface_get_array_len(0) / 6

## Material that shows the vertex colours.
static func material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true  # colours are picked like albedo colours (sRGB)
	m.roughness = 0.9
	return m

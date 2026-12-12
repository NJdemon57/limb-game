class_name VoxelMesher
extends RefCounted
## Builds one mesh from a VoxelGrid, with only the faces you can see.
## Outer (skin) faces get a small per-voxel brightness change; faces opened by a cut are darker.

const _FACES := [
	# normal, then the 4 corners of that face of a unit cube, counter-clockwise seen from outside
	[Vector3i(1, 0, 0), [Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(1, 1, 1), Vector3(1, 0, 1)]],
	[Vector3i(-1, 0, 0), [Vector3(0, 0, 1), Vector3(0, 1, 1), Vector3(0, 1, 0), Vector3(0, 0, 0)]],
	[Vector3i(0, 1, 0), [Vector3(0, 1, 0), Vector3(0, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, 0)]],
	[Vector3i(0, -1, 0), [Vector3(0, 0, 1), Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 1)]],
	[Vector3i(0, 0, 1), [Vector3(1, 0, 1), Vector3(1, 1, 1), Vector3(0, 1, 1), Vector3(0, 0, 1)]],
	[Vector3i(0, 0, -1), [Vector3(0, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, 0, 0)]],
]

static func _shade(r: Vector3i) -> float:
	var h := (r.x * 73856093) ^ (r.y * 19349663) ^ (r.z * 83492791)
	return 0.85 + 0.15 * float(absi(h) % 1000) / 999.0

static func build(g: VoxelGrid, color: Color, voxel: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var half := Vector3(g.size) / 2.0
	var cut := color.darkened(0.45)
	for z in g.size.z:
		for y in g.size.y:
			for x in g.size.x:
				var c := Vector3i(x, y, z)
				if not g.is_solid(c):
					continue
				var skin_col := Color(color.r * _shade(g.offset + c), color.g * _shade(g.offset + c), color.b * _shade(g.offset + c), color.a)
				for f in _FACES:
					var n: Vector3i = f[0]
					if g.is_solid(c + n):
						continue
					var col := skin_col if g.is_skin_face(c, n) else cut
					var q: Array = f[1]
					for i in [0, 1, 2, 0, 2, 3]:
						verts.append((Vector3(c) + q[i] - half) * voxel)
						norms.append(Vector3(n))
						cols.append(col)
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

static func face_count(mesh: ArrayMesh) -> int:
	if mesh.get_surface_count() == 0:
		return 0
	return mesh.surface_get_array_len(0) / 6

## Material that shows the vertex colours.
static func material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.9
	return m

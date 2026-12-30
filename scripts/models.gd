# Merges primitives into one vertex-coloured mesh, so a whole tree or house costs a single draw call.
extends RefCounted

static var _cache := {}
static var _solid: StandardMaterial3D
static var _glow: StandardMaterial3D

static func material(glow: bool) -> StandardMaterial3D:
	if _solid == null:
		_solid = StandardMaterial3D.new()
		_solid.vertex_color_use_as_albedo = true
		_solid.vertex_color_is_srgb = true
		_solid.roughness = 0.85
		_glow = _solid.duplicate()
		_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _glow if glow else _solid

static func cached(key: String, maker: Callable) -> ArrayMesh:
	if not _cache.has(key):
		_cache[key] = merge(maker.call())
	return _cache[key]

# Parts are built with box(), tube() and ball().
static func box(size: Vector3, pos: Vector3, c: Color, glow := false, rot := Vector3.ZERO) -> Array:
	var m = BoxMesh.new()
	m.size = size
	return [m, Transform3D(Basis.from_euler(rot), pos), c, glow]

static func tube(top: float, bottom: float, h: float, pos: Vector3, c: Color, glow := false, sides := 8, rot := Vector3.ZERO) -> Array:
	var m = CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = sides
	m.rings = 0
	return [m, Transform3D(Basis.from_euler(rot), pos), c, glow]

static func ball(r: float, pos: Vector3, c: Color, glow := false, squash := 1.0) -> Array:
	var m = SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 8
	m.rings = 4
	return [m, Transform3D(Basis().scaled(Vector3(1, squash, 1)), pos), c, glow]

static func merge(parts: Array) -> ArrayMesh:
	var out = ArrayMesh.new()
	for glow in [false, true]:
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var colours := PackedColorArray()
		var indices := PackedInt32Array()
		for p in parts:
			if p[3] != glow:
				continue
			var arrays = p[0].get_mesh_arrays()
			var t: Transform3D = p[1]
			var normal_basis = t.basis.inverse().transposed()
			var base = verts.size()
			for v in arrays[Mesh.ARRAY_VERTEX]:
				verts.append(t * v)
				colours.append(p[2])
			for n in arrays[Mesh.ARRAY_NORMAL]:
				normals.append((normal_basis * n).normalized())
			for i in arrays[Mesh.ARRAY_INDEX]:
				indices.append(base + i)
		if verts.is_empty():
			continue
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = verts
		data[Mesh.ARRAY_NORMAL] = normals
		data[Mesh.ARRAY_COLOR] = colours
		data[Mesh.ARRAY_INDEX] = indices
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		out.surface_set_material(out.get_surface_count() - 1, material(glow))
	return out

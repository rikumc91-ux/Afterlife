# Shared helpers for building meshes. Materials and meshes are cached to keep draw setup cheap on phones.
extends RefCounted

static var _mats := {}

static func mat(c: Color, glow := 0.0, rough := 0.75) -> StandardMaterial3D:
	var key = "%s|%.2f|%.2f" % [c.to_html(), glow, rough]
	if _mats.has(key):
		return _mats[key]
	var m = StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	if c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mats[key] = m
	return m

static func mesh(parent: Node, m: Mesh, pos: Vector3, material: Material, shadow := true) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = material
	mi.position = pos
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func box(parent: Node, size: Vector3, pos: Vector3, c: Color, glow := 0.0) -> MeshInstance3D:
	var m = BoxMesh.new()
	m.size = size
	return mesh(parent, m, pos, mat(c, glow), glow == 0.0)

static func ball(parent: Node, r: float, pos: Vector3, c: Color, glow := 0.0) -> MeshInstance3D:
	var m = SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 16
	m.rings = 8
	return mesh(parent, m, pos, mat(c, glow), glow == 0.0)

static func tube(parent: Node, top: float, bottom: float, h: float, pos: Vector3, c: Color, glow := 0.0) -> MeshInstance3D:
	var m = CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = 16
	m.rings = 1
	return mesh(parent, m, pos, mat(c, glow), glow == 0.0)

static func capsule(parent: Node, r: float, h: float, pos: Vector3, c: Color) -> MeshInstance3D:
	var m = CapsuleMesh.new()
	m.radius = r
	m.height = h
	m.radial_segments = 14
	m.rings = 4
	return mesh(parent, m, pos, mat(c))

static func ring(parent: Node, inner: float, outer: float, pos: Vector3, c: Color, glow := 1.6) -> MeshInstance3D:
	var m = TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	m.rings = 32
	m.ring_segments = 8
	return mesh(parent, m, pos, mat(c, glow), false)

static func solid(parent: Node, size: Vector3, pos: Vector3) -> void:
	var body = StaticBody3D.new()
	body.position = pos
	var col = CollisionShape3D.new()
	var shape = BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	parent.add_child(body)

static func text(parent: Node, value: String, pos: Vector3, c := Color.WHITE, size := 72) -> Label3D:
	var l = Label3D.new()
	l.text = value
	l.position = pos
	l.font_size = size
	l.outline_size = 18
	l.modulate = c
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	parent.add_child(l)
	return l

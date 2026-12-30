# Builds the city: sky, lighting, roads, towers, venues, park, apartment shell and traffic.
extends Node3D

const Kit = preload("res://scripts/kit.gd")
const HOME = Vector3(-18, 0, -16)
const HALF = 46.0
const CYAN = Color("00e5ff")
const PINK = Color("ff2bd6")
const GOLD = Color("ffd54f")

const WINDOWS = """
shader_type spatial;
uniform vec3 base : source_color;
uniform vec3 lit : source_color;
uniform float seed;
uniform float night = 1.0;
varying vec3 wpos;
varying vec3 wnormal;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233)) + seed) * 43758.5453); }
void fragment() {
	ALBEDO = base;
	ROUGHNESS = 0.55;
	if (abs(wnormal.y) < 0.5) {
		float u = abs(wnormal.x) > 0.5 ? wpos.z : wpos.x;
		vec2 cell = vec2(u * 0.9, wpos.y * 0.75);
		vec2 f = fract(cell);
		float pane = step(0.18, f.x) * step(f.x, 0.82) * step(0.25, f.y) * step(f.y, 0.75);
		float on = step(0.55, hash(floor(cell)));
		ALBEDO = mix(base, base * 0.35, pane);
		ALBEDO = mix(ALBEDO, vec3(0.45, 0.7, 0.9), pane * (1.0 - night) * 0.6);
		METALLIC = pane * 0.6;
		EMISSION = lit * pane * on * (0.1 + night) * (0.55 + 0.45 * hash(floor(cell) + 7.0)) * step(1.5, wpos.y);
	}
}
"""

var cars := []
var spinners := []
var beacons := []
var fountain_drops := []
var club_tiles := []
var clock := 0.0
var env: Environment
var sky_mat: ProceduralSkyMaterial
var sun: DirectionalLight3D
var disc: MeshInstance3D
var stars: MultiMeshInstance3D
var window_mats := []
var erasables := {}
var hour := 0.0

# hour: [sky top, horizon, ambient, sun colour, sun energy, ambient energy, night amount]
const SKIES = [
	[0.0, Color("050418"), Color("4a2378"), Color("7a78c8"), Color("c5d0ff"), 0.8, 0.8, 1.0],
	[6.0, Color("2b3a78"), Color("ff8a65"), Color("b39ddb"), Color("ffb38a"), 0.9, 0.8, 0.5],
	[12.0, Color("2167c9"), Color("9ccdf5"), Color("a9bcd8"), Color("fff0d0"), 0.95, 0.6, 0.05],
	[18.0, Color("3a1f6b"), Color("ff6f61"), Color("c59ac8"), Color("ff9e5e"), 1.0, 0.75, 0.6],
	[24.0, Color("050418"), Color("4a2378"), Color("7a78c8"), Color("c5d0ff"), 0.8, 0.8, 1.0],
]

func _ready() -> void:
	_sky()
	_ground()
	_skyline()
	_plaza()
	_apartment()
	_venues()
	_park()
	_lamps()
	_traffic()
	_beacons()
	_details()
	set_hour(0.0)

func set_hour(value: float) -> void:
	hour = fposmod(value, 24.0)
	for i in SKIES.size() - 1:
		var a = SKIES[i]
		var b = SKIES[i + 1]
		if hour < a[0] or hour > b[0]:
			continue
		var t = (hour - a[0]) / (b[0] - a[0])
		sky_mat.sky_top_color = a[1].lerp(b[1], t)
		sky_mat.sky_horizon_color = a[2].lerp(b[2], t)
		sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
		env.ambient_light_color = a[3].lerp(b[3], t)
		env.fog_light_color = sky_mat.sky_horizon_color.darkened(0.3)
		sun.light_color = a[4].lerp(b[4], t)
		sun.light_energy = lerp(a[5], b[5], t)
		env.ambient_light_energy = lerp(a[6], b[6], t)
		var night = lerp(a[7], b[7], t)
		for m in window_mats:
			m.set_shader_parameter("night", night)
		stars.visible = night > 0.55
		env.glow_intensity = 0.25 + 0.5 * night
		env.tonemap_exposure = 0.95 + 0.2 * night
		var day = hour >= 6.0 and hour < 18.0
		var arc = fposmod(hour - 6.0, 12.0) / 12.0
		disc.position = Vector3(cos(arc * PI) * 150.0, sin(arc * PI) * 90.0 + 12.0, -150.0)
		disc.material_override = Kit.mat(Color("fff176") if day else Color("fff3e0"), 2.0 if day else 1.2)
		sun.rotation_degrees = Vector3(-25.0 - sin(arc * PI) * 45.0, 70.0 - arc * 140.0, 0)
		return

func _group(id: String, pos: Vector3) -> Node3D:
	var g = Node3D.new()
	g.position = pos
	add_child(g)
	erasables[id] = g
	return g

func erase(id: String) -> void:
	if not erasables.has(id) or not erasables[id].visible:
		return
	erasables[id].visible = false
	for body in erasables[id].find_children("*", "StaticBody3D", true, false):
		body.process_mode = Node.PROCESS_MODE_DISABLED

func restore_all() -> void:
	for g in erasables.values():
		g.visible = true
		for body in g.find_children("*", "StaticBody3D", true, false):
			body.process_mode = Node.PROCESS_MODE_INHERIT

# Grass, bushes, wildflowers and animated billboards.
func _details() -> void:
	var rng = RandomNumberGenerator.new()
	rng.seed = 23
	var blade = CylinderMesh.new()
	blade.top_radius = 0.0
	blade.bottom_radius = 0.07
	blade.height = 0.42
	blade.radial_segments = 3
	blade.rings = 1
	for tone in [Color("43a047"), Color("7cb342"), Color("26a69a")]:
		_scatter(blade, Kit.mat(tone), 500, Rect2(-37, 8, 30, 28), 0.2, rng)
	var bloom = SphereMesh.new()
	bloom.radius = 0.09
	bloom.height = 0.18
	bloom.radial_segments = 5
	bloom.rings = 3
	for tone in [Color("ff80ab"), Color("fff176"), Color("b388ff")]:
		_scatter(bloom, Kit.mat(tone, 0.7), 70, Rect2(-37, 8, 30, 28), 0.3, rng)
	var shader = Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec3 a : source_color;
uniform vec3 b : source_color;
void fragment() {
	float wave = sin((UV.x * 3.0 + UV.y * 2.0) * 9.0 - TIME * 3.0);
	float scan = 0.75 + 0.25 * step(0.5, fract(UV.y * 40.0));
	ALBEDO = mix(a, b, smoothstep(-0.4, 0.4, wave)) * scan * 1.25;
}
"""
	var boards = [["DREAM MORE", Vector3(-7, 11, -30.3), CYAN, PINK], ["NOVA COLA", Vector3(22, 10, -29.3), PINK, GOLD], ["LIVE AGAIN", Vector3(33.3, 9, -20), Color("7c4dff"), CYAN]]
	for info in boards:
		var m = ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("a", info[2].darkened(0.55))
		m.set_shader_parameter("b", info[3].darkened(0.4))
		var quad = QuadMesh.new()
		quad.size = Vector2(6.5, 3.2)
		var board = Kit.mesh(self, quad, info[1], m, false)
		if info[1].x > 30:
			board.rotation.y = -PI / 2
		var label = Kit.text(board, info[0], Vector3(0, 0, 0.15), Color.WHITE, 110)
		label.billboard = BaseMaterial3D.BILLBOARD_DISABLED

func _scatter(m: Mesh, material: Material, count: int, area: Rect2, y: float, rng: RandomNumberGenerator) -> void:
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = m
	mm.instance_count = count
	for i in count:
		var p = Vector3(rng.randf_range(area.position.x, area.end.x), y, rng.randf_range(area.position.y, area.end.y))
		if abs(p.x + 22) < 1.4 or abs(p.z - 22) < 1.4:
			p.y = -1.0
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * rng.randf_range(0.7, 1.4)), p))
	var mmi = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

func _sky() -> void:
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("070622")
	sky_mat.sky_horizon_color = Color("5b2a86")
	sky_mat.ground_horizon_color = Color("5b2a86")
	sky_mat.ground_bottom_color = Color("0b0a1f")
	var sky = Sky.new()
	sky.sky_material = sky_mat
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("7a78c8")
	env.ambient_light_energy = 0.8
	env.fog_enabled = true
	env.fog_light_color = Color("3a2466")
	env.fog_density = 0.006
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.05
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.15
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.15
	env.adjustment_contrast = 1.05
	var we = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 38, 0)
	sun.light_color = Color("c5d0ff")
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 45.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun)
	disc = Kit.ball(self, 9.0, Vector3(-90, 75, -150), Color("fff3e0"), 1.2)
	var rng = RandomNumberGenerator.new()
	rng.seed = 7
	var star = SphereMesh.new()
	star.radius = 0.35
	star.height = 0.7
	star.radial_segments = 4
	star.rings = 2
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = star
	mm.instance_count = 260
	for i in mm.instance_count:
		var a = rng.randf() * TAU
		var e = rng.randf_range(0.12, 1.3)
		var p = Vector3(cos(a) * cos(e), sin(e), sin(a) * cos(e)) * 180.0
		mm.set_instance_transform(i, Transform3D(Basis(), p))
	stars = MultiMeshInstance3D.new()
	stars.multimesh = mm
	stars.material_override = Kit.mat(Color("dfe6ff"), 1.5)
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stars)

func _ground() -> void:
	Kit.box(self, Vector3(200, 1, 200), Vector3(0, -0.52, 0), Color("15142b"))
	Kit.solid(self, Vector3(200, 1, 200), Vector3(0, -0.5, 0))
	Kit.box(self, Vector3(HALF * 2, 0.04, HALF * 2), Vector3(0, -0.02, 0), Color("2c2b4a"))
	# two avenues with pavements, neon kerbs and lane dashes
	for along_x in [true, false]:
		var lift = 0.012 if along_x else 0.016
		var size = Vector3(HALF * 2, 0.02, 7) if along_x else Vector3(7, 0.02, HALF * 2)
		Kit.box(self, size, Vector3(0, lift, 0), Color("17172a"))
		for side in [-1, 1]:
			for seg in [-1, 1]:
				var off = Vector3(seg * (HALF + 8) / 2.0, 0.035, side * 3.7)
				var kerb = Vector3(HALF - 8, 0.03, 0.14)
				if not along_x:
					off = Vector3(off.z, off.y, off.x)
					kerb = Vector3(kerb.z, kerb.y, kerb.x)
				Kit.box(self, kerb, off, CYAN if along_x else PINK, 1.3)
		for i in range(-11, 12):
			if abs(i) < 3:
				continue
			var p = Vector3(i * 4, 0.04, 0) if along_x else Vector3(0, 0.04, i * 4)
			Kit.box(self, Vector3(1.6, 0.02, 0.18) if along_x else Vector3(0.18, 0.02, 1.6), p, GOLD, 0.5)
	# boundary barrier
	for s in [-1, 1]:
		Kit.solid(self, Vector3(1, 6, HALF * 2), Vector3(s * HALF, 3, 0))
		Kit.solid(self, Vector3(HALF * 2, 6, 1), Vector3(0, 3, s * HALF))
		for y in [0.5, 1.3]:
			Kit.box(self, Vector3(0.12, 0.12, HALF * 2), Vector3(s * HALF, y, 0), CYAN, 1.5)
			Kit.box(self, Vector3(HALF * 2, 0.12, 0.12), Vector3(0, y, s * HALF), CYAN, 1.5)

func _tower(p: Vector3, size: Vector3, tint: Color, light: Color, rng: RandomNumberGenerator, block := true) -> void:
	var g: Node3D = self
	if block:
		g = _group("tower%d" % erasables.size(), p)
	var origin = p if not block else Vector3.ZERO
	var sh = Shader.new()
	sh.code = WINDOWS
	var m = ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("base", tint)
	m.set_shader_parameter("lit", light)
	window_mats.append(m)
	m.set_shader_parameter("seed", rng.randf() * 100.0)
	var mesh = BoxMesh.new()
	mesh.size = size
	Kit.mesh(g, mesh, origin + Vector3(0, size.y / 2.0, 0), m, false)
	Kit.box(g, Vector3(size.x + 0.15, 0.22, size.z + 0.15), origin + Vector3(0, size.y, 0), light, 1.8)
	if rng.randf() > 0.5:
		Kit.tube(g, 0.04, 0.12, 4.0, origin + Vector3(0, size.y + 2.0, 0), Color("90a4ae"))
		Kit.ball(g, 0.18, origin + Vector3(0, size.y + 4.1, 0), Color("ff1744"), 3.0)
	if block:
		Kit.solid(g, size, origin + Vector3(0, size.y / 2.0, 0))

func _skyline() -> void:
	var rng = RandomNumberGenerator.new()
	rng.seed = 42
	var tints = [Color("232250"), Color("2d1f4f"), Color("182c4d"), Color("33224a")]
	var lights = [CYAN, PINK, GOLD, Color("7c4dff")]
	# outer skyline, beyond the barrier
	for i in range(-6, 7):
		for side in 4:
			var d = HALF + rng.randf_range(7, 20)
			var t = i * 9.0 + rng.randf_range(-2, 2)
			var p = [Vector3(t, 0, -d), Vector3(t, 0, d), Vector3(-d, 0, t), Vector3(d, 0, t)][side]
			var h = rng.randf_range(10, 34) if side != 1 else rng.randf_range(5, 14)
			_tower(p, Vector3(rng.randf_range(5, 8), h, rng.randf_range(5, 8)), tints[rng.randi() % 4], lights[rng.randi() % 4], rng, false)
	# towers you can walk between
	for p in [Vector3(-38, 0, -34), Vector3(-7, 0, -34), Vector3(9, 0, -36), Vector3(22, 0, -33), Vector3(37, 0, -34), Vector3(37, 0, -20), Vector3(-37, 0, -9), Vector3(-38, 0, 33), Vector3(38, 0, 36)]:
		_tower(p, Vector3(7, rng.randf_range(9, 22), 7), tints[rng.randi() % 4], lights[rng.randi() % 4], rng)

func _plaza() -> void:
	Kit.tube(self, 5.6, 5.8, 0.08, Vector3(0, 0.05, 0), Color("3b3961"))
	Kit.ring(self, 5.4, 5.62, Vector3(0, 0.1, 0), PINK)
	# fountain
	Kit.tube(self, 2.0, 2.2, 0.6, Vector3(0, 0.3, 0), Color("4a4875"))
	Kit.tube(self, 1.8, 1.8, 0.05, Vector3(0, 0.62, 0), Color("00b8d4"), 0.8)
	Kit.tube(self, 0.25, 0.4, 1.6, Vector3(0, 1.2, 0), Color("b0bec5"))
	Kit.solid(self, Vector3(3.4, 1.4, 3.4), Vector3(0, 0.7, 0))
	for i in 28:
		fountain_drops.append(Kit.ball(self, 0.07, Vector3.ZERO, Color("80d8ff"), 2.0))
	for i in 3:
		var r = Kit.ring(self, 1.0 + i * 0.35, 1.08 + i * 0.35, Vector3(0, 4.0 + i * 0.25, 0), [CYAN, PINK, GOLD][i])
		spinners.append([r, Vector3(0.6 + i * 0.3, 0.4, 0.2 * i)])
	Kit.text(self, "WORLD LITE", Vector3(0, 6.4, 0), CYAN, 140)

func _apartment() -> void:
	Kit.box(self, Vector3(11, 0.06, 11), HOME + Vector3(0, 0.04, 0), Color("6d4c41"))
	for i in range(-5, 6):
		Kit.box(self, Vector3(0.03, 0.01, 11), HOME + Vector3(i, 0.075, 0), Color("4e342e"))
	Kit.box(self, Vector3(4, 0.02, 3), HOME + Vector3(0, 0.085, 0), Color("4527a0"))
	var wall = Color("c5cae9")
	for w in [[Vector3(11, 1.6, 0.3), Vector3(0, 0.8, -5.5)], [Vector3(0.3, 1.6, 11), Vector3(-5.5, 0.8, 0)], [Vector3(0.3, 1.6, 11), Vector3(5.5, 0.8, 0)], [Vector3(3.8, 1.6, 0.3), Vector3(-3.6, 0.8, 5.5)], [Vector3(3.8, 1.6, 0.3), Vector3(3.6, 0.8, 5.5)]]:
		Kit.box(self, w[0], HOME + w[1], wall)
		Kit.solid(self, w[0], HOME + w[1])
		Kit.box(self, Vector3(w[0].x + 0.04, 0.08, w[0].z + 0.04), HOME + w[1] + Vector3(0, 0.82, 0), PINK, 1.2)
	Kit.text(self, "YOUR APARTMENT", HOME + Vector3(0, 3.3, 5.5), PINK)

func _stall(p: Vector3, c: Color, title: String) -> void:
	Kit.box(self, Vector3(7, 3.2, 4), p + Vector3(0, 1.6, -1), c.darkened(0.55))
	Kit.solid(self, Vector3(7, 3.2, 4), p + Vector3(0, 1.6, -1))
	for i in 7:
		Kit.box(self, Vector3(1.0, 0.14, 1.5), p + Vector3(i - 3, 2.6, 1.6), c if i % 2 == 0 else Color("eceff1"), 0.3)
	Kit.box(self, Vector3(5.5, 1.5, 0.1), p + Vector3(0, 1.45, 1.05), c, 0.5)
	Kit.box(self, Vector3(5.8, 0.9, 0.8), p + Vector3(0, 0.45, 1.5), Color("37345c"))
	Kit.solid(self, Vector3(5.8, 0.9, 0.8), p + Vector3(0, 0.45, 1.5))
	for i in 4:
		Kit.ball(self, 0.22, p + Vector3(i * 1.3 - 1.95, 1.12, 1.5), [CYAN, PINK, GOLD, c][i], 0.9)
	Kit.text(self, title, p + Vector3(0, 4.0, 0.6), c.lightened(0.35), 88)

func _venues() -> void:
	_stall(Vector3(12, 0, -17), Color("00bfa5"), "REX'S HOMEWARE")
	_stall(Vector3(26, 0, -17), Color("ff4081"), "ZED'S BOUTIQUE")
	# arcade cabinets
	for i in 3:
		var p = Vector3(12 + i * 2.6, 0, 12)
		var c = [Color("7e57c2"), Color("d81b60"), Color("1e88e5")][i]
		Kit.box(self, Vector3(1.6, 2.4, 1.1), p + Vector3(0, 1.2, 0), c)
		Kit.box(self, Vector3(1.2, 0.85, 0.06), p + Vector3(0, 1.65, -0.57), CYAN, 1.4)
		Kit.box(self, Vector3(1.5, 0.12, 0.5), p + Vector3(0, 1.05, -0.7), Color("212121"))
		Kit.ball(self, 0.1, p + Vector3(-0.3, 1.2, -0.75), Color("ff1744"), 1.5)
		Kit.solid(self, Vector3(1.6, 2.4, 1.1), p + Vector3(0, 1.2, 0))
	Kit.text(self, "ARCADE", Vector3(14.6, 3.6, 12), GOLD, 96)
	# club with a light-up dance floor
	var floor_colors = [CYAN, PINK, GOLD, Color("7c4dff")]
	for x in 5:
		for z in 5:
			var t = Kit.box(self, Vector3(1.5, 0.08, 1.5), Vector3(24 + x * 1.6, 0.05, 20 + z * 1.6), floor_colors[(x + z) % 4].darkened(0.3), 0.6)
			club_tiles.append(t)
	Kit.box(self, Vector3(6, 1.0, 1.6), Vector3(27.2, 0.5, 29.5), Color("261b47"))
	Kit.solid(self, Vector3(6, 1.0, 1.6), Vector3(27.2, 0.5, 29.5))
	for x in [22.6, 31.8]:
		Kit.box(self, Vector3(1.2, 3.0, 1.0), Vector3(x, 1.5, 29.5), Color("101018"))
		for y in [0.9, 2.1]:
			Kit.ring(self, 0.25, 0.4, Vector3(x, y, 28.95), PINK).rotation.x = PI / 2
		Kit.solid(self, Vector3(1.2, 3.0, 1.0), Vector3(x, 1.5, 29.5))
	Kit.text(self, "PULSE CLUB", Vector3(27.2, 4.6, 29.5), PINK, 110)
	# race gate
	for x in [-2.2, 2.2]:
		Kit.tube(self, 0.12, 0.16, 3.4, Vector3(24 + x, 1.7, 5.2), Color("cfd8dc"))
	Kit.box(self, Vector3(4.6, 0.5, 0.2), Vector3(24, 3.4, 5.2), Color("ff6d00"), 1.0)
	Kit.text(self, "HOVER RACE", Vector3(24, 4.3, 5.2), Color("ffab40"))

func _park() -> void:
	Kit.box(self, Vector3(30, 0.05, 28), Vector3(-22, 0.01, 22), Color("1b5e3a"))
	Kit.box(self, Vector3(2.2, 0.02, 28), Vector3(-22, 0.04, 22), Color("8d7b68"))
	Kit.box(self, Vector3(30, 0.02, 2.2), Vector3(-22, 0.045, 22), Color("8d7b68"))
	Kit.tube(self, 4.0, 4.0, 0.05, Vector3(-30, 0.06, 30), Color("1565c0"), 0.4)
	var rng = RandomNumberGenerator.new()
	rng.seed = 11
	var leaves = [Color("2e7d32"), Color("43a047"), Color("ec407a"), Color("26a69a")]
	for p in [Vector3(-34, 0, 11), Vector3(-27, 0, 14), Vector3(-15, 0, 11), Vector3(-10, 0, 17), Vector3(-34, 0, 20), Vector3(-17, 0, 28), Vector3(-9, 0, 34), Vector3(-25, 0, 34), Vector3(-14, 0, 17), Vector3(-35, 0, 27)]:
		var c = leaves[rng.randi() % 4]
		var g = _group("tree%d" % erasables.size(), p)
		Kit.tube(g, 0.18, 0.28, 2.0, Vector3(0, 1.0, 0), Color("5d4037"))
		Kit.ball(g, 1.3, Vector3(0, 2.8, 0), c)
		Kit.ball(g, 0.9, Vector3(0.6, 3.5, 0.3), c.lightened(0.15))
		Kit.solid(g, Vector3(0.6, 2, 0.6), Vector3(0, 1, 0))
	for p in [Vector3(-24, 0, 17), Vector3(-19, 0, 27)]:
		Kit.box(self, Vector3(2.2, 0.15, 0.6), p + Vector3(0, 0.55, 0), Color("a1887f"))
		Kit.box(self, Vector3(2.2, 0.6, 0.12), p + Vector3(0, 0.95, 0.3), Color("a1887f"))
		Kit.solid(self, Vector3(2.2, 1.0, 0.7), p + Vector3(0, 0.5, 0.1))
	Kit.text(self, "NEON PARK", Vector3(-22, 4.2, 8.5), Color("69f0ae"), 96)

func _lamps() -> void:
	for i in [-36, -26, -16, -8, 8, 16, 26, 36]:
		for p in [Vector3(i, 0, 4.4), Vector3(i, 0, -4.4), Vector3(4.4, 0, i), Vector3(-4.4, 0, i)]:
			if int(abs(i)) % 20 != 16:
				continue
			Kit.tube(self, 0.07, 0.11, 3.4, p + Vector3(0, 1.7, 0), Color("546e7a"))
			Kit.ball(self, 0.26, p + Vector3(0, 3.5, 0), Color("ffe0b2"), 2.5)
			Kit.tube(self, 1.9, 1.9, 0.01, p + Vector3(0, 0.07, 0), Color(1.0, 0.85, 0.55, 0.09))

func _traffic() -> void:
	var rng = RandomNumberGenerator.new()
	rng.seed = 99
	for i in 14:
		var car = Node3D.new()
		add_child(car)
		var c = [CYAN, PINK, GOLD, Color("76ff03")][i % 4]
		Kit.box(car, Vector3(2.2, 0.45, 1.0), Vector3.ZERO, Color("37474f"))
		Kit.box(car, Vector3(1.0, 0.35, 0.85), Vector3(-0.1, 0.38, 0), Color("80deea"), 0.4)
		Kit.box(car, Vector3(2.0, 0.08, 1.04), Vector3(0, -0.2, 0), c, 2.0)
		cars.append({"node": car, "r": rng.randf_range(30, 75), "y": rng.randf_range(11, 24), "a": rng.randf() * TAU, "v": rng.randf_range(0.08, 0.2) * (1 if i % 2 == 0 else -1)})

func _beacons() -> void:
	for p in [Vector3(-40, 0, -40), Vector3(40, 0, -40), Vector3(40, 0, 42), Vector3(-40, 0, 42)]:
		Kit.tube(self, 0.9, 1.3, 0.8, p + Vector3(0, 0.4, 0), Color("455a64"))
		var orb = Kit.ball(self, 0.55, p + Vector3(0, 1.6, 0), Color("546e7a"))
		var beam = Kit.tube(self, 0.45, 0.45, 60.0, p + Vector3(0, 31, 0), Color(0.3, 0.95, 1.0, 0.28))
		beam.visible = false
		beacons.append({"pos": p, "orb": orb, "beam": beam, "lit": false})

func light_beacon(i: int) -> void:
	var b = beacons[i]
	b.lit = true
	b.beam.visible = true
	b.orb.material_override = Kit.mat(CYAN, 3.0)

func _process(delta: float) -> void:
	clock += delta
	for c in cars:
		c.a += c.v * delta
		c.node.position = Vector3(cos(c.a) * c.r, c.y + sin(clock + c.r) * 0.3, sin(c.a) * c.r)
		c.node.rotation.y = -c.a - (PI / 2 if c.v > 0 else -PI / 2)
	for s in spinners:
		s[0].rotation += s[1] * delta
	for i in fountain_drops.size():
		var t = fmod(clock * 0.8 + i * 0.137, 1.0)
		var a = i * 2.4
		fountain_drops[i].position = Vector3(cos(a) * t * 1.5, 2.0 + 1.6 * t - 3.0 * t * t, sin(a) * t * 1.5)
	var beat = int(clock * 2.0)
	for i in club_tiles.size():
		club_tiles[i].position.y = 0.09 if (i * 7 + beat * 3) % 5 == 0 else 0.05

# God World: a whole planet. You create people; they gather, build and advance through five ages.
extends Node3D

const Kit = preload("res://scripts/kit.gd")
const Hud = preload("res://scripts/hud.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Models = preload("res://scripts/models.gd")
const Guard = preload("res://scripts/guard.gd")
const Avatar = preload("res://scripts/avatar.gd")

const NAMES = ["Ari", "Bo", "Cira", "Dax", "Elu", "Fen", "Gia", "Hux", "Ivo", "Juno", "Kip", "Lumi", "Moss", "Nia", "Oru", "Pim", "Quin", "Rhea", "Sol", "Tavi", "Uma", "Vex", "Wren", "Yara", "Zed"]
# age, name, knowledge cost, what it does
const TECHS = {
	"fire": [0, "Fire", 30, "Happier people"], "tools": [0, "Tools", 40, "Better gathering"], "huts": [0, "Shelter", 50, "More room per home"],
	"farming": [1, "Farming", 70, "Farms grow food"], "wells": [1, "Wells", 90, "Fresh water"], "pottery": [1, "Pottery", 110, "Bigger stores"],
	"temple": [2, "Temple", 150, "Much happier people"], "masonry": [2, "Masonry", 180, "Homes survive disasters"], "medicine": [2, "Medicine", 220, "More births"],
	"machines": [3, "Machines", 300, "Fast gathering"], "power": [3, "Electricity", 350, "Faster research"], "factories": [3, "Factories", 400, "Huge stores"],
	"robots": [4, "Robots", 500, "Robot helpers"], "rockets": [4, "Space travel", 700, "Rockets leave the planet"],
}

const SAVE = "user://planet.json"
const R = 30.0
const MAX_PEOPLE = 80
const MAX_BUILDINGS = 70
const STORE = 500.0
const MAX_VILLAGES = 4
const AGES = ["Stone Age", "Farming Age", "Kingdom Age", "Industrial Age", "Future Age"]
const HOUSE_ROOM = [3, 4, 5, 7, 10]
const POWERS = {
	"human": "Tap land to create people", "forest": "Tap land to grow a forest", "animals": "Tap land to create animals",
	"rain": "Tap to rain life on the land", "bless": "Tap a village to bless it", "grab": "Tap a person, then tap where to put them",
	"raise": "Tap to raise land", "lower": "Tap to sink land", "lightning": "Tap to strike", "meteor": "Tap to drop a meteor", "tornado": "Tap to summon a tornado", "volcano": "Tap to raise a volcano",
}

var noise := FastNoiseLite.new()
var planet_seed := 0
var edits := []
var sphere_dirs := PackedVector3Array()
var sphere_tris := PackedInt32Array()
var terrain: MeshInstance3D
var clouds: Node3D
var sun: DirectionalLight3D
var camera: Camera3D
var sfx: Node

var people := []
var buildings := []
var resources := []
var animals := []
var food := 30.0
var wood := 20.0
var stone := 0.0
var knowledge := 0.0
var age := 0
var capital := Vector3.ZERO
var birth_timer := 0.0
var techs := []
var auto_research := true
var disasters := true
var happiness := 70.0
var villages := []
var prayer := ""
var prayer_left := 0.0
var prayer_timer := 25.0
var disaster_timer := 100.0
var village_timer := 0.0
var note_timer := 0.0
var tornado: Dictionary = {}
var followed: Dictionary = {}
var meshes := {}
var resources_dirty := true
var prayer_button: Button

# walking inside the world
var inside := false
var hero: Node3D
var hero_dir := Vector3.UP
var heading := Vector3.FORWARD
var hero_height := 0.0
var fall := 0.0
var flying := false
var rise := false
var sink := false
var ground_zoom := 4.0
var look_pitch := 0.3
var move_id := -1
var move_origin := Vector2.ZERO
var move := Vector2.ZERO
var stick: Control
var enter_button: Button
var side_menu: VBoxContainer
var ground_bar: HBoxContainer
var fly_bar: VBoxContainer
var environment: Environment
var time_speed := 1.0
var clock := 0.0

var tool := ""
var carried: Dictionary = {}
var yaw := 0.0
var pitch := 0.35
var distance := 88.0
var touches := {}
var tap_start := {}

var ui: CanvasLayer
var root_ui: Control
var stats: Label
var message: Label
var message_time := 0.0
var tool_bar: HBoxContainer
var tool_label: Label
var panel: PanelContainer
var panel_title: Label
var panel_grid: GridContainer

func _ready() -> void:
	get_tree().set_quit_on_go_back(false)
	var saved = load_data()
	planet_seed = int(saved.get("seed", randi() % 100000))
	edits = saved.get("edits", [])
	noise.seed = planet_seed
	noise.frequency = 1.0
	noise.fractal_octaves = 4
	sfx = Sfx.new()
	add_child(sfx)
	build_sphere(5)
	build_space()
	terrain = MeshInstance3D.new()
	var m = StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.95
	terrain.material_override = m
	add_child(terrain)
	rebuild_terrain()
	build_multimeshes()
	build_ui()
	if saved.is_empty():
		seed_nature()
		show_message("In the beginning there was a planet. Press CREATE PEOPLE and tap the land.", 12.0)
	else:
		restore(saved)
		show_message("Welcome back, Creator.", 4.0)
	var report = Guard.crash_report()
	Guard.note("opened the planet")
	if report != "":
		show_panel("World Lite closed unexpectedly last time", [["Copy report", func():
			DisplayServer.clipboard_set(report)
			show_message("Report copied. Paste it in your chat.", 5.0)], ["Low graphics", func(): set_quality(false)]])

func build_multimeshes() -> void:
	for i in 3:
		var green = [Color("1f6b32"), Color("2e8b3d"), Color("3fa34d")][i]
		meshes["tree%d" % i] = Models.merge([Models.tube(0.08, 0.12, 0.5, Vector3(0, 0.25, 0), Color("6d4c41"), false, 5),
			Models.tube(0.0, 0.5, 0.9, Vector3(0, 0.85, 0), green, false, 7), Models.tube(0.0, 0.36, 0.7, Vector3(0, 1.25, 0), green.lightened(0.15), false, 7)])
	var bush = [Models.ball(0.3, Vector3(0, 0.2, 0), Color("4caf50"))]
	for i in 4:
		bush.append(Models.ball(0.08, Vector3(cos(i * 1.6) * 0.24, 0.32, sin(i * 1.6) * 0.24), Color("e53935")))
	meshes["bush"] = Models.merge(bush)
	meshes["rock"] = Models.merge([Models.ball(0.38, Vector3(0, 0.18, 0), Color("8d8d93"), false, 0.7), Models.ball(0.2, Vector3(0.35, 0.1, 0.1), Color("6f6f76"))])
	for key in meshes.keys():
		var mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[key]
		mm.instance_count = 460
		mm.visible_instance_count = 0
		var mmi = MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.custom_aabb = AABB(Vector3.ONE * -50.0, Vector3.ONE * 100.0)
		add_child(mmi)
		meshes[key] = mm

func refresh_resources() -> void:
	resources_dirty = false
	var used := {}
	for key in meshes:
		used[key] = 0
	for r in resources:
		var key: String = r.mesh
		meshes[key].set_instance_transform(used[key], Transform3D(upright(r.dir), surface(r.dir)))
		used[key] += 1
	for key in meshes:
		meshes[key].visible_instance_count = used[key]

# ---------- planet shape ----------
func build_sphere(levels: int) -> void:
	var t = (1.0 + sqrt(5.0)) / 2.0
	var verts := []
	for v in [[-1, t, 0], [1, t, 0], [-1, -t, 0], [1, -t, 0], [0, -1, t], [0, 1, t], [0, -1, -t], [0, 1, -t], [t, 0, -1], [t, 0, 1], [-t, 0, -1], [-t, 0, 1]]:
		verts.append(Vector3(v[0], v[1], v[2]).normalized())
	var faces = [0,11,5, 0,5,1, 0,1,7, 0,7,10, 0,10,11, 1,5,9, 5,11,4, 11,10,2, 10,7,6, 7,1,8, 3,9,4, 3,4,2, 3,2,6, 3,6,8, 3,8,9, 4,9,5, 2,4,11, 6,2,10, 8,6,7, 9,8,1]
	for level in levels:
		var cache := {}
		var next := []
		var mid = func(a: int, b: int) -> int:
			var key = Vector2i(mini(a, b), maxi(a, b))
			if not cache.has(key):
				cache[key] = verts.size()
				verts.append((verts[a] + verts[b]).normalized())
			return cache[key]
		for i in range(0, faces.size(), 3):
			var a = faces[i]
			var b = faces[i + 1]
			var c = faces[i + 2]
			var ab = mid.call(a, b)
			var bc = mid.call(b, c)
			var ca = mid.call(c, a)
			next.append_array([a, ab, ca, b, bc, ab, c, ca, bc, ab, bc, ca])
		faces = next
	sphere_dirs = PackedVector3Array(verts)
	sphere_tris = PackedInt32Array(faces)

# Height above sea level in the direction d (a unit vector).
func height(d: Vector3) -> float:
	var h = noise.get_noise_3dv(d * 1.6) * 6.0 + 0.5
	if h > 1.6:
		h += max(0.0, noise.get_noise_3dv(d * 4.0 + Vector3(9, 9, 9))) * (h - 1.6) * 2.5
	for e in edits:
		var reach = e[3] / R
		var angle = d.angle_to(Vector3(e[0], e[1], e[2]))
		if angle < reach:
			h += e[4] * smoothstep(0.0, 1.0, 1.0 - angle / reach)
	return h

func surface(d: Vector3) -> Vector3:
	return d * (R + max(height(d), 0.0))

func colour_for(h: float, d: Vector3) -> Color:
	if h < 0.0:
		return Color("c2b280").lerp(Color("1d4f63"), clamp(-h / 2.0, 0.0, 1.0))
	if h < 0.35:
		return Color("e8d58b")
	if abs(d.y) > 0.9 or h > 4.6:
		return Color("f4f8ff")
	if h > 3.0:
		return Color("7d746d")
	var patch = noise.get_noise_3dv(d * 7.0)
	return Color("6fbf4a").lerp(Color("2f7d3a"), clamp(patch * 2.0 + h * 0.2, 0.0, 1.0))

func rebuild_terrain() -> void:
	var points := PackedVector3Array()
	var colours := []
	points.resize(sphere_dirs.size())
	colours.resize(sphere_dirs.size())
	for i in sphere_dirs.size():
		var d = sphere_dirs[i]
		var h = height(d)
		points[i] = d * (R + h)
		colours[i] = colour_for(h, d)
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in range(0, sphere_tris.size(), 3):
		for k in [0, 2, 1]:
			var v = sphere_tris[i + k]
			st.set_color(colours[v])
			st.add_vertex(points[v])
	st.generate_normals()
	terrain.mesh = st.commit()

func reshape(d: Vector3, radius: float, amount: float) -> void:
	edits.append([d.x, d.y, d.z, radius, amount])
	if edits.size() > 120:
		edits.pop_front()
	rebuild_terrain()
	for list in [resources, buildings, people, animals]:
		for item in list.duplicate():
			if item.dir.angle_to(d) < (radius + 1.0) / R:
				if height(item.dir) < 0.0 and list != people:
					remove_from(list, item)
				elif item.has("node"):
					place(item.node, item.dir)
	resources_dirty = true

func build_space() -> void:
	var env = Environment.new()
	environment = env
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("03040d")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("6a7bb8")
	env.ambient_light_energy = 0.55
	env.glow_enabled = Guard.high_quality()
	env.glow_intensity = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.1
	var we = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = Color("fff1d6")
	sun.light_energy = 1.25
	add_child(sun)
	camera = Camera3D.new()
	camera.fov = 55.0
	camera.far = 1500.0
	add_child(camera)
	var water = SphereMesh.new()
	water.radius = R
	water.height = R * 2.0
	water.radial_segments = 96
	water.rings = 48
	var wm = StandardMaterial3D.new()
	wm.albedo_color = Color(0.08, 0.42, 0.75, 0.82)
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.roughness = 0.12
	wm.metallic = 0.3
	Kit.mesh(self, water, Vector3.ZERO, wm, false)
	var glow = Shader.new()
	glow.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never;
void fragment() {
	float edge = clamp(dot(normalize(-NORMAL), normalize(VIEW)), 0.0, 1.0);
	ALBEDO = vec3(0.3, 0.65, 1.0) * pow(abs(edge), 2.2) * 2.2;
}
"""
	var air = SphereMesh.new()
	air.radius = R * 1.22
	air.height = R * 2.44
	var am = ShaderMaterial.new()
	am.shader = glow
	Kit.mesh(self, air, Vector3.ZERO, am, false)
	var rng = RandomNumberGenerator.new()
	rng.seed = 3
	var puffs := []
	for i in 18:
		var d = random_dir(rng)
		var frame = Transform3D(upright(d), d * (R + 7.5))
		for k in 4:
			var puff = Models.ball(rng.randf_range(0.8, 1.6), Vector3(k * 1.1 - 1.6, 0, rng.randf_range(-0.7, 0.7)), Color.WHITE, false, 0.45)
			puff[1] = frame * puff[1]
			puffs.append(puff)
	var cloud_material = StandardMaterial3D.new()
	cloud_material.albedo_color = Color(1, 1, 1, 0.5)
	cloud_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	clouds = MeshInstance3D.new()
	clouds.mesh = Models.merge(puffs)
	clouds.material_override = cloud_material
	add_child(clouds)
	var star = SphereMesh.new()
	star.radius = 1.0
	star.height = 2.0
	star.radial_segments = 4
	star.rings = 2
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = star
	mm.instance_count = 500
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * rng.randf_range(0.3, 1.3)), random_dir(rng) * 600.0))
	var mmi = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = Kit.mat(Color("dfe6ff"), 1.6)
	add_child(mmi)

func random_dir(rng = null) -> Vector3:
	var y = rng.randf_range(-1, 1) if rng else randf_range(-1, 1)
	var a = (rng.randf() if rng else randf()) * TAU
	var r = sqrt(max(0.0, 1.0 - y * y))
	return Vector3(cos(a) * r, y, sin(a) * r)

func near_dir(d: Vector3, spread: float) -> Vector3:
	return (d + random_dir() * (spread / R)).normalized()

func upright(d: Vector3) -> Basis:
	var side = d.cross(Vector3.FORWARD if abs(d.z) < 0.9 else Vector3.RIGHT).normalized()
	return Basis(side, d, side.cross(d))

func place(node: Node3D, d: Vector3, radius := -1.0) -> void:
	var s = node.scale
	node.transform = Transform3D(upright(d), surface(d) if radius < 0.0 else d * radius)
	node.scale = s

# ---------- things on the planet ----------
func add_resource(kind: String, d: Vector3, amount := 12.0) -> void:
	if height(d) < 0.25 or resources.size() >= 450:
		return
	var mesh = "tree%d" % (randi() % 3) if kind == "tree" else kind
	resources.append({"kind": kind, "dir": d, "amount": amount, "mesh": mesh})
	resources_dirty = true

func seed_nature() -> void:
	var placed = 0
	for attempt in 2000:
		var d = random_dir()
		if height(d) < 0.4 or height(d) > 3.0:
			continue
		for i in 4:
			add_resource("tree", near_dir(d, 2.5))
		if attempt % 3 == 0:
			add_resource("bush", near_dir(d, 3.0))
		if attempt % 4 == 0:
			add_resource("rock", near_dir(d, 3.0))
		if attempt % 7 == 0:
			add_animal(near_dir(d, 3.0))
		placed += 1
		if placed >= 55:
			break

func instance(mesh: Mesh) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	mi.mesh = mesh
	add_child(mi)
	return mi

func add_animal(d: Vector3) -> void:
	if height(d) < 0.25 or animals.size() >= 24:
		return
	var n = instance(Models.cached("deer", func():
		var parts = [Models.box(Vector3(0.24, 0.26, 0.55), Vector3(0, 0.34, 0), Color("b07d4f")), Models.box(Vector3(0.18, 0.2, 0.22), Vector3(0, 0.56, -0.32), Color("c99566"))]
		for x in [-0.08, 0.08]:
			for z in [-0.18, 0.18]:
				parts.append(Models.box(Vector3(0.06, 0.25, 0.06), Vector3(x, 0.12, z), Color("5d4037")))
		return parts))
	place(n, d)
	animals.append({"dir": d, "node": n, "goal": near_dir(d, 4.0)})

func person_mesh(cloth: int, skin: int) -> ArrayMesh:
	return Models.cached("person%d%d" % [cloth, skin], func():
		var c = [Color("ef5350"), Color("42a5f5"), Color("ffca28"), Color("ab47bc"), Color("ff7043"), Color("eceff1")][cloth]
		var face = [Color("ffd7b5"), Color("c68642"), Color("8d5524")][skin]
		return [Models.tube(0.09, 0.17, 0.36, Vector3(0, 0.3, 0), c), Models.ball(0.16, Vector3(0, 0.62, 0), face),
			Models.ball(0.165, Vector3(0, 0.69, 0.035), Color("3e2723"), false, 0.7), Models.ball(0.028, Vector3(-0.055, 0.63, -0.15), Color("101018")),
			Models.ball(0.028, Vector3(0.055, 0.63, -0.15), Color("101018")), Models.box(Vector3(0.07, 0.16, 0.08), Vector3(-0.07, 0.07, 0), c.darkened(0.5)),
			Models.box(Vector3(0.07, 0.16, 0.08), Vector3(0.07, 0.07, 0), c.darkened(0.5))])

func add_person(d: Vector3, home := -1, who := "", years := 18.0) -> bool:
	if people.size() >= MAX_PEOPLE or height(d) < 0.15:
		return false
	if villages.is_empty():
		found_village(d)
		show_message("Your people have arrived. Tap one to meet them.", 6.0)
	if home < 0 or home >= villages.size():
		home = 0
		for i in villages.size():
			if villages[i].angle_to(d) < villages[home].angle_to(d):
				home = i
	var n = instance(person_mesh(randi() % 6, randi() % 3))
	place(n, d)
	people.append({"dir": d, "node": n, "job": "idle", "target": d, "res": null, "wait": randf(), "hop": randf() * TAU,
		"home": home, "name": who if who != "" else NAMES[randi() % NAMES.size()], "years": years})
	return true

func found_village(d: Vector3) -> void:
	villages.append(d)
	if capital == Vector3.ZERO:
		capital = d
	add_building("fire", d)

func add_building(kind: String, d: Vector3) -> void:
	var b = {"kind": kind, "dir": d, "node": instance(null)}
	buildings.append(b)
	dress_building(b)
	place(b.node, d)

func dress_building(b: Dictionary) -> void:
	var variant = int(abs(b.dir.x) * 1000) % 2
	var kind: String = b.kind
	b.node.mesh = Models.cached("%s-%d-%d" % [kind, age, variant], func(): return building_parts(kind, variant))

func building_parts(kind: String, variant: int) -> Array:
	var warm = Color("ffe082")
	var wood_colour = Color("6d4c41")
	var parts := []
	match kind:
		"fire":
			parts = [Models.tube(0.5, 0.55, 0.12, Vector3(0, 0.06, 0), Color("616161")), Models.tube(0.0, 0.28, 0.7, Vector3(0, 0.45, 0), Color("ff6d00"), true)]
			for i in 6:
				parts.append(Models.box(Vector3(0.22, 0.18, 0.22), Vector3(cos(i) * 0.75, 0.09, sin(i) * 0.75), Color("8d8d93")))
		"farm":
			parts = [Models.box(Vector3(1.8, 0.1, 1.8), Vector3(0, 0.02, 0), wood_colour)]
			for x in 5:
				parts.append(Models.box(Vector3(0.16, 0.24, 1.5), Vector3(x * 0.34 - 0.68, 0.18, 0), Color("c0ca33") if variant else Color("9ccc65")))
		"well":
			parts = [Models.tube(0.4, 0.45, 0.45, Vector3(0, 0.22, 0), Color("90a4ae")), Models.tube(0.3, 0.3, 0.05, Vector3(0, 0.46, 0), Color("29b6f6"), true),
				Models.box(Vector3(0.08, 0.9, 0.08), Vector3(-0.36, 0.7, 0), wood_colour), Models.box(Vector3(0.08, 0.9, 0.08), Vector3(0.36, 0.7, 0), wood_colour),
				Models.tube(0.0, 0.65, 0.4, Vector3(0, 1.3, 0), Color("8d6e63"), false, 4)]
		"temple":
			for i in 3:
				parts.append(Models.box(Vector3(2.4 - i * 0.3, 0.2, 2.4 - i * 0.3), Vector3(0, 0.1 + i * 0.2, 0), Color("eceff1")))
			for x in [-0.7, 0.7]:
				for z in [-0.7, 0.7]:
					parts.append(Models.tube(0.12, 0.14, 1.3, Vector3(x, 1.25, z), Color("fafafa")))
			parts.append(Models.tube(0.0, 1.4, 0.9, Vector3(0, 2.35, 0), Color("ffca28"), false, 4, Vector3(0, PI / 4, 0)))
			parts.append(Models.ball(0.28, Vector3(0, 1.3, 0), Color("fff59d"), true))
		"rocket":
			parts = [Models.tube(0.9, 1.0, 0.2, Vector3(0, 0.1, 0), Color("546e7a")), Models.tube(0.35, 0.4, 2.2, Vector3(0, 1.4, 0), Color("eceff1")),
				Models.tube(0.0, 0.35, 0.8, Vector3(0, 2.9, 0), Color("e53935")), Models.ball(0.16, Vector3(0, 1.9, -0.34), Color("4fc3f7"), true)]
			for x in [-0.45, 0.45]:
				parts.append(Models.box(Vector3(0.12, 0.7, 0.4), Vector3(x, 0.55, 0), Color("e53935")))
		"house":
			match age:
				0:
					parts = [Models.tube(0.0, 0.7, 1.0, Vector3(0, 0.5, 0), Color("c8a27a") if variant else Color("a98360"), false, 7),
						Models.box(Vector3(0.24, 0.4, 0.1), Vector3(0, 0.2, -0.55), Color("3e2723"))]
				1:
					parts = [Models.box(Vector3(1.0, 0.7, 0.9), Vector3(0, 0.35, 0), Color("d7ccc8")), Models.tube(0.0, 0.85, 0.6, Vector3(0, 1.0, 0), Color("c9a227"), false, 4, Vector3(0, PI / 4, 0)),
						Models.box(Vector3(0.24, 0.42, 0.04), Vector3(0, 0.21, -0.47), wood_colour)]
				2:
					parts = [Models.box(Vector3(1.1, 1.0, 1.0), Vector3(0, 0.5, 0), Color("fff3e0")), Models.tube(0.0, 0.95, 0.7, Vector3(0, 1.35, 0), [Color("c62828"), Color("1565c0")][variant], false, 4, Vector3(0, PI / 4, 0)),
						Models.box(Vector3(0.24, 0.42, 0.04), Vector3(-0.2, 0.21, -0.52), wood_colour), Models.box(Vector3(0.22, 0.25, 0.04), Vector3(0.28, 0.6, -0.52), warm, true)]
				3:
					parts = [Models.box(Vector3(1.1, 1.5, 1.0), Vector3(0, 0.75, 0), Color("a1543f") if variant else Color("78909c")), Models.tube(0.13, 0.16, 1.0, Vector3(0.35, 1.9, 0.2), wood_colour)]
					for y in [0.45, 1.05]:
						parts.append(Models.box(Vector3(0.8, 0.18, 1.04), Vector3(0, y, 0), warm, true))
				_:
					var glow = [Color("00e5ff"), Color("ff2bd6")][variant]
					var h = 2.2 + variant * 1.2
					parts = [Models.tube(0.38, 0.55, h, Vector3(0, h / 2, 0), Color("cfd8dc"), false, 10), Models.ball(0.34, Vector3(0, h + 0.15, 0), glow, true)]
					for k in 3:
						parts.append(Models.tube(0.56 - k * 0.05, 0.56 - k * 0.05, 0.1, Vector3(0, h * (0.25 + k * 0.27), 0), glow, true, 10))
	return parts

func remove_from(list: Array, item: Dictionary) -> void:
	if item.has("node"):
		item.node.queue_free()
	else:
		resources_dirty = true
	if is_same(item, followed):
		followed = {}
	if is_same(item, carried):
		carried = {}
	list.erase(item)

# ---------- civilisation ----------
func room() -> int:
	return 4 + count("house") * ([3, 4, 5, 7, 10][age] + (1 if "huts" in techs else 0))

func count(kind: String) -> int:
	return buildings.filter(func(b): return b.kind == kind).size()

func store() -> float:
	return STORE + (250.0 if "pottery" in techs else 0.0) + (500.0 if "factories" in techs else 0.0)

func gather_bonus() -> float:
	return (2.0 if "tools" in techs else 0.0) + (4.0 if "machines" in techs else 0.0) + (6.0 if "robots" in techs else 0.0)

func build_site(centre: Vector3, spread: float):
	for attempt in 30:
		var d = near_dir(centre, spread + attempt * 0.35)
		if height(d) < 0.3 or height(d) > 3.0:
			continue
		if buildings.all(func(b): return b.dir.angle_to(d) > 2.1 / R):
			return d
	return null

func wanted_building() -> Array:
	if buildings.size() >= MAX_BUILDINGS:
		return []
	if "temple" in techs and count("temple") < 1:
		return ["temple", 30.0]
	if "rockets" in techs and count("rocket") < 1:
		return ["rocket", 40.0]
	if "wells" in techs and count("well") < 1 + people.size() / 16:
		return ["well", 8.0]
	if people.size() + 3 >= room():
		return ["house", 12.0]
	if "farming" in techs and count("farm") < 2 + people.size() / 8:
		return ["farm", 8.0]
	return []

func choose_job(p: Dictionary) -> void:
	p.res = null
	if villages.is_empty():
		return
	var centre: Vector3 = villages[p.home]
	var want_build = wanted_building()
	if not want_build.is_empty() and wood >= want_build[1] and not people.any(func(o): return o.job.begins_with("build")):
		var site = build_site(centre, 3.0)
		if site != null:
			p.job = "build " + want_build[0]
			p.target = site
			return
	var want = "bush"
	if food > people.size() * 3.0 + 20.0:
		want = "tree" if wood <= stone * 1.5 + 30.0 else "rock"
		# enough in storage: stay home and enjoy the village
		if wood >= 250.0 and stone >= 150.0:
			want = "none"
	var best = null
	var best_score = 1e9
	for r in resources:
		if r.kind != want or r.dir.angle_to(centre) > 14.0 / R:
			continue
		var score = r.dir.angle_to(p.dir) + r.dir.angle_to(centre) + randf() * 0.15
		if score < best_score:
			best_score = score
			best = r
	if best == null:
		# nothing left nearby, so something new grows close to home
		if want != "none":
			add_resource(want, near_dir(centre, 9.0))
		p.job = "idle"
		p.wait = 1.0
		p.target = near_dir(centre, 6.0)
	else:
		p.job = "gather " + want
		p.res = best
		p.target = best.dir

func arrive(p: Dictionary) -> void:
	if p.job.begins_with("build"):
		var want_build = wanted_building()
		var kind = p.job.get_slice(" ", 1)
		if not want_build.is_empty() and want_build[0] == kind and wood >= want_build[1] and height(p.target) > 0.2 and buildings.all(func(b): return b.dir.angle_to(p.target) > 1.9 / R):
			wood -= want_build[1]
			add_building(kind, p.target)
			knowledge += 8.0
			burst(surface(p.target), Color("ffe082"), 16, 3.0)
	elif p.job.begins_with("gather") and p.res != null and p.res in resources:
		var gain = 4.0 + gather_bonus()
		match p.res.kind:
			"bush":
				food += gain
			"tree":
				wood += gain
			"rock":
				stone += gain
		knowledge += 1.0
		p.res.amount -= 2.0
		if p.res.amount <= 0.0:
			var kind = p.res.kind
			var home = p.res.dir
			remove_from(resources, p.res)
			add_resource(kind, near_dir(home, 4.0))
	p.job = "idle"
	p.wait = 0.8

func step_towards(from: Vector3, to: Vector3, amount: float) -> Vector3:
	var angle = from.angle_to(to)
	if angle <= amount or angle < 0.001:
		return to
	return from.slerp(to, amount / angle).normalized()

func simulate(delta: float) -> void:
	for p in people:
		p.hop += delta * 12.0
		p.years += delta * 0.05
		if is_same(p, carried):
			continue
		if p.wait > 0.0:
			p.wait -= delta
			continue
		if p.job == "idle":
			choose_job(p)
		var before = p.dir
		p.dir = step_towards(p.dir, p.target, (1.6 + age * 0.35) * delta / R)
		var at = surface(p.dir)
		var up: Vector3 = p.dir
		var move = at - surface(before)
		var forward = move - up * move.dot(up)
		var basis = upright(up)
		if forward.length() > 0.0005:
			var f = forward.normalized()
			basis = Basis((-f).cross(up) * -1.0, up, -f).orthonormalized()
		p.node.transform = Transform3D(basis, at + up * abs(sin(p.hop)) * 0.08)
		if p.dir.angle_to(p.target) < 0.5 / R:
			arrive(p)
	for a in animals:
		a.dir = step_towards(a.dir, a.goal, 0.5 * delta / R)
		place(a.node, a.dir)
		if a.dir.angle_to(a.goal) < 0.01 or height(a.dir) < 0.2:
			a.goal = near_dir(a.dir, 5.0)
	if not tornado.is_empty():
		move_tornado(delta)
	if people.is_empty():
		return
	food = clamp(food + (count("farm") * 0.45 - people.size() * 0.04) * delta, 0.0, store())
	wood = min(wood, store())
	stone = min(stone, store())
	knowledge += (people.size() * 0.05 + count("house") * 0.03) * delta * (1.5 if "power" in techs else 1.0)
	# mood follows food, water and faith
	var target = 55.0
	target += 15.0 if food > people.size() * 2.0 else -30.0
	if "wells" in techs:
		target += 10.0 if count("well") >= 1 + people.size() / 20 else -15.0
	target += (10.0 if "fire" in techs else 0.0) + (20.0 if count("temple") > 0 else 0.0)
	happiness = move_toward(happiness, clamp(target, 0.0, 100.0), delta * 1.5)
	birth_timer += delta * (1.6 if "medicine" in techs else 1.0) * (0.4 + happiness / 100.0)
	if birth_timer > 6.0:
		birth_timer = 0.0
		if food >= 8.0 and people.size() >= 2 and people.size() < min(room(), MAX_PEOPLE):
			var home = randi() % villages.size()
			var d = near_dir(villages[home], 2.0)
			if add_person(d, home, "", 1.0):
				food -= 6.0
				burst(surface(d), Color("ff80ab"), 12, 2.5)
	if auto_research:
		for id in available_techs():
			if knowledge >= TECHS[id][2]:
				research(id)
				break
	village_timer += delta
	if village_timer > 8.0:
		village_timer = 0.0
		expand()
	events(delta)

func expand() -> void:
	if age < 1 or villages.size() >= MAX_VILLAGES or people.size() < 24 * villages.size():
		return
	for attempt in 80:
		var d = near_dir(capital, randf_range(14.0, 30.0))
		if height(d) > 0.4 and height(d) < 2.5 and villages.all(func(v): return v.angle_to(d) > 12.0 / R):
			found_village(d)
			var movers = people.slice(0, 8)
			for p in movers:
				p.home = villages.size() - 1
				p.job = "idle"
			show_message("Your people founded village number %d!" % villages.size(), 6.0)
			sfx.play("win")
			return

# ---------- research ----------
func available_techs() -> Array:
	return TECHS.keys().filter(func(id): return id not in techs and TECHS[id][0] <= age)

func research(id: String) -> void:
	if id in techs or TECHS[id][0] > age or knowledge < TECHS[id][2]:
		return
	knowledge -= TECHS[id][2]
	techs.append(id)
	show_message("Discovered %s: %s." % [TECHS[id][1], TECHS[id][3].to_lower()], 4.0)
	sfx.play("coin")
	if age < AGES.size() - 1 and TECHS.keys().all(func(t): return TECHS[t][0] != age or t in techs):
		set_age(age + 1)

func set_age(value: int) -> void:
	age = clampi(value, 0, AGES.size() - 1)
	for id in TECHS:
		if TECHS[id][0] < age and id not in techs:
			techs.append(id)
	for b in buildings:
		dress_building(b)
	sfx.play("win")
	if capital != Vector3.ZERO:
		burst(surface(capital) + capital * 2.0, Color("ffd54f"), 60, 8.0)
	show_message("Your people entered the %s!" % AGES[age], 6.0)
	save_game()

# ---------- prayers and disasters ----------
const PRAYERS = {"rain": "Our bushes are bare. Send us rain!", "bless": "Creator, bless our village!", "forest": "We need more trees.", "animals": "The land is too quiet. Send animals."}

func events(delta: float) -> void:
	if prayer != "":
		prayer_left -= delta
		if prayer_left <= 0.0:
			happiness = max(0.0, happiness - 15.0)
			prayer = ""
	else:
		prayer_timer -= delta
		if prayer_timer <= 0.0:
			prayer_timer = randf_range(40.0, 70.0)
			prayer = PRAYERS.keys()[randi() % PRAYERS.size()]
			prayer_left = 40.0
	if not disasters or people.size() < 15:
		return
	disaster_timer -= delta
	if disaster_timer <= 0.0:
		disaster_timer = randf_range(120.0, 200.0)
		var d = near_dir(villages[randi() % villages.size()], 14.0)
		if randf() < 0.5:
			start_tornado(d)
			show_message("A tornado is coming! Lightning can break it apart.", 5.0)
		else:
			show_message("A meteor is falling!", 4.0)
			meteor(d)

func answer_prayer() -> void:
	if prayer == "" or villages.is_empty():
		return
	cast(prayer, villages[randi() % villages.size()])
	happiness = min(100.0, happiness + 20.0)
	knowledge += 25.0
	show_message("Your people praise you.", 3.0)
	prayer = ""
	sfx.play("win")
	save_game()

func start_tornado(d: Vector3) -> void:
	if not tornado.is_empty():
		return
	var n = instance(Models.cached("tornado", func():
		var parts := []
		for i in 9:
			parts.append(Models.tube(0.35 + i * 0.22, 0.2 + i * 0.2, 0.45, Vector3(sin(i * 1.3) * 0.25, 0.3 + i * 0.55, cos(i * 1.3) * 0.25), Color("b0bec5").darkened(0.04 * (i % 3))))
		return parts))
	place(n, d)
	tornado = {"dir": d, "node": n, "goal": near_dir(capital if capital != Vector3.ZERO else d, 6.0), "left": 14.0}
	sfx.play("boom")

func move_tornado(delta: float) -> void:
	tornado.left -= delta
	tornado.dir = step_towards(tornado.dir, tornado.goal, 1.4 * delta / R)
	if tornado.dir.angle_to(tornado.goal) < 0.02:
		tornado.goal = near_dir(tornado.dir, 8.0)
	place(tornado.node, tornado.dir)
	tornado.node.rotate_object_local(Vector3.UP, clock * 9.0)
	smite(tornado.dir, 1.1)
	if tornado.left <= 0.0:
		end_tornado()

func end_tornado() -> void:
	if not tornado.is_empty():
		tornado.node.queue_free()
		tornado = {}

# ---------- powers ----------
func burst(pos: Vector3, colour: Color, amount: int, speed: float) -> void:
	var p = CPUParticles3D.new()
	var m = SphereMesh.new()
	m.radius = 0.12
	m.height = 0.24
	m.radial_segments = 5
	m.rings = 3
	m.material = Kit.mat(colour, 2.0)
	p.mesh = m
	p.amount = amount if Guard.high_quality() else amount / 2
	p.lifetime = 1.3
	p.one_shot = true
	p.explosiveness = 1.0
	p.spread = 180.0
	p.gravity = -pos.normalized() * 4.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.position = pos
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.8).timeout.connect(p.queue_free)

func smite(d: Vector3, radius: float) -> void:
	for list in [people, buildings, resources, animals]:
		for item in list.duplicate():
			if item.dir.angle_to(d) < radius / R:
				# masonry saves half of the homes
				if list == buildings and (item.kind == "fire" or ("masonry" in techs and int(abs(item.dir.z) * 977) % 2 == 0)):
					continue
				remove_from(list, item)

func meteor(d: Vector3) -> void:
	var rock = Node3D.new()
	add_child(rock)
	Kit.ball(rock, 1.4, Vector3.ZERO, Color("ff6d00"), 3.0)
	rock.position = d * (R + 40.0) + upright(d).x * 20.0
	var tween = create_tween()
	tween.tween_property(rock, "position", surface(d), 1.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	await tween.finished
	rock.queue_free()
	smite(d, 4.0)
	reshape(d, 5.0, -2.6)
	burst(surface(d) + d, Color("ff3d00"), 160, 14.0)
	sfx.play("boom")
	save_game()

func use_power(screen: Vector2) -> void:
	var d = pick(screen)
	if d != null:
		cast(tool, d)

func cast(power: String, d: Vector3) -> void:
	Guard.note("power " + power)
	match power:
		"human":
			var made = 0
			for i in 3:
				if add_person(near_dir(d, 1.2) if i else d):
					made += 1
			if made == 0:
				show_message("People need dry land, and the world holds %d at most." % MAX_PEOPLE, 3.0)
				return
		"forest":
			for i in 10:
				add_resource("tree", near_dir(d, 3.0))
			add_resource("bush", near_dir(d, 3.0))
		"animals":
			for i in 3:
				add_animal(near_dir(d, 2.0))
		"rain":
			for i in 5:
				add_resource("bush", near_dir(d, 3.5))
				add_resource("tree", near_dir(d, 3.5))
			food += 25.0
			burst(d * (R + 6.0), Color("40c4ff"), 140, 4.0)
		"bless":
			food += 100.0
			wood += 80.0
			stone += 40.0
			knowledge += 80.0
			burst(surface(d) + d, Color("ffd54f"), 120, 7.0)
		"grab":
			if carried.is_empty():
				for p in people:
					if carried.is_empty() or p.dir.angle_to(d) < carried.dir.angle_to(d):
						carried = p
				if carried.is_empty() or carried.dir.angle_to(d) > 2.5 / R:
					carried = {}
					show_message("Tap closer to a person.", 2.0)
					return
				place(carried.node, carried.dir, R + height(carried.dir) + 3.0)
				tool_label.text = "Now tap where to put them"
			else:
				if height(d) < 0.0:
					show_message("They cannot live in the sea.", 2.0)
					return
				carried.dir = d
				carried.job = "idle"
				carried.wait = 1.0
				place(carried.node, d)
				carried = {}
				tool_label.text = POWERS.grab
		"tornado":
			start_tornado(d)
		"raise":
			reshape(d, 4.0, 1.4)
		"lower":
			reshape(d, 4.0, -1.4)
		"lightning":
			var bolt = Node3D.new()
			add_child(bolt)
			place(bolt, d)
			for i in 8:
				Kit.box(bolt, Vector3(0.18, 1.6, 0.18), Vector3(randf_range(-0.5, 0.5), 0.8 + i * 1.4, randf_range(-0.5, 0.5)), Color("e1f5fe"), 6.0)
			get_tree().create_timer(0.2).timeout.connect(bolt.queue_free)
			smite(d, 1.3)
			if not tornado.is_empty() and tornado.dir.angle_to(d) < 3.0 / R:
				end_tornado()
			burst(surface(d), Color("80d8ff"), 50, 6.0)
		"meteor":
			meteor(d)
		"volcano":
			smite(d, 4.0)
			reshape(d, 4.5, 6.0)
			reshape(d, 1.2, -1.5)
			burst(surface(d) + d, Color("ff3d00"), 180, 11.0)
	sfx.play("boom" if power in ["lightning", "volcano", "lower", "raise", "tornado"] else "coin")
	if power != "meteor":
		save_game()

# March along the camera ray until it goes under the ground or water.
func pick(screen: Vector2):
	var from = camera.project_ray_origin(screen)
	var dir = camera.project_ray_normal(screen)
	var travel = max(0.0, from.length() - R - 12.0)
	while travel < from.length() + R:
		var point = from + dir * travel
		if point.length() < R + 10.0:
			var d = point.normalized()
			if point.length() <= R + max(height(d), 0.0):
				return d
		travel += 0.35
	return null

# ---------- interface ----------
func button(parent: Node, text: String, action: Callable, size := Vector2(190, 70)) -> Button:
	var b = Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func():
		sfx.play("click")
		Guard.note("button " + b.text)
		action.call())
	parent.add_child(b)
	return b

func build_ui() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	root_ui = Control.new()
	root_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var theme = Theme.new()
	theme.default_font_size = 24
	theme.set_stylebox("normal", "Button", Hud.style(Hud.PANEL, Hud.EDGE))
	theme.set_stylebox("hover", "Button", Hud.style(Hud.PANEL, Hud.EDGE))
	theme.set_stylebox("pressed", "Button", Hud.style(Color(0.55, 0.1, 0.5, 0.95), Hud.PINK))
	theme.set_stylebox("panel", "PanelContainer", Hud.style(Hud.PANEL, Color("ffd54f")))
	root_ui.theme = theme
	ui.add_child(root_ui)
	root_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	stats = Label.new()
	stats.position = Vector2(20, 16)
	stats.add_theme_stylebox_override("normal", Hud.style(Hud.PANEL, Color(0, 0.9, 1, 0.5), 14, 1))
	root_ui.add_child(stats)

	message = Label.new()
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.add_theme_stylebox_override("normal", Hud.style(Hud.PANEL, Color("ffd54f")))
	root_ui.add_child(message)
	pin(message, Control.PRESET_CENTER_TOP, Rect2(-260, 16, 520, 0))

	stick = Hud.Stick.new()
	stick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ui.add_child(stick)
	stick.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stick.visible = false

	var right = VBoxContainer.new()
	side_menu = right
	right.add_theme_constant_override("separation", 10)
	root_ui.add_child(right)
	pin(right, Control.PRESET_TOP_RIGHT, Rect2(-260, 16, 240, 0))
	button(right, "CREATE PEOPLE", func(): choose("human"))
	button(right, "God powers", powers_menu)
	button(right, "Research", research_menu)
	button(right, "Time x1", func(): pass).pressed.connect(func():
		time_speed = {1.0: 3.0, 3.0: 8.0, 8.0: 0.0, 0.0: 1.0}[time_speed]
		right.get_child(3).text = "Paused" if time_speed == 0.0 else "Time x%d" % int(time_speed))
	button(right, "My village", go_home)
	button(right, "Menu", main_menu)

	prayer_button = button(root_ui, "", answer_prayer, Vector2(420, 70))
	pin(prayer_button, Control.PRESET_BOTTOM_LEFT, Rect2(20, -96, 420, 76))
	prayer_button.visible = false

	enter_button = button(root_ui, "ENTER WORLD", toggle_inside, Vector2(280, 100))
	enter_button.add_theme_font_size_override("font_size", 32)
	for state in ["normal", "hover"]:
		enter_button.add_theme_stylebox_override(state, Hud.style(Color(0.6, 0.08, 0.5, 0.95), Hud.PINK, 50, 4))
	pin(enter_button, Control.PRESET_BOTTOM_RIGHT, Rect2(-300, -120, 280, 100))

	ground_bar = HBoxContainer.new()
	ground_bar.add_theme_constant_override("separation", 10)
	root_ui.add_child(ground_bar)
	pin(ground_bar, Control.PRESET_TOP_RIGHT, Rect2(-520, 16, 500, 70))
	ground_bar.alignment = BoxContainer.ALIGNMENT_END
	button(ground_bar, "God powers", powers_menu)
	button(ground_bar, "Menu", main_menu, Vector2(140, 70))
	ground_bar.visible = false

	fly_bar = VBoxContainer.new()
	fly_bar.add_theme_constant_override("separation", 10)
	root_ui.add_child(fly_bar)
	pin(fly_bar, Control.PRESET_BOTTOM_RIGHT, Rect2(-460, -250, 140, 230))
	var up = button(fly_bar, "Jump", func(): pass, Vector2(140, 80))
	up.button_down.connect(func():
		rise = true
		if not flying and hero_height <= 0.01:
			fall = 5.0)
	up.button_up.connect(func(): rise = false)
	var down = button(fly_bar, "Down", func(): pass, Vector2(140, 70))
	down.button_down.connect(func(): sink = true)
	down.button_up.connect(func(): sink = false)
	button(fly_bar, "Fly", func():
		flying = not flying
		fall = 0.0
		show_message("Flying on. Hold Up or Down." if flying else "Flying off.", 2.0), Vector2(140, 70))
	fly_bar.visible = false

	tool_bar = HBoxContainer.new()
	tool_bar.add_theme_constant_override("separation", 10)
	tool_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	root_ui.add_child(tool_bar)
	tool_label = Label.new()
	tool_label.add_theme_stylebox_override("normal", Hud.style(Hud.PANEL, Color("ffd54f"), 14, 2))
	tool_bar.add_child(tool_label)
	button(tool_bar, "Done", end_tool, Vector2(130, 66))
	pin(tool_bar, Control.PRESET_CENTER_BOTTOM, Rect2(-320, -92, 640, 70))
	tool_bar.visible = false

	panel = PanelContainer.new()
	root_ui.add_child(panel)
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	panel_title = Label.new()
	panel_title.add_theme_font_size_override("font_size", 32)
	v.add_child(panel_title)
	panel_grid = GridContainer.new()
	panel_grid.columns = 5
	panel_grid.add_theme_constant_override("h_separation", 12)
	panel_grid.add_theme_constant_override("v_separation", 12)
	v.add_child(panel_grid)
	panel.visible = false

func pin(c: Control, preset: int, r: Rect2) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = r.position.x
	c.offset_top = r.position.y
	c.offset_right = r.end.x
	c.offset_bottom = r.end.y

func show_panel(title: String, entries: Array) -> void:
	panel_title.text = title
	for c in panel_grid.get_children():
		panel_grid.remove_child(c)
		c.queue_free()
	for e in entries:
		button(panel_grid, e[0], e[1])
	button(panel_grid, "Close", func(): panel.visible = false)
	panel.visible = true
	var centre = func():
		panel.reset_size()
		panel.position = Vector2((root_ui.size.x - panel.size.x) / 2.0, root_ui.size.y - panel.size.y - 16)
	centre.call_deferred()

func show_message(text: String, seconds: float) -> void:
	message.text = text
	message.visible = true
	message_time = seconds

func choose(power: String) -> void:
	tool = power
	carried = {}
	panel.visible = false
	tool_label.text = POWERS[power]
	tool_bar.visible = true

func end_tool() -> void:
	if not carried.is_empty():
		place(carried.node, carried.dir)
	carried = {}
	tool = ""
	tool_bar.visible = false

func powers_menu() -> void:
	var entries = []
	for e in [["Tornado", "tornado"], ["People", "human"], ["Forest", "forest"], ["Animals", "animals"], ["Rain", "rain"], ["Bless", "bless"], ["Pick up", "grab"], ["Raise land", "raise"], ["Sink land", "lower"], ["Lightning", "lightning"], ["Meteor", "meteor"], ["Volcano", "volcano"]]:
		entries.append([e[0], func(): choose(e[1])])
	entries.append(["Next age", func():
		panel.visible = false
		if age < AGES.size() - 1:
			set_age(age + 1)
		else:
			show_message("They are already in the Future Age.", 3.0)])
	entries.append(["Disasters: " + ("on" if disasters else "off"), func():
		disasters = not disasters
		save_game()
		powers_menu()])
	show_panel("God powers", entries)

func go_home() -> void:
	followed = {}
	if capital == Vector3.ZERO:
		show_message("Create people first.", 3.0)
		return
	yaw = atan2(capital.x, capital.z)
	pitch = asin(clamp(capital.y, -1.0, 1.0))
	distance = R + 20.0

func research_menu() -> void:
	var entries = [["Auto: " + ("on" if auto_research else "off"), func():
		auto_research = not auto_research
		research_menu()]]
	for id in available_techs():
		entries.append(["%s  %d" % [TECHS[id][1], TECHS[id][2]], func():
			if knowledge < TECHS[id][2]:
				show_message("%s: %s. Needs %d knowledge." % [TECHS[id][1], TECHS[id][3], TECHS[id][2]], 3.0)
			research(id)
			research_menu()])
	show_panel("Research: %d knowledge, %d of %d found" % [knowledge, techs.size(), TECHS.size()], entries)

func set_quality(high: bool) -> void:
	Guard.set_high_quality(high)
	save_game()
	get_tree().reload_current_scene.call_deferred()

func inspect(screen: Vector2) -> void:
	var best: Dictionary = {}
	var reach = 60.0
	for p in people:
		var at = p.node.global_position + p.dir * 0.4
		if (not inside and camera.position.dot(p.dir) < R) or camera.is_position_behind(at):
			continue
		var d = camera.unproject_position(at).distance_to(screen)
		if d < reach:
			reach = d
			best = p
	if best.is_empty():
		return
	var doing = best.job.replace("gather bush", "picking berries").replace("gather tree", "chopping wood").replace("gather rock", "mining stone").replace("idle", "resting")
	show_panel("%s, age %d, %s" % [best.name, best.years, doing.replace("build ", "building a ")], [["Follow", func():
		panel.visible = false
		if inside:
			toggle_inside()
		followed = best
		distance = R + 11.0], ["Bless", func():
		panel.visible = false
		happiness = min(100.0, happiness + 3.0)
		burst(surface(best.dir) + best.dir, Color("ffd54f"), 30, 3.0)]])

func main_menu() -> void:
	show_panel("World Lite", [["Neon City", func():
		save_game()
		get_tree().change_scene_to_file("res://main.tscn")], ["Sound on/off", func(): sfx.set_muted(not sfx.muted)],
		["Graphics: " + ("High" if Guard.high_quality() else "Low"), func(): set_quality(not Guard.high_quality())], ["New planet", func():
		show_panel("Destroy this world and make another?", [["Yes, new planet", func():
			DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
			get_tree().reload_current_scene()]])]])

# ---------- inside the world ----------
func toggle_inside() -> void:
	inside = not inside
	followed = {}
	move_id = -1
	move = Vector2.ZERO
	stick.active = false
	stick.value = Vector2.ZERO
	rise = false
	sink = false
	touches.clear()
	if inside:
		# step down where the camera is looking, or at the village if that is sea
		var d = Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
		if height(d) < 0.2 and capital != Vector3.ZERO:
			d = near_dir(capital, 3.0)
		for attempt in 300:
			if height(d) >= 0.2:
				break
			d = near_dir(d, 2.0 + attempt * 0.1)
		hero_dir = d
		heading = upright(d).z * -1.0
		hero_height = 0.0
		if hero == null:
			hero = Avatar.new()
			add_child(hero)
			hero.build({"body": 3, "legs": 7, "hair": 4, "style": 2, "acc": 3})
		show_message("You walk among them. Left side moves, right side looks, pinch for first person.", 6.0)
	else:
		yaw = atan2(hero_dir.x, hero_dir.z)
		pitch = asin(clamp(hero_dir.y, -1.0, 1.0))
		distance = R + 30.0
		camera.fov = 55.0
		environment.background_color = Color("03040d")
	if hero:
		hero.visible = inside
	stick.visible = inside
	side_menu.visible = not inside
	ground_bar.visible = inside
	fly_bar.visible = inside
	enter_button.text = "PLANET VIEW" if inside else "ENTER WORLD"
	clouds.visible = true
	Guard.note("entered the world" if inside else "back to planet view")

func walk(delta: float) -> void:
	var up = hero_dir
	heading = (heading - up * heading.dot(up)).normalized()
	var right = heading.cross(up).normalized()
	var input = move
	input.x += float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	input.y += float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	input = input.limit_length(1.0)
	var wanted = right * input.x - heading * input.y
	var speed = (9.0 if flying else 4.0) * input.length()
	if speed > 0.05:
		var next = (hero_dir + wanted.normalized() * speed * delta / R).normalized()
		# walls: homes and temples stop you unless you fly over them
		var blocked = hero_height < 1.5 and buildings.any(func(b):
			var reach = 1.7 if b.kind == "temple" else (1.1 if b.kind in ["house", "rocket", "well"] else 0.0)
			return b.dir.angle_to(next) * R < reach and b.dir.angle_to(next) < b.dir.angle_to(hero_dir))
		if not blocked:
			hero_dir = next
	if flying:
		hero_height = clamp(hero_height + (float(rise) - float(sink)) * 6.0 * delta, 0.0, 25.0)
	else:
		hero_height += fall * delta
		fall -= 14.0 * delta
		if hero_height <= 0.0:
			hero_height = 0.0
			fall = 0.0
	up = hero_dir
	heading = (heading - up * heading.dot(up)).normalized()
	var at = surface(up) + up * hero_height
	var face = heading
	if speed > 0.05:
		var flat = wanted - up * wanted.dot(up)
		if flat.length() > 0.01:
			face = flat.normalized()
	var target = Basis((-face).cross(up) * -1.0, up, -face).orthonormalized()
	var turn = target.get_rotation_quaternion()
	if hero.quaternion.angle_to(turn) < 2.8:
		turn = hero.quaternion.slerp(turn, min(1.0, delta * 12.0))
	hero.transform = Transform3D(Basis(turn).scaled(Vector3.ONE * 0.5), at)
	hero.animate(delta, speed)

	# camera: behind the shoulder, or through the eyes when zoomed right in
	var first = ground_zoom < 1.0
	hero.visible = not first
	var eye = at + up * 0.95
	var look = (heading * cos(look_pitch) - up * sin(look_pitch)).normalized()
	var from = eye
	if not first:
		# come closer rather than clip through a wall behind you
		for step in range(1, 13):
			var point = eye - look * (ground_zoom * step / 12.0)
			var d = point.normalized()
			if point.length() - R - max(height(d), 0.0) < 2.2 and buildings.any(func(b): return b.kind != "farm" and b.kind != "fire" and b.dir.angle_to(d) * R < 0.95):
				break
			from = point
	if from.length() < R + max(height(from.normalized()), 0.0) + 0.35:
		from = from.normalized() * (R + max(height(from.normalized()), 0.0) + 0.35)
	camera.position = from
	camera.look_at(eye + look * 6.0, up)
	camera.fov = 70.0
	# daylight from the side of wherever you stand
	sun.look_at_from_position(Vector3.ZERO, -(up + right * 0.7 + heading * 0.3).normalized(), up)
	var high = clamp(hero_height / 25.0, 0.0, 1.0)
	environment.background_color = Color("6db8ff").lerp(Color("0b1640"), high)

func ground_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			touches[e.index] = e.position
			tap_start[e.index] = [e.position, clock, touches.size() == 1]
			if move_id == -1 and e.position.x < root_ui.size.x * 0.45:
				move_id = e.index
				move_origin = e.position
				stick.active = true
				stick.origin = e.position
		else:
			var start = tap_start.get(e.index)
			touches.erase(e.index)
			tap_start.erase(e.index)
			if e.index == move_id:
				move_id = -1
				move = Vector2.ZERO
				stick.active = false
				stick.value = Vector2.ZERO
			if start != null and start[0].distance_to(e.position) < 18.0 and clock - start[1] < 0.4:
				if tool != "":
					use_power(e.position)
				elif not panel.visible:
					inspect(e.position)
	elif e is InputEventScreenDrag:
		var before = touches.duplicate()
		touches[e.index] = e.position
		if e.index == move_id:
			move = ((e.position - move_origin) / 80.0).limit_length(1.0)
			stick.value = move
		elif move_id == -1 and touches.size() == 2:
			var k = touches.keys()
			var old = before[k[0]].distance_to(before[k[1]])
			var now = touches[k[0]].distance_to(touches[k[1]])
			if now > 1.0:
				ground_zoom = clamp(max(ground_zoom, 0.8) * old / now, 0.8, 10.0)
		else:
			heading = heading.rotated(hero_dir, -e.relative.x * 0.006)
			look_pitch = clamp(look_pitch + e.relative.y * 0.004, -0.6, 1.2)

# ---------- input and loop ----------
func orbit(delta: float) -> void:
	if not followed.is_empty():
		yaw = lerp_angle(yaw, atan2(followed.dir.x, followed.dir.z), min(1.0, delta * 4.0))
		pitch = lerp(pitch, asin(clamp(followed.dir.y, -1.0, 1.0)), min(1.0, delta * 4.0))
	var d = Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	camera.position = camera.position.lerp(d * distance, min(1.0, delta * 10.0))
	# tilt towards the horizon when close to the ground
	var near = clamp((R + 45.0 - distance) / 37.0, 0.0, 1.0)
	var north = Vector3(-sin(yaw) * sin(pitch), cos(pitch), -cos(yaw) * sin(pitch))
	camera.look_at(north * near * 9.0 + d * R * near, north)
	# the sun follows the view from the side, so the visible face has day and dusk
	sun.look_at_from_position(Vector3.ZERO, -d.rotated(Vector3.UP, 0.7 + sin(clock * 0.03) * 0.6), Vector3.UP)

func _unhandled_input(e: InputEvent) -> void:
	if inside:
		ground_input(e)
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			touches[e.index] = e.position
			tap_start[e.index] = [e.position, clock, touches.size() == 1]
		else:
			var start = tap_start.get(e.index)
			touches.erase(e.index)
			tap_start.erase(e.index)
			if start != null and start[2] and start[0].distance_to(e.position) < 18.0 and clock - start[1] < 0.5:
				if tool != "":
					use_power(e.position)
				elif not panel.visible:
					inspect(e.position)
	elif e is InputEventScreenDrag:
		var before = touches.duplicate()
		touches[e.index] = e.position
		if e.relative.length() > 3.0:
			followed = {}
		if touches.size() == 1:
			var turn = 0.006 * (distance - R) / 58.0
			yaw -= e.relative.x * turn
			pitch = clamp(pitch + e.relative.y * turn, -1.45, 1.45)
		elif touches.size() == 2:
			var k = touches.keys()
			var old = before[k[0]].distance_to(before[k[1]])
			var now = touches[k[0]].distance_to(touches[k[1]])
			if now > 1.0:
				distance = clamp(R + (distance - R) * old / now, R + 8.0, R + 110.0)
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = max(R + 8.0, distance - 4.0)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = min(R + 110.0, distance + 4.0)

func _process(delta: float) -> void:
	delta = min(delta, 0.1)
	clock += delta
	if time_speed > 0.0:
		var total = delta * time_speed
		while total > 0.0:
			simulate(min(total, 0.2))
			total -= 0.2
	if resources_dirty:
		refresh_resources()
	clouds.rotate_y(delta * 0.02)
	if inside:
		walk(delta)
		stick.queue_redraw()
	else:
		orbit(delta)
	if message_time > 0.0:
		message_time -= delta
		message.visible = message_time > 0.0
	prayer_button.visible = prayer != "" and tool == "" and not panel.visible and not inside
	enter_button.visible = tool == "" and not panel.visible
	fly_bar.visible = inside and tool == "" and not panel.visible
	if prayer != "":
		prayer_button.text = "%s  (tap to answer)" % PRAYERS[prayer]
	stats.text = "%s\nPeople %d / %d   Villages %d\nFood %d   Wood %d   Stone %d\nKnowledge %d   Happy %d%%" % [AGES[age], people.size(), min(room(), MAX_PEOPLE), villages.size(), food, wood, stone, knowledge, happiness]
	note_timer += delta
	if note_timer > 10.0:
		note_timer = 0.0
		Guard.note("playing, %d people, %d buildings" % [people.size(), buildings.size()])

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if tool != "":
			end_tool()
		elif panel.visible:
			panel.visible = false
		elif inside:
			toggle_inside()
		elif Guard.confirm_exit():
			save_game()
			Guard.clean_exit()
			get_tree().quit()
		else:
			show_message("Press back again to exit.", 2.0)
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		save_game()
		Guard.clean_exit()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		Guard.note("resumed")
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		Guard.clean_exit()

# ---------- saving ----------
func pack(list: Array) -> Array:
	return list.map(func(i): return [i.get("kind", ""), i.dir.x, i.dir.y, i.dir.z, i.get("amount", 0.0)])

func save_game() -> void:
	if planet_seed == 0 and people.is_empty() and resources.is_empty():
		return
	var file = FileAccess.open(SAVE, FileAccess.WRITE)
	if file == null:
		push_warning("Could not save: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify({"seed": planet_seed, "edits": edits, "food": food, "wood": wood, "stone": stone, "knowledge": knowledge, "age": age,
		"capital": [capital.x, capital.y, capital.z], "people": pack(people), "buildings": pack(buildings), "resources": pack(resources), "animals": pack(animals),
		"techs": techs, "auto": auto_research, "disasters": disasters, "happiness": happiness,
		"villages": villages.map(func(v): return [v.x, v.y, v.z]), "folk": people.map(func(p): return [p.name, p.years, p.home])}))

func load_data() -> Dictionary:
	if not FileAccess.file_exists(SAVE):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if parsed is Dictionary:
		return parsed
	push_warning("Planet save is unreadable, starting a new world.")
	return {}

func restore(s: Dictionary) -> void:
	food = s.get("food", food)
	wood = s.get("wood", wood)
	stone = s.get("stone", stone)
	knowledge = s.get("knowledge", 0.0)
	age = clampi(int(s.get("age", 0)), 0, AGES.size() - 1)
	var c = s.get("capital", [0, 0, 0])
	capital = Vector3(c[0], c[1], c[2])
	for v in s.get("villages", [c] if capital != Vector3.ZERO else []):
		villages.append(Vector3(v[0], v[1], v[2]).normalized())
	auto_research = s.get("auto", true)
	disasters = s.get("disasters", true)
	happiness = s.get("happiness", 70.0)
	techs = s.get("techs", []).filter(func(t): return TECHS.has(t))
	for id in TECHS:
		if TECHS[id][0] < age and id not in techs:
			techs.append(id)
	for r in s.get("resources", []):
		add_resource(r[0], Vector3(r[1], r[2], r[3]).normalized(), r[4])
	for a in s.get("animals", []):
		add_animal(Vector3(a[1], a[2], a[3]).normalized())
	for b in s.get("buildings", []):
		add_building(b[0], Vector3(b[1], b[2], b[3]).normalized())
	var folk = s.get("folk", [])
	var saved_people = s.get("people", [])
	for i in saved_people.size():
		var p = saved_people[i]
		var info = folk[i] if i < folk.size() else ["", 18.0, 0]
		var spot = Vector3(p[1], p[2], p[3]).normalized()
		# someone saved while wading comes back at their village
		if height(spot) < 0.15 and not villages.is_empty():
			spot = villages[clampi(int(info[2]), 0, villages.size() - 1)]
		add_person(spot, int(info[2]), info[0], info[1])

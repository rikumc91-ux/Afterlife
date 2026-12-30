# God World: a whole planet. You create people; they gather, build and advance through five ages.
extends Node3D

const Kit = preload("res://scripts/kit.gd")
const Hud = preload("res://scripts/hud.gd")
const Sfx = preload("res://scripts/sfx.gd")

const SAVE = "user://planet.json"
const R = 30.0
const MAX_PEOPLE = 90
const MAX_BUILDINGS = 70
const STORE = 500.0
const AGES = ["Stone Age", "Farming Age", "Kingdom Age", "Industrial Age", "Future Age"]
const AGE_KNOWLEDGE = [0, 120, 400, 900, 1800]
const HOUSE_ROOM = [3, 4, 5, 7, 10]
const POWERS = {
	"human": "Tap land to create people", "forest": "Tap land to grow a forest", "animals": "Tap land to create animals",
	"rain": "Tap to rain life on the land", "bless": "Tap a village to bless it", "grab": "Tap a person, then tap where to put them",
	"raise": "Tap to raise land", "lower": "Tap to sink land", "lightning": "Tap to strike", "meteor": "Tap to drop a meteor", "volcano": "Tap to raise a volcano",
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
	build_ui()
	if saved.is_empty():
		seed_nature()
		show_message("In the beginning there was a planet. Press CREATE PEOPLE and tap the land.", 12.0)
	else:
		restore(saved)
		show_message("Welcome back, Creator.", 4.0)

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
	rebuild_terrain()
	for list in [resources, buildings, people, animals]:
		for item in list.duplicate():
			if item.dir.angle_to(d) < (radius + 1.0) / R:
				if height(item.dir) < 0.0 and list != people:
					item.node.queue_free()
					list.erase(item)
				else:
					place(item.node, item.dir)

func build_space() -> void:
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("03040d")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("6a7bb8")
	env.ambient_light_energy = 0.55
	env.glow_enabled = true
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
	clouds = Node3D.new()
	add_child(clouds)
	var rng = RandomNumberGenerator.new()
	rng.seed = 3
	for i in 22:
		var d = random_dir(rng)
		var group = Node3D.new()
		clouds.add_child(group)
		place(group, d, R + 7.5)
		for k in 5:
			var puff = Kit.ball(group, rng.randf_range(0.8, 1.7), Vector3(k * 1.1 - 2.2, rng.randf_range(-0.2, 0.3), rng.randf_range(-0.8, 0.8)), Color(1, 1, 1, 0.55))
			puff.scale.y = 0.45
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
	var n = Node3D.new()
	add_child(n)
	if kind == "tree":
		var green = [Color("1f6b32"), Color("2e8b3d"), Color("3fa34d")][randi() % 3]
		Kit.tube(n, 0.08, 0.12, 0.5, Vector3(0, 0.25, 0), Color("6d4c41"))
		Kit.tube(n, 0.0, 0.5, 0.9, Vector3(0, 0.85, 0), green)
		Kit.tube(n, 0.0, 0.36, 0.7, Vector3(0, 1.25, 0), green.lightened(0.12))
	elif kind == "bush":
		Kit.ball(n, 0.3, Vector3(0, 0.2, 0), Color("4caf50"))
		for i in 4:
			Kit.ball(n, 0.08, Vector3(cos(i * 1.6) * 0.24, 0.32, sin(i * 1.6) * 0.24), Color("e53935"), 0.4)
	else:
		Kit.ball(n, 0.38, Vector3(0, 0.18, 0), Color("8d8d93")).scale.y = 0.7
		Kit.ball(n, 0.2, Vector3(0.35, 0.1, 0.1), Color("6f6f76"))
	place(n, d)
	resources.append({"kind": kind, "dir": d, "node": n, "amount": amount})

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

func add_animal(d: Vector3) -> void:
	if height(d) < 0.25 or animals.size() >= 30:
		return
	var n = Node3D.new()
	add_child(n)
	Kit.box(n, Vector3(0.24, 0.26, 0.55), Vector3(0, 0.34, 0), Color("b07d4f"))
	Kit.box(n, Vector3(0.18, 0.2, 0.22), Vector3(0, 0.56, -0.32), Color("c99566"))
	for x in [-0.08, 0.08]:
		for z in [-0.18, 0.18]:
			Kit.box(n, Vector3(0.06, 0.25, 0.06), Vector3(x, 0.12, z), Color("5d4037"))
	place(n, d)
	animals.append({"dir": d, "node": n, "goal": near_dir(d, 4.0)})

func add_person(d: Vector3) -> bool:
	if people.size() >= MAX_PEOPLE or height(d) < 0.15:
		return false
	if capital == Vector3.ZERO:
		capital = d
		add_building("fire", d)
		show_message("Your people have arrived. Watch them gather and build.", 6.0)
	var n = Node3D.new()
	add_child(n)
	var cloth = Color.from_hsv(randf(), 0.65, 0.95)
	Kit.capsule(n, 0.13, 0.42, Vector3(0, 0.3, 0), cloth)
	Kit.ball(n, 0.15, Vector3(0, 0.62, 0), [Color("ffd7b5"), Color("c68642"), Color("8d5524")][randi() % 3])
	Kit.ball(n, 0.155, Vector3(0, 0.68, 0.03), Color("3e2723")).scale.y = 0.7
	for x in [-0.05, 0.05]:
		Kit.ball(n, 0.025, Vector3(x, 0.63, -0.14), Color("101018"))
	place(n, d)
	people.append({"dir": d, "node": n, "job": "idle", "target": d, "res": null, "wait": randf(), "hop": randf() * TAU})
	return true

func add_building(kind: String, d: Vector3) -> void:
	var n = Node3D.new()
	add_child(n)
	var b = {"kind": kind, "dir": d, "node": n}
	buildings.append(b)
	dress_building(b)
	place(n, d)

func dress_building(b: Dictionary) -> void:
	var n: Node3D = b.node
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()
	match b.kind:
		"fire":
			Kit.tube(n, 0.5, 0.55, 0.12, Vector3(0, 0.06, 0), Color("616161"))
			Kit.tube(n, 0.0, 0.28, 0.7, Vector3(0, 0.45, 0), Color("ff6d00"), 3.0)
			if age >= 2:
				Kit.box(n, Vector3(1.6, 1.4, 1.6), Vector3(0, 0.7, 1.6), Color("eceff1"))
				Kit.tube(n, 0.0, 1.25, 1.1, Vector3(0, 1.95, 1.6), Color("ffd54f"), 0.4)
		"farm":
			Kit.box(n, Vector3(1.8, 0.1, 1.8), Vector3(0, 0.02, 0), Color("795548"))
			for x in 4:
				for z in 4:
					Kit.box(n, Vector3(0.14, 0.3, 0.3), Vector3(x * 0.42 - 0.63, 0.2, z * 0.42 - 0.63), Color("c0ca33"))
		"house":
			match age:
				0:
					Kit.tube(n, 0.0, 0.7, 1.0, Vector3(0, 0.5, 0), Color("c8a27a"))
				1:
					Kit.box(n, Vector3(1.0, 0.7, 0.9), Vector3(0, 0.35, 0), Color("bcaaa4"))
					Kit.tube(n, 0.0, 0.85, 0.6, Vector3(0, 1.0, 0), Color("c9a227"))
				2:
					Kit.box(n, Vector3(1.1, 1.0, 1.0), Vector3(0, 0.5, 0), Color("fff3e0"))
					Kit.tube(n, 0.0, 0.95, 0.7, Vector3(0, 1.35, 0), Color("c62828"))
					Kit.box(n, Vector3(0.22, 0.25, 0.04), Vector3(0.28, 0.6, -0.52), Color("ffe082"), 1.6)
				3:
					Kit.box(n, Vector3(1.1, 1.5, 1.0), Vector3(0, 0.75, 0), Color("a1543f"))
					Kit.tube(n, 0.13, 0.16, 1.0, Vector3(0.35, 1.9, 0.2), Color("4e342e"))
					for y in [0.45, 1.05]:
						Kit.box(n, Vector3(0.8, 0.18, 1.04), Vector3(0, y, 0), Color("ffe082"), 1.4)
				4:
					var glow = Color("00e5ff") if int(b.dir.x * 1000) % 2 == 0 else Color("ff2bd6")
					var h = 2.0 + fmod(abs(b.dir.y * 97.0), 2.0)
					Kit.tube(n, 0.38, 0.55, h, Vector3(0, h / 2, 0), Color("cfd8dc"))
					for k in 3:
						Kit.ring(n, 0.45, 0.58, Vector3(0, h * (0.3 + k * 0.28), 0), glow, 2.0)
					Kit.ball(n, 0.3, Vector3(0, h + 0.2, 0), glow, 2.5)

func remove_from(list: Array, item: Dictionary) -> void:
	item.node.queue_free()
	list.erase(item)

# ---------- civilisation ----------
func room() -> int:
	return 4 + count("house") * HOUSE_ROOM[age]

func count(kind: String) -> int:
	return buildings.filter(func(b): return b.kind == kind).size()

func build_site(spread: float):
	for attempt in 40:
		var d = near_dir(capital, spread + attempt * 0.3)
		if height(d) < 0.3 or height(d) > 3.0:
			continue
		if buildings.all(func(b): return b.dir.angle_to(d) > 1.9 / R):
			return d
	return null

func choose_job(p: Dictionary) -> void:
	p.res = null
	if capital == Vector3.ZERO:
		return
	var need_house = people.size() + 3 >= room() and buildings.size() < MAX_BUILDINGS
	var need_farm = age >= 1 and count("farm") < 2 + people.size() / 8 and buildings.size() < MAX_BUILDINGS
	if (need_house and wood >= 12.0) or (need_farm and wood >= 8.0):
		var kind = "house" if need_house and wood >= 12.0 else "farm"
		var site = build_site(3.0)
		if site != null and not people.any(func(o): return o.job.begins_with("build")):
			p.job = "build " + kind
			p.target = site
			return
	var want = "bush"
	if food > people.size() * 3.0 + 20.0:
		want = "tree" if wood <= stone * 1.5 + 30.0 else "rock"
		if wood >= STORE and stone >= STORE:
			want = "none"
	var best = null
	var best_score = 1e9
	for r in resources:
		if r.kind != want:
			continue
		var score = r.dir.angle_to(p.dir) + r.dir.angle_to(capital) + randf() * 0.15
		if score < best_score:
			best_score = score
			best = r
	if best == null:
		p.job = "idle"
		p.target = near_dir(capital, 6.0)
	else:
		p.job = "gather"
		p.res = best
		p.target = best.dir

func arrive(p: Dictionary) -> void:
	if p.job.begins_with("build"):
		var kind = p.job.get_slice(" ", 1)
		var cost = 12.0 if kind == "house" else 8.0
		if wood >= cost and height(p.target) > 0.2 and buildings.all(func(b): return b.dir.angle_to(p.target) > 1.7 / R):
			wood -= cost
			add_building(kind, p.target)
			knowledge += 8.0
			burst(surface(p.target), Color("ffe082"), 20, 3.0)
	elif p.job == "gather" and p.res != null and p.res in resources:
		var gain = 4.0 + age * 2.0
		match p.res.kind:
			"bush":
				food += gain
			"tree":
				wood += gain
			"rock":
				stone += gain
		food = min(food, STORE)
		wood = min(wood, STORE)
		stone = min(stone, STORE)
		knowledge += 1.0
		p.res.amount -= 2.0
		if p.res.amount <= 0.0:
			var kind = p.res.kind
			var home = p.res.dir
			remove_from(resources, p.res)
			add_resource(kind, near_dir(home, 4.0))
	p.job = "idle"
	p.wait = 0.6

func step_towards(from: Vector3, to: Vector3, amount: float) -> Vector3:
	var angle = from.angle_to(to)
	if angle <= amount or angle < 0.001:
		return to
	return from.slerp(to, amount / angle).normalized()

func simulate(delta: float) -> void:
	food = min(food, STORE)
	wood = min(wood, STORE)
	stone = min(stone, STORE)
	for p in people:
		p.hop += delta * 12.0
		if p == carried:
			continue
		if p.wait > 0.0:
			p.wait -= delta
			continue
		if p.job == "idle":
			choose_job(p)
		var before = p.dir
		p.dir = step_towards(p.dir, p.target, (1.6 + age * 0.35) * delta / R)
		var p_at = surface(p.dir)
		var move = p_at - surface(before)
		var up = p.dir
		var facing = move - up * move.dot(up)
		var basis = upright(up)
		if facing.length() > 0.0001:
			var f = facing.normalized()
			basis = Basis(f.cross(up).normalized() * -1.0, up, -f)
			basis.x = up.cross(basis.z).normalized()
		p.node.transform = Transform3D(basis, p_at + up * abs(sin(p.hop)) * 0.08)
		if p.dir.angle_to(p.target) < 0.5 / R:
			arrive(p)
	for a in animals:
		a.dir = step_towards(a.dir, a.goal, 0.5 * delta / R)
		place(a.node, a.dir)
		if a.dir.angle_to(a.goal) < 0.01 or height(a.dir) < 0.2:
			a.goal = near_dir(a.dir, 5.0)
	if people.is_empty():
		return
	food = max(0.0, food + (count("farm") * 0.45 - people.size() * 0.04) * delta)
	knowledge += (people.size() * 0.05 + count("house") * 0.03) * delta
	birth_timer += delta
	if birth_timer > 5.0:
		birth_timer = 0.0
		if food >= 8.0 and people.size() >= 2 and people.size() < min(room(), MAX_PEOPLE):
			var d = near_dir(capital, 2.0)
			if add_person(d):
				food -= 6.0
				burst(surface(d), Color("ff80ab"), 16, 2.5)
	if age < AGES.size() - 1 and knowledge >= AGE_KNOWLEDGE[age + 1]:
		set_age(age + 1)

func set_age(value: int) -> void:
	age = clampi(value, 0, AGES.size() - 1)
	knowledge = max(knowledge, float(AGE_KNOWLEDGE[age]))
	for b in buildings:
		dress_building(b)
	sfx.play("win")
	if capital != Vector3.ZERO:
		burst(surface(capital) + capital * 2.0, Color("ffd54f"), 90, 8.0)
	show_message("Your people entered the %s!" % AGES[age], 6.0)
	save_game()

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
	p.amount = amount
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
	if d == null:
		return
	match tool:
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
			burst(surface(d), Color("80d8ff"), 50, 6.0)
		"meteor":
			meteor(d)
		"volcano":
			smite(d, 4.0)
			reshape(d, 4.5, 6.0)
			reshape(d, 1.2, -1.5)
			burst(surface(d) + d, Color("ff3d00"), 180, 11.0)
	sfx.play("boom" if tool in ["lightning", "volcano", "lower", "raise"] else "coin")
	if tool != "meteor":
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

	var right = VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	root_ui.add_child(right)
	pin(right, Control.PRESET_TOP_RIGHT, Rect2(-260, 16, 240, 0))
	button(right, "CREATE PEOPLE", func(): choose("human"))
	button(right, "God powers", powers_menu)
	button(right, "Time x1", func(): pass).pressed.connect(func():
		time_speed = {1.0: 3.0, 3.0: 8.0, 8.0: 0.0, 0.0: 1.0}[time_speed]
		right.get_child(2).text = "Paused" if time_speed == 0.0 else "Time x%d" % int(time_speed))
	button(right, "My village", go_home)
	button(right, "Menu", main_menu)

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
	panel_grid.columns = 4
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
	for e in [["People", "human"], ["Forest", "forest"], ["Animals", "animals"], ["Rain", "rain"], ["Bless", "bless"], ["Pick up", "grab"], ["Raise land", "raise"], ["Sink land", "lower"], ["Lightning", "lightning"], ["Meteor", "meteor"], ["Volcano", "volcano"]]:
		entries.append([e[0], func(): choose(e[1])])
	entries.append(["Next age", func():
		panel.visible = false
		if age < AGES.size() - 1:
			set_age(age + 1)
		else:
			show_message("They are already in the Future Age.", 3.0)])
	show_panel("God powers", entries)

func go_home() -> void:
	if capital == Vector3.ZERO:
		show_message("Create people first.", 3.0)
		return
	yaw = atan2(capital.x, capital.z)
	pitch = asin(clamp(capital.y, -1.0, 1.0))
	distance = R + 20.0

func main_menu() -> void:
	show_panel("God World", [["Neon City", func():
		save_game()
		get_tree().change_scene_to_file("res://main.tscn")], ["Sound on/off", func(): sfx.set_muted(not sfx.muted)], ["New planet", func():
		show_panel("Destroy this world and make another?", [["Yes, new planet", func():
			DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
			get_tree().reload_current_scene()]])]])

# ---------- input and loop ----------
func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			touches[e.index] = e.position
			tap_start[e.index] = [e.position, clock, touches.size() == 1]
		else:
			var start = tap_start.get(e.index)
			touches.erase(e.index)
			tap_start.erase(e.index)
			if tool != "" and start != null and start[2] and start[0].distance_to(e.position) < 18.0 and clock - start[1] < 0.5:
				use_power(e.position)
	elif e is InputEventScreenDrag:
		var before = touches.duplicate()
		touches[e.index] = e.position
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
	clock += delta
	if time_speed > 0.0:
		var total = delta * time_speed
		while total > 0.0:
			simulate(min(total, 0.1))
			total -= 0.1
	clouds.rotate_y(delta * 0.02)
	var d = Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	camera.position = camera.position.lerp(d * distance, min(1.0, delta * 10.0))
	# tilt towards the horizon when close to the ground
	var near = clamp((R + 45.0 - distance) / 37.0, 0.0, 1.0)
	var north = Vector3(-sin(yaw) * sin(pitch), cos(pitch), -cos(yaw) * sin(pitch))
	camera.look_at(north * near * 9.0 + d * R * near, north)
	# the sun follows the view from the side, so the visible face has day and dusk
	sun.look_at_from_position(Vector3.ZERO, -d.rotated(Vector3.UP, 0.7 + sin(clock * 0.03) * 0.6), Vector3.UP)
	if message_time > 0.0:
		message_time -= delta
		message.visible = message_time > 0.0
	stats.text = "%s\nPeople %d / %d\nFood %d   Wood %d   Stone %d\nKnowledge %d%s" % [AGES[age], people.size(), min(room(), MAX_PEOPLE), food, wood, stone, knowledge, " / %d" % AGE_KNOWLEDGE[age + 1] if age < AGES.size() - 1 else ""]

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if tool != "":
			end_tool()
		elif panel.visible:
			panel.visible = false
		else:
			save_game()
			get_tree().quit()
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		save_game()

# ---------- saving ----------
func pack(list: Array) -> Array:
	return list.map(func(i): return [i.get("kind", ""), i.dir.x, i.dir.y, i.dir.z, i.get("amount", 0.0)])

func save_game() -> void:
	var file = FileAccess.open(SAVE, FileAccess.WRITE)
	if file == null:
		push_warning("Could not save: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify({"seed": planet_seed, "edits": edits, "food": food, "wood": wood, "stone": stone, "knowledge": knowledge, "age": age,
		"capital": [capital.x, capital.y, capital.z], "people": pack(people), "buildings": pack(buildings), "resources": pack(resources), "animals": pack(animals)}))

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
	for r in s.get("resources", []):
		add_resource(r[0], Vector3(r[1], r[2], r[3]).normalized(), r[4])
	for a in s.get("animals", []):
		add_animal(Vector3(a[1], a[2], a[3]).normalized())
	for b in s.get("buildings", []):
		add_building(b[0], Vector3(b[1], b[2], b[3]).normalized())
	for p in s.get("people", []):
		add_person(Vector3(p[1], p[2], p[3]).normalized())

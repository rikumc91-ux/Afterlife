# The Creator's powers: creating, erasing and reshaping the world, weather, time and spectacles.
extends Node3D

const Kit = preload("res://scripts/kit.gd")
const Avatar = preload("res://scripts/avatar.gd")

const MAX_CREATIONS = 300
const CREATIONS = ["Tree", "Blossom", "Tower", "House", "Person", "Crowd", "Dog", "Car", "Lantern", "Crystal", "Fountain", "Rock", "Pyramid", "Portal", "Dragon", "Giant"]
const WEATHERS = ["Clear", "Rain", "Snow", "Fireflies", "Storm", "Petals"]

var world: Node3D
var sfx: Node
var creations := []
var folk := []
var fliers := []
var weather := "Clear"
var sky_fx: CPUParticles3D
var follow := Vector3.ZERO
var people_mode := "wander"
var time_flows := false
var storm_timer := 2.0
var clock := 0.0

# ---------- creating ----------
func create(kind: String, pos: Vector3, rot := 0.0, size := 1.0) -> bool:
	if kind not in CREATIONS or creations.size() >= MAX_CREATIONS:
		return false
	var n = Node3D.new()
	n.position = pos
	n.rotation.y = rot
	n.scale = Vector3.ONE * size
	add_child(n)
	var entry = {"kind": kind, "node": n, "rot": rot, "size": size, "home": pos, "phase": randf() * TAU}
	_build(entry)
	creations.append(entry)
	return true

func _person(parent: Node3D, offset: Vector3) -> void:
	var a = Avatar.new()
	a.position = offset
	parent.add_child(a)
	a.build({"body": randi() % 8, "legs": randi() % 8, "hair": randi() % 7, "style": randi() % 5, "skin": randi() % 5, "acc": [0, 0, 0, 1, 2, 3][randi() % 6]})
	folk.append({"node": a, "goal": Vector3.ZERO, "wait": 0.0})

func _build(entry: Dictionary) -> void:
	var n: Node3D = entry.node
	var neon = [Color("00e5ff"), Color("ff2bd6"), Color("ffd54f"), Color("76ff03"), Color("7c4dff")][randi() % 5]
	match entry.kind:
		"Tree", "Blossom":
			var leaf = Color("ec407a") if entry.kind == "Blossom" else Color("388e3c")
			Kit.tube(n, 0.18, 0.3, 2.2, Vector3(0, 1.1, 0), Color("5d4037"))
			for o in [[Vector3(0, 2.9, 0), 1.25], [Vector3(0.8, 2.6, 0.2), 0.8], [Vector3(-0.7, 2.7, -0.3), 0.85], [Vector3(0.1, 3.8, 0.1), 0.8]]:
				Kit.ball(n, o[1], o[0], leaf.lightened(randf() * 0.2))
			Kit.solid(n, Vector3(0.6, 2.2, 0.6), Vector3(0, 1.1, 0))
		"Tower":
			var h = randf_range(8, 20)
			Kit.box(n, Vector3(4, h, 4), Vector3(0, h / 2, 0), Color("2a2760"))
			for y in range(2, int(h), 2):
				Kit.box(n, Vector3(4.06, 0.5, 4.06), Vector3(0, y, 0), neon.darkened(0.2), 0.9)
			Kit.tube(n, 0.0, 2.6, 2.0, Vector3(0, h + 1.0, 0), neon, 0.7)
			Kit.solid(n, Vector3(4, h, 4), Vector3(0, h / 2, 0))
		"House":
			Kit.box(n, Vector3(3.6, 2.4, 3.2), Vector3(0, 1.2, 0), Color("ffe0b2"))
			var roof = Kit.tube(n, 0.0, 3.0, 1.6, Vector3(0, 3.2, 0), Color("c62828"))
			roof.rotation.y = PI / 4
			Kit.box(n, Vector3(0.8, 1.5, 0.06), Vector3(0, 0.75, 1.62), Color("5d4037"))
			for x in [-1.15, 1.15]:
				Kit.box(n, Vector3(0.7, 0.7, 0.06), Vector3(x, 1.4, 1.62), Color("fff59d"), 1.4)
			Kit.solid(n, Vector3(3.6, 2.4, 3.2), Vector3(0, 1.2, 0))
		"Person":
			_person(n, Vector3.ZERO)
		"Crowd":
			for i in 6:
				_person(n, Vector3(cos(i * TAU / 6) * 2.0, 0, sin(i * TAU / 6) * 2.0))
		"Giant":
			_person(n, Vector3.ZERO)
			n.scale *= 5.0
		"Dog":
			Kit.box(n, Vector3(0.45, 0.4, 0.9), Vector3(0, 0.55, 0), Color("c68642"))
			Kit.ball(n, 0.27, Vector3(0, 0.85, -0.55), Color("c68642"))
			Kit.ball(n, 0.07, Vector3(0, 0.82, -0.83), Color("212121"))
			for x in [-0.17, 0.17]:
				Kit.box(n, Vector3(0.1, 0.25, 0.08), Vector3(x, 1.1, -0.5), Color("8d5524"))
				for z in [-0.3, 0.3]:
					Kit.capsule(n, 0.07, 0.4, Vector3(x, 0.2, z), Color("8d5524"))
			Kit.capsule(n, 0.05, 0.45, Vector3(0, 0.85, 0.55), Color("8d5524")).rotation.x = 0.8
		"Car":
			Kit.box(n, Vector3(1.5, 0.5, 2.8), Vector3(0, 0.6, 0), neon)
			Kit.box(n, Vector3(1.3, 0.45, 1.4), Vector3(0, 1.05, 0.15), Color("263238"))
			for x in [-0.75, 0.75]:
				for z in [-0.9, 0.9]:
					Kit.tube(n, 0.34, 0.34, 0.25, Vector3(x, 0.34, z), Color("111111")).rotation.z = PI / 2
				Kit.ball(n, 0.12, Vector3(x * 0.6, 0.65, -1.42), Color("fffde7"), 3.0)
			Kit.solid(n, Vector3(1.5, 1.2, 2.8), Vector3(0, 0.7, 0))
		"Lantern":
			for i in 5:
				Kit.ball(n, 0.28, Vector3(randf_range(-1.5, 1.5), randf_range(2, 4.5), randf_range(-1.5, 1.5)), Color("ffab40"), 2.6)
		"Crystal":
			for i in 5:
				var h = randf_range(1.0, 3.2)
				var c = Kit.tube(n, 0.0, 0.4, h, Vector3(randf_range(-0.7, 0.7), h / 2, randf_range(-0.7, 0.7)), neon, 1.3)
				c.rotation = Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3))
		"Fountain":
			Kit.tube(n, 1.5, 1.7, 0.6, Vector3(0, 0.3, 0), Color("78909c"))
			Kit.tube(n, 1.3, 1.3, 0.05, Vector3(0, 0.62, 0), Color("00b8d4"), 0.9)
			var jet = _particles(80, Color("b3e5fc"), 0.07, Vector3(0, -9, 0), 1.2)
			jet.direction = Vector3.UP
			jet.spread = 18.0
			jet.initial_velocity_min = 4.5
			jet.initial_velocity_max = 6.0
			jet.position.y = 0.7
			n.add_child(jet)
			Kit.solid(n, Vector3(3, 0.6, 3), Vector3(0, 0.3, 0))
		"Rock":
			var r = Kit.ball(n, 1.2, Vector3(0, 0.6, 0), Color("6d6a75"))
			r.scale = Vector3(1.3, 0.8, 1.0)
			Kit.ball(n, 0.6, Vector3(1.3, 0.3, 0.4), Color("57545e"))
			Kit.solid(n, Vector3(2.6, 1.4, 2.0), Vector3(0, 0.7, 0))
		"Pyramid":
			for i in 8:
				var w = 8.0 - i
				Kit.box(n, Vector3(w, 0.6, w), Vector3(0, 0.3 + i * 0.6, 0), Color("d4a857").darkened(i % 2 * 0.1))
				Kit.solid(n, Vector3(w, 0.6, w), Vector3(0, 0.3 + i * 0.6, 0))
			Kit.ball(n, 0.35, Vector3(0, 5.5, 0), Color("fff176"), 3.0)
		"Portal":
			Kit.ring(n, 1.6, 2.0, Vector3(0, 2.2, 0), Color("7c4dff"), 2.5).rotation.x = PI / 2
			var swirl = _particles(120, Color("b388ff"), 0.08, Vector3.ZERO, 1.4)
			swirl.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			swirl.emission_sphere_radius = 1.5
			swirl.position.y = 2.2
			swirl.orbit_velocity_min = 0.3
			swirl.orbit_velocity_max = 0.6
			n.add_child(swirl)
		"Dragon":
			var segments = []
			for i in 14:
				var s = Node3D.new()
				n.add_child(s)
				Kit.ball(s, 0.9 - i * 0.05, Vector3.ZERO, Color("e53935") if i % 2 == 0 else Color("ffb300"), 0.25)
				if i == 0:
					for x in [-0.4, 0.4]:
						Kit.ball(s, 0.17, Vector3(x, 0.35, 0.65), Color("fff176"), 3.0)
						Kit.tube(s, 0.0, 0.2, 0.9, Vector3(x, 1.0, 0), Color("eceff1"))
				if i == 3:
					for x in [-1.0, 1.0]:
						Kit.box(s, Vector3(2.6, 0.08, 1.2), Vector3(x * 1.8, 0.3, 0), Color("b71c1c"))
				segments.append(s)
			entry["segments"] = segments

func remove(entry: Dictionary) -> void:
	for f in folk.duplicate():
		if entry.node.is_ancestor_of(f.node):
			folk.erase(f)
	creations.erase(entry)
	burst(entry.node.position + Vector3(0, 1.5, 0), Color("ffffff"), 40)
	entry.node.queue_free()

func clear_creations() -> void:
	for e in creations.duplicate():
		remove(e)

func serialise() -> Array:
	return creations.map(func(e): return [e.kind, e.home.x, e.home.y, e.home.z, e.rot, e.size])

# ---------- spectacles ----------
func _particles(amount: int, color: Color, radius: float, gravity: Vector3, life: float) -> CPUParticles3D:
	var p = CPUParticles3D.new()
	var m = SphereMesh.new()
	m.radius = radius
	m.height = radius * 2
	m.radial_segments = 5
	m.rings = 3
	m.material = Kit.mat(color, 2.0)
	p.mesh = m
	p.amount = amount
	p.lifetime = life
	p.gravity = gravity
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

func burst(pos: Vector3, color: Color, amount := 90, speed := 9.0) -> void:
	var p = _particles(amount, color, 0.13, Vector3(0, -6, 0), 1.6)
	p.position = pos
	p.one_shot = true
	p.explosiveness = 1.0
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	add_child(p)
	p.emitting = true
	get_tree().create_timer(2.2).timeout.connect(p.queue_free)

func fireworks(around: Vector3) -> void:
	for i in 14:
		var at = around + Vector3(randf_range(-16, 16), randf_range(9, 18), randf_range(-20, 4))
		burst(at, Color.from_hsv(randf(), 0.8, 1.0), 110, 11.0)
		sfx.play("boom")
		await get_tree().create_timer(0.28).timeout

func lightning(at: Vector3) -> void:
	var bolt = Node3D.new()
	add_child(bolt)
	var last = at
	for i in 12:
		var next = at + Vector3(randf_range(-1.2, 1.2), (i + 1) * 3.0, randf_range(-1.2, 1.2))
		var seg = Kit.box(bolt, Vector3(0.22, 0.22, last.distance_to(next)), (last + next) / 2, Color("e1f5fe"), 6.0)
		seg.look_at_from_position(seg.position, next, Vector3.RIGHT)
		last = next
	burst(at + Vector3(0, 0.3, 0), Color("80d8ff"), 60, 7.0)
	sfx.play("boom")
	var normal = world.env.ambient_light_energy
	world.env.ambient_light_energy = 3.0
	await get_tree().create_timer(0.12).timeout
	world.env.ambient_light_energy = normal
	bolt.queue_free()

func meteor(at: Vector3) -> void:
	var rock = Node3D.new()
	rock.position = at + Vector3(25, 45, -10)
	add_child(rock)
	Kit.ball(rock, 1.3, Vector3.ZERO, Color("ff6d00"), 3.0)
	var trail = _particles(70, Color("ffab40"), 0.3, Vector3.ZERO, 0.6)
	trail.local_coords = false
	rock.add_child(trail)
	var tween = create_tween()
	tween.tween_property(rock, "position", at, 1.3).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	await tween.finished
	burst(at + Vector3(0, 0.5, 0), Color("ff3d00"), 160, 16.0)
	burst(at + Vector3(0, 0.5, 0), Color("ffd54f"), 90, 10.0)
	sfx.play("boom")
	for f in folk:
		if f.node.global_position.distance_to(at) < 12.0:
			fliers.append({"node": f.node, "v": Vector3(randf_range(-4, 4), randf_range(9, 15), randf_range(-4, 4))})
	rock.queue_free()

# ---------- weather ----------
func set_weather(value: String) -> void:
	weather = value if value in WEATHERS else "Clear"
	if sky_fx:
		sky_fx.queue_free()
		sky_fx = null
	if weather == "Clear":
		return
	var look = {"Rain": [700, Color("90caf9"), 0.03, Vector3(0, -30, 0), 0.9], "Storm": [900, Color("90caf9"), 0.035, Vector3(3, -38, 0), 0.8], "Snow": [500, Color("ffffff"), 0.07, Vector3(0, -1.6, 0), 6.0], "Fireflies": [130, Color("eeff41"), 0.06, Vector3(0, 0.15, 0), 5.0], "Petals": [260, Color("ff80ab"), 0.09, Vector3(0.6, -1.2, 0), 7.0]}[weather]
	sky_fx = _particles(look[0], look[1], look[2], look[3], look[4])
	sky_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	sky_fx.emission_box_extents = Vector3(22, 3 if weather == "Fireflies" else 1, 22)
	sky_fx.local_coords = false
	sky_fx.preprocess = look[4]
	if weather == "Rain" or weather == "Storm":
		sky_fx.mesh.height = 0.7
	add_child(sky_fx)

# ---------- loop ----------
func _process(delta: float) -> void:
	clock += delta
	if time_flows:
		world.set_hour(world.hour + delta * 0.4)
	if sky_fx:
		sky_fx.position = follow + Vector3(0, 2.0 if weather == "Fireflies" else 14.0, 0)
	if weather == "Storm":
		storm_timer -= delta
		if storm_timer <= 0.0:
			storm_timer = randf_range(2.0, 5.0)
			lightning(follow + Vector3(randf_range(-25, 25), -follow.y, randf_range(-30, 5)))
	_move_people(delta)
	for f in fliers.duplicate():
		if not is_instance_valid(f.node):
			fliers.erase(f)
			continue
		f.v.y -= 18.0 * delta
		f.node.position += f.v * delta
		f.node.rotation.x += delta * 6.0
		if f.node.position.y <= 0.0:
			f.node.position.y = 0.0
			f.node.rotation.x = 0.0
			fliers.erase(f)
	for e in creations:
		if e.kind == "Dragon":
			for i in e.segments.size():
				var t = clock * 0.7 - i * 0.11 + e.phase
				var s = e.segments[i]
				s.position = Vector3(cos(t) * 11.0, 9.0 + sin(t * 3.0) * 1.5, sin(t) * 11.0)
				s.rotation.y = -t
		elif e.kind == "Lantern":
			e.node.position.y = e.home.y + sin(clock + e.phase) * 0.35

func _move_people(delta: float) -> void:
	for f in folk:
		var a = f.node
		if fliers.any(func(x): return x.node == a):
			continue
		var holder: Node3D = a.get_parent()
		a.dancing = people_mode == "dance"
		var speed = 0.0
		if people_mode == "wander" or people_mode == "follow":
			var goal: Vector3 = holder.to_local(Vector3(follow.x, holder.position.y, follow.z)) if people_mode == "follow" else f.goal
			var step = Vector3(goal.x - a.position.x, 0, goal.z - a.position.z)
			if step.length() > (2.0 if people_mode == "follow" else 0.3):
				speed = 3.2 if people_mode == "follow" else 1.3
				a.position += step.normalized() * speed * delta / holder.scale.x
				a.rotation.y = atan2(-step.x, -step.z)
			elif people_mode == "wander":
				f.wait -= delta
				if f.wait <= 0.0:
					f.wait = randf_range(0.5, 3.0)
					f.goal = a.position + Vector3(randf_range(-5, 5), 0, randf_range(-5, 5))
		a.animate(delta, speed)

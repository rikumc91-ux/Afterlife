extends Node3D

const SAVE = "user://save.json"
const HOME = Vector3(-14, 0, -12)
const COLORS = [Color("4fc3f7"), Color("ef5350"), Color("66bb6a"), Color("ffca28"), Color("ab47bc"), Color("eceff1")]
const HAIR = [Color("212121"), Color("6d4c41"), Color("fdd835"), Color("e91e63"), Color("00e5ff")]
const SHOP = {"Sofa": 0, "Table": 0, "Lamp": 20, "Plant": 15, "Bed": 40, "Holo TV": 80}

var data = {"body": 0, "legs": 4, "hair": 0, "style": 0, "credits": 30, "mission": 0, "shards": [], "items": [], "owned": ["Sofa", "Table"], "best": 0, "secret": false}
var player: CharacterBody3D
var model: Node3D
var cam_pivot: Node3D
var furniture = []
var held: Node3D = null
var shards = {}
var orbs = []
var game_time = 0.0
var score = 0
var move_id = -1
var look_id = -1
var move_origin = Vector2.ZERO
var stick = Vector2.ZERO
var info: Label
var toast: Label
var menu: VBoxContainer
var actions: HBoxContainer
var toast_time = 0.0

func _ready():
	load_game()
	build_world()
	build_player()
	build_ui()
	for entry in data.items:
		spawn_item(entry[0], Vector3(entry[1], 0, entry[2]), entry[3])
	say("Welcome to AFTERLIFE. Talk to Nova, the pink figure.")

# ---------- building blocks ----------
func mat(c: Color, glow := false) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = c
	if glow:
		m.emission_enabled = true
		m.emission = c
	return m

func box(parent: Node, size: Vector3, pos: Vector3, c: Color, solid := false, glow := false) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	var mesh = BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat(c, glow)
	mi.position = pos
	parent.add_child(mi)
	if solid:
		var body = StaticBody3D.new()
		var col = CollisionShape3D.new()
		var shape = BoxShape3D.new()
		shape.size = size
		col.shape = shape
		body.add_child(col)
		mi.add_child(body)
	return mi

func sign_text(text: String, pos: Vector3):
	var l = Label3D.new()
	l.text = text
	l.position = pos
	l.font_size = 96
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(l)

func person(c: Color, pos: Vector3, title: String):
	box(self, Vector3(0.7, 1.1, 0.4), pos + Vector3(0, 0.75, 0), c, true)
	box(self, Vector3(0.45, 0.45, 0.45), pos + Vector3(0, 1.55, 0), Color("ffccaa"))
	sign_text(title, pos + Vector3(0, 2.3, 0))

func build_world():
	var env = WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("141033")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("8890c0")
	add_child(env)
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	add_child(sun)
	box(self, Vector3(60, 1, 60), Vector3(0, -0.5, 0), Color("2b2d42"), true)
	for x in [-30, 30]:
		box(self, Vector3(1, 4, 60), Vector3(x, 2, 0), Color("00e5ff"), true)
	for z in [-30, 30]:
		box(self, Vector3(60, 4, 1), Vector3(0, 2, z), Color("00e5ff"), true)
	# towers with neon bands
	for p in [Vector3(-24, 0, 4), Vector3(-24, 0, 20), Vector3(24, 0, -22), Vector3(24, 0, -8), Vector3(0, 0, -25), Vector3(12, 0, -24)]:
		var h = 8.0 + fmod(abs(p.x + p.z), 9.0)
		box(self, Vector3(6, h, 6), p + Vector3(0, h / 2, 0), Color("3d3b6e"), true)
		box(self, Vector3(6.1, 0.3, 6.1), p + Vector3(0, h - 1, 0), Color("ff2bd6"), false, true)
	# apartment: open roof, door on the south side
	box(self, Vector3(10, 0.05, 10), HOME + Vector3(0, 0.03, 0), Color("8d6e63"))
	for w in [[Vector3(10, 2, 0.3), Vector3(0, 1, -5)], [Vector3(0.3, 2, 10), Vector3(-5, 1, 0)], [Vector3(0.3, 2, 10), Vector3(5, 1, 0)], [Vector3(3.5, 2, 0.3), Vector3(-3.25, 1, 5)], [Vector3(3.5, 2, 0.3), Vector3(3.25, 1, 5)]]:
		box(self, w[0], HOME + w[1], Color("b0bec5"), true)
	sign_text("YOUR APARTMENT", HOME + Vector3(0, 3, 5))
	# shop
	box(self, Vector3(6, 3, 4), Vector3(14, 1.5, -12), Color("00897b"), true)
	sign_text("SHOP", Vector3(14, 4, -10))
	# park
	box(self, Vector3(16, 0.05, 14), Vector3(-10, 0.03, 14), Color("2e7d32"))
	for p in [Vector3(-16, 0, 10), Vector3(-5, 0, 19), Vector3(-15, 0, 19), Vector3(-4, 0, 10)]:
		box(self, Vector3(0.4, 1.6, 0.4), p + Vector3(0, 0.8, 0), Color("5d4037"), true)
		box(self, Vector3(2, 2, 2), p + Vector3(0, 2.5, 0), Color("43a047"))
	# arcade
	box(self, Vector3(2, 2.4, 1), Vector3(14, 1.2, 12), Color("7e57c2"), true)
	box(self, Vector3(1.4, 0.9, 0.1), Vector3(14, 1.6, 11.45), Color("00e5ff"), false, true)
	sign_text("ARCADE", Vector3(14, 3.2, 12))
	person(Color("ff4081"), Vector3(3, 0, -4), "Nova")
	person(Color("ff9800"), Vector3(10, 0, -8), "Rex (shopkeeper)")
	person(Color("8bc34a"), Vector3(-9, 0, 13), "Ivy")
	if data.mission == 1:
		spawn_shards()

func spawn_shards():
	var spots = [Vector3(-16, 0.8, 17), Vector3(20, 0.8, 22), Vector3(20, 0.8, -15)]
	for i in 3:
		if i in data.shards.map(func(v): return int(v)):
			continue
		shards[i] = box(self, Vector3(0.5, 0.5, 0.5), spots[i], Color("00e5ff"), false, true)

# ---------- player ----------
func build_player():
	player = CharacterBody3D.new()
	var col = CollisionShape3D.new()
	var cap = CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	player.add_child(col)
	player.position = Vector3(0, 0.1, 2)
	add_child(player)
	dress()
	cam_pivot = Node3D.new()
	add_child(cam_pivot)
	var cam = Camera3D.new()
	cam.position = Vector3(0, 6, 8)
	cam.rotation_degrees.x = -32
	cam_pivot.add_child(cam)

func dress():
	if model:
		model.queue_free()
	model = Node3D.new()
	player.add_child(model)
	box(model, Vector3(0.7, 0.7, 0.4), Vector3(0, 1.05, 0), COLORS[int(data.body)])
	for x in [-0.18, 0.18]:
		box(model, Vector3(0.28, 0.7, 0.32), Vector3(x, 0.35, 0), COLORS[int(data.legs)].darkened(0.4))
		box(model, Vector3(0.08, 0.08, 0.05), Vector3(x * 0.6, 1.68, -0.24), Color.BLACK)
	box(model, Vector3(0.46, 0.46, 0.46), Vector3(0, 1.64, 0), Color("ffccaa"))
	var hair = HAIR[int(data.hair)]
	var style = int(data.style)
	box(model, Vector3(0.52, 0.16, 0.52), Vector3(0, 1.93, 0), hair)
	if style == 1:
		box(model, Vector3(0.52, 0.7, 0.14), Vector3(0, 1.6, 0.28), hair)
	elif style == 2:
		box(model, Vector3(0.12, 0.35, 0.5), Vector3(0, 2.15, 0), hair)

# ---------- UI ----------
func button(parent: Node, text: String, action: Callable):
	var b = Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(170, 64)
	b.add_theme_font_size_override("font_size", 24)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	parent.add_child(b)

func label(ui: Node, pos: Vector2) -> Label:
	var l = Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", 28)
	ui.add_child(l)
	return l

func build_ui():
	var ui = CanvasLayer.new()
	add_child(ui)
	info = label(ui, Vector2(24, 16))
	toast = label(ui, Vector2(24, 110))
	menu = VBoxContainer.new()
	menu.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	menu.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ui.add_child(menu)
	actions = HBoxContainer.new()
	actions.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	actions.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	actions.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ui.add_child(actions)
	button(actions, "Style", style_menu)
	button(actions, "Home", home_menu)
	button(actions, "Interact", interact)

func clear_menu():
	for c in menu.get_children():
		menu.remove_child(c)
		c.queue_free()

func say(text: String):
	toast.text = text
	toast_time = 5.0

func style_menu():
	clear_menu()
	for entry in [["Top colour", "body", COLORS.size()], ["Trouser colour", "legs", COLORS.size()], ["Hair colour", "hair", HAIR.size()], ["Hair style", "style", 3]]:
		button(menu, entry[0], func():
			data[entry[1]] = (int(data[entry[1]]) + 1) % entry[2]
			dress()
			save_game())
	button(menu, "Close", clear_menu)

func at_home(p: Vector3) -> bool:
	return abs(p.x - HOME.x) < 5 and abs(p.z - HOME.z) < 5

func home_menu():
	clear_menu()
	if not at_home(player.position):
		say("Go inside your apartment to decorate.")
		return
	for item in data.owned:
		button(menu, "Add " + item, func():
			if furniture.size() >= 20:
				say("The apartment is full.")
				return
			spawn_item(item, front(), 0.0)
			save_game())
	button(menu, "Move / Drop", func():
		held = null if held else nearest()
		save_game())
	button(menu, "Rotate", func():
		var n = held if held else nearest()
		if n:
			n.rotation.y += PI / 4
			save_game())
	button(menu, "Store", func():
		var n = held if held else nearest()
		if n:
			furniture.erase(n)
			n.queue_free()
			held = null
			save_game())
	button(menu, "Close", clear_menu)

func front() -> Vector3:
	var p = player.position - model.basis.z * 1.8
	return Vector3(clamp(p.x, HOME.x - 4, HOME.x + 4), 0, clamp(p.z, HOME.z - 4, HOME.z + 4))

func nearest() -> Node3D:
	var best: Node3D = null
	var d = 3.5
	for f in furniture:
		if f.position.distance_to(player.position) < d:
			d = f.position.distance_to(player.position)
			best = f
	return best

func spawn_item(item: String, pos: Vector3, rot: float):
	var n = Node3D.new()
	n.set_meta("item", item)
	n.position = pos
	n.rotation.y = rot
	add_child(n)
	furniture.append(n)
	match item:
		"Sofa":
			box(n, Vector3(2, 0.5, 0.9), Vector3(0, 0.3, 0), Color("e53935"))
			box(n, Vector3(2, 0.7, 0.25), Vector3(0, 0.8, 0.35), Color("c62828"))
		"Table":
			box(n, Vector3(1.4, 0.12, 0.9), Vector3(0, 0.75, 0), Color("a1887f"))
			box(n, Vector3(0.2, 0.7, 0.2), Vector3(0, 0.35, 0), Color("5d4037"))
		"Lamp":
			box(n, Vector3(0.1, 1.5, 0.1), Vector3(0, 0.75, 0), Color("90a4ae"))
			box(n, Vector3(0.5, 0.4, 0.5), Vector3(0, 1.65, 0), Color("fff59d"), false, true)
		"Plant":
			box(n, Vector3(0.45, 0.45, 0.45), Vector3(0, 0.23, 0), Color("bf6f4a"))
			box(n, Vector3(0.7, 0.8, 0.7), Vector3(0, 0.85, 0), Color("4caf50"))
		"Bed":
			box(n, Vector3(1.4, 0.5, 2.2), Vector3(0, 0.25, 0), Color("5c6bc0"))
			box(n, Vector3(1.1, 0.2, 0.5), Vector3(0, 0.6, -0.75), Color("eceff1"))
		"Holo TV":
			box(n, Vector3(1.6, 0.9, 0.08), Vector3(0, 1.3, 0), Color("00e5ff"), false, true)
			box(n, Vector3(1, 0.4, 0.4), Vector3(0, 0.2, 0), Color("263238"))

func near(p: Vector3) -> bool:
	return Vector2(player.position.x - p.x, player.position.z - p.z).length() < 3.0

func interact():
	clear_menu()
	if near(Vector3(3, 0, -4)):
		if data.mission == 0:
			data.mission = 1
			spawn_shards()
			say("Nova: Find my 3 blue data shards around the city.")
		elif data.mission == 1 and data.shards.size() == 3:
			data.mission = 2
			data.credits += 100
			say("Nova: You found them all! +100 credits.")
		else:
			say("Nova: Keep looking." if data.mission == 1 else "Nova: I hear the north-west corner hides something.")
		save_game()
	elif near(Vector3(10, 0, -8)) or near(Vector3(14, 0, -10)):
		say("Rex: Take a look.")
		for item in SHOP:
			if item not in data.owned:
				button(menu, "%s (%d)" % [item, SHOP[item]], func(): buy(item))
		button(menu, "Close", clear_menu)
	elif near(Vector3(-9, 0, 13)):
		say("Ivy: The arcade pays 1 credit per orb. Be quick.")
	elif near(Vector3(14, 0, 11)):
		start_game()
	else:
		say("Nothing here. Walk closer to someone or something.")

func buy(item: String):
	if item in data.owned:
		return
	if data.credits < SHOP[item]:
		say("Not enough credits.")
		return
	data.credits -= SHOP[item]
	data.owned.append(item)
	say(item + " bought. Place it from Home in your apartment.")
	clear_menu()
	save_game()

func start_game():
	if game_time > 0:
		return
	game_time = 30.0
	score = 0
	for i in 6:
		orbs.append(box(self, Vector3(0.6, 0.6, 0.6), orb_spot(), Color("ffeb3b"), false, true))
	say("Orb Rush: collect as many as you can in 30 seconds!")

func orb_spot() -> Vector3:
	return Vector3(randf_range(3, 24), 0.8, randf_range(3, 24))

# ---------- input and loop ----------
func _unhandled_input(e):
	if e is InputEventScreenTouch:
		if e.pressed:
			if e.position.x < get_viewport().get_visible_rect().size.x / 2:
				move_id = e.index
				move_origin = e.position
			else:
				look_id = e.index
		else:
			if e.index == move_id:
				move_id = -1
				stick = Vector2.ZERO
			if e.index == look_id:
				look_id = -1
	elif e is InputEventScreenDrag:
		if e.index == move_id:
			stick = ((e.position - move_origin) / 90.0).limit_length(1.0)
		elif e.index == look_id:
			cam_pivot.rotation.y -= e.relative.x * 0.006

func _physics_process(delta):
	var v = stick
	v.x += float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	v.y += float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	v = v.limit_length(1.0)
	var dir = Vector3(v.x, 0, v.y).rotated(Vector3.UP, cam_pivot.rotation.y)
	player.velocity = Vector3(dir.x * 7, -5, dir.z * 7)
	player.move_and_slide()
	if dir.length() > 0.1:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-dir.x, -dir.z), 0.2)
	cam_pivot.position = cam_pivot.position.lerp(player.position, 0.15)
	if held:
		held.position = front()
	for i in shards.keys():
		shards[i].rotate_y(delta * 2)
		if near(shards[i].position):
			shards[i].queue_free()
			shards.erase(i)
			data.shards.append(i)
			say("Shard %d of 3 found." % data.shards.size())
			save_game()
	if not data.secret and near(Vector3(-27, 0, -27)):
		data.secret = true
		data.credits += 50
		say("Secret found: a forgotten cache. +50 credits.")
		save_game()
	if game_time > 0:
		game_time -= delta
		for o in orbs:
			if near(o.position):
				o.position = orb_spot()
				score += 1
		if game_time <= 0:
			for o in orbs:
				o.queue_free()
			orbs.clear()
			data.best = max(data.best, score)
			data.credits += score
			say("Time! Score %d, best %d." % [score, data.best])
			save_game()
	toast_time -= delta
	toast.visible = toast_time > 0
	var goal = ["Talk to Nova", "Shards %d/3, then return to Nova" % data.shards.size(), "Mission complete"][int(data.mission)]
	info.text = "Credits: %d\nGoal: %s" % [data.credits, goal]
	if game_time > 0:
		info.text += "\nOrbs: %d   Time: %d" % [score, ceil(game_time)]

# ---------- saving ----------
func save_game():
	data.items = furniture.map(func(f): return [f.get_meta("item"), f.position.x, f.position.z, f.rotation.y])
	var file = FileAccess.open(SAVE, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data))

func load_game():
	if not FileAccess.file_exists(SAVE):
		return
	var saved = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if saved is Dictionary:
		data.merge(saved, true)
		for k in ["credits", "mission", "best"]:
			data[k] = int(data[k])

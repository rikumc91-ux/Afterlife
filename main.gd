# AFTERLIFE: player, camera, NPCs, quests, shops, apartment, mini-games and saving.
extends Node3D

const Kit = preload("res://scripts/kit.gd")
const Avatar = preload("res://scripts/avatar.gd")
const World = preload("res://scripts/world.gd")
const Hud = preload("res://scripts/hud.gd")
const Sfx = preload("res://scripts/sfx.gd")
const God = preload("res://scripts/god.gd")
const Guard = preload("res://scripts/guard.gd")

const SAVE = "user://save.json"
const HOME = World.HOME
const MAX_FURNITURE = 30
const FURNITURE = {"Sofa": 0, "Table": 0, "Lamp": 20, "Plant": 15, "Bed": 40, "Holo TV": 80, "Aquarium": 90, "Arcade cab": 120, "Jukebox": 100, "Trophy": 150}
const OUTFIT_PRICES = [0, 40, 60, 120, 150, 300]

# id: display name, position, look, lines used when the NPC has no quest business
const PEOPLE = {
	"nova": ["Nova", Vector3(4, 0, -5), {"body": 4, "hair": 3, "style": 1, "acc": 1}, ["The city remembers everyone who walks it.", "Gold stars are hidden all over town. Find all ten."]],
	"rex": ["Rex", Vector3(12, 0, -13.5), {"body": 6, "hair": 1, "style": 2, "skin": 2}, ["Good furniture makes a good afterlife."]],
	"zed": ["Zed", Vector3(26, 0, -13.5), {"body": 7, "hair": 5, "style": 3, "acc": 2, "skin": 3}, ["Darling, you need accessories."]],
	"ivy": ["Ivy", Vector3(-19, 0, 19), {"body": 2, "hair": 1, "style": 4, "skin": 1}, ["The park glows brightest at midnight. Lucky it is always midnight."]],
	"kai": ["Kai", Vector3(20, 0, 6), {"body": 1, "hair": 4, "style": 2, "acc": 4}, ["Think you're quick? Prove it."]],
	"dj": ["DJ Pulse", Vector3(27.2, 1.0, 29.5), {"body": 3, "hair": 6, "style": 4, "acc": 2, "skin": 4}, ["Feel that bass?"]],
}
const CHATTER = ["Creator! You made all this.", "Have you tried the Pulse Club?", "I swear the fountain talks.", "Nova knows more than she says.", "The corners of the city hold old beacons.", "Rex just restocked the aquariums.", "Kai has never lost a race. Allegedly.", "I came for a day. That was a century ago."]
const STAR_SPOTS = [Vector3(-30, 0, 30), Vector3(-40, 0, -25), Vector3(-18, 0, -25), Vector3(3, 0, -40), Vector3(31, 0, -38), Vector3(41, 0, 3), Vector3(33, 0, 33), Vector3(3, 0, 40), Vector3(-41, 0, 8), Vector3(19, 0, -22)]
const SHARD_SPOTS = [Vector3(-28, 0, 24), Vector3(32, 0, 38), Vector3(31, 0, -26)]
const FLOWER_SPOTS = [Vector3(-31, 0, 14), Vector3(-11, 0, 12), Vector3(-12, 0, 31), Vector3(-32, 0, 35), Vector3(-25, 0, 27)]
const RACE_POINTS = [Vector3(24, 0, 2), Vector3(38, 0, 2), Vector3(38, 0, -11), Vector3(2, 0, -11), Vector3(2, 0, -24), Vector3(-30, 0, -2), Vector3(-6, 0, 24), Vector3(2, 0, 12), Vector3(20, 0, 6)]

var data := {"name": "", "body": 0, "legs": 4, "hair": 0, "style": 0, "skin": 0, "acc": 0, "credits": 30, "mission": 0, "shards": [], "flowers": [], "beacons": [], "stars": [], "items": [], "owned": ["Sofa", "Table"], "outfits": [0], "best": 0, "best_race": 0.0, "best_beat": 0, "secret": false, "muted": false, "creations": [], "erased": [], "hour": 0.0, "weather": "Clear", "flows": false}

var world: Node3D
var hud: CanvasLayer
var sfx: Node
var player: CharacterBody3D
var model: Node3D
var yaw_node: Node3D
var arm: SpringArm3D
var camera: Camera3D
var marker: Node3D
var npcs := {}
var walkers := []
var furniture := []
var held: Node3D
var pickups := []
var playing := false
var clock := 0.0

var move_id := -1
var look_id := -1
var move_origin := Vector2.ZERO
var stick := Vector2.ZERO
var touches := {}
var zoom := 1.0
var vertical := 0.0
var want_jump := false

var game := ""
var game_time := 0.0
var score := 0
var orbs := []
var gate: Node3D
var gate_index := 0
var beat_seq := []
var beat_pos := 0
var beat_showing := false
var beat_round := 0
var beat_buttons := []

var god: Node3D
var tool := ""
var carried: Dictionary = {}
var flying := false
var sky_view := false
var sky_focus := Vector3.ZERO
var rise := false
var sink := false
var super_speed := false
var moon_gravity := false
var giant := 1.0
var tap_start := {}

# ---------- setup ----------
func _ready() -> void:
	load_game()
	get_tree().set_quit_on_go_back(false)
	Guard.note("opened the city")
	world = World.new()
	add_child(world)
	if not Guard.high_quality():
		world.sun.shadow_enabled = false
		world.env.glow_enabled = false
	sfx = Sfx.new()
	add_child(sfx)
	sfx.set_muted(data.muted)
	hud = Hud.new()
	add_child(hud)
	hud.act.connect(interact)
	hud.jump.connect(func(): want_jump = true)
	hud.open_style.connect(style_menu)
	hud.open_home.connect(home_menu)
	hud.open_journal.connect(journal)
	hud.toggle_sound.connect(func():
		data.muted = not data.muted
		sfx.set_muted(data.muted)
		hud.say("Sound off" if data.muted else "Sound on", 2.0)
		save_game())
	hud.started.connect(begin)
	god = God.new()
	god.world = world
	god.sfx = sfx
	add_child(god)
	for c in data.creations:
		if c is Array and c.size() >= 6:
			god.create(str(c[0]), Vector3(c[1], c[2], c[3]), c[4], c[5])
	for id in data.erased:
		world.erase(str(id))
	world.set_hour(data.hour)
	god.set_weather(data.weather)
	god.time_flows = data.flows
	hud.open_god.connect(god_menu)
	hud.tool_done.connect(end_tool)
	hud.ascend.connect(func(on): rise = on)
	hud.descend.connect(func(on): sink = on)
	build_player()
	build_people()
	for entry in data.items:
		if entry is Array and entry.size() >= 4 and FURNITURE.has(entry[0]):
			spawn_item(entry[0], Vector3(entry[1], 0, entry[2]), entry[3])
	for i in data.beacons:
		world.light_beacon(int(i))
	spawn_pickups()
	marker = Node3D.new()
	add_child(marker)
	Kit.tube(marker, 0.35, 0.0, 0.6, Vector3.ZERO, Color("ffd54f"), 2.0)
	setup_minimap()
	refresh_hud()
	hud.show_title(data.name, data.name != "")

func begin(player_name: String) -> void:
	data.name = player_name
	playing = true
	sfx.play("win")
	hud.say("Welcome, Creator %s. This world is yours. Press GOD to shape it." % player_name, 6.0)
	save_game()

func build_player() -> void:
	player = CharacterBody3D.new()
	var col = CollisionShape3D.new()
	var cap = CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	player.add_child(col)
	player.position = Vector3(0, 0.1, 8)
	add_child(player)
	model = Avatar.new()
	player.add_child(model)
	model.build(data)
	yaw_node = Node3D.new()
	yaw_node.position = player.position
	add_child(yaw_node)
	arm = SpringArm3D.new()
	arm.position.y = 1.6
	arm.rotation.x = -0.42
	arm.spring_length = 8.5
	arm.margin = 0.3
	arm.add_excluded_object(player.get_rid())
	yaw_node.add_child(arm)
	camera = Camera3D.new()
	camera.fov = 65.0
	camera.far = 420.0
	arm.add_child(camera)

func build_people() -> void:
	for id in PEOPLE:
		var p = PEOPLE[id]
		var a = Avatar.new()
		a.position = p[1]
		a.rotation.y = PI
		add_child(a)
		a.build(p[2])
		Kit.text(a, p[0], Vector3(0, 2.75, 0), Color("ffd54f"), 56)
		if id != "dj":
			Kit.solid(self, Vector3(0.6, 1.8, 0.6), p[1] + Vector3(0, 0.9, 0))
		npcs[id] = a
	var rng = RandomNumberGenerator.new()
	rng.seed = 5
	for i in 10:
		var a = Avatar.new()
		add_child(a)
		a.build({"body": rng.randi() % 8, "legs": rng.randi() % 8, "hair": rng.randi() % 7, "style": rng.randi() % 5, "skin": rng.randi() % 5, "acc": [0, 0, 0, 1, 2][rng.randi() % 5]})
		var along_x = i % 2 == 0
		var lane = (4.9 if i % 4 < 2 else -4.9)
		walkers.append({"node": a, "x": along_x, "lane": lane, "t": rng.randf_range(-35, 35), "v": rng.randf_range(1.4, 2.6) * (1 if i % 3 else -1), "line": CHATTER[i % CHATTER.size()]})
	for i in 4:
		var a = Avatar.new()
		a.position = Vector3(25 + (i % 2) * 4.5, 0.1, 21.5 + (i / 2) * 4.0)
		add_child(a)
		a.build({"body": rng.randi() % 8, "hair": rng.randi() % 7, "style": rng.randi() % 5, "skin": rng.randi() % 5})
		a.dancing = true
		a.phase = i * 1.3
		walkers.append({"node": a, "x": false, "lane": 0.0, "t": 0.0, "v": 0.0, "line": "Dance with us!"})

func pickup(kind: String, id: int, pos: Vector3, color: Color) -> void:
	var n = Node3D.new()
	n.position = pos + Vector3(0, 0.9, 0)
	add_child(n)
	if kind == "flower":
		for i in 6:
			var a = TAU * i / 6.0
			Kit.ball(n, 0.17, Vector3(cos(a) * 0.25, 0, sin(a) * 0.25), color, 1.6)
		Kit.ball(n, 0.15, Vector3.ZERO, Color("fff176"), 2.0)
	elif kind == "star":
		for i in 3:
			var b = Kit.box(n, Vector3(0.7, 0.14, 0.14), Vector3.ZERO, color, 2.0)
			b.rotation.z = i * PI / 3
	else:
		var d = Kit.box(n, Vector3(0.45, 0.45, 0.45), Vector3.ZERO, color, 2.2)
		d.rotation = Vector3(0.6, 0, 0.6)
	pickups.append({"kind": kind, "id": id, "node": n})

func ids(key: String) -> Array:
	return data[key].map(func(v): return int(v))

func spawn_pickups() -> void:
	for p in pickups:
		p.node.queue_free()
	pickups.clear()
	for i in STAR_SPOTS.size():
		if i not in ids("stars"):
			pickup("star", i, STAR_SPOTS[i], Color("ffd54f"))
	if data.mission == 1:
		for i in SHARD_SPOTS.size():
			if i not in ids("shards"):
				pickup("shard", i, SHARD_SPOTS[i], Color("00e5ff"))
	if data.mission == 3:
		for i in FLOWER_SPOTS.size():
			if i not in ids("flowers"):
				pickup("flower", i, FLOWER_SPOTS[i], Color("ff4081"))

func setup_minimap() -> void:
	var spots = []
	for p in [[HOME, Color("ff2bd6")], [Vector3(12, 0, -15), Color("00bfa5")], [Vector3(26, 0, -15), Color("ff4081")], [Vector3(14.6, 0, 12), Color("ffca28")], [Vector3(27, 0, 24), Color("b388ff")], [Vector3(-22, 0, 22), Color("69f0ae")], [Vector3(24, 0, 5), Color("ff6d00")]]:
		spots.append([Vector2(p[0].x, p[0].z), p[1]])
	hud.minimap.spots = spots

# ---------- quests ----------
func objective() -> Array:
	match int(data.mission):
		0:
			return ["Talk to Nova by the fountain", PEOPLE.nova[1]]
		1:
			if data.shards.size() >= 3:
				return ["Return the shards to Nova", PEOPLE.nova[1]]
			return ["Find Nova's data shards %d/3" % data.shards.size(), next_pickup("shard")]
		2:
			return ["Visit Ivy in Neon Park", PEOPLE.ivy[1]]
		3:
			if data.flowers.size() >= 5:
				return ["Bring the glow flowers to Ivy", PEOPLE.ivy[1]]
			return ["Pick glow flowers %d/5" % data.flowers.size(), next_pickup("flower")]
		4:
			return ["Meet Kai at the race gate", PEOPLE.kai[1]]
		5:
			return ["Win Kai's hover race", PEOPLE.kai[1]]
		6:
			return ["See DJ Pulse at the club", PEOPLE.dj[1]]
		7:
			return ["Reach round 5 in Beat Match", PEOPLE.dj[1]]
		8:
			return ["Tell Nova what you have learned", PEOPLE.nova[1]]
		9:
			for i in world.beacons.size():
				if i not in ids("beacons"):
					return ["Light the corner beacons %d/4" % data.beacons.size(), world.beacons[i].pos]
			return ["Return to Nova", PEOPLE.nova[1]]
	return ["Keeper of the city. Stars found %d/10" % data.stars.size(), next_pickup("star")]

func next_pickup(kind: String):
	var best = null
	for p in pickups:
		if p.kind == kind and (best == null or p.node.position.distance_to(player.position) < best.distance_to(player.position)):
			best = p.node.position
	return best

func advance(reward: int, speaker: String, line: String) -> void:
	data.mission += 1
	data.credits += reward
	sfx.play("win" if reward > 0 else "talk")
	hud.show_panel(speaker, line + ("\n\n+%d credits" % reward if reward > 0 else ""), [])
	spawn_pickups()
	save_game()

func quest_talk(id: String) -> bool:
	var m = int(data.mission)
	if id == "nova":
		if m == 0:
			advance(0, "Nova", "New face! Good. Three data shards fell out of my memory and landed around the city. Bring them back and I will make it worth your while.")
		elif m == 1 and data.shards.size() >= 3:
			advance(100, "Nova", "That is me, all in one piece. Go and see Ivy in the park. She could use someone reliable.")
		elif m == 8:
			advance(0, "Nova", "Shards, flowers, speed and rhythm. You are ready. Four beacons stand in the corners of the city. Wake them all.")
		elif m == 9 and data.beacons.size() >= 4:
			advance(500, "Nova", "Look up. The whole city can see you now. You are its Keeper. The crown is yours, so wear it well.")
			if 5 not in ids("outfits"):
				data.outfits.append(5)
			data.acc = 5
			model.build(data)
			save_game()
		else:
			return false
		return true
	if id == "ivy":
		if m == 2:
			advance(0, "Ivy", "My glow flowers scattered in the last breeze. There are five of them. Please pick them before they fade.")
		elif m == 3 and data.flowers.size() >= 5:
			advance(120, "Ivy", "They are still warm. Thank you. Kai has been asking for a challenger, over at the race gate.")
		else:
			return false
		return true
	if id == "kai" and m == 4:
		advance(0, "Kai", "Nine gates, one clock. Finish before it runs out and I will admit you are fast. Press the button again to start.")
		return true
	if id == "dj" and m == 6:
		advance(0, "DJ Pulse", "Anyone can dance. Can you listen? Repeat my pattern up to round five.")
		return true
	return false

func journal() -> void:
	if not playing:
		return
	var goals = ["Nova's memory shards", "Ivy's glow flowers", "Kai's hover race", "DJ Pulse's beat", "Wake the four beacons"]
	var done = [2, 4, 6, 8, 10]
	var body = "Current: %s\n" % objective()[0]
	for i in goals.size():
		body += "\n%s  %s" % ["[done]" if data.mission >= done[i] else "[    ]", goals[i]]
	body += "\n\nStars %d/10    Orb Rush best %d    Beat round %d" % [data.stars.size(), data.best, data.best_beat]
	if data.best_race > 0.0:
		body += "    Race %.1fs" % data.best_race
	hud.show_panel("%s's journal" % data.name, body, [])

# ---------- interaction ----------
func flat_distance(p: Vector3) -> float:
	return Vector2(player.position.x - p.x, player.position.z - p.z).length()

func context() -> Array:
	for id in npcs:
		if flat_distance(npcs[id].position) < (4.0 if id == "dj" else 3.0):
			var verb = {"rex": "Shop", "zed": "Shop", "kai": "Race", "dj": "Beat Match"}.get(id, "Talk")
			return [verb, id]
	if flat_distance(Vector3(14.6, 0, 11)) < 4.0:
		return ["Orb Rush", "arcade"]
	for i in world.beacons.size():
		if data.mission == 9 and not world.beacons[i].lit and flat_distance(world.beacons[i].pos) < 3.5:
			return ["Wake", "beacon%d" % i]
	for w in walkers:
		if flat_distance(w.node.position) < 2.2:
			return ["Chat", w]
	if at_home(player.position):
		return ["Decorate", "home"]
	if at_floor():
		return ["Stop" if model.dancing else "Dance", "dance"]
	return ["Wave", "none"]

func at_floor() -> bool:
	return player.position.x > 23 and player.position.x < 32 and player.position.z > 19 and player.position.z < 28

func interact() -> void:
	if not playing or game == "orbs" or game == "race":
		return
	var c = context()
	sfx.play("click")
	if c[1] is Dictionary:
		hud.show_panel("Citizen", "Creator %s... %s" % [data.name, c[1].line], [])
		return
	var id: String = c[1]
	if npcs.has(id):
		npcs[id].rotation.y = atan2(npcs[id].position.x - player.position.x, npcs[id].position.z - player.position.z)
		if quest_talk(id):
			return
		match id:
			"rex":
				furniture_shop()
			"zed":
				boutique()
			"kai":
				start_race()
			"dj":
				start_beat()
			_:
				var lines = PEOPLE[id][3]
				hud.show_panel(PEOPLE[id][0], lines[randi() % lines.size()], [])
	elif id == "arcade":
		start_orbs()
	elif id.begins_with("beacon"):
		var i = int(id.substr(6))
		world.light_beacon(i)
		data.beacons.append(i)
		sfx.play("win")
		hud.say("Beacon %d of 4 is awake." % data.beacons.size())
		save_game()
	elif id == "home":
		home_menu()
	elif id == "dance":
		model.dancing = not model.dancing
	else:
		hud.say("Nothing to use here. Walk up to someone or follow the gold marker.", 2.5)

# ---------- shops and looks ----------
func furniture_shop() -> void:
	var entries = []
	for item in FURNITURE:
		if item not in data.owned:
			entries.append(["%s  %d" % [item, FURNITURE[item]], func(): buy_furniture(item), data.credits >= FURNITURE[item]])
	hud.show_panel("Rex's Homeware", "Credits: %d. Bought items can be placed any number of times." % data.credits if entries else "You own the whole catalogue.", entries)

func buy_furniture(item: String) -> void:
	if item in data.owned or data.credits < FURNITURE[item]:
		return
	data.credits -= FURNITURE[item]
	data.owned.append(item)
	sfx.play("coin")
	hud.say(item + " bought. Place it in your apartment.")
	save_game()
	furniture_shop()

func boutique() -> void:
	var entries = []
	for i in Avatar.ACCESSORIES.size():
		var have = i in ids("outfits")
		if i == 5 and not have:
			continue
		var label = Avatar.ACCESSORIES[i]
		if have:
			label += "  (on)" if int(data.acc) == i else "  (wear)"
		else:
			label += "  %d" % OUTFIT_PRICES[i]
		entries.append([label, func(): wear(i), have or data.credits >= OUTFIT_PRICES[i]])
	hud.show_panel("Zed's Boutique", "Credits: %d" % data.credits, entries)

func wear(i: int) -> void:
	if i not in ids("outfits"):
		if data.credits < OUTFIT_PRICES[i]:
			return
		data.credits -= OUTFIT_PRICES[i]
		data.outfits.append(i)
		sfx.play("coin")
	data.acc = i
	model.build(data)
	save_game()
	boutique()

func style_menu() -> void:
	if not playing:
		return
	var entries = []
	for e in [["Top colour", "body", Avatar.TOPS.size()], ["Trousers", "legs", Avatar.TOPS.size()], ["Skin tone", "skin", Avatar.SKINS.size()], ["Hair colour", "hair", Avatar.HAIRS.size()], ["Hair style", "style", Avatar.HAIR_STYLES]]:
		entries.append([e[0], func():
			data[e[1]] = (int(data[e[1]]) + 1) % e[2]
			model.build(data)
			sfx.play("click")
			save_game()])
	entries.append(["Surprise me", func():
		data.body = randi() % Avatar.TOPS.size()
		data.legs = randi() % Avatar.TOPS.size()
		data.hair = randi() % Avatar.HAIRS.size()
		data.style = randi() % Avatar.HAIR_STYLES
		model.build(data)
		sfx.play("coin")
		save_game()])
	model.rotation.y = yaw_node.rotation.y + PI
	hud.show_panel("Your look", "", entries, 4)

# ---------- apartment ----------
func at_home(p: Vector3) -> bool:
	return abs(p.x - HOME.x) < 5.5 and abs(p.z - HOME.z) < 5.5

func home_menu() -> void:
	if not playing:
		return
	if not at_home(player.position):
		hud.show_panel("Your apartment", "Decorating works inside your apartment.", [["Teleport home", func():
			cancel_game()
			player.position = HOME + Vector3(0, 0.1, 3)
			yaw_node.position = player.position
			hud.close_panel()
			home_menu()]])
		return
	var entries = []
	for item in data.owned:
		entries.append(["+ " + item, func():
			if furniture.size() >= MAX_FURNITURE:
				hud.say("The apartment is full.")
				return
			spawn_item(item, front(), model.rotation.y)
			sfx.play("click")
			save_game()])
	entries.append(["Drop" if held else "Move nearest", func():
		held = null if held else nearest()
		save_game()
		home_menu()])
	entries.append(["Rotate", func():
		var n = held if held else nearest()
		if n:
			n.rotation.y += PI / 4
			save_game()])
	entries.append(["Store", func():
		var n = held if held else nearest()
		if n:
			furniture.erase(n)
			n.queue_free()
			held = null
			save_game()])
	hud.show_panel("Decorate", "", entries, 4)

func front() -> Vector3:
	var p = player.position - model.basis.z * 1.8
	return Vector3(clamp(p.x, HOME.x - 4.6, HOME.x + 4.6), 0.08, clamp(p.z, HOME.z - 4.6, HOME.z + 4.6))

func nearest() -> Node3D:
	var best: Node3D = null
	var d = 3.5
	for f in furniture:
		var dist = flat_distance(f.position)
		if dist < d:
			d = dist
			best = f
	return best

func spawn_item(item: String, pos: Vector3, rot: float) -> void:
	var n = Node3D.new()
	n.set_meta("item", item)
	n.position = Vector3(pos.x, 0.08, pos.z)
	n.rotation.y = rot
	add_child(n)
	furniture.append(n)
	match item:
		"Sofa":
			Kit.box(n, Vector3(2.2, 0.45, 0.9), Vector3(0, 0.3, 0), Color("e53935"))
			Kit.box(n, Vector3(2.2, 0.75, 0.25), Vector3(0, 0.75, 0.4), Color("c62828"))
			for x in [-1.15, 1.15]:
				Kit.box(n, Vector3(0.25, 0.7, 0.95), Vector3(x, 0.45, 0), Color("b71c1c"))
		"Table":
			Kit.tube(n, 0.75, 0.75, 0.1, Vector3(0, 0.75, 0), Color("a1887f"))
			Kit.tube(n, 0.1, 0.35, 0.7, Vector3(0, 0.35, 0), Color("5d4037"))
		"Lamp":
			Kit.tube(n, 0.04, 0.2, 1.5, Vector3(0, 0.75, 0), Color("90a4ae"))
			Kit.tube(n, 0.2, 0.4, 0.45, Vector3(0, 1.65, 0), Color("fff59d"), 1.8)
		"Plant":
			Kit.tube(n, 0.3, 0.22, 0.45, Vector3(0, 0.23, 0), Color("bf6f4a"))
			Kit.ball(n, 0.42, Vector3(0, 0.8, 0), Color("43a047"))
			Kit.ball(n, 0.28, Vector3(0.15, 1.2, 0), Color("66bb6a"))
		"Bed":
			Kit.box(n, Vector3(1.6, 0.5, 2.3), Vector3(0, 0.25, 0), Color("5c6bc0"))
			Kit.box(n, Vector3(1.2, 0.2, 0.5), Vector3(0, 0.6, -0.8), Color("eceff1"))
			Kit.box(n, Vector3(1.7, 1.0, 0.15), Vector3(0, 0.6, -1.2), Color("283593"))
		"Holo TV":
			Kit.box(n, Vector3(1.9, 1.05, 0.05), Vector3(0, 1.4, 0), Color(0.0, 0.9, 1.0, 0.55))
			Kit.box(n, Vector3(1.2, 0.35, 0.45), Vector3(0, 0.18, 0), Color("263238"))
			Kit.box(n, Vector3(0.8, 0.05, 0.1), Vector3(0, 0.4, 0), Color("00e5ff"), 2.0)
		"Aquarium":
			Kit.box(n, Vector3(1.6, 0.5, 0.6), Vector3(0, 0.25, 0), Color("37474f"))
			Kit.box(n, Vector3(1.5, 0.8, 0.55), Vector3(0, 0.92, 0), Color(0.1, 0.6, 1.0, 0.35))
			for i in 4:
				Kit.ball(n, 0.09, Vector3(i * 0.32 - 0.48, 0.75 + (i % 3) * 0.15, 0), [Color("ff9100"), Color("ff4081")][i % 2], 1.4)
		"Arcade cab":
			Kit.box(n, Vector3(0.9, 1.8, 0.8), Vector3(0, 0.9, 0), Color("6a1b9a"))
			Kit.box(n, Vector3(0.7, 0.55, 0.05), Vector3(0, 1.3, -0.42), Color("00e5ff"), 1.4)
		"Jukebox":
			Kit.box(n, Vector3(1.1, 1.2, 0.7), Vector3(0, 0.6, 0), Color("4e342e"))
			Kit.ring(n, 0.38, 0.5, Vector3(0, 1.2, -0.3), Color("ff2bd6")).rotation.x = PI / 2
		"Trophy":
			Kit.box(n, Vector3(0.6, 0.7, 0.6), Vector3(0, 0.35, 0), Color("37474f"))
			Kit.tube(n, 0.32, 0.08, 0.5, Vector3(0, 1.0, 0), Color("ffd54f"), 0.7)

# ---------- mini-games ----------
func start_orbs() -> void:
	if game != "":
		return
	game = "orbs"
	game_time = 30.0
	score = 0
	for i in 8:
		orbs.append(Kit.ball(self, 0.4, orb_spot(), Color("ffeb3b"), 2.0))
	hud.close_panel()
	hud.say("Orb Rush! Grab as many as you can in 30 seconds.")

func orb_spot() -> Vector3:
	return Vector3(randf_range(6, 22), 0.9, randf_range(5, 17))

func start_race() -> void:
	if game != "":
		return
	game = "race"
	game_time = 45.0
	gate_index = 0
	player.position = Vector3(20, 0.1, 2)
	gate = Node3D.new()
	add_child(gate)
	Kit.ring(gate, 1.6, 1.95, Vector3(0, 1.8, 0), Color("ff6d00"), 2.2).rotation.x = PI / 2
	Kit.tube(gate, 0.25, 0.25, 12.0, Vector3(0, 9, 0), Color(1.0, 0.45, 0.0, 0.3))
	place_gate()
	hud.close_panel()
	hud.say("Go! Run through all nine rings.")

func place_gate() -> void:
	gate.position = RACE_POINTS[gate_index]
	var from = player.position if gate_index == 0 else RACE_POINTS[gate_index - 1]
	gate.rotation.y = atan2(gate.position.x - from.x, gate.position.z - from.z)

func cancel_game() -> void:
	for o in orbs:
		o.queue_free()
	orbs.clear()
	if gate:
		gate.queue_free()
		gate = null
	game = ""
	beat_showing = false

func finish_orbs() -> void:
	var total = score
	cancel_game()
	data.best = max(int(data.best), total)
	data.credits += total * 3
	sfx.play("win" if total > 0 else "lose")
	hud.show_panel("Time!", "You grabbed %d orbs and earned %d credits.\nBest: %d" % [total, total * 3, data.best], [["Play again", start_orbs]])
	save_game()

func finish_race(won: bool) -> void:
	var taken = 45.0 - game_time
	cancel_game()
	if not won:
		sfx.play("lose")
		hud.show_panel("Kai", "Too slow. Cut the corners tighter.", [["Try again", start_race]])
		return
	if data.best_race == 0.0 or taken < data.best_race:
		data.best_race = taken
	if data.mission == 5:
		advance(150, "Kai", "%.1f seconds. Fine. You are fast. DJ Pulse wants to see you at the club." % taken)
	else:
		data.credits += 25
		sfx.play("win")
		hud.show_panel("Finished", "%.1f seconds. Best %.1f. +25 credits." % [taken, data.best_race], [["Race again", start_race]])
	save_game()

func start_beat() -> void:
	if game != "":
		return
	game = "beat"
	beat_seq.clear()
	beat_round = 0
	var entries = []
	for i in 4:
		entries.append([["Kick", "Snare", "Synth", "Bass"][i], func(): beat_press(i)])
	hud.show_panel("Beat Match", "Listen...", entries, 4)
	beat_buttons = hud.panel_list.get_children()
	var colors = [Color("00838f"), Color("ad1457"), Color("ff8f00"), Color("5e35b1")]
	for i in 4:
		beat_buttons[i].add_theme_stylebox_override("normal", Hud.style(colors[i], Color.WHITE))
		beat_buttons[i].add_theme_stylebox_override("hover", Hud.style(colors[i], Color.WHITE))
		beat_buttons[i].add_theme_stylebox_override("pressed", Hud.style(colors[i].lightened(0.6), Color.WHITE))
	next_beat()

func next_beat() -> void:
	var token = beat_seq
	beat_showing = true
	beat_pos = 0
	beat_round += 1
	beat_seq.append(randi() % 4)
	hud.panel_body.text = "Round %d. Listen..." % beat_round
	await get_tree().create_timer(0.8).timeout
	for i in beat_seq.duplicate():
		if game != "beat" or not is_same(token, beat_seq):
			return
		sfx.play("pad%d" % i)
		if is_instance_valid(beat_buttons[i]):
			beat_buttons[i].modulate = Color(2.4, 2.4, 2.4)
		await get_tree().create_timer(0.38).timeout
		if is_instance_valid(beat_buttons[i]):
			beat_buttons[i].modulate = Color.WHITE
		await get_tree().create_timer(0.14).timeout
	if game == "beat":
		beat_showing = false
		hud.panel_body.text = "Round %d. Your turn." % beat_round

func beat_press(i: int) -> void:
	if game != "beat" or beat_showing or beat_pos >= beat_seq.size():
		return
	sfx.play("pad%d" % i)
	if beat_seq[beat_pos] != i:
		finish_beat()
		return
	beat_pos += 1
	if beat_pos == beat_seq.size():
		data.best_beat = max(int(data.best_beat), beat_round)
		if data.mission == 7 and beat_round >= 5:
			game = ""
			advance(150, "DJ Pulse", "You can hear it. Nova will want to know. Go.")
		else:
			next_beat()

func finish_beat() -> void:
	var reached = beat_round - 1
	game = ""
	beat_seq = []
	data.credits += reached * 5
	sfx.play("lose")
	hud.show_panel("Off beat", "You cleared %d rounds and earned %d credits." % [reached, reached * 5], [["Try again", start_beat]])
	save_game()

# ---------- the Creator ----------
func god_menu() -> void:
	if not playing:
		return
	cancel_game()
	hud.show_panel("Creator %s" % data.name, "Your world. What shall happen?", [
		["Create", create_menu], ["Time", time_menu], ["Weather", weather_menu], ["Powers", power_menu],
		["People", people_menu], ["Miracles", miracle_menu], ["Erase", func(): begin_tool("erase", "Tap anything to erase it")],
		["Move", func(): begin_tool("move", "Tap a creation, then tap where it goes")],
		["Undo", undo], ["Reset world", confirm_reset], ["God World", func():
			save_game()
			get_tree().change_scene_to_file("res://planet.tscn")],
		["Photo mode", func():
			hud.close_panel()
			hud.set_hidden(true)], ["Back to me", end_sky_view]], 4)

func create_menu() -> void:
	var entries = []
	for kind in God.CREATIONS:
		entries.append([kind, func(): begin_tool(kind, "Tap the ground to create: " + kind)])
	hud.show_panel("Create", "%d of %d creations" % [god.creations.size(), God.MAX_CREATIONS], entries, 5)

func time_menu() -> void:
	var entries = []
	for t in [["Sunrise", 6.0], ["Noon", 12.0], ["Sunset", 18.0], ["Midnight", 0.0]]:
		entries.append([t[0], func():
			world.set_hour(t[1])
			save_game()])
	entries.append(["Stop time" if god.time_flows else "Let time flow", func():
		god.time_flows = not god.time_flows
		save_game()
		time_menu()])
	entries.append(["Back", god_menu])
	hud.show_panel("Command the sun", "", entries, 4)

func weather_menu() -> void:
	var entries = []
	for w in God.WEATHERS:
		entries.append([w, func():
			god.set_weather(w)
			save_game()])
	entries.append(["Back", god_menu])
	hud.show_panel("Command the sky", "", entries, 4)

func power_menu() -> void:
	var entries = [
		["Fly: " + ("ON" if flying else "off"), func():
			flying = not flying
			vertical = 0.0
			power_menu()],
		["Sky view: " + ("ON" if sky_view else "off"), func():
			if sky_view:
				end_sky_view()
			else:
				sky_view = true
				sky_focus = Vector3(player.position.x, 0, player.position.z)
				arm.rotation.x = -0.95
				zoom = 3.0
			power_menu()],
		["Super speed: " + ("ON" if super_speed else "off"), func():
			super_speed = not super_speed
			power_menu()],
		["Moon jump: " + ("ON" if moon_gravity else "off"), func():
			moon_gravity = not moon_gravity
			power_menu()],
		["Grow", func(): resize(1.5)], ["Shrink", func(): resize(1.0 / 1.5)], ["Normal size", func(): resize(1.0 / giant)],
		["Back", god_menu]]
	hud.show_panel("Your powers", "", entries, 4)

func resize(factor: float) -> void:
	giant = clamp(giant * factor, 0.3, 8.0)
	player.scale = Vector3.ONE * giant
	god.burst(player.position + Vector3(0, giant, 0), Color("ffd54f"), 50)
	sfx.play("win")

func people_menu() -> void:
	var entries = []
	for m in [["Wander", "wander"], ["Follow me", "follow"], ["Dance!", "dance"], ["Freeze", "freeze"]]:
		entries.append([m[0], func():
			god.people_mode = m[1]
			hud.close_panel()])
	entries.append(["Back", god_menu])
	hud.show_panel("Command your people", "Applies to people you create.", entries, 4)

func miracle_menu() -> void:
	hud.show_panel("Miracles", "", [
		["Fireworks", func():
			hud.close_panel()
			god.fireworks(player.position)],
		["Lightning", func(): begin_tool("lightning", "Tap to strike")],
		["Meteor", func(): begin_tool("meteor", "Tap to call a meteor")],
		["Back", god_menu]], 4)

func confirm_reset() -> void:
	hud.show_panel("Reset the world?", "Removes everything you created and restores what you erased.", [["Yes, reset", func():
		god.clear_creations()
		world.restore_all()
		data.erased = []
		save_game()
		hud.close_panel()], ["Back", god_menu]])

func begin_tool(value: String, hint: String) -> void:
	tool = value
	carried = {}
	hud.close_panel()
	hud.tool_label.text = hint
	hud.tool_bar.visible = true

func end_tool() -> void:
	tool = ""
	carried = {}
	hud.tool_bar.visible = false

func end_sky_view() -> void:
	sky_view = false
	zoom = 1.0
	arm.rotation.x = -0.42
	hud.close_panel()

func undo() -> void:
	if god.creations.is_empty():
		hud.say("Nothing to undo.", 2.0)
		return
	god.remove(god.creations.back())
	save_game()

# The point in the world under a screen position, or null when the tap hits the sky.
func tapped_point(screen: Vector2):
	var from = camera.project_ray_origin(screen)
	var dir = camera.project_ray_normal(screen)
	var query = PhysicsRayQueryParameters3D.create(from, from + dir * 400.0, 1, [player.get_rid()])
	var hit = get_world_3d().direct_space_state.intersect_ray(query)
	if hit and hit.normal.y > 0.7:
		return hit.position
	return Plane(Vector3.UP, 0.0).intersects_ray(from, dir)

# The creation or city object drawn closest to the tap.
func pick(screen: Vector2) -> Dictionary:
	var best := {}
	var reach := 110.0
	var candidates = []
	for e in god.creations:
		candidates.append({"entry": e, "pos": e.node.global_position})
	if tool == "erase":
		for id in world.erasables:
			if world.erasables[id].visible:
				candidates.append({"city": id, "pos": world.erasables[id].global_position})
	for c in candidates:
		for height in [0.3, 2.0, 5.0]:
			var p = c.pos + Vector3(0, height, 0)
			if camera.is_position_behind(p):
				continue
			var d = camera.unproject_position(p).distance_to(screen)
			if d < reach:
				reach = d
				best = c
	return best

func use_tool(screen: Vector2) -> void:
	if tool == "erase":
		var found = pick(screen)
		if found.has("entry"):
			god.remove(found.entry)
		elif found.has("city"):
			god.burst(found.pos + Vector3(0, 3, 0), Color("b388ff"), 120)
			world.erase(found.city)
			data.erased.append(found.city)
		else:
			return
		sfx.play("boom")
		save_game()
		return
	if tool == "move" and carried.is_empty():
		var found = pick(screen)
		if found.has("entry"):
			carried = found.entry
			hud.tool_label.text = "Now tap where the %s goes" % carried.kind
			sfx.play("click")
		return
	var point = tapped_point(screen)
	if point == null:
		return
	match tool:
		"move":
			carried.home = point
			carried.node.position = point
			carried = {}
			hud.tool_label.text = "Tap a creation, then tap where it goes"
		"lightning":
			god.lightning(point)
		"meteor":
			god.meteor(point)
		_:
			if not god.create(tool, point, randf() * TAU):
				hud.say("The world is full. Erase something first.")
				return
			god.burst(point + Vector3(0, 1, 0), Color("ffd54f"), 45, 6.0)
	sfx.play("coin")
	save_game()

# ---------- input ----------
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if hud and not hud.root.visible:
			hud.set_hidden(false)
		elif tool != "":
			end_tool()
		elif hud and hud.panel.visible:
			hud.close_panel()
		else:
			if Guard.confirm_exit():
				save_game()
				Guard.clean_exit()
				get_tree().quit()
			else:
				hud.say("Press back again to exit.", 2.0)
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		save_game()
		Guard.clean_exit()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		Guard.note("resumed in the city")

func _unhandled_input(e: InputEvent) -> void:
	if not playing:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			if not hud.root.visible:
				hud.set_hidden(false)
				return
			tap_start[e.index] = [e.position, clock]
			touches[e.index] = e.position
			if move_id == -1 and e.position.x < get_viewport().get_visible_rect().size.x * 0.45:
				move_id = e.index
				move_origin = e.position
				hud.stick.active = true
				hud.stick.origin = e.position
			elif look_id == -1:
				look_id = e.index
		else:
			var start = tap_start.get(e.index)
			tap_start.erase(e.index)
			if tool != "" and start != null and start[0].distance_to(e.position) < 18.0 and clock - start[1] < 0.5:
				use_tool(e.position)
			touches.erase(e.index)
			if e.index == move_id:
				move_id = -1
				stick = Vector2.ZERO
				hud.stick.active = false
				hud.stick.value = Vector2.ZERO
			if e.index == look_id:
				look_id = -1
	elif e is InputEventScreenDrag:
		var before = touches.duplicate()
		touches[e.index] = e.position
		if e.index == move_id:
			stick = ((e.position - move_origin) / 80.0).limit_length(1.0)
			hud.stick.value = stick
		elif move_id == -1 and touches.size() == 2:
			var keys = touches.keys()
			var old = before[keys[0]].distance_to(before[keys[1]])
			var now = touches[keys[0]].distance_to(touches[keys[1]])
			if now > 1.0:
				zoom = clamp(zoom * old / now, 0.55, 5.0 if sky_view else 2.2)
		elif e.index == look_id:
			yaw_node.rotation.y -= e.relative.x * 0.006
			arm.rotation.x = clamp(arm.rotation.x - e.relative.y * 0.004, -1.4, 0.15)

# ---------- loop ----------
func _physics_process(delta: float) -> void:
	var v = stick
	v.x += float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	v.y += float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	if not playing:
		v = Vector2.ZERO
	v = v.limit_length(1.0)
	var speed = 11.0 if game == "race" else 7.5
	if super_speed:
		speed *= 2.5
	var dir = Vector3(v.x, 0, v.y).rotated(Vector3.UP, yaw_node.rotation.y)
	if sky_view:
		sky_focus += dir * 14.0 * zoom * delta
		sky_focus.x = clamp(sky_focus.x, -60.0, 60.0)
		sky_focus.z = clamp(sky_focus.z, -60.0, 60.0)
		dir = Vector3.ZERO
	if flying:
		var lift = float(rise or Input.is_physical_key_pressed(KEY_SPACE)) - float(sink)
		vertical = lift * 10.0
	elif player.is_on_floor():
		vertical = (16.0 if moon_gravity else 9.0) if want_jump and playing else -0.5
		if vertical > 0.0:
			sfx.play("jump")
	else:
		vertical -= (9.0 if moon_gravity else 24.0) * delta
	want_jump = false
	player.velocity = Vector3(dir.x * speed, vertical, dir.z * speed)
	player.move_and_slide()
	player.position.y = min(player.position.y, 60.0)
	if player.position.y < -5.0:
		player.position = Vector3(0, 0.1, 8)
	if dir.length() > 0.1:
		model.dancing = false
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-dir.x, -dir.z), 0.22)
	model.animate(delta, dir.length() * speed)

func _process(delta: float) -> void:
	clock += delta
	if not playing:
		yaw_node.rotation.y += delta * 0.12
	var focus = sky_focus if sky_view else player.position
	yaw_node.position = yaw_node.position.lerp(focus, min(1.0, delta * 9.0))
	arm.collision_mask = 0 if sky_view else 1
	arm.spring_length = lerp(arm.spring_length, 8.5 * zoom * max(1.0, giant * 0.7), min(1.0, delta * 6.0))
	god.follow = focus
	hud.jump_button.text = "Up" if flying else "Jump"
	hud.down_button.visible = flying
	hud.god_button.visible = playing
	for w in walkers:
		if w.v != 0.0:
			w.t = wrapf(w.t + w.v * delta, -40.0, 40.0)
			w.node.position = Vector3(w.t, 0, w.lane) if w.x else Vector3(w.lane, 0, w.t)
			w.node.rotation.y = atan2(-w.v, 0.0) if w.x else atan2(0.0, -w.v)
		w.node.animate(delta, abs(w.v))
	for id in npcs:
		npcs[id].animate(delta, 0.0)
	if held:
		held.position = front()
	collect(delta)
	run_game(delta)
	if playing and not data.secret and flat_distance(Vector3(-43, 0, -43)) < 3.0:
		data.secret = true
		data.credits += 75
		sfx.play("coin")
		hud.say("Secret found: a forgotten cache. +75 credits.")
		save_game()
	refresh_hud()

func collect(delta: float) -> void:
	for p in pickups.duplicate():
		p.node.rotation.y += delta * 2.2
		p.node.position.y = 0.9 + sin(clock * 3.0 + p.id) * 0.18
		if not playing or flat_distance(p.node.position) > 1.3 or player.position.y > 2.5:
			continue
		var key = {"star": "stars", "shard": "shards", "flower": "flowers"}[p.kind]
		data[key].append(p.id)
		if p.kind == "star":
			data.credits += 15
			hud.say("Gold star %d of 10. +15 credits." % data.stars.size())
		elif p.kind == "shard":
			hud.say("Data shard %d of 3." % data.shards.size())
		else:
			hud.say("Glow flower %d of 5." % data.flowers.size())
		sfx.play("coin")
		p.node.queue_free()
		pickups.erase(p)
		save_game()

func run_game(delta: float) -> void:
	if game != "orbs" and game != "race":
		if game == "beat" and not hud.panel.visible:
			game = ""
			beat_seq = []
		return
	game_time -= delta
	if game == "orbs":
		for o in orbs:
			if flat_distance(o.position) < 1.2:
				o.position = orb_spot()
				score += 1
				sfx.play("coin")
		if game_time <= 0.0:
			finish_orbs()
	else:
		if flat_distance(gate.position) < 2.2:
			gate_index += 1
			sfx.play("coin")
			if gate_index >= RACE_POINTS.size():
				finish_race(true)
				return
			place_gate()
		if game_time <= 0.0:
			finish_race(false)

func refresh_hud() -> void:
	var o = objective()
	var target = o[1]
	if game == "race":
		target = gate.position
	hud.credits.text = "Credits  %d" % data.credits
	hud.goal.text = o[0]
	hud.timer.visible = game == "orbs" or game == "race"
	if game == "orbs":
		hud.timer.text = "%d s   Orbs %d" % [ceil(game_time), score]
	elif game == "race":
		hud.timer.text = "%.1f s   Ring %d/%d" % [game_time, gate_index + 1, RACE_POINTS.size()]
	marker.visible = target != null and playing
	if target != null:
		marker.position = target + Vector3(0, 4.0 + sin(clock * 4.0) * 0.25, 0)
		marker.rotation.y += 0.04
	hud.minimap.target = Vector2(target.x, target.z) if target != null else null
	hud.minimap.me = Vector2(player.position.x, player.position.z)
	hud.minimap.heading = model.rotation.y
	hud.action_button.text = context()[0]
	hud.action_button.visible = playing and not hud.panel.visible and game == "" and tool == ""

# ---------- saving ----------
func save_game() -> void:
	data.creations = god.serialise()
	data.hour = world.hour
	data.weather = god.weather
	data.flows = god.time_flows
	data.items = furniture.map(func(f): return [f.get_meta("item"), f.position.x, f.position.z, f.rotation.y])
	var file = FileAccess.open(SAVE, FileAccess.WRITE)
	if file == null:
		push_warning("Could not save: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify(data))

func load_game() -> void:
	if not FileAccess.file_exists(SAVE):
		return
	var saved = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if not saved is Dictionary:
		push_warning("Save file is unreadable, starting fresh.")
		return
	for key in data:
		if not saved.has(key):
			continue
		var kind = typeof(data[key])
		var value = saved[key]
		if kind == TYPE_INT and typeof(value) == TYPE_FLOAT:
			data[key] = int(value)
		elif typeof(value) == kind:
			data[key] = value

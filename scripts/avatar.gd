# A jointed, animated low-poly person used for the player and every NPC.
extends Node3D

const Kit = preload("res://scripts/kit.gd")
const TOPS = [Color("4fc3f7"), Color("ef5350"), Color("66bb6a"), Color("ffca28"), Color("ab47bc"), Color("eceff1"), Color("ff7043"), Color("263238")]
const HAIRS = [Color("212121"), Color("6d4c41"), Color("fdd835"), Color("e91e63"), Color("00e5ff"), Color("b388ff"), Color("eceff1")]
const SKINS = [Color("ffd7b5"), Color("eab38a"), Color("c68642"), Color("8d5524"), Color("5c3a21")]
const HAIR_STYLES = 5
const ACCESSORIES = ["None", "Visor", "Headphones", "Halo", "Jet pack", "Crown"]

var legs := []
var arms := []
var torso: Node3D
var phase := 0.0
var dancing := false

func build(look: Dictionary) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	legs.clear()
	arms.clear()
	var top: Color = TOPS[posmod(int(look.get("body", 0)), TOPS.size())]
	var trousers: Color = TOPS[posmod(int(look.get("legs", 4)), TOPS.size())].darkened(0.55)
	var hair: Color = HAIRS[posmod(int(look.get("hair", 0)), HAIRS.size())]
	var skin: Color = SKINS[posmod(int(look.get("skin", 0)), SKINS.size())]
	torso = Node3D.new()
	add_child(torso)
	Kit.capsule(torso, 0.27, 0.82, Vector3(0, 1.12, 0), top)
	Kit.box(torso, Vector3(0.06, 0.42, 0.03), Vector3(0, 1.16, -0.265), top.lightened(0.6), 0.8)
	Kit.ball(torso, 0.27, Vector3(0, 1.72, 0), skin)
	for x in [-0.095, 0.095]:
		Kit.ball(torso, 0.042, Vector3(x, 1.74, -0.25), Color("101018"))
	for side in [-1, 1]:
		var leg = Node3D.new()
		leg.position = Vector3(0.14 * side, 0.82, 0)
		add_child(leg)
		Kit.capsule(leg, 0.11, 0.78, Vector3(0, -0.38, 0), trousers)
		Kit.box(leg, Vector3(0.22, 0.13, 0.34), Vector3(0, -0.76, -0.05), Color("eceff1"))
		legs.append(leg)
		var arm = Node3D.new()
		arm.position = Vector3(0.36 * side, 1.38, 0)
		arm.rotation.z = 0.12 * side
		add_child(arm)
		Kit.capsule(arm, 0.085, 0.66, Vector3(0, -0.27, 0), top.darkened(0.15))
		Kit.ball(arm, 0.085, Vector3(0, -0.62, 0), skin)
		arms.append(arm)
	_hair(int(look.get("style", 0)), hair)
	_accessory(int(look.get("acc", 0)), top)

func _hair(style: int, c: Color) -> void:
	var cap = Kit.ball(torso, 0.285, Vector3(0, 1.82, 0.045), c)
	cap.scale = Vector3(1.02, 0.78, 1.0)
	match posmod(style, HAIR_STYLES):
		1:
			Kit.capsule(torso, 0.16, 0.7, Vector3(0, 1.55, 0.21), c)
		2:
			for i in 5:
				Kit.box(torso, Vector3(0.09, 0.3 - abs(i - 2) * 0.04, 0.12), Vector3(0, 2.07 - abs(i - 2) * 0.03, -0.18 + i * 0.1), c)
		3:
			for x in [-0.3, 0.3]:
				Kit.ball(torso, 0.13, Vector3(x, 1.95, 0.05), c)
		4:
			Kit.ball(torso, 0.34, Vector3(0, 1.98, 0.07), c)

func _accessory(kind: int, c: Color) -> void:
	match kind:
		1:
			Kit.box(torso, Vector3(0.44, 0.1, 0.08), Vector3(0, 1.75, -0.26), Color("00e5ff"), 2.0)
		2:
			for x in [-0.3, 0.3]:
				Kit.ball(torso, 0.11, Vector3(x, 1.72, 0), Color("ff2bd6"), 1.2)
			Kit.box(torso, Vector3(0.62, 0.05, 0.07), Vector3(0, 2.04, 0), Color("263238"))
		3:
			Kit.ring(torso, 0.19, 0.25, Vector3(0, 2.3, 0), Color("fff176"), 2.2)
		4:
			for x in [-0.14, 0.14]:
				Kit.capsule(torso, 0.11, 0.55, Vector3(x, 1.18, 0.34), Color("90a4ae"))
				Kit.ball(torso, 0.08, Vector3(x, 0.86, 0.34), Color("ff9100"), 2.5)
		5:
			Kit.tube(torso, 0.2, 0.18, 0.1, Vector3(0, 2.1, 0), Color("ffd54f"), 0.6)
			for i in 5:
				var a = TAU * i / 5.0
				Kit.tube(torso, 0.0, 0.05, 0.14, Vector3(cos(a) * 0.17, 2.2, sin(a) * 0.17), Color("ffd54f"), 0.6)

func animate(delta: float, speed: float) -> void:
	if torso == null:
		return
	if dancing and speed < 0.1:
		phase += delta * 8.0
		for i in 2:
			arms[i].rotation.x = 2.6 + sin(phase + i * PI) * 0.5
			legs[i].rotation.x = sin(phase + i * PI) * 0.25
		torso.position.y = abs(sin(phase)) * 0.12
		rotation.y += delta * 1.5
		return
	if speed > 0.1:
		phase += delta * (5.0 + speed)
		var swing = sin(phase) * clamp(speed / 8.0, 0.35, 0.9)
		legs[0].rotation.x = swing
		legs[1].rotation.x = -swing
		arms[0].rotation.x = -swing
		arms[1].rotation.x = swing
		torso.position.y = abs(cos(phase)) * 0.06
	else:
		phase += delta * 2.0
		for limb in legs + arms:
			limb.rotation.x = lerp(limb.rotation.x, 0.0, min(1.0, delta * 10.0))
		torso.position.y = sin(phase) * 0.015

## A fetched fighter (the owner's look): the model scaled to its height, feet at the origin
## facing +Z, a weapon in its right hand, and the animation packs' clips retargeted onto its
## rig (LooksRetarget). UnitView asks it to play: idle, walk, ready, shoot, melee, hit,
## death. One-shots go back to idle; death holds its last pose.
class_name OwnerFigure
extends Node3D

const ONESHOTS := ["shoot", "melee", "hit"]

var model: Node3D
var player: AnimationPlayer
var state := ""
var _next := "idle"

func setup(m: Node3D, height: float, weapon: Array) -> void:
	model = m
	add_child(model)
	var box := OwnerLook._aabb(model, Transform3D.IDENTITY)
	if box.size.y > 0.001:
		model.scale = Vector3.ONE * (height / box.size.y)
		model.position = -Vector3(box.get_center().x, box.position.y, box.get_center().z) * model.scale
	var skels := model.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	var skel: Skeleton3D = skels[0]
	if not weapon.is_empty():
		_attach(skel, weapon)
	_animations(skel)
	play("idle")

## The weapon in the right hand: lengthwise along the hand's own forward axis, at its real
## size (the skeleton's space is centimetres under a 0.01 node).
func _attach(skel: Skeleton3D, weapon: Array) -> void:
	var bone := skel.find_bone("Hand_R")
	if bone < 0:
		return
	var at := BoneAttachment3D.new()
	at.bone_name = "Hand_R"
	skel.add_child(at)
	var w: Node3D = (weapon[0] as PackedScene).instantiate()
	var space := LooksRetarget.scene_space(skel, model)
	var k := 1.0 / maxf(space.basis.get_scale().x, 1e-4)
	w.scale = Vector3.ONE * k
	# Turn the weapon's length axis onto the hand bone's own x axis (these rigs point each
	# bone's x along it), so it is carried pointing down along the arm.
	match str(weapon[1]):
		"y":
			w.rotation = Vector3(0, 0, -PI * 0.5)
		"z":
			w.rotation = Vector3(0, PI * 0.5, 0)
	w.name = "Weapon"
	at.add_child(w)

func _animations(skel: Skeleton3D) -> void:
	player = AnimationPlayer.new()
	player.name = "AnimationPlayer"
	model.add_child(player)
	var lib := AnimationLibrary.new()
	var skel_path := str(model.get_path_to(skel))
	var clips: Dictionary = OwnerLook.manifest.get("clips", {})
	for name in clips:
		var spec: Array = clips[name]
		var a := LooksRetarget.load_clip(OwnerLook.ROOT + str(spec[0]), skel_path, skel, model.scene_file_path, bool(spec[1]), model)
		if a != null:
			lib.add_animation(name, a)
	player.add_animation_library("", lib)
	player.animation_finished.connect(_on_finished)

func play(s: String) -> void:
	if player == null or not player.has_animation(s):
		return
	if s == state and not ONESHOTS.has(s):
		return
	state = s
	player.play(s, 0.15 if s != "death" else 0.05)

## Play a one-shot, then go on to `then` (idle by default).
func play_then(s: String, then: String = "idle") -> void:
	_next = then
	play(s)

func _on_finished(anim: StringName) -> void:
	if ONESHOTS.has(String(anim)):
		state = ""
		play(_next)
		_next = "idle"

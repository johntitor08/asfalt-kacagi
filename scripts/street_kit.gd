class_name StreetKit
extends RefCounted
## Sokak hayatı modelleri (tools/blender/sokak.py -> assets/models/sokak/*.glb): tezgâhlar, çalgılar,
## bardak oyunu ve hayvanlar. "duvar" ve "cati" malzemeli yüzeyler verilen iki renge boyanır,
## "cam" ve "isik" şehrin ortak malzemelerini alır (ışık gece parlar).

const DIR := "res://assets/models/sokak/"

static var _scenes := {}


static func spawn(name: String, wall := Color.WHITE, second := Color.WHITE, far := 130.0) -> Node3D:
	if not _scenes.has(name):
		_scenes[name] = load(DIR + name + ".glb")
	var root: Node3D = (_scenes[name] as PackedScene).instantiate()
	root.name = name
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = far
		for k in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(k)
			var n := m.resource_name if m else ""
			if n.begins_with("duvar"):
				mi.set_surface_override_material(k, HumanModel.mat(wall))
			elif n.begins_with("cati"):
				mi.set_surface_override_material(k, HumanModel.mat(second))
			elif n.begins_with("isik"):
				mi.set_surface_override_material(k, BuildingKit.light_material())
	return root


## Adı verilen parça (hayvanların eklemleri).
static func part(root: Node3D, name: String) -> Node3D:
	return root.find_child(name, true, false) as Node3D


## Konuşma baloncuğu: kişinin üstünde birkaç saniye duran yazı. Yenisi eskisinin yerini alır.
static func say(who: Node3D, text: String, secs := 2.6, col := Color(1, 1, 1), h := 2.15) -> void:
	if not is_instance_valid(who):
		return
	var old := who.get_node_or_null("soz")
	if old:
		old.name = "eski"
		old.queue_free()
	var l := Label3D.new()
	l.name = "soz"
	l.text = text
	l.font_size = 48
	l.outline_size = 14
	l.modulate = col
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.pixel_size = 0.0042
	l.width = 620.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	l.visibility_range_end = 24.0
	l.position = Vector3(0, h, 0)
	who.add_child(l)
	var tw := l.create_tween()
	tw.tween_interval(secs)
	tw.tween_property(l, "modulate:a", 0.0, 0.3)
	tw.parallel().tween_property(l, "outline_modulate:a", 0.0, 0.3)
	tw.tween_callback(l.queue_free)


static func said(who: Node3D) -> String:
	var l := who.get_node_or_null("soz") as Label3D
	return l.text if l else ""

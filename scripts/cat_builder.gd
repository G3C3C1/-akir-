extends Node2D

@export var body_path: String = "res://assets/cat/body/cat_body.png"
@export var tail_path: String = "res://assets/cat/body/cat_tail.png"
@export var face_sheet_path: String = "res://assets/cat/faces/face_sheet.png"
@export var touch_radius: float = 240.0

var tail_sprite: Sprite2D
var body_sprite: Sprite2D
var eyes_sprite: Sprite2D
var mouth_sprite: Sprite2D
var touch_area: Area2D

func _ready() -> void:
	_build_rig()
	_attach_anim()
	_attach_touch()

func _build_rig() -> void:
	tail_sprite = _ensure_sprite("Tail", tail_path, -2)
	# Kuyruk kok noktasindan sallansin
	tail_sprite.offset = Vector2(74, -716)
	tail_sprite.position = Vector2(280, 540)
	tail_sprite.scale = Vector2(0.6, 0.6)

	body_sprite = _ensure_sprite("Body", body_path, 0)
	body_sprite.position = Vector2.ZERO

	var face_tex := _safe_load(face_sheet_path)
	eyes_sprite = _ensure_sprite("Eyes", "", 2, body_sprite)
	eyes_sprite.position = Vector2(28, -335)
	eyes_sprite.scale = Vector2(1.5, 1.5)
	if face_tex:
		eyes_sprite.texture = face_tex
		eyes_sprite.region_enabled = true
		# face_sheet.png içindeki Idle Eyes bölgesini kendi görseline göre ince ayarla
		eyes_sprite.region_rect = Rect2(100, 565, 300, 150)

	mouth_sprite = _ensure_sprite("Mouth", "", 3, body_sprite)
	mouth_sprite.position = Vector2(28, -165)
	mouth_sprite.scale = Vector2(1.2, 1.2)
	if face_tex:
		mouth_sprite.texture = face_tex
		mouth_sprite.region_enabled = true
		# face_sheet.png içindeki Idle Mouth bölgesini kendi görseline göre ince ayarla
		mouth_sprite.region_rect = Rect2(120, 1300, 370, 170)

func _ensure_sprite(node_name: String, tex_path: String, z_idx: int, parent: Node = self) -> Sprite2D:
	var s := parent.get_node_or_null(node_name) as Sprite2D
	if s == null:
		s = Sprite2D.new()
		s.name = node_name
		parent.add_child(s)
	s.z_index = z_idx
	if tex_path != "":
		var tex := _safe_load(tex_path)
		if tex:
			s.texture = tex
	return s

func _attach_anim() -> void:
	var anim_node := get_node_or_null("CatAnim")
	if anim_node == null:
		anim_node = Node.new()
		anim_node.name = "CatAnim"
		var anim_script := load("res://scripts/cat_anim.gd")
		if anim_script:
			anim_node.set_script(anim_script)
		add_child(anim_node)
	if "body" in anim_node:
		anim_node.body = body_sprite
	if "tail" in anim_node:
		anim_node.tail = tail_sprite

func _attach_touch() -> void:
	touch_area = get_node_or_null("TouchArea") as Area2D
	if touch_area == null:
		touch_area = Area2D.new()
		touch_area.name = "TouchArea"
		# Script sahneye eklemeden once atanmali, yoksa _ready() calismaz
		touch_area.set_script(load("res://scripts/cat_touch.gd"))
		add_child(touch_area)

	var shape_node := touch_area.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape_node == null:
		shape_node = CollisionShape2D.new()
		shape_node.name = "CollisionShape2D"
		touch_area.add_child(shape_node)

	var circle := CircleShape2D.new()
	circle.radius = touch_radius
	shape_node.shape = circle

	if "cat_anim" in touch_area:
		touch_area.cat_anim = get_node_or_null("CatAnim")

func _safe_load(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null

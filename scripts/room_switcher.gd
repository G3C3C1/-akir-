extends Node

@export var bg_current: Sprite2D
@export var bg_next: Sprite2D
@export var room_label: Label
@export var start_index: int = 1
@export var swipe_threshold: float = 80.0

var rooms: Array[Dictionary] = [
	{"name": "Mutfak", "path": "res://assets/bg/bg_kitchen.jpg"},
	{"name": "Salon",  "path": "res://assets/bg/bg_living.jpg"},
	{"name": "Bahçe",  "path": "res://assets/bg/bg_garden.jpg"},
	{"name": "Banyo",  "path": "res://assets/bg/bg_bathroom.jpg"}
]

var current_index: int = 1
var is_transitioning: bool = false
var drag_start_x: float = 0.0
var is_dragging: bool = false

func _ready() -> void:
	current_index = clampi(start_index, 0, rooms.size() - 1)
	if bg_next:
		bg_next.visible = false
	_set_texture(bg_current, current_index)
	_update_label()

func _unhandled_input(event: InputEvent) -> void:
	if is_transitioning:
		return

	if event is InputEventScreenTouch:
		if event.pressed:
			is_dragging = true
			drag_start_x = event.position.x
		elif is_dragging:
			is_dragging = false
			_check_swipe(event.position.x - drag_start_x)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			is_dragging = true
			drag_start_x = event.position.x
		elif is_dragging:
			is_dragging = false
			_check_swipe(event.position.x - drag_start_x)

func _check_swipe(delta_x: float) -> void:
	if abs(delta_x) < swipe_threshold:
		return
	switch_room(-1 if delta_x > 0 else 1)

func switch_room(direction: int) -> void:
	if bg_current == null or bg_next == null:
		return
	is_transitioning = true
	var next_idx := (current_index + direction + rooms.size()) % rooms.size()
	var w := bg_current.get_viewport_rect().size.x

	_set_texture(bg_next, next_idx)
	bg_next.position = Vector2(direction * w, 0)
	bg_next.visible = true

	var tw := bg_current.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(bg_current, "position:x", -direction * w, 0.25)
	tw.tween_property(bg_next, "position:x", 0.0, 0.25)
	await tw.finished

	current_index = next_idx
	bg_current.texture = bg_next.texture
	bg_current.scale = bg_next.scale
	bg_current.position = Vector2.ZERO
	bg_next.visible = false
	_update_label()
	is_transitioning = false

func _set_texture(sprite: Sprite2D, idx: int) -> void:
	if sprite == null:
		return
	var path: String = rooms[idx]["path"]
	var img := Image.new()
	var err := img.load(path)
	if err != OK:
		push_warning("Image okunamadi: " + path)
		return
	var tex := ImageTexture.create_from_image(img)
	sprite.centered = false
	sprite.texture = tex
	var vp := sprite.get_viewport_rect().size
	# Dikey (1080x1920) ekranda bosluk kalmamasi icin kapsama olcegi
	var cover_scale := maxf(vp.x / float(img.get_width()), vp.y / float(img.get_height()))
	sprite.scale = Vector2(cover_scale, cover_scale)

func _update_label() -> void:
if room_label:
room_label.text = rooms[current_index]["name"]

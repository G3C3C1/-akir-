extends Node

signal room_changed(index: int, room_name: String)

@export var bg_current: Sprite2D
@export var bg_next: Sprite2D
@export var room_label: Label
@export var start_index: int = 0
@export var swipe_threshold: float = 80.0

var rooms: Array[Dictionary] = [
	{"name": "Salon", "path": "res://assets/bg/bg_living.jpg"},
	{"name": "Mutfak", "path": "res://assets/bg/bg_kitchen.jpg"},
	{"name": "Banyo", "path": "res://assets/bg/bg_bathroom.jpg"},
	{"name": "Park", "path": "res://assets/bg/bg_garden.jpg"}
]

var current_index: int = 0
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
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if event.pressed:
		is_dragging = true
		drag_start_x = event.position.x
	elif is_dragging:
		is_dragging = false
		var delta_x: float = event.position.x - drag_start_x
		if absf(delta_x) >= swipe_threshold:
			switch_room(-1 if delta_x > 0 else 1)

func switch_room(direction: int) -> void:
	_transition((current_index + direction + rooms.size()) % rooms.size(), direction)

func go_to_room(index: int) -> void:
	if index < 0 or index >= rooms.size() or index == current_index:
		return
	_transition(index, 1 if index > current_index else -1)

func _transition(next_index: int, direction: int) -> void:
	if is_transitioning or bg_current == null or bg_next == null:
		return
	is_transitioning = true
	current_index = next_index
	_update_label()
	room_changed.emit(current_index, rooms[current_index]["name"])

	var width := bg_current.get_viewport_rect().size.x
	_set_texture(bg_next, next_index)
	bg_next.position = Vector2(direction * width, 0)
	bg_next.visible = true

	var tw := bg_current.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(bg_current, "position:x", -direction * width, 0.25)
	tw.tween_property(bg_next, "position:x", 0.0, 0.25)
	await tw.finished

	bg_current.texture = bg_next.texture
	bg_current.scale = bg_next.scale
	bg_current.position = Vector2.ZERO
	bg_next.visible = false
	is_transitioning = false

func _set_texture(sprite: Sprite2D, index: int) -> void:
	if sprite == null:
		return
	var path: String = rooms[index]["path"]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	if tex == null:
		push_warning("Resim okunamadi: " + path)
		return
	sprite.centered = false
	sprite.texture = tex
	var view := sprite.get_viewport_rect().size
	var cover := maxf(view.x / float(tex.get_width()), view.y / float(tex.get_height()))
	sprite.scale = Vector2(cover, cover)

func _update_label() -> void:
	if room_label:
		room_label.text = rooms[current_index]["name"]

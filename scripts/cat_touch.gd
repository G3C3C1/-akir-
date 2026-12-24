extends Area2D

@export var cat_anim: Node
@export var face_controller: Node # İstersen sonra bağlarsın, boş kalsa da çalışır
@export var cooldown: float = 0.35

var _can_trigger: bool = true

func _ready() -> void:
	input_event.connect(_on_input_event)

func _on_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if not _can_trigger:
		return

	var pressed := false
	if event is InputEventScreenTouch and event.pressed:
		pressed = true
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed = true

	if not pressed:
		return

	_can_trigger = false
	if cat_anim and cat_anim.has_method("play_poke"):
		cat_anim.play_poke()
	if face_controller and face_controller.has_method("set_expression"):
		face_controller.set_expression("shocked", 0.6)

	await get_tree().create_timer(cooldown).timeout
	_can_trigger = true

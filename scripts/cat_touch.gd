extends Area2D

@export var cat_anim: Node
@export var face_controller: Node # Bos kalirsa ifadeleri cat_anim yonetir
@export var body_sprite: Sprite2D
@export var tail_sprite: Sprite2D
@export var head_bottom: float = -20.0 # Govde gorselinde kafanin alt siniri (y)
@export var tap_max_distance: float = 30.0 # Fazlasi kaydirma sayilir
@export var double_tap_ms: int = 450

var _pressed: bool = false
var _press_position: Vector2 = Vector2.ZERO
var _max_drag: float = 0.0
var _last_head_tap_ms: int = -100000

# Android'de dokunma, fare olayi olarak da gelir. Yalnizca fare olayi dinlenir,
# boylece tek dokunus iki kez sayilmaz. Olay "handled" yapilmaz: oda kaydirma calisir.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and _pressed:
		_max_drag = maxf(_max_drag, event.position.distance_to(_press_position))
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if event.pressed:
		_pressed = true
		_press_position = event.position
		_max_drag = 0.0
	elif _pressed:
		_pressed = false
		if maxf(_max_drag, event.position.distance_to(_press_position)) > tap_max_distance:
			return
		var local_event := make_input_local(event) as InputEventMouseButton
		_react(_zone_at(to_global(local_event.position)))

func _zone_at(point: Vector2) -> String:
	_find_sprites()
	if body_sprite:
		var p := body_sprite.to_local(point)
		if body_sprite.is_pixel_opaque(p):
			return "head" if p.y < head_bottom else "belly"
	if tail_sprite and tail_sprite.is_pixel_opaque(tail_sprite.to_local(point)):
		return "tail"
	return ""

func _react(zone: String) -> void:
	match zone:
		"head":
			var now := Time.get_ticks_msec()
			var repeated := now - _last_head_tap_ms <= double_tap_ms
			_last_head_tap_ms = now
			if repeated:
				_play("play_angry", "angry")
			else:
				_play("play_happy", "happy")
		"belly":
			_play("play_relax", "relaxed")
		"tail":
			_play("play_startle", "shocked")

func _play(method: String, expression: String) -> void:
	if cat_anim == null:
		cat_anim = get_node_or_null("../CatAnim")
	if cat_anim and cat_anim.has_method(method):
		cat_anim.call(method)
	elif cat_anim and cat_anim.has_method("play_poke"):
		cat_anim.call("play_poke")
	if face_controller and face_controller.has_method("set_expression"):
		face_controller.call("set_expression", expression, 1.0)

func _find_sprites() -> void:
	if body_sprite == null:
		body_sprite = get_node_or_null("../Body") as Sprite2D
	if tail_sprite == null:
		tail_sprite = get_node_or_null("../Tail") as Sprite2D

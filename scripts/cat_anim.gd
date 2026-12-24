extends Node

@export var body: Node2D
@export var tail: Node2D
@export var eyes: Sprite2D
@export var mouth: Sprite2D

# hframes/vframes > 1 ise "eye_frame/mouth_frame", degilse "eyes/mouth" bolgesi kullanilir.
var expressions: Dictionary = {
	"idle": {"eyes": Rect2(78, 545, 340, 200), "mouth": Rect2(93, 1262, 420, 246), "eye_frame": 0, "mouth_frame": 0},
	"happy": {"eyes": Rect2(466, 545, 340, 200), "mouth": Rect2(93, 1262, 420, 246), "eye_frame": 1, "mouth_frame": 0},
	"shocked": {"eyes": Rect2(854, 545, 340, 200), "mouth": Rect2(574, 1262, 420, 246), "eye_frame": 2, "mouth_frame": 1},
	"angry": {"eyes": Rect2(1241, 545, 340, 200), "mouth": Rect2(1530, 1262, 420, 246), "eye_frame": 3, "mouth_frame": 3},
	"relaxed": {"eyes": Rect2(1629, 545, 340, 200), "mouth": Rect2(93, 1262, 420, 246), "eye_frame": 4, "mouth_frame": 0},
}

var is_reacting: bool = false
var elapsed: float = 0.0
var tail_boost: float = 0.0
var _body_tween: Tween
var _face_tween: Tween
var _base_position: Vector2 = Vector2.ZERO
var _base_scale: Vector2 = Vector2.ONE
var _base_saved: bool = false

func _process(delta: float) -> void:
	_save_base()
	elapsed += delta
	tail_boost = move_toward(tail_boost, 0.0, delta * 40.0)
	if tail:
		var speed := 14.0 if tail_boost > 0.0 else 2.4
		tail.rotation = deg_to_rad(sin(elapsed * speed) * (10.0 + tail_boost))
	if body and not is_reacting:
		var breathe := sin(elapsed * 2.0) * 0.02
		body.scale = _base_scale * Vector2(1.0 + breathe, 1.0 - breathe * 0.7)

func play_happy() -> void:
	set_expression("happy", 1.2)
	var tw := _start_reaction()
	if tw == null:
		return
	# Mirlama: kucuk, hizli titresim
	for i in 6:
		tw.tween_property(body, "position", _base_position + Vector2(8, 0), 0.05)
		tw.tween_property(body, "position", _base_position + Vector2(-8, 0), 0.05)
	tw.tween_property(body, "position", _base_position, 0.05)

func play_angry() -> void:
	set_expression("angry", 1.4)
	tail_boost = 18.0
	var tw := _start_reaction()
	if tw == null:
		return
	tw.tween_property(body, "scale", _base_scale * Vector2(1.08, 1.08), 0.08)
	for i in 3:
		tw.tween_property(body, "position", _base_position + Vector2(30, 0), 0.05)
		tw.tween_property(body, "position", _base_position + Vector2(-30, 0), 0.05)
	tw.tween_property(body, "position", _base_position, 0.05)
	tw.tween_property(body, "scale", _base_scale, 0.12)

func play_relax() -> void:
	set_expression("relaxed", 1.3)
	var tw := _start_reaction()
	if tw == null:
		return
	tw.tween_property(body, "scale", _base_scale * Vector2(0.93, 1.09), 0.45).set_trans(Tween.TRANS_SINE)
	tw.tween_property(body, "scale", _base_scale * Vector2(1.06, 0.95), 0.35).set_trans(Tween.TRANS_SINE)
	tw.tween_property(body, "scale", _base_scale, 0.25)

func play_startle() -> void:
	set_expression("shocked", 0.9)
	tail_boost = 25.0
	var tw := _start_reaction()
	if tw == null:
		return
	tw.tween_property(body, "position", _base_position + Vector2(0, -90), 0.10).set_ease(Tween.EASE_OUT)
	tw.tween_property(body, "position", _base_position, 0.22).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)

# Eski cagrilar icin
func play_poke() -> void:
	play_relax()

func set_expression(expression: String, duration: float = 0.0) -> void:
	if _face_tween:
		_face_tween.kill()
	_apply_expression(expression)
	if duration > 0.0:
		_face_tween = create_tween()
		_face_tween.tween_interval(duration)
		_face_tween.tween_callback(_apply_expression.bind("idle"))

func _apply_expression(expression: String) -> void:
	_find_face()
	var data: Dictionary = expressions.get(expression, expressions.get("idle", {}))
	_apply_to_sprite(eyes, data, "eyes", "eye_frame")
	_apply_to_sprite(mouth, data, "mouth", "mouth_frame")

func _apply_to_sprite(sprite: Sprite2D, data: Dictionary, rect_key: String, frame_key: String) -> void:
	if sprite == null:
		return
	var count := sprite.hframes * sprite.vframes
	if count > 1:
		var index: int = data.get(frame_key, 0)
		sprite.frame = index if index >= 0 and index < count else 0
	elif sprite.region_enabled and data.has(rect_key):
		sprite.region_rect = data[rect_key]

func _find_face() -> void:
	if body == null:
		return
	if eyes == null:
		eyes = body.get_node_or_null("Eyes") as Sprite2D
	if mouth == null:
		mouth = body.get_node_or_null("Mouth") as Sprite2D

func _save_base() -> void:
	if body and not _base_saved:
		_base_position = body.position
		_base_scale = body.scale
		_base_saved = true

func _start_reaction() -> Tween:
	if body == null:
		return null
	_save_base()
	if _body_tween:
		_body_tween.kill()
	body.position = _base_position
	body.scale = _base_scale
	is_reacting = true
	_body_tween = body.create_tween()
	_body_tween.finished.connect(func() -> void: is_reacting = false)
	return _body_tween

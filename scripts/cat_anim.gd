extends Node

@export var body: Node2D
@export var tail: Node2D

var is_reacting: bool = false
var elapsed: float = 0.0

func _process(delta: float) -> void:
	elapsed += delta
	if tail:
		tail.rotation = deg_to_rad(sin(elapsed * 2.4) * 10.0)
	if body and not is_reacting:
		var breathe := sin(elapsed * 2.0) * 0.02
		body.scale = Vector2(1.0 + breathe, 1.0 - breathe * 0.7)

func play_poke() -> void:
	if body == null or is_reacting:
		return
	is_reacting = true
	var tw := body.create_tween()
	tw.tween_property(body, "scale", Vector2(1.12, 0.88), 0.09)
	tw.tween_property(body, "scale", Vector2(0.95, 1.06), 0.10)
	tw.tween_property(body, "scale", Vector2.ONE, 0.12)
	await tw.finished
	is_reacting = false

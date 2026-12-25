extends Node
## Ortak surukleme altyapisi: kilitleme, kedi isabet testi, parcacik yardimcilari.

var main: Node
var ui: CanvasLayer
var cat_rig: Node2D
var dragging: bool = false
var _locked: Dictionary = {}

func _setup_refs() -> void:
	main = get_parent()
	ui = main.get_node_or_null("UI") as CanvasLayer
	cat_rig = main.get_node_or_null("CatRig") as Node2D

func _body() -> Sprite2D:
	return cat_rig.get_node_or_null("Body") as Sprite2D if cat_rig else null

func _cat_anim() -> Node:
	return cat_rig.get_node_or_null("CatAnim") if cat_rig else null

func _react(method: String) -> void:
	var anim := _cat_anim()
	if anim and anim.has_method(method):
		anim.call(method)

func _face(expression: String, duration: float = 0.0) -> void:
	var anim := _cat_anim()
	if anim and anim.has_method("set_expression"):
		anim.set_expression(expression, duration)

# --- Oda kaydirma ve kedi dokunusu kilidi ---
func _lock_world() -> void:
	if not _locked.is_empty():
		return
	for node in [main.get_node_or_null("RoomSwitcher"), cat_rig.get_node_or_null("TouchArea") if cat_rig else null]:
		if node:
			_locked[node] = node.process_mode
			node.process_mode = Node.PROCESS_MODE_DISABLED
			if "is_dragging" in node:
				node.is_dragging = false
			if "_pressed" in node:
				node._pressed = false

func _unlock_world() -> void:
	for node in _locked:
		if is_instance_valid(node):
			node.process_mode = _locked[node]
	_locked.clear()

# --- Surukleme olaylari (alt sinif doldurur) ---
func _drag_moved(_pos: Vector2) -> void:
	pass

func _drag_released(_pos: Vector2) -> void:
	pass

func _drag_cancelled() -> void:
	pass

func _input(event: InputEvent) -> void:
	if not dragging:
		return
	if event is InputEventMouseMotion:
		_drag_moved(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		dragging = false
		_drag_released(event.position)
		_unlock_world.call_deferred()

func cancel_drag() -> void:
	if not dragging:
		return
	dragging = false
	_drag_cancelled()
	_unlock_world()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		cancel_drag()

# --- Kedi isabet testi (ekran koordinati) ---
func _to_world(screen_pos: Vector2) -> Vector2:
	return get_viewport().canvas_transform.affine_inverse() * screen_pos

func _over_cat(screen_pos: Vector2) -> bool:
	if cat_rig == null:
		return false
	var world := _to_world(screen_pos)
	var body := _body()
	if body and body.texture:
		return body.is_pixel_opaque(body.to_local(world))
	return world.distance_to(cat_rig.global_position) < 420.0 * cat_rig.scale.x

func _over_mouth(screen_pos: Vector2) -> bool:
	if cat_rig == null:
		return false
	var world := _to_world(screen_pos)
	var body := _body()
	if body == null or body.texture == null:
		return world.distance_to(cat_rig.global_position + Vector2(0, -180) * cat_rig.scale.y) < 320.0 * cat_rig.scale.x
	var p := body.to_local(world)
	var head_bottom := -20.0
	var touch := cat_rig.get_node_or_null("TouchArea")
	if touch and "head_bottom" in touch:
		head_bottom = touch.head_bottom
	if p.distance_to(Vector2(28, -165)) < 280.0:
		return true
	return p.y < head_bottom and body.is_pixel_opaque(p)

# --- Gorsel yardimcilar ---
func _load_tex(path: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path) else null

# Mevcut butonun (cam) stilini yeni butona aynen tasir
func _copy_style(from: Control, to: Button) -> void:
	if from == null:
		return
	to.theme = from.theme
	to.theme_type_variation = from.theme_type_variation
	to.material = from.material
	for style in ["normal", "hover", "pressed"]:
		to.add_theme_stylebox_override(style, from.get_theme_stylebox(style))

func _dot_texture(size: int, heart: bool = false) -> Texture2D:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var u := (x + 0.5) / size * 2.6 - 1.3
			var v := 1.3 - (y + 0.5) / size * 2.6
			var inside: bool
			if heart:
				inside = pow(u * u + v * v - 1.0, 3.0) - u * u * v * v * v <= 0.0
			else:
				inside = u * u + v * v <= 1.0
			img.set_pixel(x, y, Color.WHITE if inside else Color(1, 1, 1, 0))
	return ImageTexture.create_from_image(img)

func _particles(tex: Texture2D, color: Color, amount: int, life: float, gravity: Vector2, speed: float) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.texture = tex
	p.color = color
	p.amount = amount
	p.lifetime = life
	p.gravity = gravity
	p.direction = Vector2.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	p.z_index = 30
	p.emitting = false
	main.add_child(p)
	return p

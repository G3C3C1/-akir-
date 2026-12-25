extends "res://scripts/drag_base.gd"
## MutfakPanel: yemegi tutup kedinin agzina surukle.

signal food_eaten(food_id: String)

const FOOD_DIR := "res://assets/foods/"
const FOODS: Array[Dictionary] = [
	{"id": "simit_cay", "name": "Simit & Çay"},
	{"id": "lahmacun", "name": "Lahmacun"},
	{"id": "menemen", "name": "Menemen"},
	{"id": "cig_kofte", "name": "Çiğ Köfte"},
	{"id": "baklava", "name": "Baklava"},
]
const GHOST_SIZE := 260.0
const LIFT := Vector2(0, -90) # Gorsel parmagin altinda kalmasin

var food_index: int = 0
var _slot: Button
var _ghost: TextureRect
var _busy: bool = false
var _look_nodes: Dictionary = {}
var _rig_rotation: float = 0.0

func _ready() -> void:
	_setup_refs()
	_build.call_deferred() # Diger scriptlerin stil ve baglantilari once kurulsun

func _build() -> void:
	var panel := ui.get_node_or_null("MutfakPanel") as Control if ui else null
	if panel == null:
		push_warning("FoodDrag: MutfakPanel yok")
		return
	var prev := panel.find_child("PrevButton", true, false) as BaseButton
	var next := panel.find_child("NextButton", true, false) as BaseButton
	var old := panel.find_child("FoodButton", true, false) as Button
	var row: Node = old.get_parent() if old else panel.get_child(0)

	_slot = Button.new()
	_slot.name = "FoodSlot"
	_slot.focus_mode = Control.FOCUS_NONE
	_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slot.expand_icon = true
	_slot.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_slot.add_theme_font_size_override("font_size", 40)
	_copy_style(old, _slot)
	row.add_child(_slot)
	if old:
		row.move_child(_slot, old.get_index())
		old.visible = false
	_slot.button_down.connect(_start_drag)
	if prev:
		prev.pressed.connect(_step.bind(-1))
	if next:
		next.pressed.connect(_step.bind(1))
	panel.visibility_changed.connect(cancel_drag)

	_ghost = TextureRect.new()
	_ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ghost.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ghost.size = Vector2.ONE * GHOST_SIZE
	_ghost.pivot_offset = _ghost.size / 2.0
	_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ghost.visible = false
	ui.add_child(_ghost)
	_step(0)

func _texture() -> Texture2D:
	return _load_tex(FOOD_DIR + FOODS[food_index]["id"] + ".png")

func _step(step: int) -> void:
	if dragging or _busy:
		return
	food_index = posmod(food_index + step, FOODS.size())
	_show_slot()

func _show_slot() -> void:
	var tex := _texture()
	_slot.icon = tex
	_slot.text = "" if tex else str(FOODS[food_index]["name"])
	_slot.tooltip_text = FOODS[food_index]["name"]

func _start_drag() -> void:
	if dragging or _busy or _texture() == null:
		return
	dragging = true
	_lock_world()
	_save_look()
	_ghost.texture = _texture()
	_ghost.scale = Vector2.ONE
	_ghost.visible = true
	_slot.icon = null
	_drag_moved(_slot.get_viewport().get_mouse_position())

func _drag_moved(pos: Vector2) -> void:
	var center := pos + LIFT
	_ghost.global_position = center - _ghost.size / 2.0
	_ghost.scale = Vector2.ONE * (1.18 if _over_mouth(center) else 1.0)
	_look_at_screen(center)

func _drag_released(pos: Vector2) -> void:
	_look_reset()
	if _over_mouth(pos + LIFT):
		_eat()
	else:
		_return_to_slot()

func _drag_cancelled() -> void:
	_look_reset()
	_ghost.visible = false
	_show_slot()

func _return_to_slot() -> void:
	_busy = true
	var target := _slot.get_global_rect().get_center() - _ghost.size / 2.0
	var tw := _ghost.create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_ghost, "global_position", target, 0.35)
	tw.tween_property(_ghost, "scale", Vector2.ONE * 0.6, 0.35)
	await tw.finished
	_ghost.visible = false
	_busy = false
	_show_slot()

# --- Goz / yuz takibi ---
func _save_look() -> void:
	_look_nodes.clear()
	if cat_rig == null:
		return
	_rig_rotation = cat_rig.rotation
	var body := _body()
	if body:
		for node_name in ["Eyes", "Mouth"]:
			var node := body.get_node_or_null(node_name) as Node2D
			if node:
				_look_nodes[node] = node.position

func _look_at_screen(screen_pos: Vector2) -> void:
	if cat_rig == null:
		return
	var head := cat_rig.to_global(Vector2(0, -300))
	var diff := _to_world(screen_pos) - head
	var dir := (diff / 500.0).limit_length(1.0)
	for node in _look_nodes:
		var amount := Vector2(26, 18) if node.name == &"Eyes" else Vector2(10, 7)
		node.position = _look_nodes[node] + dir * amount
	# Yuz sprite'i olmasa bile hafif bas egme kalir
	cat_rig.rotation = _rig_rotation + dir.x * 0.04

func _look_reset() -> void:
	for node in _look_nodes:
		if is_instance_valid(node):
			node.create_tween().tween_property(node, "position", _look_nodes[node], 0.2)
	_look_nodes.clear()
	if cat_rig:
		cat_rig.create_tween().tween_property(cat_rig, "rotation", _rig_rotation, 0.2)

# --- Yeme ---
func _mouth_position() -> Vector2:
	var body := _body()
	if body:
		return body.to_global(Vector2(28, -165))
	return cat_rig.to_global(Vector2(0, -165))

func _eat() -> void:
	_busy = true
	var mouth := _mouth_position()
	var screen := get_viewport().canvas_transform * mouth
	var tw := _ghost.create_tween().set_parallel(true)
	tw.tween_property(_ghost, "global_position", screen - _ghost.size / 2.0, 0.18)
	tw.tween_property(_ghost, "scale", Vector2.ONE * 0.15, 0.3)
	await tw.finished
	_ghost.visible = false
	_burst(_dot_texture(16), Color(0.85, 0.6, 0.25), 30, mouth, Vector2(0, 1200), 320.0)
	_burst(_dot_texture(48, true), Color(1.0, 0.3, 0.45), 10, mouth + Vector2(0, -150), Vector2(0, -250), 200.0)
	food_eaten.emit(FOODS[food_index]["id"])
	await _chew()
	_react("play_happy")
	_busy = false
	_show_slot()

func _burst(tex: Texture2D, color: Color, amount: int, at: Vector2, gravity: Vector2, speed: float) -> void:
	var p := _particles(tex, color, amount, 1.1, gravity, speed)
	p.global_position = at
	p.one_shot = true
	p.explosiveness = 0.85
	p.emitting = true
	get_tree().create_timer(1.6).timeout.connect(p.queue_free)

func _chew() -> void:
	var anim := _cat_anim()
	if anim:
		var table = anim.get("expressions")
		if table is Dictionary and table.has("idle") and table.has("shocked"):
			var chew: Dictionary = table["idle"].duplicate()
			chew["mouth"] = table["shocked"]["mouth"]
			chew["mouth_frame"] = table["shocked"]["mouth_frame"]
			table["chew"] = chew
	for i in 4:
		_face("chew")
		await get_tree().create_timer(0.17).timeout
		_face("idle")
		await get_tree().create_timer(0.13).timeout

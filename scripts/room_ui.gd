extends Node

@export var cat_y: float = 1130.0
@export var animation_player: AnimationPlayer # Istege bagli: "eat", "bath"

const PANELS: Array[String] = ["SalonPanel", "MutfakPanel", "BanyoPanel", "ParkPanel"]
const ICONS: Array[String] = ["SalonIcon", "MutfakIcon", "BanyoIcon", "ParkIcon"]
const FOODS: Array[String] = ["Balık", "Süt", "Köfte", "Mama"]
const GAME_DIR := "res://scenes/minigames"

var food_index: int = 0
var sleeping: bool = false
var _room: int = 0
var _action: Tween
var _particles: Array[CPUParticles2D] = []
var _game_layer: CanvasLayer

@onready var main: Node = get_parent().get_parent()
@onready var ui: CanvasLayer = get_parent()
@onready var switcher: Node = main.get_node_or_null("RoomSwitcher")
@onready var voice: Node = main.get_node_or_null("VoiceRepeater")
@onready var cat_rig: Node2D = main.get_node_or_null("CatRig")

func _ready() -> void:
	if cat_rig:
		cat_rig.position.y = cat_y
	var label := ui.get_node_or_null("RoomLabel") as Control
	if label:
		label.offset_top = 215.0
		label.offset_bottom = 315.0
	for i in ICONS.size():
		_connect_button("RoomBar/" + ICONS[i], _go.bind(i))
	_connect_button("SalonPanel/Row/SleepButton", _toggle_sleep)
	var talk := ui.get_node_or_null("SalonPanel/Row/TalkButton") as BaseButton
	if talk:
		talk.button_down.connect(_wake)
	_connect_button("MutfakPanel/Row/PrevButton", _step_food.bind(-1))
	_connect_button("MutfakPanel/Row/NextButton", _step_food.bind(1))
	_connect_button("MutfakPanel/Row/FoodButton", _toggle_menu.bind("FoodMenu"))
	_connect_button("MutfakPanel/Row/EatButton", _eat)
	_connect_button("BanyoPanel/Row/BathButton", _bath)
	_connect_button("ParkPanel/Row/PlayButton", _open_games)
	_fill_food_menu()
	_step_food(0)
	if switcher and switcher.has_signal("room_changed"):
		switcher.room_changed.connect(_on_room_changed)
		_room = switcher.current_index
	else:
		push_warning("RoomUI: RoomSwitcher bulunamadi.")
	_show_room(_room)

func _connect_button(path: String, action: Callable) -> void:
	var button := ui.get_node_or_null(path) as BaseButton
	if button:
		button.pressed.connect(action)
	else:
		push_warning("RoomUI: buton yok: " + path)

func _go(index: int) -> void:
	if switcher:
		switcher.go_to_room(index)
	_highlight() # Toggle butonun durumunu gercek odaya gore duzelt

func _on_room_changed(index: int, _room_name: String) -> void:
	_wake()
	_stop_action()
	if voice and voice.has_method("stop_all"):
		voice.stop_all()
	_room = index
	_show_room(index)

func _show_room(index: int) -> void:
	for i in PANELS.size():
		var panel := ui.get_node_or_null(PANELS[i]) as CanvasItem
		if panel:
			panel.visible = i == index
	_close_menus()
	_highlight()

func _highlight() -> void:
	var current: int = switcher.current_index if switcher else _room
	for i in ICONS.size():
		var button := ui.get_node_or_null("RoomBar/" + ICONS[i]) as Button
		if button:
			button.set_pressed_no_signal(i == current)
			button.modulate = Color(1.0, 0.85, 0.35) if i == current else Color(1, 1, 1, 0.8)

func _close_menus() -> void:
	for menu_name in ["FoodMenu", "GameMenu"]:
		var menu := ui.get_node_or_null(menu_name) as CanvasItem
		if menu:
			menu.visible = false

func _toggle_menu(menu_name: String) -> void:
	var menu := ui.get_node_or_null(menu_name) as CanvasItem
	if menu:
		menu.visible = not menu.visible

func _cat_anim() -> Node:
	return cat_rig.get_node_or_null("CatAnim") if cat_rig else null

func _face(expression: String, duration: float = 0.0) -> void:
	var anim := _cat_anim()
	if anim and anim.has_method("set_expression"):
		anim.set_expression(expression, duration)

func _react(method: String) -> void:
	var anim := _cat_anim()
	if anim and anim.has_method(method):
		anim.call(method)

func _play_animation(animation_name: StringName) -> bool:
	if animation_player and animation_player.has_animation(animation_name):
		animation_player.play(animation_name)
		return true
	return false

# --- Salon ---
func _toggle_sleep() -> void:
	if sleeping:
		_wake()
		return
	if voice and voice.has_method("stop_all"):
		voice.stop_all()
	sleeping = true
	_apply_sleep()
	_face("relaxed")

func _wake() -> void:
	if not sleeping:
		return
	sleeping = false
	_apply_sleep()
	_face("idle")

func _apply_sleep() -> void:
	var shade := ui.get_node_or_null("SleepShade") as CanvasItem
	if shade:
		shade.visible = sleeping
	var button := ui.get_node_or_null("SalonPanel/Row/SleepButton") as Button
	if button:
		button.text = "Uyandır" if sleeping else "Uyu"
	var touch := cat_rig.get_node_or_null("TouchArea") if cat_rig else null
	if touch:
		touch.process_mode = Node.PROCESS_MODE_DISABLED if sleeping else Node.PROCESS_MODE_INHERIT

# --- Mutfak ---
func _fill_food_menu() -> void:
	var list := ui.get_node_or_null("FoodMenu/List")
	if list == null:
		return
	for i in FOODS.size():
		var button := _make_button(FOODS[i])
		button.pressed.connect(_select_food.bind(i))
		list.add_child(button)

func _select_food(index: int) -> void:
	food_index = index
	_step_food(0)
	_close_menus()

func _step_food(step: int) -> void:
	food_index = posmod(food_index + step, FOODS.size())
	var button := ui.get_node_or_null("MutfakPanel/Row/FoodButton") as Button
	if button:
		button.text = FOODS[food_index]

func _eat() -> void:
	if _action and _action.is_running():
		return
	_close_menus()
	if _play_animation(&"eat"):
		return
	var anim := _cat_anim()
	if anim == null or not anim.has_method("set_expression"):
		return
	var table = anim.get("expressions")
	if table is Dictionary and table.has("idle") and table.has("shocked"):
		var chew: Dictionary = table["idle"].duplicate()
		chew["mouth"] = table["shocked"]["mouth"]
		chew["mouth_frame"] = table["shocked"]["mouth_frame"]
		table["chew"] = chew
	_action = create_tween()
	for i in 5:
		_action.tween_callback(_face.bind("chew"))
		_action.tween_interval(0.18)
		_action.tween_callback(_face.bind("idle"))
		_action.tween_interval(0.14)
	_action.tween_callback(_react.bind("play_happy"))

# --- Banyo ---
func _bath() -> void:
	if (_action and _action.is_running()) or cat_rig == null:
		return
	_particles = [
		_make_particles(Vector2(0, -560), Color(0.45, 0.75, 1.0, 0.9), Vector2(0, 1400), 0.35, 120),
		_make_particles(Vector2(0, 80), Color(1, 1, 1, 0.85), Vector2(0, -90), 1.4, 60),
	]
	if not _play_animation(&"bath"):
		_react("play_relax")
	_action = create_tween()
	_action.tween_interval(1.4)
	_action.tween_callback(_react.bind("play_happy"))
	_action.tween_interval(1.4)
	_action.tween_callback(_clear_particles)

func _make_particles(offset: Vector2, color: Color, gravity: Vector2, size: float, amount: int) -> CPUParticles2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.75, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 0.7), Color.WHITE, Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	var p := CPUParticles2D.new()
	p.texture = tex
	p.color = color
	p.amount = amount
	p.lifetime = 0.9
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(230, 60 if gravity.y > 0 else 260)
	p.gravity = gravity
	p.initial_velocity_min = 10.0
	p.initial_velocity_max = 60.0
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size
	p.position = cat_rig.position + offset
	p.z_index = 20
	main.add_child(p)
	return p

func _clear_particles() -> void:
	for p in _particles:
		if is_instance_valid(p):
			p.queue_free()
	_particles.clear()

func _stop_action() -> void:
	if _action:
		_action.kill()
	_clear_particles()
	if animation_player:
		animation_player.stop()
	_face("idle")

# --- Park ---
func _find_games() -> PackedStringArray:
	var games := PackedStringArray()
	if not DirAccess.dir_exists_absolute(GAME_DIR):
		return games
	for file in ResourceLoader.list_directory(GAME_DIR):
		if file.ends_with(".tscn") or file.ends_with(".scn"):
			games.append(file)
	return games

func _open_games() -> void:
	var list := ui.get_node_or_null("GameMenu/List")
	if list == null:
		return
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	var games := _find_games()
	if games.is_empty():
		var empty := Label.new()
		empty.text = "Henüz mini oyun yok"
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.add_theme_font_size_override("font_size", 48)
		list.add_child(empty)
	for file in games:
		var button := _make_button(file.get_basename().capitalize())
		button.pressed.connect(_start_game.bind(GAME_DIR.path_join(file)))
		list.add_child(button)
	_toggle_menu("GameMenu")

func _make_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, 110)
	button.add_theme_font_size_override("font_size", 48)
	return button

func _start_game(path: String) -> void:
	var packed := load(path) as PackedScene
	if packed == null:
		push_warning("RoomUI: oyun acilamadi: " + path)
		return
	_close_menus()
	_game_layer = CanvasLayer.new()
	_game_layer.layer = 10
	var back := ColorRect.new()
	back.color = Color(0.12, 0.12, 0.16)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_game_layer.add_child(back)
	_game_layer.add_child(packed.instantiate())
	var close := _make_button("Kapat")
	close.position = Vector2(30, 30)
	close.size = Vector2(240, 110)
	close.pressed.connect(_close_game)
	_game_layer.add_child(close)
	main.add_child(_game_layer)
	_set_main_active(false)

func _close_game() -> void:
	if _game_layer:
		_game_layer.queue_free()
		_game_layer = null
	_set_main_active(true)

# Mini oyun acikken kedi dokunusu ve oda kaydirma kapali
func _set_main_active(active: bool) -> void:
	ui.visible = active
	for node in [cat_rig, switcher]:
		if node:
			node.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED

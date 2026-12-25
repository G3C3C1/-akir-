extends Node

@export var cat_y: float = 1125.0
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
var stats: Dictionary = {"food": 85.0, "energy": 90.0, "clean": 75.0}
var _save_timer: float = 0.0
var _ring_tween: Tween
var _mic_note: String = ""

const SAVE_PATH := "user://tekir.cfg"
const DECAY := {"food": 0.05, "energy": 0.03, "clean": 0.02} # saniyede yuzde
const THEME_PATH := "res://assets/ui/ui_theme.tres"

@onready var main: Node = get_parent().get_parent()
@onready var ui: CanvasLayer = get_parent()
@onready var switcher: Node = main.get_node_or_null("RoomSwitcher")
@onready var voice: Node = main.get_node_or_null("VoiceRepeater")
@onready var cat_rig: Node2D = main.get_node_or_null("CatRig")

func _ready() -> void:
	if cat_rig:
		cat_rig.position.y = cat_y
	_style_room_label()
	for i in ICONS.size():
		_connect_button("TopBar/" + ICONS[i], _go.bind(i))
	_connect_button("SalonPanel/SleepButton", _toggle_sleep)
	_connect_button("SalonPanel/SoundButton", _toggle_menu.bind("SoundMenu"))
	var mic := _mic_button()
	if mic:
		mic.toggled.connect(_on_mic_toggled)
	_setup_voice()
	_connect_button("MutfakPanel/PrevButton", _step_food.bind(-1))
	_connect_button("MutfakPanel/NextButton", _step_food.bind(1))
	_connect_button("MutfakPanel/FoodButton", _toggle_menu.bind("FoodMenu"))
	_connect_button("MutfakPanel/EatButton", _eat)
	_connect_button("BanyoPanel/BathButton", _bath)
	_connect_button("ParkPanel/PlayButton", _open_games)
	_fill_food_menu()
	_step_food(0)
	if switcher and switcher.has_signal("room_changed"):
		switcher.room_changed.connect(_on_room_changed)
		_room = switcher.current_index
	else:
		push_warning("RoomUI: RoomSwitcher bulunamadi.")
	_show_room(_room)
	_update_badges()

func _process(delta: float) -> void:
	for key in stats:
		var rate: float = DECAY[key]
		if key == "energy" and sleeping:
			rate = -2.0
		stats[key] = clampf(stats[key] - rate * delta, 0.0, 100.0)
	_update_badges()
	_save_timer += delta
	if _save_timer >= 10.0:
		_save()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save()

func _update_badges() -> void:
	for entry in [["Food", "food"], ["Energy", "energy"], ["Clean", "clean"]]:
		var label := ui.get_node_or_null("Badges/%s/Box/Value" % entry[0]) as Label
		if label:
			label.text = "%d%%" % roundi(stats[entry[1]])

func _add_stat(key: String, amount: float) -> void:
	stats[key] = clampf(stats[key] + amount, 0.0, 100.0)
	_save()

func _load() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	for key in stats:
		stats[key] = clampf(float(config.get_value("stats", key, stats[key])), 0.0, 100.0)
	if voice:
		voice.set_pitch(float(config.get_value("voice", "pitch", voice.pitch)))
		voice.threshold_db = float(config.get_value("voice", "threshold_db", voice.threshold_db))

func _save() -> void:
	_save_timer = 0.0
	var config := ConfigFile.new()
	for key in stats:
		config.set_value("stats", key, stats[key])
	if voice:
		config.set_value("voice", "pitch", voice.pitch)
		config.set_value("voice", "threshold_db", voice.threshold_db)
	config.save(SAVE_PATH)

func _style_room_label() -> void:
	var label := ui.get_node_or_null("RoomLabel") as Label
	if label == null:
		return
	if ResourceLoader.exists(THEME_PATH):
		label.theme = load(THEME_PATH)
	label.theme_type_variation = &"RoomPill"
	for key in ["font_size", "outline_size"]:
		label.remove_theme_font_size_override(key)
		label.remove_theme_constant_override(key)
	label.remove_theme_color_override("font_outline_color")
	label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	label.position = Vector2(37, 253)
	label.size = Vector2(220, 76)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

# --- Mikrofon ---
func _mic_button() -> Button:
	return ui.get_node_or_null("SalonPanel/TalkButton") as Button

func _setup_voice() -> void:
	_load()
	if voice == null or not voice.has_signal("state_changed"):
		push_warning("RoomUI: VoiceRepeater bulunamadi.")
		return
	voice.state_changed.connect(_on_voice_state)
	voice.mic_failed.connect(_on_mic_failed)
	var pitch := ui.get_node_or_null("SoundMenu/List/PitchSlider") as HSlider
	if pitch:
		pitch.value = voice.pitch
		pitch.value_changed.connect(func(v: float) -> void:
			voice.set_pitch(v)
			_save())
	var sense := ui.get_node_or_null("SoundMenu/List/SenseSlider") as HSlider
	if sense:
		# Saga kaydirinca daha hassas (esik daha dusuk)
		sense.value = -voice.threshold_db
		sense.value_changed.connect(func(v: float) -> void:
			voice.threshold_db = -v
			_save())
	_on_voice_state(voice.state)

func _on_mic_toggled(pressed: bool) -> void:
	_mic_note = ""
	if pressed:
		_wake()
		_close_menus()
	if voice:
		voice.set_enabled(pressed)

func _on_mic_failed(_reason: String) -> void:
	_mic_note = "Mikrofon yok"
	_on_voice_state(0)

func _on_voice_state(state: int) -> void:
	var mic := _mic_button()
	if mic:
		mic.set_pressed_no_signal(state != 0)
	var caption := ui.get_node_or_null("SalonPanel/TalkLabel") as Label
	if caption:
		var texts: Array[String] = ["Konuş", "Dinliyor", "Duyuyorum", "Tekrarlıyor", "Dinliyor"]
		caption.text = _mic_note if state == 0 and _mic_note != "" else texts[state]
	_set_rings(state != 0)

func _set_rings(active: bool) -> void:
	var rings := ui.get_node_or_null("SalonPanel/Rings") as Control
	if rings == null or rings.visible == active:
		return
	rings.visible = active
	if _ring_tween:
		_ring_tween.kill()
		_ring_tween = null
	rings.scale = Vector2.ONE
	if active:
		_ring_tween = rings.create_tween().set_loops()
		_ring_tween.tween_property(rings, "scale", Vector2(1.08, 1.08), 0.6).set_trans(Tween.TRANS_SINE)
		_ring_tween.tween_property(rings, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_SINE)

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
		var button := ui.get_node_or_null("TopBar/" + ICONS[i]) as Button
		if button:
			button.set_pressed_no_signal(i == current)

func _close_menus() -> void:
	for menu_name in ["FoodMenu", "GameMenu", "SoundMenu"]:
		var menu := ui.get_node_or_null(menu_name) as CanvasItem
		if menu:
			menu.visible = false

func _toggle_menu(menu_name: String) -> void:
	var menu := ui.get_node_or_null(menu_name) as CanvasItem
	if menu:
		var open := not menu.visible
		_close_menus()
		menu.visible = open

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
	var button := ui.get_node_or_null("SalonPanel/SleepButton") as Button
	if button:
		button.set_pressed_no_signal(sleeping)
	var caption := ui.get_node_or_null("SalonPanel/SleepLabel") as Label
	if caption:
		caption.text = "Uyandır" if sleeping else "Uyu"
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
	var button := ui.get_node_or_null("MutfakPanel/FoodButton") as Button
	if button:
		button.text = FOODS[food_index]

func _eat() -> void:
	if _action and _action.is_running():
		return
	_close_menus()
	_add_stat("food", 15.0)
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
	_add_stat("clean", 25.0)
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
	if ResourceLoader.exists(THEME_PATH):
		close.theme = load(THEME_PATH)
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

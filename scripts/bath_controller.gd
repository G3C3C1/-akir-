extends "res://scripts/drag_base.gd"
## Banyo: sabun + dus basligi, kir ve kopuk durumu.

signal bath_state_changed(dirt: float, foam: float)
signal became_clean

@export_range(0.0, 100.0) var dirt: float = 40.0
@export_range(0.0, 100.0) var foam: float = 0.0
@export var soap_rate: float = 28.0 # kopuk / sn (sabun kedide gezerken)
@export var rinse_rate: float = 22.0 # durulama / sn
@export var passive_dirt_per_min: float = 2.0
@export var game_dirt: float = 10.0 # her mini oyun sonrasi
@export var food_dirt: float = 3.0 # her yemek sonrasi

const SAVE_PATH := "user://bath.cfg"
const TOOL_SIZE := 210.0

var _tool: String = ""
var _tool_pos: Vector2 = Vector2.ZERO
var _moved: float = 0.0
var _move_timer: float = 0.0
var _buttons: Dictionary = {}
var _ghost: Control
var _info: Label
var _overlay: Node2D
var _spots: PackedVector2Array = PackedVector2Array()
var _bubbles: PackedVector2Array = PackedVector2Array()
var _foam_fx: CPUParticles2D
var _water_fx: CPUParticles2D
var _save_timer: float = 0.0
var _shown: Vector2 = Vector2(-1, -1)
var _game_open: bool = false

func _ready() -> void:
	_setup_refs()
	_load_state()
	_build.call_deferred()

func _build() -> void:
	if ui == null:
		return
	var panel := ui.get_node_or_null("BanyoPanel") as Control
	if panel == null:
		push_warning("Bath: BanyoPanel yok")
		return
	var style_source := panel.find_child("BathButton", true, false) as Button
	_buttons["soap"] = _make_tool("soap", style_source, 0.0, 30.0)
	_buttons["shower"] = _make_tool("shower", style_source, 1.0, -30.0 - TOOL_SIZE)

	_info = Label.new()
	_info.anchor_top = 1.0
	_info.anchor_bottom = 1.0
	_info.anchor_right = 1.0
	_info.offset_top = -310.0
	_info.offset_bottom = -240.0
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info.add_theme_font_size_override("font_size", 40)
	_info.add_theme_constant_override("outline_size", 12)
	_info.add_theme_color_override("font_outline_color", Color.BLACK)
	ui.add_child(_info)

	_ghost = Control.new()
	_ghost.size = Vector2.ONE * TOOL_SIZE
	_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ghost.visible = false
	_ghost.draw.connect(func() -> void: _draw_tool(_ghost, _tool))
	ui.add_child(_ghost)

	_foam_fx = _particles(_dot_texture(40), Color(1, 1, 1, 0.85), 40, 1.0, Vector2(0, -80), 130.0)
	_water_fx = _particles(_dot_texture(14), Color(0.45, 0.75, 1.0, 0.9), 90, 0.6, Vector2(0, 1500), 120.0)
	_water_fx.direction = Vector2.DOWN
	_water_fx.spread = 18.0
	_water_fx.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_water_fx.emission_rect_extents = Vector2(55, 5)

	_build_overlay()
	panel.visibility_changed.connect(_on_panel_visibility.bind(panel))
	ui.visibility_changed.connect(_on_ui_visibility)
	var food := main.get_node_or_null("FoodDrag")
	if food and food.has_signal("food_eaten"):
		food.food_eaten.connect(func(_id: String) -> void: add_dirt(food_dirt))
	_on_panel_visibility(panel)
	_refresh(true)

func _make_tool(kind: String, style_source: Button, anchor_x: float, offset_x: float) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	_copy_style(style_source, b)
	b.anchor_left = anchor_x
	b.anchor_right = anchor_x
	b.anchor_top = 1.0
	b.anchor_bottom = 1.0
	b.offset_left = offset_x
	b.offset_right = offset_x + TOOL_SIZE
	b.offset_top = -540.0
	b.offset_bottom = -540.0 + TOOL_SIZE
	var art := Control.new()
	art.name = "Art"
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.draw.connect(func() -> void: _draw_tool(art, kind))
	b.add_child(art)
	b.button_down.connect(_start_drag.bind(kind))
	ui.add_child(b)
	return b

func _draw_tool(c: CanvasItem, kind: String) -> void:
	if kind == "soap":
		var box := StyleBoxFlat.new()
		box.bg_color = Color(1.0, 0.6, 0.75)
		box.border_color = Color.WHITE
		box.set_border_width_all(6)
		box.set_corner_radius_all(36)
		c.draw_style_box(box, Rect2(35, 70, 140, 90))
		for bubble in [Vector3(60, 55, 18), Vector3(95, 38, 12), Vector3(150, 52, 22)]:
			c.draw_circle(Vector2(bubble.x, bubble.y), bubble.z, Color(1, 1, 1, 0.85))
	else:
		c.draw_line(Vector2(170, 30), Vector2(112, 92), Color(0.7, 0.75, 0.82), 26.0, true)
		c.draw_colored_polygon(PackedVector2Array([Vector2(80, 75), Vector2(130, 75), Vector2(165, 135), Vector2(45, 135)]), Color(0.85, 0.9, 0.95))
		for i in 4:
			c.draw_circle(Vector2(63 + i * 28, 162), 9.0, Color(0.45, 0.75, 1.0))

# --- Surukleme ---
func _start_drag(kind: String) -> void:
	if dragging:
		return
	_tool = kind
	dragging = true
	_moved = 0.0
	_move_timer = 0.0
	_lock_world()
	_buttons[kind].get_node("Art").visible = false
	_tool_pos = _buttons[kind].get_global_rect().get_center()
	_ghost.visible = true
	_ghost.queue_redraw()
	_drag_moved(get_viewport().get_mouse_position())

func _drag_moved(pos: Vector2) -> void:
	var center := pos + Vector2(0, -80)
	_moved += center.distance_to(_tool_pos)
	_move_timer = 0.15
	_tool_pos = center
	_ghost.global_position = center - _ghost.size / 2.0

func _drag_released(_pos: Vector2) -> void:
	_end_tool(true)

func _drag_cancelled() -> void:
	_end_tool(false)

func _end_tool(animate: bool) -> void:
	_foam_fx.emitting = false
	_water_fx.emitting = false
	var button: Button = _buttons[_tool]
	var ghost := _ghost
	var done := func() -> void:
		button.get_node("Art").visible = true
		if not dragging:
			ghost.visible = false
	if animate:
		var tw := ghost.create_tween()
		tw.tween_property(ghost, "global_position", button.get_global_rect().position, 0.2)
		tw.tween_callback(done)
	else:
		done.call()
	_save_state()

# --- Durum ---
func _process(delta: float) -> void:
	if passive_dirt_per_min > 0.0 and not (dragging and _tool == "shower"):
		dirt = minf(dirt + passive_dirt_per_min / 60.0 * delta, 100.0)
	if dragging:
		_use_tool(delta)
	_save_timer += delta
	if _save_timer >= 10.0:
		_save_timer = 0.0
		_save_state()
	_refresh()

func _use_tool(delta: float) -> void:
	var on_cat := _over_cat(_tool_pos)
	var world := _to_world(_tool_pos)
	_move_timer -= delta
	if _tool == "soap":
		var scrubbing := on_cat and _move_timer > 0.0 and _moved > 4.0
		_foam_fx.global_position = world
		_foam_fx.emitting = scrubbing
		if scrubbing:
			foam = minf(foam + soap_rate * delta, 100.0)
	else:
		_water_fx.global_position = world + Vector2(0, 50)
		_water_fx.emitting = true
		if on_cat:
			var before := dirt
			# Kopuklu yikama kiri cok daha hizli cikarir
			var power := 1.0 if foam > 0.0 else 0.25
			dirt = maxf(dirt - rinse_rate * power * delta, 0.0)
			foam = maxf(foam - rinse_rate * delta, 0.0)
			if before > 0.0 and dirt <= 0.0:
				_celebrate()

func add_dirt(amount: float) -> void:
	dirt = clampf(dirt + amount, 0.0, 100.0)
	_save_state()

func _celebrate() -> void:
	became_clean.emit()
	_react("play_happy")
	if cat_rig == null:
		return
	var base := cat_rig.rotation
	var tw := cat_rig.create_tween()
	for i in 6:
		tw.tween_property(cat_rig, "rotation", base + (0.09 if i % 2 == 0 else -0.09), 0.06)
	tw.tween_property(cat_rig, "rotation", base, 0.08)

func _refresh(force: bool = false) -> void:
	var now := Vector2(floorf(dirt), floorf(foam))
	if not force and now == _shown:
		return
	_shown = now
	if _info:
		_info.text = "Kir %%%d    Köpük %%%d" % [ceili(dirt), ceili(foam)]
	if _overlay:
		_overlay.queue_redraw()
	bath_state_changed.emit(dirt, foam)

# --- Kedi uzerindeki kir lekeleri ve kopuk ---
func _build_overlay() -> void:
	var body := _body()
	if body == null or body.texture == null:
		return
	var rect := body.get_rect()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 3000:
		var p := rect.position + Vector2(rng.randf(), rng.randf()) * rect.size
		# Yuz bolgesi temiz kalsin
		if not body.is_pixel_opaque(p) or p.distance_to(Vector2(28, -260)) < 260.0:
			continue
		if _spots.size() < 14:
			_spots.append(p)
		elif _bubbles.size() < 60:
			_bubbles.append(p)
		else:
			break
	_overlay = Node2D.new()
	_overlay.name = "BathOverlay"
	_overlay.z_index = 1
	_overlay.draw.connect(_draw_overlay)
	body.add_child(_overlay)

func _draw_overlay() -> void:
	var alpha := dirt / 100.0 * 0.7
	for i in _spots.size():
		var p := _spots[i]
		_overlay.draw_circle(p, 34.0 + (i % 3) * 14.0, Color(0.3, 0.19, 0.08, alpha * 0.6))
		_overlay.draw_circle(p + Vector2(22, 12), 22.0, Color(0.25, 0.15, 0.06, alpha))
	for i in int(_bubbles.size() * foam / 100.0):
		var p := _bubbles[i]
		_overlay.draw_circle(p, 30.0 + (i % 4) * 9.0, Color(1, 1, 1, 0.82))
		_overlay.draw_circle(p + Vector2(-10, -10), 9.0, Color(0.8, 0.92, 1.0, 0.9))

# --- Gorunurluk ---
func _on_panel_visibility(panel: Control) -> void:
	var on := panel.visible
	if not on:
		cancel_drag()
	for b in _buttons.values():
		b.visible = on
	_info.visible = on

# Mini oyun UI'yi gizler; geri donunce kedi biraz kirlenir
func _on_ui_visibility() -> void:
	if not ui.visible:
		cancel_drag()
		_game_open = true
	elif _game_open:
		_game_open = false
		add_dirt(game_dirt)

# --- Kayit ---
func _load_state() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	var away := _minutes_since(float(cfg.get_value("bath", "time", 0.0)))
	dirt = clampf(float(cfg.get_value("bath", "dirt", dirt)) + away * passive_dirt_per_min, 0.0, 100.0)
	foam = clampf(float(cfg.get_value("bath", "foam", 0.0)), 0.0, 100.0)

func _minutes_since(since: float) -> float:
	if since <= 0.0:
		return 0.0
	return maxf(Time.get_unix_time_from_system() - since, 0.0) / 60.0

func _save_state() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("bath", "dirt", dirt)
	cfg.set_value("bath", "foam", foam)
	cfg.set_value("bath", "time", Time.get_unix_time_from_system())
	cfg.save(SAVE_PATH)

func _exit_tree() -> void:
	_save_state()

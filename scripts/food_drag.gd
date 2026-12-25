extends "res://scripts/drag_base.gd"
## MutfakPanel: tum yiyecekler kaydirilabilir seritte; karti yukari cek ve kedinin agzina birak.
## Yatay kaydir: serit. Yukari cek veya basili tut: surukle. Dokun: sec. "Ye": secileni yedir.

signal food_eaten(food_id: String)

const FOOD_DIR := "res://assets/foods/"
const FALLBACK_DIR := "res://assets/Foods/"
const EXTENSIONS: Array[String] = ["png", "jpg", "jpeg", "webp", "svg"]
const KNOWN: Array[String] = ["simit_cay", "lahmacun", "menemen", "cig_kofte", "baklava"]
const NAMES: Dictionary = {
	"simit_cay": "Simit & Çay", "lahmacun": "Lahmacun", "menemen": "Menemen",
	"cig_kofte": "Çiğ Köfte", "baklava": "Baklava",
}
const GHOST_SIZE := 260.0
const LIFT := Vector2(0, -90) # Gorsel parmagin altinda kalmasin
const CARD := Vector2(187, 167)
const GAP := 10.0
const HOLD_SECONDS := 0.25

var foods: Array[Dictionary] = [] # {id, name, tex}
var food_index: int = 0
var _cards: Array[Button] = []
var _clip: Control
var _row: HBoxContainer
var _name_button: Button
var _ghost: TextureRect
var _busy: bool = false
var _look_nodes: Dictionary = {}
var _rig_rotation: float = 0.0
var _press_index: int = -1
var _press_pos: Vector2 = Vector2.ZERO
var _press_time: float = 0.0
var _row_start: float = 0.0
var _scrolling: bool = false

func _ready() -> void:
	_setup_refs()
	_build.call_deferred()

# --- Tarama ---
func _scan_dir(dir: String, found: Dictionary) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for file in ResourceLoader.list_directory(dir):
		if not file.get_extension().to_lower() in EXTENSIONS:
			continue
		var id := file.get_basename().to_lower()
		var path := dir + file
		if found.has(id) or _import_failed(path) or not ResourceLoader.exists(path):
			continue
		var tex := load(path) as Texture2D
		if tex:
			found[id] = _shrink(tex)

# Ice aktarilamayan (bozuk) gorseli load() etme: Cikti paneline hata basar
func _import_failed(path: String) -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(path + ".import") != OK:
		return false
	return not cfg.get_value("remap", "valid", true)

# 2048px gorseller kartlarda titremesin ve bellek yemesin
func _shrink(tex: Texture2D) -> Texture2D:
	var img := tex.get_image()
	if img == null or img.is_empty() or maxi(img.get_width(), img.get_height()) <= 384:
		return tex
	if img.is_compressed() and img.decompress() != OK:
		return tex
	var k := 384.0 / maxi(img.get_width(), img.get_height())
	img.resize(maxi(1, int(img.get_width() * k)), maxi(1, int(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(_trim(img))

# Saydam kenar boslugunu kirp: yemek kartta buyuk gorunsun
func _trim(img: Image) -> Image:
	var lo := Vector2i(img.get_width(), img.get_height())
	var hi := Vector2i.ZERO
	for y in range(0, img.get_height(), 3):
		for x in range(0, img.get_width(), 3):
			if img.get_pixel(x, y).a > 0.2:
				lo = lo.min(Vector2i(x, y))
				hi = hi.max(Vector2i(x, y))
	if hi.x <= lo.x or hi.y <= lo.y:
		return img
	return img.get_region(Rect2i(lo, hi - lo).grow(6).intersection(Rect2i(Vector2i.ZERO, img.get_size())))

func _scan() -> void:
	var found: Dictionary = {}
	_scan_dir(FOOD_DIR, found)
	if found.is_empty():
		_scan_dir(FALLBACK_DIR, found)
	var ids: Array = KNOWN.duplicate()
	for id in found:
		if not id in ids:
			ids.append(id)
	foods.clear()
	for id in ids:
		# Eksik/bozuk dosya: renkli daire + ad
		var tex: Texture2D = found[id] if found.has(id) else _dot_texture(128)
		foods.append({"id": id, "name": NAMES.get(id, str(id).capitalize()), "tex": tex, "missing": not found.has(id)})

# --- Arayuz ---
func _build() -> void:
	var panel := ui.get_node_or_null("MutfakPanel") as Control if ui else null
	if panel == null:
		push_warning("FoodDrag: MutfakPanel yok")
		return
	_scan()

	var strip := Panel.new()
	strip.name = "FoodStrip"
	strip.theme_type_variation = &"GlassPanel"
	strip.position = Vector2(37, 1500)
	strip.size = Vector2(1006, 191)
	panel.add_child(strip)
	_clip = Control.new()
	_clip.clip_contents = true
	_clip.position = Vector2(14, 12)
	_clip.size = Vector2(978, CARD.y)
	_clip.mouse_filter = Control.MOUSE_FILTER_PASS
	strip.add_child(_clip)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", int(GAP))
	_row.mouse_filter = Control.MOUSE_FILTER_PASS
	_clip.add_child(_row)
	for i in foods.size():
		_cards.append(_make_card(i))

	_name_button = panel.get_node_or_null("FoodButton") as Button
	if _name_button:
		_name_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var prev := panel.get_node_or_null("PrevButton") as BaseButton
	var next := panel.get_node_or_null("NextButton") as BaseButton
	var eat := panel.get_node_or_null("EatButton") as BaseButton
	if prev:
		prev.pressed.connect(_step.bind(-1))
	if next:
		next.pressed.connect(_step.bind(1))
	if eat:
		eat.pressed.connect(feed_selected)
	panel.visibility_changed.connect(cancel_drag)

	_ghost = TextureRect.new()
	_ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ghost.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ghost.size = Vector2.ONE * GHOST_SIZE
	_ghost.pivot_offset = _ghost.size / 2.0
	_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ghost.visible = false
	ui.add_child(_ghost)
	_select(0)

func _make_card(index: int) -> Button:
	var card := Button.new()
	card.name = "Card_" + str(foods[index]["id"])
	card.focus_mode = Control.FOCUS_NONE
	card.custom_minimum_size = CARD
	card.tooltip_text = foods[index]["name"]
	var art := TextureRect.new()
	art.name = "Art"
	art.texture = foods[index]["tex"]
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.position = Vector2(8, 4)
	art.size = CARD - Vector2(16, 40 if foods[index]["missing"] else 8)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(art)
	if foods[index]["missing"]:
		var label := Label.new()
		label.text = foods[index]["name"]
		label.clip_text = true
		label.position = Vector2(4, CARD.y - 36)
		label.size = Vector2(CARD.x - 8, 30)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 24)
		card.add_child(label)
	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_press(index, card.get_global_transform() * event.position))
	_row.add_child(card)
	return card

func _select(index: int) -> void:
	if foods.is_empty():
		return
	food_index = posmod(index, foods.size())
	for i in _cards.size():
		_cards[i].modulate = Color(1.0, 0.85, 0.4) if i == food_index else Color.WHITE
	if _name_button:
		_name_button.text = foods[food_index]["name"]
	# Secili kart gorunur olsun
	var left := food_index * (CARD.x + GAP)
	if left + _row.position.x < 0.0:
		_scroll_to(-left)
	elif left + CARD.x + _row.position.x > _clip.size.x:
		_scroll_to(_clip.size.x - left - CARD.x)

func _scroll_to(x: float) -> void:
	var width := foods.size() * (CARD.x + GAP) - GAP
	_row.position.x = clampf(x, minf(_clip.size.x - width, 0.0), 0.0)

func _step(step: int) -> void:
	if not dragging and not _busy:
		_select(food_index + step)

func _card_center(index: int) -> Vector2:
	return _cards[index].get_global_rect().get_center()

# --- Dokunma ayrimi: sec / kaydir / surukle ---
func _press(index: int, pos: Vector2) -> void:
	if dragging or _busy:
		return
	_press_index = index
	_press_pos = pos
	_press_time = 0.0
	_row_start = _row.position.x
	_scrolling = false

func _process(delta: float) -> void:
	if _press_index >= 0 and not _scrolling:
		_press_time += delta
		if _press_time >= HOLD_SECONDS:
			_start_drag(_press_index, _press_pos)

func _input(event: InputEvent) -> void:
	if dragging:
		super(event)
		return
	if _press_index < 0:
		return
	if event is InputEventMouseMotion:
		var d: Vector2 = event.position - _press_pos
		if not _scrolling and d.y < -24.0 and absf(d.y) > absf(d.x) * 0.7:
			_start_drag(_press_index, event.position)
		elif _scrolling or absf(d.x) > 24.0:
			_scrolling = true
			_scroll_to(_row_start + d.x)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		if not _scrolling:
			_select(_press_index)
		_press_index = -1

func cancel_drag() -> void:
	_press_index = -1
	super()

func _start_drag(index: int, pos: Vector2) -> void:
	_press_index = -1
	_select(index)
	dragging = true
	_lock_world()
	_save_look()
	_show_ghost(pos + LIFT)
	_drag_moved(pos)

func _show_ghost(center: Vector2) -> void:
	_ghost.texture = foods[food_index]["tex"]
	_ghost.scale = Vector2.ONE
	_ghost.global_position = center - _ghost.size / 2.0
	_ghost.visible = true
	_cards[food_index].get_node("Art").visible = false

func _hide_ghost() -> void:
	_ghost.visible = false
	for card in _cards:
		card.get_node("Art").visible = true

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
		_return_to_card()

func _drag_cancelled() -> void:
	_look_reset()
	_hide_ghost()

func _return_to_card() -> void:
	_busy = true
	var target := _card_center(food_index) - _ghost.size / 2.0
	var tw := _ghost.create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_ghost, "global_position", target, 0.35)
	tw.tween_property(_ghost, "scale", Vector2.ONE * 0.6, 0.35)
	await tw.finished
	_hide_ghost()
	_busy = false

# "Ye" butonu
func feed_selected() -> void:
	if dragging or _busy or cat_rig == null or foods.is_empty():
		return
	_show_ghost(_card_center(food_index))
	_eat()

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
	var dir := ((_to_world(screen_pos) - head) / 500.0).limit_length(1.0)
	for node in _look_nodes:
		var amount := Vector2(26, 18) if node.name == &"Eyes" else Vector2(10, 7)
		node.position = _look_nodes[node] + dir * amount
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
	tw.tween_property(_ghost, "global_position", screen - _ghost.size / 2.0, 0.25)
	tw.tween_property(_ghost, "scale", Vector2.ONE * 0.15, 0.35)
	await tw.finished
	_hide_ghost()
	_burst(_dot_texture(16), Color(0.85, 0.6, 0.25), 30, mouth, Vector2(0, 1200), 320.0)
	_burst(_dot_texture(48, true), Color(1.0, 0.3, 0.45), 10, mouth + Vector2(0, -150), Vector2(0, -250), 200.0)
	food_eaten.emit(foods[food_index]["id"])
	await _chew()
	_react("play_happy")
	_busy = false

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

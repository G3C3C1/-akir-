extends Node
## Ust barlar (Aclik, Sikilma, Kirlenme) ve kedinin bunlara tepkisi. Veri: Main/Stats.

const THEME_PATH := "res://assets/ui/ui_theme.tres"
const BAD := 70 # Bu yuzde ve ustunde kedi sikayet eder
const BARS: Array[Dictionary] = [
	{"key": "hunger", "title": "Açlık", "say": "Acıktım!", "face": "shocked"},
	{"key": "boredom", "title": "Sıkılma", "say": "Sıkıldım...", "face": "relaxed"},
	{"key": "dirt", "title": "Kirlenme", "say": "Kirlendim!", "face": "angry"},
]

var _main: Node
var _stats: Node
var _labels: Dictionary = {}
var _bars: Dictionary = {}
var _fills: Dictionary = {}
var _shown: Dictionary = {}
var _bubble: Label
var _timer: float = 3.0

func _ready() -> void:
	_main = get_parent()
	_stats = _main.get_node_or_null("Stats")
	_build.call_deferred()

func _build() -> void:
	var ui := _main.get_node_or_null("UI")
	if ui == null or _stats == null:
		push_warning("StatHud: UI veya Stats yok")
		return
	# Eski Tokluk/Temizlik rozetlerinin yerini barlar aliyor (Enerji rozeti kalir)
	for old in ["Badges/Food", "Badges/Clean"]:
		var node := ui.get_node_or_null(old) as CanvasItem
		if node:
			node.visible = false

	var row := HBoxContainer.new()
	row.name = "StatBars"
	row.position = Vector2(37, 345)
	row.size = Vector2(1006, 96)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	if ResourceLoader.exists(THEME_PATH):
		row.theme = load(THEME_PATH)
	for data in BARS:
		row.add_child(_make_bar(data))
	ui.add_child(row)

	_bubble = Label.new()
	_bubble.name = "MoodBubble"
	_bubble.theme = row.theme
	_bubble.theme_type_variation = &"CaptionLabel"
	_bubble.position = Vector2(0, 460)
	_bubble.size = Vector2(1080, 60)
	_bubble.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(_bubble)

	_stats.changed.connect(_on_changed)
	for data in BARS:
		_on_changed(data["key"], _stats.get_value(data["key"]))

func _make_bar(data: Dictionary) -> Control:
	var pill := PanelContainer.new()
	pill.name = str(data["key"]).capitalize()
	pill.theme_type_variation = &"Pill"
	pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(box)
	var label := Label.new()
	label.theme_type_variation = &"BadgeLabel"
	label.add_theme_font_size_override("font_size", 32)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	var bar := ProgressBar.new()
	bar.min_value = 0
	bar.max_value = 100
	bar.step = 1
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 18)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.35)
	back.set_corner_radius_all(9)
	var fill := back.duplicate() as StyleBoxFlat
	bar.add_theme_stylebox_override("background", back)
	bar.add_theme_stylebox_override("fill", fill)
	box.add_child(bar)
	_labels[data["key"]] = label
	_bars[data["key"]] = bar
	_fills[data["key"]] = fill
	return pill

func _on_changed(key: String, _value: float) -> void:
	if not _bars.has(key):
		return
	var v: int = _stats.percent(key)
	var before: int = _shown.get(key, -1)
	if v == before:
		return
	_shown[key] = v
	_bars[key].value = v
	for data in BARS:
		if data["key"] == key:
			_labels[key].text = "%s %%%d" % [data["title"], v]
	_fills[key].bg_color = Color(0.45, 0.85, 0.4) if v < 40 else (Color(1.0, 0.8, 0.25) if v < BAD else Color(1.0, 0.35, 0.3))
	_update_bubble()
	if before >= 0 and before < BAD and v >= BAD:
		_timer = 0.0 # Esik asildi: hemen tepki ver

# En kotu durum (esik ustunde) ya da bos sozluk
func _worst() -> Dictionary:
	var worst: Dictionary = {}
	var top := BAD - 1
	for data in BARS:
		var v: int = _shown.get(data["key"], 0)
		if v > top:
			top = v
			worst = data
	return worst

func _update_bubble() -> void:
	if _bubble:
		_bubble.text = _worst().get("say", "")

func _busy() -> bool:
	if _stats.sleeping:
		return true
	for path in ["FoodDrag", "BathController"]:
		var node := _main.get_node_or_null(path)
		if node and (node.dragging or node.get("_busy") == true):
			return true
	var voice := _main.get_node_or_null("VoiceRepeater")
	return voice != null and voice.get("state") != null and int(voice.get("state")) > 1

func _process(delta: float) -> void:
	if _stats == null or _bubble == null:
		return
	_timer -= delta
	if _timer > 0.0 or _busy():
		return
	_timer = 7.0
	var mood := _worst()
	var rig := _main.get_node_or_null("CatRig")
	var anim := rig.get_node_or_null("CatAnim") if rig else null
	if not mood.is_empty() and anim and anim.has_method("set_expression"):
		anim.set_expression(mood["face"], 1.6)

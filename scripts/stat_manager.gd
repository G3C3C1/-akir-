extends Node
## Tek durum kaynagi (Main/Stats). Aclik, sikilma, kir: yuksek = kotu. Enerji: yuksek = iyi.

signal changed(key: String, value: float)

const SAVE_PATH := "user://stats.cfg"
const OFFLINE_FACTOR := 0.25 # Oyun kapaliyken artis hizi

# Dakikada degisim (%)
var per_minute: Dictionary = {"hunger": 3.0, "boredom": 4.0, "dirt": 2.0, "energy": -1.8}
var values: Dictionary = {"hunger": 20.0, "boredom": 20.0, "dirt": 30.0, "energy": 90.0}
var paused: Dictionary = {} # or. {"dirt": true} dus altindayken
var sleeping: bool = false
var _save_timer: float = 0.0

func _ready() -> void:
	_load()
	_connect_food.call_deferred()

func _connect_food() -> void:
	var food := get_parent().get_node_or_null("FoodDrag")
	if food and food.has_signal("food_eaten"):
		food.food_eaten.connect(func(_id: String) -> void: apply_food())

func get_value(key: String) -> float:
	return values.get(key, 0.0)

# Ekranda gosterilen yuzde. Bar dolulugu ve yazi bunu kullanir.
func percent(key: String) -> int:
	return roundi(get_value(key))

func set_value(key: String, value: float) -> void:
	var v := clampf(value, 0.0, 100.0)
	if not values.has(key) or values[key] == v:
		return
	values[key] = v
	changed.emit(key, v)

func add(key: String, amount: float) -> void:
	set_value(key, get_value(key) + amount)

func apply_food() -> void:
	add("hunger", -20.0)
	add("boredom", -8.0) # mutluluk
	add("dirt", 3.0)
	save()

func apply_play() -> void:
	add("boredom", -25.0)
	add("dirt", 8.0)
	add("hunger", 5.0)
	add("energy", -5.0)
	save()

func apply_wash(amount: float) -> void:
	add("dirt", -amount)
	save()

func _process(delta: float) -> void:
	for key in values:
		if paused.get(key, false):
			continue
		var rate: float = per_minute[key]
		if key == "energy" and sleeping:
			rate = 120.0
		set_value(key, values[key] + rate / 60.0 * delta)
	_save_timer += delta
	if _save_timer >= 10.0:
		save()

func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		_migrate()
		return
	for key in values:
		values[key] = clampf(float(cfg.get_value("stats", key, values[key])), 0.0, 100.0)
	var since := float(cfg.get_value("meta", "time", 0.0))
	if since <= 0.0:
		return
	var minutes := maxf(Time.get_unix_time_from_system() - since, 0.0) / 60.0
	for key in ["hunger", "boredom", "dirt"]:
		values[key] = clampf(values[key] + per_minute[key] * minutes * OFFLINE_FACTOR, 0.0, 100.0)

# Eski kayitlar: tekir.cfg (food/energy/clean) ve bath.cfg (dirt)
func _migrate() -> void:
	var old := ConfigFile.new()
	if old.load("user://tekir.cfg") == OK:
		values["hunger"] = clampf(100.0 - float(old.get_value("stats", "food", 80.0)), 0.0, 100.0)
		values["energy"] = clampf(float(old.get_value("stats", "energy", 90.0)), 0.0, 100.0)
	var bath := ConfigFile.new()
	if bath.load("user://bath.cfg") == OK:
		values["dirt"] = clampf(float(bath.get_value("bath", "dirt", values["dirt"])), 0.0, 100.0)

func save() -> void:
	_save_timer = 0.0
	var cfg := ConfigFile.new()
	for key in values:
		cfg.set_value("stats", key, values[key])
	cfg.set_value("meta", "time", Time.get_unix_time_from_system())
	cfg.save(SAVE_PATH)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		save()

func _exit_tree() -> void:
	save()

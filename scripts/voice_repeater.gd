extends Node
## Bas-tut: start_listen() / stop_and_replay()   Otomatik: listen_for(saniye)

signal listening_started
signal replay_started
signal replay_finished
signal mic_failed(reason: String)

@export var cat_anim: Node # Bos kalirsa "CatAnim" aranir
@export var animation_player: AnimationPlayer # Istege bagli
@export var talk_animation: StringName = &"talk"
@export var talk_button: BaseButton # Bos kalirsa bir buton olusturulur
@export var create_button_if_missing: bool = true
@export_range(1.0, 2.5, 0.05) var pitch: float = 1.6
@export var max_record_seconds: float = 8.0
@export var min_record_seconds: float = 0.3
@export var silence_threshold: int = 500 # 0..32767

const RECORD_BUS := &"Record"
const VOICE_BUS := &"Voice"
const PERMISSION := "android.permission.RECORD_AUDIO"

var is_listening: bool = false
var is_replaying: bool = false
var _record: AudioEffectRecord
var _mic: AudioStreamPlayer
var _voice: AudioStreamPlayer
var _limit: Timer
var _mouth: Timer
var _mouth_open: bool = false
var _started_ms: int = 0

func _ready() -> void:
	_setup_buses()
	_mic = _ensure_player("MicPlayer")
	_mic.stream = AudioStreamMicrophone.new()
	_mic.bus = RECORD_BUS
	_voice = _ensure_player("VoicePlayer")
	_voice.bus = VOICE_BUS
	_voice.finished.connect(_on_replay_finished)
	_limit = Timer.new()
	_limit.one_shot = true
	_limit.timeout.connect(stop_and_replay)
	add_child(_limit)
	_mouth = Timer.new()
	_mouth.wait_time = 0.14
	_mouth.timeout.connect(_flap_mouth)
	add_child(_mouth)
	if talk_button == null:
		talk_button = get_node_or_null("../UI/SalonPanel/Row/TalkButton") as BaseButton
	if talk_button == null and create_button_if_missing:
		_create_button()
	if talk_button:
		# Sahnede zaten bagliysa ikinci kez baglama
		if not talk_button.button_down.is_connected(start_listen):
			talk_button.button_down.connect(start_listen)
		if not talk_button.button_up.is_connected(stop_and_replay):
			talk_button.button_up.connect(stop_and_replay)
	if OS.get_name() == "Android":
		get_tree().on_request_permissions_result.connect(_on_permission_result)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if is_listening:
			cancel_listen()

func _exit_tree() -> void:
	if is_listening:
		cancel_listen()

func start_listen() -> void:
	if is_listening:
		return
	if not _has_permission():
		return
	if not ProjectSettings.get_setting("audio/driver/enable_input", false):
		_fail("Project Settings > audio/driver/enable_input kapali. Ac ve yeniden baslat.")
		return
	if _record == null:
		_fail("Record bus'inda AudioEffectRecord yok.")
		return
	if is_replaying:
		_voice.stop()
		_on_replay_finished()
	_mic.play()
	_record.set_recording_active(true)
	is_listening = true
	_started_ms = Time.get_ticks_msec()
	_limit.start(max_record_seconds)
	_set_button_text("Dinliyorum...")
	listening_started.emit()

func listen_for(seconds: float = 3.0) -> void:
	start_listen()
	if is_listening:
		_limit.start(clampf(seconds, min_record_seconds, max_record_seconds))

func stop_and_replay() -> void:
	if not is_listening:
		return
	var seconds := (Time.get_ticks_msec() - _started_ms) / 1000.0
	var recording := _stop_recording()
	if seconds < min_record_seconds:
		return
	if recording == null or recording.data.is_empty():
		_fail("Mikrofondan veri gelmedi.")
		return
	replay(recording)

func cancel_listen() -> void:
	if is_listening:
		_stop_recording(false)

# Kaydi iptal eder ve calan sesi susturur (salondan cikinca)
func stop_all() -> void:
	cancel_listen()
	if is_replaying:
		_voice.stop()
		_on_replay_finished()

func replay(recording: AudioStreamWAV) -> void:
	if recording == null:
		return
	if _peak(recording) < silence_threshold:
		_fail("Ses duyulmadi (mikrofon kapali ya da cok sessiz).")
		return
	_voice.stream = recording
	_voice.play()
	is_replaying = true
	_set_button_text("Konusuyor...")
	_start_talking()
	replay_started.emit()

func _stop_recording(keep: bool = true) -> AudioStreamWAV:
	_limit.stop()
	is_listening = false
	var recording: AudioStreamWAV = null
	if _record:
		if keep:
			recording = _record.get_recording()
		_record.set_recording_active(false)
	_mic.stop()
	_set_button_text("Konuş")
	return recording

# Kayit 16 bit; en yuksek genligi ornekleyerek olcer.
func _peak(recording: AudioStreamWAV) -> int:
	if recording.format != AudioStreamWAV.FORMAT_16_BITS:
		return 32767
	var data := recording.data
	var highest := 0
	for i in range(0, data.size() - 1, 32):
		highest = maxi(highest, absi(data.decode_s16(i)))
	return highest

func _on_replay_finished() -> void:
	is_replaying = false
	_mouth.stop()
	if animation_player and animation_player.current_animation == talk_animation:
		animation_player.stop()
	if cat_anim and cat_anim.has_method("set_expression"):
		cat_anim.call("set_expression", "idle")
	_set_button_text("Konuş")
	replay_finished.emit()

func _start_talking() -> void:
	if animation_player and animation_player.has_animation(talk_animation):
		animation_player.play(talk_animation)
	if cat_anim == null and get_tree().current_scene:
		cat_anim = get_tree().current_scene.find_child("CatAnim", true, false)
	if cat_anim == null or not cat_anim.has_method("set_expression"):
		return
	# Konusma ifadesi: normal gozler + acik agiz
	var table = cat_anim.get("expressions")
	if table is Dictionary and table.has("idle") and table.has("shocked"):
		var talk: Dictionary = table["idle"].duplicate()
		talk["mouth"] = table["shocked"]["mouth"]
		talk["mouth_frame"] = table["shocked"]["mouth_frame"]
		table["talk"] = talk
	_mouth_open = false
	_flap_mouth()
	_mouth.start()

func _flap_mouth() -> void:
	_mouth_open = not _mouth_open
	if cat_anim and cat_anim.has_method("set_expression"):
		cat_anim.call("set_expression", "talk" if _mouth_open else "idle")

func _has_permission() -> bool:
	if OS.get_name() != "Android":
		return true
	if PERMISSION in OS.get_granted_permissions():
		return true
	OS.request_permission("RECORD_AUDIO")
	push_warning("Mikrofon izni istendi. Izin verip tekrar basili tut.")
	return false

func _on_permission_result(permission: String, granted: bool) -> void:
	if permission == PERMISSION and not granted:
		_fail("Mikrofon izni reddedildi. Android ayarlarindan izin ver.")

func _fail(reason: String) -> void:
	push_warning("VoiceRepeater: " + reason)
	_set_button_text("Mikrofon yok / ses yok")
	mic_failed.emit(reason)

func _setup_buses() -> void:
	var record_index := _ensure_bus(RECORD_BUS)
	AudioServer.set_bus_mute(record_index, true) # Mikrofon hoparlore geri donmesin
	_record = _find_effect(record_index, "AudioEffectRecord") as AudioEffectRecord
	if _record == null:
		push_warning("VoiceRepeater: AudioEffectRecord eksik, ekleniyor.")
		_record = AudioEffectRecord.new()
		AudioServer.add_bus_effect(record_index, _record)

	var voice_index := _ensure_bus(VOICE_BUS)
	var shift := _find_effect(voice_index, "AudioEffectPitchShift") as AudioEffectPitchShift
	if shift == null:
		push_warning("VoiceRepeater: AudioEffectPitchShift eksik, ekleniyor.")
		shift = AudioEffectPitchShift.new()
		AudioServer.add_bus_effect(voice_index, shift)
	shift.pitch_scale = pitch

func _ensure_bus(bus_name: StringName) -> int:
	var index := AudioServer.get_bus_index(bus_name)
	if index == -1:
		push_warning("VoiceRepeater: '%s' bus'i yok, olusturuluyor." % bus_name)
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus_name)
		AudioServer.set_bus_send(index, &"Master")
	return index

func _find_effect(bus_index: int, type_name: String) -> AudioEffect:
	for i in AudioServer.get_bus_effect_count(bus_index):
		var effect := AudioServer.get_bus_effect(bus_index, i)
		if effect.is_class(type_name):
			return effect
	return null

func _ensure_player(node_name: String) -> AudioStreamPlayer:
	var player := get_node_or_null(node_name) as AudioStreamPlayer
	if player == null:
		player = AudioStreamPlayer.new()
		player.name = node_name
		add_child(player)
	return player

func _create_button() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var button := Button.new()
	button.text = "Konuş"
	button.focus_mode = Control.FOCUS_NONE
	button.clip_text = true
	button.add_theme_font_size_override("font_size", 56)
	layer.add_child(button)
	button.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	button.offset_left = -360.0
	button.offset_right = 360.0
	button.offset_top = -200.0
	button.offset_bottom = -60.0
	talk_button = button

func _set_button_text(text: String) -> void:
	if talk_button is Button:
		(talk_button as Button).text = text

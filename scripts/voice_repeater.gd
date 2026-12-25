extends Node
## Ac/kapat mikrofon: set_enabled(true/false) veya toggle()
## Ses esigi asilinca kaydeder, sessizlikte keser, ince sesle tekrarlar.

signal state_changed(state: int)
signal mic_failed(reason: String)

enum State { OFF, LISTENING, CAPTURING, REPLAYING, COOLDOWN }

@export var cat_anim: Node # Bos kalirsa "CatAnim" aranir
@export var animation_player: AnimationPlayer # Istege bagli: "talk"
@export_range(1.0, 2.5, 0.05) var pitch: float = 1.6
@export_range(-60.0, -10.0, 1.0) var threshold_db: float = -35.0
@export var silence_seconds: float = 0.75
@export var max_record_seconds: float = 4.0
@export var min_voice_seconds: float = 0.2 # Tik/carpma seslerini ele
@export var pre_roll_seconds: float = 0.25 # Ilk hece kesilmesin
@export var cooldown_seconds: float = 0.4 # Hoparlor yankisi sonsun

const RECORD_BUS := &"Record"
const VOICE_BUS := &"Voice"
const PERMISSION := "android.permission.RECORD_AUDIO"

var state: int = State.OFF
var _capture: AudioEffectCapture
var _shift: AudioEffectPitchShift
var _mic: AudioStreamPlayer
var _voice: AudioStreamPlayer
var _mouth: Timer
var _mouth_open: bool = false
var _rate: float = 44100.0
var _pre := PackedFloat32Array()
var _samples := PackedFloat32Array()
var _voiced: int = 0
var _silent: int = 0
var _cooldown_left: float = 0.0
var _waiting_permission: bool = false
var _no_data_time: float = 0.0

func _ready() -> void:
	_rate = AudioServer.get_mix_rate()
	_setup_buses()
	_mic = _ensure_player("MicPlayer")
	_mic.stream = AudioStreamMicrophone.new()
	_mic.bus = RECORD_BUS
	_voice = _ensure_player("VoicePlayer")
	_voice.bus = VOICE_BUS
	_voice.finished.connect(_on_replay_finished)
	_mouth = Timer.new()
	_mouth.wait_time = 0.14
	_mouth.timeout.connect(_flap_mouth)
	add_child(_mouth)
	if OS.get_name() == "Android":
		get_tree().on_request_permissions_result.connect(_on_permission_result)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if state != State.OFF:
			set_enabled(false)

func is_enabled() -> bool:
	return state != State.OFF

func toggle() -> void:
	set_enabled(state == State.OFF)

func stop_all() -> void:
	set_enabled(false)

func set_pitch(value: float) -> void:
	pitch = value
	if _shift:
		_shift.pitch_scale = value

func set_enabled(enabled: bool) -> void:
	if enabled:
		_turn_on()
	else:
		_turn_off()

func _turn_on() -> void:
	if state != State.OFF:
		return
	if not _has_permission():
		state_changed.emit(state)
		return
	if not ProjectSettings.get_setting("audio/driver/enable_input", false):
		_fail("audio/driver/enable_input kapali. Ac ve yeniden baslat.")
		return
	if _capture == null:
		_fail("Record bus'inda AudioEffectCapture yok.")
		return
	_mic.play()
	_no_data_time = 0.0
	_listen_again()

func _turn_off() -> void:
	_waiting_permission = false
	var was := state
	state = State.OFF
	if was == State.REPLAYING:
		_voice.stop()
		_stop_talking()
	if _mic:
		_mic.stop()
	_samples.clear()
	_pre.clear()
	if was != State.OFF:
		state_changed.emit(state)

func _listen_again() -> void:
	_capture.clear_buffer()
	_samples.clear()
	_pre.clear()
	_voiced = 0
	_silent = 0
	_set_state(State.LISTENING)

func _set_state(value: int) -> void:
	state = value
	state_changed.emit(state)

func _process(delta: float) -> void:
	if state == State.OFF or _capture == null:
		return
	var available := _capture.get_frames_available()
	var frames := PackedVector2Array()
	if available > 0:
		frames = _capture.get_buffer(available)
	# Yanki kilidi: calarken ve hemen sonrasinda mikrofon verisi atilir
	if state == State.REPLAYING:
		return
	if state == State.COOLDOWN:
		_cooldown_left -= delta
		if _cooldown_left <= 0.0:
			_listen_again()
		return
	if frames.is_empty():
		_no_data_time += delta
		if _no_data_time > 3.0:
			_turn_off()
			_fail("Mikrofondan veri gelmiyor.")
		return
	_no_data_time = 0.0
	_feed(frames)

# Mikrofon karelerini isler (test icin de cagrilabilir)
func _feed(frames: PackedVector2Array) -> void:
	var block := int(_rate * 0.02)
	var start := 0
	while start < frames.size() and (state == State.LISTENING or state == State.CAPTURING):
		var chunk := PackedFloat32Array()
		var sum := 0.0
		for i in range(start, mini(start + block, frames.size())):
			var v := (frames[i].x + frames[i].y) * 0.5
			chunk.append(v)
			sum += v * v
		start += block
		var loud := linear_to_db(sqrt(sum / chunk.size())) > threshold_db
		if state == State.LISTENING:
			_pre.append_array(chunk)
			var keep := int(_rate * pre_roll_seconds)
			if _pre.size() > keep:
				_pre = _pre.slice(_pre.size() - keep)
			if loud:
				_samples = _pre.duplicate()
				_voiced = chunk.size()
				_silent = 0
				_set_state(State.CAPTURING)
		else:
			_samples.append_array(chunk)
			if loud:
				_voiced += chunk.size()
				_silent = 0
			else:
				_silent += chunk.size()
			if _silent >= int(_rate * silence_seconds) or _samples.size() >= int(_rate * max_record_seconds):
				_finish_capture()

func _finish_capture() -> void:
	if _voiced < int(_rate * min_voice_seconds):
		_listen_again()
		return
	# Sondaki sessizligin cogunu kirp
	var end := _samples.size() - maxi(0, _silent - int(_rate * 0.15))
	var data := PackedByteArray()
	data.resize(end * 2)
	for i in end:
		data.encode_s16(i * 2, int(clampf(_samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(_rate)
	wav.data = data
	_voice.stream = wav
	_voice.play()
	_set_state(State.REPLAYING)
	_start_talking()

func _on_replay_finished() -> void:
	if state != State.REPLAYING:
		return
	_stop_talking()
	_cooldown_left = cooldown_seconds
	_set_state(State.COOLDOWN)

func _start_talking() -> void:
	if animation_player and animation_player.has_animation(&"talk"):
		animation_player.play(&"talk")
	if cat_anim == null and get_tree().current_scene:
		cat_anim = get_tree().current_scene.find_child("CatAnim", true, false)
	if cat_anim == null:
		var rig := get_node_or_null("../CatRig")
		cat_anim = rig.get_node_or_null("CatAnim") if rig else null
	if cat_anim == null or not cat_anim.has_method("set_expression"):
		return
	var table = cat_anim.get("expressions")
	if table is Dictionary and table.has("idle") and table.has("shocked"):
		var talk: Dictionary = table["idle"].duplicate()
		talk["mouth"] = table["shocked"]["mouth"]
		talk["mouth_frame"] = table["shocked"]["mouth_frame"]
		table["talk"] = talk
	_mouth_open = false
	_flap_mouth()
	_mouth.start()

func _stop_talking() -> void:
	_mouth.stop()
	if animation_player and animation_player.current_animation == &"talk":
		animation_player.stop()
	if cat_anim and cat_anim.has_method("set_expression"):
		cat_anim.call("set_expression", "idle")

func _flap_mouth() -> void:
	_mouth_open = not _mouth_open
	if cat_anim and cat_anim.has_method("set_expression"):
		cat_anim.call("set_expression", "talk" if _mouth_open else "idle")

func _has_permission() -> bool:
	if OS.get_name() != "Android":
		return true
	if PERMISSION in OS.get_granted_permissions():
		return true
	_waiting_permission = true
	OS.request_permission("RECORD_AUDIO")
	return false

func _on_permission_result(permission: String, granted: bool) -> void:
	if permission != PERMISSION or not _waiting_permission:
		return
	_waiting_permission = false
	if granted:
		_turn_on()
	else:
		_fail("Mikrofon izni reddedildi. Android ayarlarindan izin ver.")

func _fail(reason: String) -> void:
	push_warning("VoiceRepeater: " + reason)
	mic_failed.emit(reason)
	state_changed.emit(state)

func _setup_buses() -> void:
	var record_index := _ensure_bus(RECORD_BUS)
	AudioServer.set_bus_mute(record_index, true) # Mikrofon hoparlore gitmesin
	_capture = _find_effect(record_index, "AudioEffectCapture") as AudioEffectCapture
	if _capture == null:
		push_warning("VoiceRepeater: AudioEffectCapture eksik, ekleniyor.")
		_capture = AudioEffectCapture.new()
		AudioServer.add_bus_effect(record_index, _capture)
	var voice_index := _ensure_bus(VOICE_BUS)
	_shift = _find_effect(voice_index, "AudioEffectPitchShift") as AudioEffectPitchShift
	if _shift == null:
		push_warning("VoiceRepeater: AudioEffectPitchShift eksik, ekleniyor.")
		_shift = AudioEffectPitchShift.new()
		AudioServer.add_bus_effect(voice_index, _shift)
	_shift.pitch_scale = pitch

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

class_name AudioManager
extends Node
## Lightweight survey-map foley and ambient rain controller.
## Can be attached as a child of AppRoot or registered as an autoload.
## Safely tolerates headless/dummy audio drivers and missing imports.

const AUDIO_DIR: String = "res://assets/audio"
const SFX_POOL_SIZE: int = 8

const SFX_FILES: Dictionary = {
	"dig_thud": "dig_thud.wav",
	"raise_pat": "raise_pat.wav",
	"water_trickle": "water_trickle.wav",
	"water_drain": "water_drain.wav",
	"erosion_carve": "erosion_carve.wav",
	"bund_stress": "bund_stress.wav",
	"bund_break": "bund_break.wav",
	"crop_grow": "crop_grow.wav",
	"harvest_chime": "harvest_chime.wav",
	"crop_flood": "crop_flood.wav",
	"ui_tap": "ui_tap.wav",
	"handover_seal": "handover_seal.wav",
	"footstep_soft": "footstep_soft.wav",
	"farmer_shrug": "farmer_shrug.wav",
}

const RAIN_AMBIENT_FILE: String = "rain_ambient.wav"
const RAIN_MIN_DB: float = -42.0
const RAIN_MAX_DB: float = -10.0

var sfx_enabled: bool = true
var music_enabled: bool = true
var _rain_intensity: float = 0.0
var _current_rain_db: float = RAIN_MIN_DB
var _target_rain_db: float = RAIN_MIN_DB

var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_cursor: int = 0
var _rain_player: AudioStreamPlayer = null
var _is_dummy_driver: bool = false


func _ready() -> void:
	_is_dummy_driver = (AudioServer.get_driver_name() == "Dummy")
	_load_streams()
	_setup_players()
	_update_rain_target()


func _process(delta: float) -> void:
	if _rain_player == null:
		return
	var speed: float = 28.0 * delta
	if absf(_current_rain_db - _target_rain_db) <= speed:
		_current_rain_db = _target_rain_db
	elif _current_rain_db < _target_rain_db:
		_current_rain_db += speed
	else:
		_current_rain_db -= speed
	_rain_player.volume_db = _current_rain_db
	var should_play: bool = music_enabled and _rain_intensity > 0.01 and _rain_player.stream != null
	if should_play and not _rain_player.playing and _rain_player.is_inside_tree():
		_rain_player.play()
	elif not should_play and _rain_player.playing and _current_rain_db <= RAIN_MIN_DB + 0.5:
		_rain_player.stop()


func set_sfx_enabled(enabled: bool) -> void:
	sfx_enabled = enabled


func set_music_enabled(enabled: bool) -> void:
	music_enabled = enabled
	_update_rain_target()
	if not music_enabled and _rain_player != null:
		_rain_player.stop()


## Sets monsoon rain bed intensity in [0.0..1.0], fading volume smoothly.
func set_rain_intensity(level: float) -> void:
	_rain_intensity = clampf(level, 0.0, 1.0)
	_update_rain_target()
	if music_enabled and _rain_intensity > 0.01 and _rain_player != null and _rain_player.stream != null:
		if not _rain_player.playing and _rain_player.is_inside_tree():
			_rain_player.volume_db = _current_rain_db
			_rain_player.play()


func play_sfx(sfx_name: String, pitch_scale: float = 1.0, volume_db: float = 0.0) -> void:
	if not sfx_enabled:
		return
	var stream_v: Variant = _streams.get(sfx_name, null)
	if not (stream_v is AudioStream):
		return
	if _pool.is_empty():
		return
	var player: AudioStreamPlayer = _pool[_pool_cursor]
	_pool_cursor = (_pool_cursor + 1) % _pool.size()
	player.stream = stream_v as AudioStream
	player.pitch_scale = clampf(pitch_scale, 0.5, 2.0)
	player.volume_db = volume_db
	if player.is_inside_tree():
		player.play()


## Maps a simulation event to subtle tactile foley.
func play_for_event(ev: SimEvent) -> void:
	if ev == null or not sfx_enabled:
		return
	match ev.kind:
		SimTypes.EventKind.FARMER_MOVE:
			play_sfx("footstep_soft", randf_range(0.92, 1.08), -5.0)
		SimTypes.EventKind.FARMER_BLOCKED, SimTypes.EventKind.ACTION_BLOCKED:
			play_sfx("farmer_shrug", 1.0, -3.0)
		SimTypes.EventKind.ACTION_DIG:
			play_sfx("dig_thud", 1.0, -1.0)
		SimTypes.EventKind.ACTION_RAISE:
			play_sfx("raise_pat", 1.0, -1.0)
		SimTypes.EventKind.ACTION_CANCEL:
			play_sfx("ui_tap", 0.85, -4.0)
		SimTypes.EventKind.RAIN_DROP:
			var p_rain: float = 0.92 + 0.08 * clampf(float(ev.amount), 0.0, 4.0)
			play_sfx("water_trickle", p_rain, -6.5)
		SimTypes.EventKind.WATER_MOVE:
			# Pitch-shift softly by resulting water stack height.
			var stack_h: float = float(maxi(1, ev.after_val))
			var p_flow: float = 0.90 + 0.11 * minf(stack_h, 5.0)
			play_sfx("water_trickle", p_flow, -7.5)
		SimTypes.EventKind.WATER_DRAIN:
			play_sfx("water_drain", 1.0, -4.5)
		SimTypes.EventKind.EROSION:
			play_sfx("erosion_carve", 1.0, -1.5)
		SimTypes.EventKind.BUND_STRESS:
			play_sfx("bund_stress", 1.0, -1.5)
		SimTypes.EventKind.BUND_BREAK:
			play_sfx("bund_break", 1.0, 0.0)
		SimTypes.EventKind.FIELD_GROW:
			var grow_pitch: float = 0.96 + 0.12 * float(clampi(ev.after_val, 0, 3))
			play_sfx("crop_grow", grow_pitch, -1.5)
		SimTypes.EventKind.FIELD_HARVEST:
			play_sfx("harvest_chime", 1.0, -1.0)
		SimTypes.EventKind.FIELD_FLOOD:
			play_sfx("crop_flood", 1.0, -1.0)
		SimTypes.EventKind.WATER_EVAP:
			pass
		SimTypes.EventKind.GAME_OVER:
			play_sfx("harvest_chime", 0.92, -0.5)


func has_sfx(sfx_name: String) -> bool:
	return _streams.has(sfx_name)


func _load_streams() -> void:
	for sfx_name: String in SFX_FILES.keys():
		var path: String = AUDIO_DIR.path_join(str(SFX_FILES[sfx_name]))
		var stream: AudioStream = _safe_load_audio(path)
		if stream != null:
			_streams[sfx_name] = stream

	var rain_path: String = AUDIO_DIR.path_join(RAIN_AMBIENT_FILE)
	var rain_stream: AudioStream = _safe_load_audio(rain_path)
	if rain_stream is AudioStreamWAV:
		var wav: AudioStreamWAV = (rain_stream as AudioStreamWAV).duplicate()
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		var computed_end: int = int(round(wav.get_length() * float(wav.mix_rate)))
		if computed_end > 0:
			wav.loop_end = computed_end
		_streams["rain_ambient"] = wav
	elif rain_stream != null:
		_streams["rain_ambient"] = rain_stream


func _safe_load_audio(path: String) -> AudioStream:
	if not ResourceLoader.exists(path):
		return null
	var res: Resource = load(path)
	if res is AudioStream:
		return res as AudioStream
	return null


func _setup_players() -> void:
	_pool.clear()
	for i: int in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "SfxPlayer_%d" % i
		p.bus = "Master"
		add_child(p)
		_pool.append(p)

	_rain_player = AudioStreamPlayer.new()
	_rain_player.name = "RainAmbientPlayer"
	_rain_player.bus = "Master"
	_rain_player.volume_db = RAIN_MIN_DB
	if _streams.has("rain_ambient"):
		_rain_player.stream = _streams["rain_ambient"] as AudioStream
	add_child(_rain_player)


func _update_rain_target() -> void:
	if not music_enabled or _rain_intensity <= 0.01:
		_target_rain_db = RAIN_MIN_DB
	else:
		_target_rain_db = lerpf(RAIN_MIN_DB, RAIN_MAX_DB, _rain_intensity)

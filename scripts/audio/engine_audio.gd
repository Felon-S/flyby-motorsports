class_name EngineAudio
extends Node
## Multi-layer V8 engine & chassis audio system.
## Uses 4 RPM-layered BMW S65 V8 OGG loops (CC BY 4.0) with equal-power
## crossfading, pitch scaling, throttle load dynamics, redline ignition cut,
## gear-shift transients, overrun exhaust crackle, wind, off-track rumble,
## and a layered CC-BY tire-squeal loop.

const FX_SAMPLE_RATE := 22050.0
const ENGINE_BASE_DB := -7.5
const TIRE_SQUEAL_PATH := "res://assets/audio/engine/tire_squeal.ogg"

const ENGINE_LAYERS := [
	{
		"name": "idle",
		"path": "res://assets/audio/engine/engine_idle.ogg",
		"ref_rpm": 782.0,
		"in_start": 0.0,
		"in_end": 0.0,
		"out_start": 1350.0,
		"out_end": 2350.0,
		"trim_db": -2.5,
	},
	{
		"name": "low",
		"path": "res://assets/audio/engine/engine_low.ogg",
		"ref_rpm": 2314.0,
		"in_start": 1350.0,
		"in_end": 2350.0,
		"out_start": 2750.0,
		"out_end": 3700.0,
		"trim_db": 0.0,
	},
	{
		"name": "mid",
		"path": "res://assets/audio/engine/engine_mid.ogg",
		"ref_rpm": 3596.0,
		"in_start": 2750.0,
		"in_end": 3700.0,
		"out_start": 4250.0,
		"out_end": 5300.0,
		"trim_db": 0.5,
	},
	{
		"name": "high",
		"path": "res://assets/audio/engine/engine_high.ogg",
		"ref_rpm": 5230.0,
		"in_start": 4250.0,
		"in_end": 5300.0,
		"out_start": 99999.0,
		"out_end": 99999.0,
		"trim_db": 1.0,
	},
]

var car: PrototypeCar
# Engine/tire/chassis audio only runs during an active session (countdown and
# race). In the menu/showroom the car is parked on a static grid, so its idle
# must stay silent.
var engine_active := false

var _layer_players: Array[AudioStreamPlayer] = []
var _tire_player: AudioStreamPlayer
var _fx_player: AudioStreamPlayer
var _fx_playback: AudioStreamGeneratorPlayback

var _smooth_rpm := 1100.0
var _smooth_throttle := 0.0
var _prev_throttle := 0.0
var _smooth_skid := 0.0
var _last_gear := 1
var _upshift_cut := 0.0
var _downshift_blip := 0.0
var _shift_pop := 0.0
var _overrun_energy := 0.0
var _limiter_phase := 0.0
var _noise_lp := 0.0
var _pop_env := 0.0
var _pop_freq := 140.0
var _pop_phase := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 5150

	for spec in ENGINE_LAYERS:
		var p := AudioStreamPlayer.new()
		p.name = "EngineLayer_%s" % String(spec["name"])
		var stream := load(String(spec["path"])) as AudioStream
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		p.stream = stream
		p.volume_db = -80.0
		p.pitch_scale = 1.0
		add_child(p)
		if stream != null:
			p.play()
		_layer_players.append(p)

	_tire_player = AudioStreamPlayer.new()
	_tire_player.name = "TireSquealPlayer"
	var tire_stream := load(TIRE_SQUEAL_PATH) as AudioStream
	if tire_stream is AudioStreamOggVorbis:
		(tire_stream as AudioStreamOggVorbis).loop = true
	_tire_player.stream = tire_stream
	_tire_player.volume_db = -80.0
	add_child(_tire_player)
	if tire_stream != null:
		_tire_player.play()

	_fx_player = AudioStreamPlayer.new()
	_fx_player.name = "ChassisFxPlayer"
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = FX_SAMPLE_RATE
	gen.buffer_length = 0.12
	_fx_player.stream = gen
	_fx_player.volume_db = -10.0
	add_child(_fx_player)
	_fx_player.play()
	_fx_playback = _fx_player.get_stream_playback() as AudioStreamGeneratorPlayback


func setup(target: PrototypeCar) -> void:
	car = target
	if is_instance_valid(car):
		_smooth_rpm = car.rpm
		_last_gear = car.gear


func set_engine_active(on: bool) -> void:
	engine_active = on
	if not on:
		_mute_all()


func _mute_all() -> void:
	for p in _layer_players:
		p.volume_db = -80.0
		p.stream_paused = true
	if is_instance_valid(_tire_player):
		_tire_player.volume_db = -80.0
		_tire_player.stream_paused = true
	if is_instance_valid(_fx_player):
		_fx_player.volume_db = -80.0
		_fx_player.stream_paused = true
	if _fx_playback != null:
		var frames := mini(_fx_playback.get_frames_available(), 1024)
		for i in frames:
			_fx_playback.push_frame(Vector2.ZERO)


func _ensure_unpaused() -> void:
	for p in _layer_players:
		p.stream_paused = false
		if p.stream != null and not p.playing:
			p.play()
	if is_instance_valid(_tire_player):
		_tire_player.stream_paused = false
		if _tire_player.stream != null and not _tire_player.playing:
			_tire_player.play()
	if is_instance_valid(_fx_player):
		_fx_player.stream_paused = false
		_fx_player.volume_db = -10.0
		if not _fx_player.playing:
			_fx_player.play()
			_fx_playback = _fx_player.get_stream_playback() as AudioStreamGeneratorPlayback


func _layer_weight(spec: Dictionary, rpm: float) -> float:
	var in_start := float(spec["in_start"])
	var in_end := float(spec["in_end"])
	var out_start := float(spec["out_start"])
	var out_end := float(spec["out_end"])

	var w_in := 1.0
	if in_end > in_start:
		var t_in := clampf((rpm - in_start) / (in_end - in_start), 0.0, 1.0)
		w_in = sin(t_in * PI * 0.5)

	var w_out := 1.0
	if out_end > out_start:
		var t_out := clampf((rpm - out_start) / (out_end - out_start), 0.0, 1.0)
		w_out = cos(t_out * PI * 0.5)

	return w_in * w_out


func _process(delta: float) -> void:
	if not is_instance_valid(car) or get_tree().paused or not engine_active:
		_mute_all()
		return

	_ensure_unpaused()

	var rpm := car.rpm
	var redline := maxf(car.redline_rpm, 1000.0)
	var throttle := clampf(car.throttle_input, 0.0, 1.0)
	var speed := car.speed_ms
	var gear := car.gear

	if gear != _last_gear:
		if gear > _last_gear and _last_gear > 0:
			_upshift_cut = 0.065
			_shift_pop = 1.0
		elif gear < _last_gear and gear > 0:
			_downshift_blip = 1.0
			_shift_pop = 0.75
		_last_gear = gear

	if _prev_throttle > 0.42 and throttle < 0.14 and rpm > 3100.0:
		_overrun_energy = clampf(_overrun_energy + 0.85, 0.0, 1.2)
	_prev_throttle = throttle

	_upshift_cut = maxf(_upshift_cut - delta, 0.0)
	_downshift_blip = maxf(_downshift_blip - delta * 4.5, 0.0)
	_shift_pop = maxf(_shift_pop - delta * 6.5, 0.0)
	_overrun_energy = maxf(_overrun_energy - delta * 1.1, 0.0)

	var rpm_rate := 18.0 if rpm > _smooth_rpm else 12.0
	_smooth_rpm = lerpf(_smooth_rpm, rpm, 1.0 - exp(-rpm_rate * delta))
	var th_rate := 16.0 if throttle > _smooth_throttle else 8.0
	_smooth_throttle = lerpf(_smooth_throttle, throttle, 1.0 - exp(-th_rate * delta))

	var rpm_norm := clampf((_smooth_rpm - car.idle_rpm) / maxf(redline - car.idle_rpm, 1.0), 0.0, 1.0)
	var load_gain := lerpf(0.62, 1.16, _smooth_throttle) * lerpf(0.76, 1.12, rpm_norm)
	if car.controls_locked:
		load_gain *= 0.65
	if _upshift_cut > 0.0:
		load_gain *= 0.45

	var limiter_gain := 1.0
	if rpm > redline - 150.0 and throttle > 0.2:
		_limiter_phase = fmod(_limiter_phase + delta * 22.0, 1.0)
		limiter_gain = 0.38 if _limiter_phase < 0.42 else 1.0

	var effective_rpm := _smooth_rpm + _downshift_blip * 420.0
	for i in mini(_layer_players.size(), ENGINE_LAYERS.size()):
		var p := _layer_players[i]
		var spec: Dictionary = ENGINE_LAYERS[i]
		var w := _layer_weight(spec, effective_rpm)
		var ref_rpm := float(spec["ref_rpm"])
		p.pitch_scale = clampf(effective_rpm / ref_rpm, 0.45, 2.25)
		var linear_gain := w * load_gain * limiter_gain
		if linear_gain < 0.002:
			p.volume_db = -80.0
		else:
			p.volume_db = ENGINE_BASE_DB + float(spec["trim_db"]) + linear_to_db(linear_gain)

	# Tire squeal and off-track rumble
	var max_skid := 0.0
	var off_track := 0.0
	for w in car.wheels:
		if not w.contact:
			continue
		if w.surface_name == "asphalt" or w.surface_name == "escape_asphalt":
			max_skid = maxf(max_skid, w.skid)
		elif w.surface_name == "grass" or w.surface_name == "gravel":
			off_track = maxf(off_track, clampf(speed / 28.0, 0.0, 1.0))

	var skid_target := max_skid if speed > 2.5 else 0.0
	_smooth_skid = lerpf(_smooth_skid, skid_target, 1.0 - exp(-14.0 * delta))
	if is_instance_valid(_tire_player):
		if _smooth_skid > 0.10:
			var skid_norm := clampf((_smooth_skid - 0.10) / 0.85, 0.0, 1.0)
			_tire_player.volume_db = lerpf(-26.0, -7.5, skid_norm)
			_tire_player.pitch_scale = lerpf(0.88, 1.16, clampf(speed / 45.0, 0.0, 1.0) * 0.6 + skid_norm * 0.4)
		else:
			_tire_player.volume_db = -80.0

	_push_chassis_fx(speed, off_track)


func _push_chassis_fx(speed: float, off_track: float) -> void:
	if _fx_playback == null:
		return
	var frames := mini(_fx_playback.get_frames_available(), 2048)
	if frames <= 0:
		return

	var wind_gain := clampf((speed - 14.0) / 75.0, 0.0, 1.0) * 0.14
	var gravel_gain := off_track * 0.18
	var pop_chance := 0.00055 * _overrun_energy
	if _shift_pop > 0.7 and _pop_env < 0.2:
		_pop_env = 0.85
		_pop_freq = _rng.randf_range(110.0, 190.0)
		_shift_pop = 0.0

	for i in frames:
		var white := _rng.randf_range(-1.0, 1.0)
		_noise_lp = lerpf(_noise_lp, white, 0.065)

		if _overrun_energy > 0.05 and _pop_env < 0.05 and _rng.randf() < pop_chance:
			_pop_env = _rng.randf_range(0.35, 0.85) * minf(_overrun_energy, 1.0)
			_pop_freq = _rng.randf_range(85.0, 185.0)

		var pop := 0.0
		if _pop_env > 0.002:
			_pop_phase += _pop_freq / FX_SAMPLE_RATE
			if _pop_phase >= 1.0:
				_pop_phase -= floor(_pop_phase)
			pop = (sin(_pop_phase * TAU) * 0.65 + white * 0.35) * _pop_env * 0.42
			_pop_env *= 0.9986

		var wind := _noise_lp * wind_gain
		var gravel := (white * 0.45 + _noise_lp * 0.55) * gravel_gain
		var sample := clampf(wind + gravel + pop, -0.65, 0.65)
		_fx_playback.push_frame(Vector2(sample, sample))

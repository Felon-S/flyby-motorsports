class_name EngineAudio
extends Node
## Tiny procedural V8 synthesizer. No audio assets required: firing-order
## harmonics, intake noise, wind, tire scrub and a gear-shift transient are
## generated into an AudioStreamGenerator.

const SAMPLE_RATE := 22050.0

var car: PrototypeCar
var _player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _phase := 0.0
var _freq := 40.0
var _noise_lp := 0.0
var _amp := 0.0
var _shift_env := 0.0
var _last_gear := 1
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 5150
	_player = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = SAMPLE_RATE
	gen.buffer_length = 0.14
	_player.stream = gen
	_player.volume_db = -9.0
	add_child(_player)
	_player.play()
	_playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback


func setup(target: PrototypeCar) -> void:
	car = target


func _process(delta: float) -> void:
	if _playback == null:
		return
	var frames := mini(_playback.get_frames_available(), 2048)
	if frames <= 0:
		return

	if not is_instance_valid(car) or get_tree().paused:
		for i in frames:
			_playback.push_frame(Vector2.ZERO)
		return

	var speed := car.speed_ms
	var rpm := car.rpm
	var throttle := car.throttle_input
	var gear := car.gear
	if gear != _last_gear:
		_shift_env = 1.0
		_last_gear = gear

	var target_freq := rpm / 60.0 * 4.0
	_freq = lerpf(_freq, target_freq, 1.0 - exp(-10.0 * delta))

	var max_skid := 0.0
	for w in car.wheels:
		if w.contact and w.surface_name == "asphalt":
			max_skid = maxf(max_skid, w.skid)

	var wind := clampf(speed / 85.0, 0.0, 1.0)
	var gain_target := 0.11 + throttle * 0.23 + clampf(rpm / car.redline_rpm, 0.0, 1.0) * 0.14
	var noise_gain := 0.018 + throttle * 0.045 + wind * 0.05 + max_skid * 0.04
	var redline_cut := rpm > car.redline_rpm - 180.0 and throttle > 0.2

	for i in frames:
		_phase += _freq / SAMPLE_RATE
		if _phase >= 1.0:
			_phase -= floor(_phase)
		var ph := _phase * TAU
		var s := 0.36 * sin(ph)
		s += (0.13 + throttle * 0.09) * sin(ph * 2.0 + 0.55)
		s += 0.075 * sin(ph * 3.0 + 1.2)
		s += 0.035 * sin(ph * 5.0 + 0.3)

		var white := _rng.randf_range(-1.0, 1.0)
		_noise_lp = lerpf(_noise_lp, white, 0.075)
		var intake := _noise_lp * noise_gain
		var high := (white - _noise_lp) * max_skid * 0.035

		var shift_sound := 0.0
		if _shift_env > 0.001:
			shift_sound = (white * 0.16 + sin(_phase * TAU * 0.25) * 0.10) * _shift_env
			_shift_env *= 0.99992

		_amp = lerpf(_amp, gain_target, 0.00065 if i == 0 else 0.00012)
		var v := (s + intake + high + shift_sound) * _amp
		if redline_cut:
			v = tanh(v * 2.2) * 0.42
		v = clampf(v, -0.7, 0.7)
		var pan_phase := sin(_phase * TAU * 0.5) * 0.025
		_playback.push_frame(Vector2(v * (1.0 - pan_phase), v * (1.0 + pan_phase)))

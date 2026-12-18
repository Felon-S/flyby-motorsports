class_name EngineAudio
extends Node
## Multi-layer V8 engine & chassis audio system.
## Uses 4 RPM-layered BMW S65 V8 OGG loops (CC BY 4.0) with equal-power
## crossfading, pitch scaling, throttle load dynamics, redline ignition cut,
## gear-shift transients, overrun exhaust crackle, wind, off-track rumble,
## and a layered CC-BY tire-squeal loop.
##
## Tur 3 eklemeleri (geriye uyumlu):
##  - Arac bazli ses karakteri: set_car_profile("flyby_gtp" | "apex_v10" | "monza_lmh").
##    Mevcut V8 kayitlari yeni kayit eklenmeden pitch + 10 bantli EQ + alcak geciren filtre ile
##    V10 (daha pes, parlak/ciglik, redline ~8600) veya LMH hibrit (daha bas, turbo vinitisi) gibi
##    seslendirilir. Profil verilmezse car uzerindeki car_id / selected_car_id / redline_rpm
##    ipuclarindan otomatik secilir; hicbiri yoksa eski V8 davranisi birebir korunur.
##  - set_boost_active(on): ERS aktifken AudioDirector uzerinden hafif elektrik vinitisi (ers_loop).
##    Acikca cagrilmazsa car uzerinde ers_active / boost_active / nitro_active varsa otomatik izlenir.

const FX_SAMPLE_RATE := 22050.0
const ENGINE_BASE_DB := -7.5
const TIRE_SQUEAL_PATH := "res://assets/audio/engine/tire_squeal.ogg"
const ENGINE_BUS := "Engine"
const PROFILE_POLL_INTERVAL := 0.5

## EQ10 bant merkezleri: 31, 62, 125, 250, 500, 1k, 2k, 4k, 8k, 16k Hz.
const CAR_PROFILES := {
	"flyby_gtp": {
		"display": "MIDNIGHT VELOCITY GT-P (V8 kayitlari, notr)",
		"pitch_mul": 1.0,
		"blip_mul": 1.0,
		"base_offset_db": 0.0,
		"load_gain_mul": 1.0,
		"overrun_mul": 1.0,
		"turbo_whine": 0.0,
		"lowpass_hz": 20500.0,
		"lowpass_on": false,
		"eq_db": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	},
	"apex_v10": {
		# Yuksek devirli atmosferik V10: daha yuksek perde, ust orta/parlak bolge guclu, ciglik tonu.
		"display": "APEX V10 GT3 (atmosferik V10 profili)",
		"pitch_mul": 1.085,
		"blip_mul": 1.12,
		"base_offset_db": 0.8,
		"load_gain_mul": 1.03,
		"overrun_mul": 1.15,
		"turbo_whine": 0.0,
		"lowpass_hz": 19000.0,
		"lowpass_on": false,
		"eq_db": [0.0, 0.0, 0.0, 0.5, 0.5, 1.0, 1.6, 3.4, 4.6, 2.6],
	},
	"monza_lmh": {
		# LMH hibrit: daha alcak/dolgun perde, kalin bas, yumusak tiz, turbo + elektrik vinitisi.
		"display": "FLYBY HYPERCAR LMH (hibrit turbo profili)",
		"pitch_mul": 0.86,
		"blip_mul": 0.82,
		"base_offset_db": 1.0,
		"load_gain_mul": 1.04,
		"overrun_mul": 0.55,
		"turbo_whine": 1.0,
		"lowpass_hz": 5200.0,
		"lowpass_on": true,
		"eq_db": [2.4, 3.0, 2.2, 1.0, 0.2, -0.4, -1.0, -2.4, -4.0, -6.0],
	},
}
const PROFILE_ALIASES := {
	"flyby_gtp": "flyby_gtp", "gtp": "flyby_gtp", "gt_p": "flyby_gtp", "v8": "flyby_gtp",
	"default": "flyby_gtp", "midnight_gtp": "flyby_gtp",
	"apex_v10": "apex_v10", "apex": "apex_v10", "apex_gt3": "apex_v10", "apex_v10_gt3": "apex_v10", "v10": "apex_v10",
	"monza_lmh": "monza_lmh", "lmh": "monza_lmh", "hypercar": "monza_lmh", "flyby_hypercar": "monza_lmh",
	"flyby_hypercar_lmh": "monza_lmh", "flyby_lmh": "monza_lmh", "lmh_hybrid": "monza_lmh", "hybrid": "monza_lmh",
}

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

# --- Tur 3: profil / ERS / motor bus'ı -------------------------------------
var _car_profile_id := "flyby_gtp"
var _profile_explicit := false
var _pitch_mul := 1.0
var _blip_mul := 1.0
var _base_offset_db := 0.0
var _load_gain_mul := 1.0
var _overrun_mul := 1.0
var _turbo_whine := 0.0
var _profile_poll := 0.0
var _engine_bus_index := -1
var _owns_engine_bus := false
var _engine_eq: AudioEffectEQ10
var _engine_lp: AudioEffectLowPassFilter
var _boost_override := false
var _boost_requested := false
var _boost_effective := false
var _turbo_phase := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 5150
	_ensure_engine_bus()
	_apply_profile("flyby_gtp")

	for spec in ENGINE_LAYERS:
		var p := AudioStreamPlayer.new()
		p.name = "EngineLayer_%s" % String(spec["name"])
		if _engine_bus_index >= 0:
			p.bus = ENGINE_BUS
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


func _exit_tree() -> void:
	_apply_boost(false)
	for p in _layer_players:
		if is_instance_valid(p):
			p.stop()
	if is_instance_valid(_tire_player):
		_tire_player.stop()
	if is_instance_valid(_fx_player):
		_fx_player.stop()
	_fx_playback = null
	if _owns_engine_bus and _engine_bus_index >= 0:
		if _engine_bus_index < AudioServer.get_bus_count() and AudioServer.get_bus_name(_engine_bus_index) == ENGINE_BUS:
			AudioServer.remove_bus(_engine_bus_index)
		_owns_engine_bus = false
		_engine_bus_index = -1
		_engine_eq = null
		_engine_lp = null


func _ensure_engine_bus() -> void:
	_engine_bus_index = AudioServer.get_bus_index(ENGINE_BUS)
	if _engine_bus_index >= 0:
		# Baska bir ornek olusturmus olabilir; mevcut bus'a dokunmadan kullan.
		_engine_eq = null
		_engine_lp = null
		return
	_engine_bus_index = AudioServer.get_bus_count()
	AudioServer.add_bus(_engine_bus_index)
	AudioServer.set_bus_name(_engine_bus_index, ENGINE_BUS)
	AudioServer.set_bus_send(_engine_bus_index, "Master")
	AudioServer.set_bus_volume_db(_engine_bus_index, 0.0)
	_owns_engine_bus = true
	_engine_eq = AudioEffectEQ10.new()
	AudioServer.add_bus_effect(_engine_bus_index, _engine_eq, 0)
	_engine_lp = AudioEffectLowPassFilter.new()
	_engine_lp.cutoff_hz = 20500.0
	AudioServer.add_bus_effect(_engine_bus_index, _engine_lp, 1)
	AudioServer.set_bus_effect_enabled(_engine_bus_index, 1, false)


func _apply_profile_to_bus(prof: Dictionary) -> void:
	if _engine_bus_index < 0:
		return
	if _engine_eq != null:
		var gains: Array = prof["eq_db"]
		for i in mini(gains.size(), 10):
			_engine_eq.set_band_gain_db(i, float(gains[i]))
	if _engine_lp != null:
		_engine_lp.cutoff_hz = float(prof["lowpass_hz"])
		AudioServer.set_bus_effect_enabled(_engine_bus_index, 1, bool(prof["lowpass_on"]))


func _apply_profile(profile_id: String) -> void:
	var id := profile_id if CAR_PROFILES.has(profile_id) else "flyby_gtp"
	_car_profile_id = id
	var prof: Dictionary = CAR_PROFILES[id]
	_pitch_mul = float(prof["pitch_mul"])
	_blip_mul = float(prof["blip_mul"])
	_base_offset_db = float(prof["base_offset_db"])
	_load_gain_mul = float(prof["load_gain_mul"])
	_overrun_mul = float(prof["overrun_mul"])
	_turbo_whine = float(prof["turbo_whine"])
	_apply_profile_to_bus(prof)
	_profile_poll = 0.0


func _resolve_profile_id(raw: String) -> String:
	var key := raw.strip_edges().to_lower()
	if PROFILE_ALIASES.has(key):
		return String(PROFILE_ALIASES[key])
	for pid in ["apex_v10", "monza_lmh", "flyby_gtp"]:
		if key.contains(pid):
			return pid
	if key.contains("v10") or key.contains("apex"):
		return "apex_v10"
	if key.contains("lmh") or key.contains("hypercar") or key.contains("hybrid"):
		return "monza_lmh"
	return "flyby_gtp"


## Arac ses karakterini acikca secer ve otomatik algilamayi kilitler.
## Gecerli kimlikler: "flyby_gtp" (V8 varsayilan), "apex_v10", "monza_lmh" (takma adlar kabul edilir).
func set_car_profile(car_id: String) -> void:
	_profile_explicit = true
	_apply_profile(_resolve_profile_id(car_id))


## Otomatik profil algilamayi yeniden acar (car/Settings ipuclari tekrar okunur).
func use_auto_profile() -> void:
	_profile_explicit = false
	_refresh_auto_profile()


func get_car_profile() -> String:
	return _car_profile_id


func get_car_profile_display() -> String:
	return String((CAR_PROFILES[_car_profile_id] as Dictionary)["display"])


func _read_car_id_hint() -> String:
	if not is_instance_valid(car):
		return ""
	for prop in ["car_id", "selected_car_id", "model_id", "config_id", "vehicle_id", "car_key", "variant_id", "current_car_id"]:
		if prop in car:
			var v: Variant = car.get(prop)
			if v is String or v is StringName:
				var s := String(v).strip_edges()
				if not s.is_empty():
					return s
	for meta_key in ["car_id", "car_profile", "car_model"]:
		if car.has_meta(meta_key):
			var mv: Variant = car.get_meta(meta_key)
			if mv is String or mv is StringName:
				var ms := String(mv).strip_edges()
				if not ms.is_empty():
					return ms
	if car.has_method("get_car_id"):
		var cid: Variant = car.call("get_car_id")
		if cid is String or cid is StringName:
			var cs := String(cid).strip_edges()
			if not cs.is_empty():
				return cs
	return ""


func _detect_profile_id() -> String:
	var hint := _read_car_id_hint()
	if not hint.is_empty():
		return _resolve_profile_id(hint)
	# Arac kimligini aciklamiyorsa yuksek redline (>= 8500) V10 ipucudur (V8 kaydi 8200).
	if is_instance_valid(car) and float(car.redline_rpm) >= 8500.0:
		return "apex_v10"
	var settings := get_node_or_null("/root/Settings")
	if settings != null and ("selected_car_id" in settings):
		var sid := String(settings.get("selected_car_id")).strip_edges()
		if not sid.is_empty():
			return _resolve_profile_id(sid)
	return "flyby_gtp"


func _refresh_auto_profile() -> void:
	if _profile_explicit:
		return
	var pid := _detect_profile_id()
	if pid != _car_profile_id:
		_apply_profile(pid)


func setup(target: PrototypeCar) -> void:
	car = target
	if is_instance_valid(car):
		_smooth_rpm = car.rpm
		_last_gear = car.gear
	if not _profile_explicit:
		_refresh_auto_profile()


## ERS / boost vinitisi. Gercek ses AudioDirector'daki "ers_loop" katmanindan gelir;
## AudioDirector yoksa sessizce yoksayilir. Yalnizca motor aktifken ve oyun duraklatilmamisken calar.
func set_boost_active(on: bool) -> void:
	_boost_override = true
	_boost_requested = on
	_apply_boost(on and engine_active and is_instance_valid(car) and not get_tree().paused)


func is_boost_active() -> bool:
	return _boost_effective


func _read_car_boost() -> bool:
	if not is_instance_valid(car):
		return false
	for prop in ["ers_active", "boost_active", "ers_boost_active", "nitro_active", "ers_deploying"]:
		if prop in car:
			var v: Variant = car.get(prop)
			if v is bool:
				return v
			if v is float or v is int:
				return float(v) > 0.05
	return false


func _apply_boost(on: bool) -> void:
	if on == _boost_effective:
		return
	_boost_effective = on
	var director := get_node_or_null("/root/AudioDirector")
	if director != null and director.has_method("set_boost_active"):
		director.set_boost_active(on)


func set_engine_active(on: bool) -> void:
	engine_active = on
	if not on:
		_mute_all()


func _mute_all() -> void:
	_apply_boost(false)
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

	_profile_poll += delta
	if _profile_poll >= PROFILE_POLL_INTERVAL:
		_profile_poll = 0.0
		_refresh_auto_profile()
	if not _boost_override:
		_boost_requested = _read_car_boost()
	_apply_boost(_boost_requested)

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
	var load_gain := lerpf(0.62, 1.16, _smooth_throttle) * lerpf(0.76, 1.12, rpm_norm) * _load_gain_mul
	if car.controls_locked:
		load_gain *= 0.65
	if _upshift_cut > 0.0:
		load_gain *= 0.45

	var limiter_gain := 1.0
	if rpm > redline - 150.0 and throttle > 0.2:
		_limiter_phase = fmod(_limiter_phase + delta * 22.0, 1.0)
		limiter_gain = 0.38 if _limiter_phase < 0.42 else 1.0

	var effective_rpm := _smooth_rpm + _downshift_blip * 420.0 * _blip_mul
	for i in mini(_layer_players.size(), ENGINE_LAYERS.size()):
		var p := _layer_players[i]
		var spec: Dictionary = ENGINE_LAYERS[i]
		var w := _layer_weight(spec, effective_rpm)
		var ref_rpm := float(spec["ref_rpm"])
		p.pitch_scale = clampf(effective_rpm / ref_rpm * _pitch_mul, 0.45, 2.4)
		var linear_gain := w * load_gain * limiter_gain
		if linear_gain < 0.002:
			p.volume_db = -80.0
		else:
			p.volume_db = ENGINE_BASE_DB + float(spec["trim_db"]) + _base_offset_db + linear_to_db(linear_gain)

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

	_push_chassis_fx(speed, off_track, rpm_norm, _smooth_throttle)


func _push_chassis_fx(speed: float, off_track: float, rpm_norm: float = 0.0, throttle: float = 0.0) -> void:
	if _fx_playback == null:
		return
	var frames := mini(_fx_playback.get_frames_available(), 2048)
	if frames <= 0:
		return

	var wind_gain := clampf((speed - 14.0) / 75.0, 0.0, 1.0) * 0.14
	var gravel_gain := off_track * 0.18
	var pop_chance := 0.00055 * _overrun_energy * _overrun_mul
	# LMH hibrit profili: gaz yukune bagli ince turbo/elektrik vinitisi (cok hafif, isinma yok).
	var turbo_gain := _turbo_whine * clampf(throttle, 0.0, 1.0) * (0.2 + 0.8 * rpm_norm) * 0.03
	var turbo_inc := (1100.0 + 2600.0 * (0.25 + 0.75 * rpm_norm) * (0.35 + 0.65 * throttle)) / FX_SAMPLE_RATE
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
		var turbo := 0.0
		if turbo_gain > 0.00001:
			_turbo_phase += turbo_inc
			if _turbo_phase >= 1.0:
				_turbo_phase -= 1.0
			turbo = (sin(_turbo_phase * TAU) + 0.35 * sin(_turbo_phase * TAU * 2.0)) * turbo_gain
		var sample := clampf(wind + gravel + pop + turbo, -0.65, 0.65)
		_fx_playback.push_frame(Vector2(sample, sample))

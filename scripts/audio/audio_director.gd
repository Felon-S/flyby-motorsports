extends Node
## AudioDirector — Flyby Motorsports Tur 3 ses yonetmeni (autoload: /root/AudioDirector).
##
## Gorevleri:
##  - Master altinda Music / SFX / Ambience veri yollari (bus) ve dengeli varsayilan seviyeler
##  - Oyun moduna gore yumusak gecisli muzik: menu, race, time_attack, practice, results
##  - Kisa SFX'ler icin cevrimici (pool) tek-atimlik calma: play_sfx(name, volume_db)
##  - Dongulu katmanlar: ERS/boost vinitisi (ers_loop), yagmur ambiyansi (set_weather), ruzgar
##  - Duraklatilmis oyunda (get_tree().paused) muzik, SFX ve ambiyans calismaya devam eder
##  - Elle set_mode cagrilmadiysa ana sahnedeki fazı sezip modu kendi kendine izler
##
## Entegrasyon (lead / main.gd):
##   AudioDirector.set_mode("practice" | "race" | "time_attack" | "menu" | "results")
##   AudioDirector.set_mode("results", "race")   # fanfar biter, verilen moda doner
##   AudioDirector.play_sfx("ui_click" | "countdown_beep" | "countdown_go" | "lap_complete" | ...)
##   AudioDirector.set_weather("rain" | "dry")
##   AudioDirector.set_boost_active(true | false)   # ERS vinitisi
##   AudioDirector.play_music("menu_theme" | "race_theme" | "time_attack_theme" | "victory_sting")
## Ilk acilista kendiliginden menu_theme calar; Settings.master_volume Settings tarafindan
## Master bus'a uygulanir (burada ayrica Master'a dokunulmaz, yalnizca OKUNUR).
##
## Not: Otomatik izleme icin main.gd'ye istege bagli olarak
##   func get_audio_mode() -> String: return "menu" / "practice" / "time_attack" / "race" / "results"
## eklenmesi yeterlidir. Bu yoksa mevcut main.gd'deki _phase (0/1 menu, 2/3 yaris) yedek
## olarak okunur. Ilk kez acikca set_mode() cagrildiginda otomatik izleme kapanir.

signal mode_changed(mode: String)
signal track_changed(track: String)
signal sfx_triggered(sfx_name: String, volume_db: float)

const MUSIC_DIR := "res://assets/audio/music/"
const SFX_DIR := "res://assets/audio/sfx/"

const BUS_MUSIC := "Music"
const BUS_SFX := "SFX"
const BUS_AMBIENCE := "Ambience"
## Varsayilan bus seviyeleri (Master'a gore dB). Muzik dosyalari -1 dBFS tepe / ~-15 dBFS RMS
## seviyesinde ustalastirilmistir; bu trim'lerle muzik motor sesinin altinda kalir.
const BUS_DEFAULTS_DB := {"Music": -4.0, "SFX": -1.0, "Ambience": -6.0}

const MUSIC_FADE_S := 1.1
const SFX_POOL_SIZE := 12
const LOOP_NAMES := ["ers_loop", "rain_loop", "wind_speed_loop"]
const LOOP_FADE_IN_S := {"ers_loop": 0.35, "rain_loop": 1.2, "wind_speed_loop": 0.8}
const LOOP_FADE_OUT_S := {"ers_loop": 0.45, "rain_loop": 1.4, "wind_speed_loop": 0.9}

## Mod -> parca tanimi. practice, yaris temanin daha sakin (dusuk seviyeli) varyantidir.
const MODE_TRACKS := {
	"menu": {"track": "menu_theme", "loop": true, "gain_db": 0.0, "fade_s": 1.2, "drive": false},
	"race": {"track": "race_theme", "loop": true, "gain_db": 0.0, "fade_s": 0.9, "drive": true},
	"time_attack": {"track": "time_attack_theme", "loop": true, "gain_db": 0.0, "fade_s": 0.8, "drive": true},
	"practice": {"track": "race_theme", "loop": true, "gain_db": -3.5, "fade_s": 0.9, "drive": true},
	"results": {"track": "victory_sting", "loop": false, "gain_db": 0.0, "fade_s": 0.45, "drive": false},
}
const KNOWN_TRACKS := ["menu_theme", "race_theme", "time_attack_theme", "victory_sting"]
const MODE_ALIASES := {
	"main_menu": "menu", "showroom": "menu", "garage": "menu", "pause": "menu", "attract": "menu",
	"qualifying": "time_attack", "timeattack": "time_attack", "time": "time_attack", "siralama": "time_attack",
	"antrenman": "practice", "free_practice": "practice", "free": "practice",
	"yaris": "race", "sonuc": "results", "result": "results",
}
const RESULT_RETURN_FALLBACK := "menu"

## Genel durum (test / hata ayiklama / UI icin okunabilir).
var current_mode := "menu"
var current_track := ""
var auto_sync_scene := true

var _manual_control := false
var _ready_done := false

var _music_players: Array[AudioStreamPlayer] = []
var _active_music: AudioStreamPlayer
var _music_tween: Tween
var _music_cache: Dictionary = {}
var _music_gain_db := 0.0

var _results_active := false
var _results_remaining := 0.0
var _results_return_mode := RESULT_RETURN_FALLBACK

var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cache: Dictionary = {}
var _sfx_next_voice := 0

var _loop_players: Dictionary = {}
var _loop_state: Dictionary = {"ers_loop": false, "rain_loop": false, "wind_speed_loop": false}
var _loop_gain_db: Dictionary = {"ers_loop": 0.0, "rain_loop": 0.0, "wind_speed_loop": 0.0}
var _loop_tweens: Dictionary = {}

var _weather := "dry"
var _boost_active := false
var _wind_active := false

var _auto_sync_accum := 0.0
var _auto_sync_interval := 0.2


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_audio()
	_ready_done = true
	# Settings varsa Master sesini uygula (yoksa varsayilan 0 dB kalir; cokme olmaz).
	var settings := get_node_or_null("/root/Settings")
	if settings != null and settings.has_method("apply_audio_volume"):
		settings.apply_audio_volume()
	_apply_mode("menu", "")


func _exit_tree() -> void:
	_kill_music_tween()
	for p in _music_players:
		if is_instance_valid(p):
			p.stop()
			p.stream = null
	for v in _sfx_players:
		if is_instance_valid(v):
			v.stop()
			v.stream = null
	for key in _loop_tweens.keys():
		_kill_loop_tween(String(key))
	_stop_loop_immediate("ers_loop")
	_stop_loop_immediate("rain_loop")
	_stop_loop_immediate("wind_speed_loop")
	for lp in _loop_players.values():
		if lp is AudioStreamPlayer and is_instance_valid(lp):
			(lp as AudioStreamPlayer).stream = null
	_music_cache.clear()
	_sfx_cache.clear()


# ---------------------------------------------------------------------------
# Kurulum
# ---------------------------------------------------------------------------


func _ensure_bus(bus_name: String) -> int:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		return idx
	idx = AudioServer.get_bus_count()
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, "Master")
	AudioServer.set_bus_volume_db(idx, float(BUS_DEFAULTS_DB.get(bus_name, 0.0)))
	AudioServer.set_bus_mute(idx, false)
	return idx


func _setup_audio() -> void:
	# Master'a dokunmuyoruz; yalnizca alt bus'lari olusturuyoruz.
	for bus_name in [BUS_MUSIC, BUS_SFX, BUS_AMBIENCE]:
		_ensure_bus(bus_name)

	for i in 2:
		var p := AudioStreamPlayer.new()
		p.name = "MusicA" if i == 0 else "MusicB"
		p.bus = BUS_MUSIC
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		p.volume_db = -60.0
		add_child(p)
		_music_players.append(p)
	_active_music = null

	for i in SFX_POOL_SIZE:
		var v := AudioStreamPlayer.new()
		v.name = "SfxVoice%02d" % i
		v.bus = BUS_SFX
		v.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(v)
		_sfx_players.append(v)

	for loop_name in LOOP_NAMES:
		var lp := AudioStreamPlayer.new()
		lp.name = "Loop_" + String(loop_name)
		lp.bus = BUS_SFX if loop_name == "ers_loop" else BUS_AMBIENCE
		lp.process_mode = Node.PROCESS_MODE_ALWAYS
		lp.volume_db = -60.0
		add_child(lp)
		_loop_players[loop_name] = lp


func _kill_music_tween() -> void:
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music_tween = null


func _new_tween() -> Tween:
	var t := create_tween()
	t.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	return t


# ---------------------------------------------------------------------------
# Muzik
# ---------------------------------------------------------------------------


func _normalize_mode(mode: String) -> String:
	var key := mode.strip_edges().to_lower()
	if MODE_TRACKS.has(key):
		return key
	return String(MODE_ALIASES.get(key, ""))


func _normalize_sfx_name(raw: String) -> String:
	var key := raw.strip_edges().to_lower()
	if key.ends_with(".wav"):
		key = key.get_basename()
	if key.is_empty() or key.contains("/") or key.contains("\\") or key.contains(".."):
		return ""
	return key


func _get_music_stream(track: String) -> AudioStream:
	if _music_cache.has(track):
		return _music_cache[track] as AudioStream
	var path := MUSIC_DIR + track + ".ogg"
	if not ResourceLoader.exists(path):
		var wav_path := MUSIC_DIR + track + ".wav"
		if not ResourceLoader.exists(wav_path):
			_music_cache[track] = null
			return null
		path = wav_path
	var res := load(path)
	if res == null or not (res is AudioStream):
		_music_cache[track] = null
		return null
	_music_cache[track] = res
	return res as AudioStream


func _configure_music_loop(stream: AudioStream, loop: bool) -> void:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = loop
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = loop
	elif stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		if loop:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(round(wav.get_length() * float(wav.mix_rate)))
		else:
			wav.loop_mode = AudioStreamWAV.LOOP_DISABLED


func _crossfade_to(track: String, loop: bool, gain_db: float, fade_s: float) -> bool:
	var stream := _get_music_stream(track)
	if stream == null:
		return false
	# Ayni parca zaten caliyorsa bastan baslatma; yalnizca seviyeyi yumusakca ayarla.
	if _active_music != null and _active_music.playing and current_track == track:
		_retune_active(gain_db, fade_s)
		return true
	_configure_music_loop(stream, loop)
	_kill_music_tween()
	var outgoing := _active_music
	var incoming: AudioStreamPlayer = _music_players[1] if _active_music == _music_players[0] else _music_players[0]
	if incoming.playing:
		incoming.stop()
	incoming.stream = stream
	incoming.volume_db = -60.0
	incoming.pitch_scale = 1.0
	incoming.play()
	var has_out := outgoing != null and is_instance_valid(outgoing) and outgoing.playing
	if fade_s <= 0.02:
		incoming.volume_db = gain_db
		if has_out:
			outgoing.stop()
	else:
		var t := _new_tween()
		t.set_parallel(true)
		if has_out:
			t.tween_property(outgoing, "volume_db", -60.0, fade_s).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		t.tween_property(incoming, "volume_db", gain_db, fade_s).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		t.chain().tween_callback(_on_music_fade_done.bind(outgoing))
		_music_tween = t
	_active_music = incoming
	_music_gain_db = gain_db
	current_track = track
	track_changed.emit(track)
	return true


func _retune_active(gain_db: float, fade_s: float) -> void:
	if _active_music == null:
		return
	_kill_music_tween()
	_music_gain_db = gain_db
	if fade_s <= 0.02 or not _active_music.playing:
		_active_music.volume_db = gain_db
		return
	var t := _new_tween()
	t.tween_property(_active_music, "volume_db", gain_db, fade_s).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_music_tween = t


func _on_music_fade_done(old_player: AudioStreamPlayer) -> void:
	if old_player != null and is_instance_valid(old_player) and old_player != _active_music:
		old_player.stop()


func _apply_mode(mode: String, return_to: String = "") -> void:
	var key := _normalize_mode(mode)
	if key.is_empty():
		return
	if key == "results":
		if current_mode == "results" and _results_active:
			return
		var ret := _normalize_mode(return_to)
		if ret.is_empty() or ret == "results":
			if current_mode in ["race", "time_attack", "practice"]:
				ret = current_mode
			else:
				ret = RESULT_RETURN_FALLBACK
		_results_return_mode = ret
		_stop_drive_loops()
		var spec: Dictionary = MODE_TRACKS["results"]
		var ok := _crossfade_to(String(spec["track"]), false, float(spec["gain_db"]), float(spec["fade_s"]))
		current_mode = "results"
		current_track = "victory_sting" if ok else ""
		_results_active = ok
		if ok:
			_results_remaining = maxf(_track_length(String(spec["track"])), 1.0) - 0.25
		else:
			_results_remaining = 0.0
			current_mode = ret
		mode_changed.emit(current_mode)
		return

	_results_active = false
	_results_remaining = 0.0
	var spec2: Dictionary = MODE_TRACKS[key]
	if not bool(spec2["drive"]):
		_stop_drive_loops()
	if key == current_mode and current_track == String(spec2["track"]) and _active_music != null and _active_music.playing:
		# Ayni mod tekrar cagrildi: parcayi kesme, yalnizca hedef seviyeyi koru.
		if absf(_active_music.volume_db - float(spec2["gain_db"])) > 0.05:
			_retune_active(float(spec2["gain_db"]), float(spec2["fade_s"]))
		return
	_crossfade_to(String(spec2["track"]), bool(spec2["loop"]), float(spec2["gain_db"]), float(spec2["fade_s"]))
	current_mode = key
	mode_changed.emit(current_mode)


func _track_length(track: String) -> float:
	var st := _get_music_stream(track)
	if st == null:
		return 12.0
	return st.get_length()


## Modu degistirir. Gecerli modlar: "menu", "race", "time_attack", "practice", "results".
## "results" icin ikinci arguman donulecek moddur (bos ise onceki yaris modu veya "menu").
## Bu cagri yapildiktan sonra sahne tabanli otomatik izleme devre disi kalir.
func set_mode(mode: String, return_to: String = "") -> void:
	_manual_control = true
	_apply_mode(mode, return_to)


## Adi verilen parcayi dogrudan calar. Mod adlari ("menu", "race", ...) de kabul edilir.
## Bilinmeyen ad sessizce false doner.
func play_music(name: String) -> bool:
	_manual_control = true
	var key := name.strip_edges().to_lower()
	if key.ends_with(".ogg") or key.ends_with(".wav"):
		key = key.get_file().get_basename()
	if MODE_TRACKS.has(key):
		_apply_mode(key, "")
		return true
	if key in KNOWN_TRACKS:
		_results_active = false
		_results_remaining = 0.0
		var loop := key != "victory_sting"
		var ok := _crossfade_to(key, loop, 0.0, MUSIC_FADE_S)
		if ok:
			current_mode = "custom"
			mode_changed.emit(current_mode)
		return ok
	return false


func get_mode() -> String:
	return current_mode


func get_track() -> String:
	return current_track


func is_music_playing() -> bool:
	return _active_music != null and is_instance_valid(_active_music) and _active_music.playing


func get_music_position() -> float:
	if _active_music == null or not is_instance_valid(_active_music):
		return 0.0
	return _active_music.get_playback_position() + AudioServer.get_time_since_last_mix()


# ---------------------------------------------------------------------------
# SFX
# ---------------------------------------------------------------------------


func _load_sfx(key: String) -> AudioStream:
	if _sfx_cache.has(key):
		return _sfx_cache[key] as AudioStream
	var path := SFX_DIR + key + ".wav"
	if not ResourceLoader.exists(path):
		_sfx_cache[key] = null
		return null
	var res := load(path)
	if res == null or not (res is AudioStream):
		_sfx_cache[key] = null
		return null
	if res is AudioStreamWAV and key in LOOP_NAMES:
		var wav := res as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(round(wav.get_length() * float(wav.mix_rate)))
	_sfx_cache[key] = res
	return res as AudioStream


func _pick_sfx_voice() -> AudioStreamPlayer:
	for v in _sfx_players:
		if not v.playing:
			return v
	# Tum sesler mesgulse en eski/es zamanli kanali sirayla yeniden kullan (sessizce).
	_sfx_next_voice = (_sfx_next_voice + 1) % _sfx_players.size()
	return _sfx_players[_sfx_next_voice]


## Tek atimlik SFX calar. Ornek: play_sfx("ui_click"), play_sfx("countdown_beep", -2.0).
## Dongulu adlar ("ers_loop", "rain_loop", "wind_speed_loop") verilirse ilgili donguyu baslatir.
## Bilinmeyen isim sessizce yoksayilir (false doner, hata basmaz).
func play_sfx(sfx_name: String, volume_db: float = 0.0) -> bool:
	var key := _normalize_sfx_name(sfx_name)
	if key.is_empty():
		return false
	if key in LOOP_NAMES:
		return set_loop(key, true, volume_db)
	var stream := _load_sfx(key)
	if stream == null:
		return false
	var voice := _pick_sfx_voice()
	if voice == null:
		return false
	voice.stream = stream
	voice.volume_db = clampf(volume_db, -60.0, 12.0)
	voice.pitch_scale = 1.0
	voice.play()
	sfx_triggered.emit(key, volume_db)
	return true


## Dongulu SFX'lerden birini durdurur (orn. "ers_loop"). Tek atimlikler icin etkisizdir.
func stop_sfx(sfx_name: String) -> void:
	var key := _normalize_sfx_name(sfx_name)
	if key in LOOP_NAMES:
		set_loop(key, false)


## Dongulu katmani ac/kapat. Su an: "ers_loop", "rain_loop", "wind_speed_loop".
func set_loop(loop_name: String, on: bool, volume_db: float = 0.0) -> bool:
	var key := _normalize_sfx_name(loop_name)
	if not (key in LOOP_NAMES):
		return false
	var player: AudioStreamPlayer = _loop_players.get(key) as AudioStreamPlayer
	if player == null:
		return false
	if on:
		var stream := _load_sfx(key)
		if stream == null:
			return false
		_loop_state[key] = true
		_loop_gain_db[key] = clampf(volume_db, -60.0, 12.0)
		_kill_loop_tween(key)
		if not player.playing:
			player.stream = stream
			player.volume_db = -60.0
			player.play()
		var target := float(_loop_gain_db[key])
		var fade_in := float(LOOP_FADE_IN_S.get(key, 0.4))
		var t_in := _new_tween()
		t_in.tween_property(player, "volume_db", target, fade_in).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_loop_tweens[key] = t_in
		if key == "ers_loop":
			_boost_active = true
		elif key == "rain_loop":
			_weather = "rain"
		elif key == "wind_speed_loop":
			_wind_active = true
		return true
	# kapatma
	_loop_state[key] = false
	if key == "ers_loop":
		_boost_active = false
	elif key == "rain_loop":
		_weather = "dry"
	elif key == "wind_speed_loop":
		_wind_active = false
	_kill_loop_tween(key)
	if not player.playing:
		return true
	var fade_out := float(LOOP_FADE_OUT_S.get(key, 0.5))
	var t_out := _new_tween()
	t_out.tween_property(player, "volume_db", -60.0, fade_out).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	t_out.tween_callback(_on_loop_fade_done.bind(key, player))
	_loop_tweens[key] = t_out
	return true


func _kill_loop_tween(key: String) -> void:
	if _loop_tweens.has(key):
		var tw: Variant = _loop_tweens[key]
		if tw is Tween and (tw as Tween).is_valid():
			(tw as Tween).kill()
		_loop_tweens.erase(key)


func _on_loop_fade_done(key: String, player: AudioStreamPlayer) -> void:
	if player != null and is_instance_valid(player) and not bool(_loop_state.get(key, false)):
		player.stop()


func _stop_loop_immediate(key: String) -> void:
	_kill_loop_tween(key)
	_loop_state[key] = false
	var player: AudioStreamPlayer = _loop_players.get(key) as AudioStreamPlayer
	if player != null and is_instance_valid(player):
		player.stop()
		player.volume_db = -60.0
	_loop_gain_db[key] = 0.0


func _stop_drive_loops() -> void:
	if bool(_loop_state.get("ers_loop", false)):
		set_loop("ers_loop", false)
	if bool(_loop_state.get("wind_speed_loop", false)):
		set_loop("wind_speed_loop", false)


func is_loop_active(loop_name: String) -> bool:
	return bool(_loop_state.get(_normalize_sfx_name(loop_name), false))


# ---------------------------------------------------------------------------
# Hava durumu / ERS / ruzgar
# ---------------------------------------------------------------------------


## "rain" (yagmur/firtina) veya "dry" (kuru). Yagmur ambiyansi yumusak fade ile acilir/kapanir.
func set_weather(weather: String) -> void:
	var w := weather.strip_edges().to_lower()
	var wet := w in ["rain", "rainy", "raining", "wet", "storm", "stormy", "thunder", "firtina", "yagmur", "yagmurlu"]
	if wet:
		_weather = "rain"
		var gain := 2.0 if w in ["storm", "stormy", "thunder", "firtina"] else 0.0
		set_loop("rain_loop", true, gain)
	else:
		_weather = "dry"
		set_loop("rain_loop", false)


func get_weather() -> String:
	return _weather


## ERS / boost aktifken hafif elektrik vinitisi (ers_loop) calar; kapaninca yumusak soner.
func set_boost_active(on: bool) -> void:
	if on == _boost_active and bool(_loop_state.get("ers_loop", false)) == on:
		return
	set_loop("ers_loop", on, float(_loop_gain_db.get("ers_loop", 0.0)))


func set_ers_active(on: bool) -> void:
	set_boost_active(on)


func is_boost_active() -> bool:
	return _boost_active


## Ruzgar / kabin hava akisi katmani. level 0..1 arasi ses siddeti (1 = tam seviye).
func set_wind_active(on: bool, level: float = 1.0) -> void:
	if on:
		var gain_db := linear_to_db(clampf(level, 0.02, 1.0))
		set_loop("wind_speed_loop", true, gain_db)
	else:
		set_loop("wind_speed_loop", false)


# ---------------------------------------------------------------------------
# Bus seviyeleri (istege bagli ince ayar / ayarlar ekrani icin)
# ---------------------------------------------------------------------------


func set_bus_gain_db(bus_name: String, volume_db: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx >= 0 and bus_name != "Master":
		AudioServer.set_bus_volume_db(idx, clampf(volume_db, -60.0, 6.0))


func get_bus_gain_db(bus_name: String) -> float:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		return AudioServer.get_bus_volume_db(idx)
	return 0.0


func set_music_volume_db(volume_db: float) -> void:
	set_bus_gain_db(BUS_MUSIC, volume_db)


func set_sfx_volume_db(volume_db: float) -> void:
	set_bus_gain_db(BUS_SFX, volume_db)


func set_ambience_volume_db(volume_db: float) -> void:
	set_bus_gain_db(BUS_AMBIENCE, volume_db)


# ---------------------------------------------------------------------------
# Otomatik sahne izleme (yalnizca set_mode elle cagrilmadiysa)
# ---------------------------------------------------------------------------


func _process(delta: float) -> void:
	if _results_active:
		_results_remaining -= delta
		if _results_remaining <= 0.0:
			_results_active = false
			var ret := _results_return_mode
			_results_return_mode = RESULT_RETURN_FALLBACK
			_apply_mode(ret, "")
	if not _ready_done or not auto_sync_scene or _manual_control:
		return
	_auto_sync_accum += delta
	if _auto_sync_accum < _auto_sync_interval:
		return
	_auto_sync_accum = 0.0
	var inferred := _infer_mode_from_scene()
	if not inferred.is_empty() and inferred != current_mode:
		_apply_mode(inferred, "")


func _infer_mode_from_scene() -> String:
	var scene := get_tree().current_scene
	if scene == null or not is_instance_valid(scene):
		return ""
	# 1) Acik sozlesme: main.gd -> get_audio_mode() / audio_mode degiskeni
	if scene.has_method("get_audio_mode"):
		var m: Variant = scene.call("get_audio_mode")
		if m is String or m is StringName:
			var key := _normalize_mode(String(m))
			if not key.is_empty():
				return key
	if "audio_mode" in scene:
		var am: Variant = scene.get("audio_mode")
		if (am is String or am is StringName):
			var key2 := _normalize_mode(String(am))
			if not key2.is_empty():
				return key2
	# 2) Mevcut main.gd uyumlulugu: _phase (0 MENU, 1 CAR_SELECT, 2 COUNTDOWN, 3 RACE)
	if not ("_phase" in scene):
		return ""
	var phase_var: Variant = scene.get("_phase")
	if not (phase_var is int or phase_var is float):
		return ""
	var phase := int(phase_var)
	if phase <= 1:
		return "menu"
	# Ucus modu ipuclari (main.gd'de varsa): current_mode / game_mode / session_mode / race_mode / _mode
	for prop in ["current_mode", "game_mode", "session_mode", "race_mode", "_session_mode", "_game_mode"]:
		if prop in scene:
			var v: Variant = scene.get(prop)
			if v is String or v is StringName:
				var hint := _normalize_mode(String(v))
				if hint in ["time_attack", "practice", "race"]:
					return hint
	return "race"


# ---------------------------------------------------------------------------
# Hata ayiklama / test
# ---------------------------------------------------------------------------


func get_debug_state() -> Dictionary:
	var buses := {}
	for bus_name in [BUS_MUSIC, BUS_SFX, BUS_AMBIENCE]:
		var idx := AudioServer.get_bus_index(bus_name)
		buses[bus_name] = {
			"index": idx,
			"volume_db": AudioServer.get_bus_volume_db(idx) if idx >= 0 else 0.0,
			"send": AudioServer.get_bus_send(idx) if idx >= 0 else "",
		}
	var loops := {}
	for k in LOOP_NAMES:
		var p: AudioStreamPlayer = _loop_players.get(k) as AudioStreamPlayer
		loops[k] = {
			"requested": bool(_loop_state.get(k, false)),
			"playing": p != null and is_instance_valid(p) and p.playing,
			"volume_db": p.volume_db if p != null and is_instance_valid(p) else -80.0,
		}
	var active_voices := 0
	for v in _sfx_players:
		if v.playing:
			active_voices += 1
	return {
		"mode": current_mode,
		"track": current_track,
		"music_playing": is_music_playing(),
		"music_position": snappedf(get_music_position(), 0.001),
		"music_volume_db": _active_music.volume_db if _active_music != null and is_instance_valid(_active_music) else -80.0,
		"music_bus_db": get_bus_gain_db(BUS_MUSIC),
		"sfx_bus_db": get_bus_gain_db(BUS_SFX),
		"ambience_bus_db": get_bus_gain_db(BUS_AMBIENCE),
		"master_volume_db": AudioServer.get_bus_volume_db(0),
		"master_mute": AudioServer.is_bus_mute(0),
		"buses": buses,
		"sfx_pool_size": _sfx_players.size(),
		"sfx_active_voices": active_voices,
		"loops": loops,
		"weather": _weather,
		"boost": _boost_active,
		"wind": _wind_active,
		"results_active": _results_active,
		"results_remaining": snappedf(_results_remaining, 0.01),
		"results_return_mode": _results_return_mode,
		"manual_control": _manual_control,
		"auto_sync_scene": auto_sync_scene,
		"paused": get_tree().paused if is_inside_tree() else false,
	}

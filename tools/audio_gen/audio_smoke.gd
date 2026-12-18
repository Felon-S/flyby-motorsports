extends Node
## Flyby Motorsports Tur 3 -- AudioDirector + EngineAudio headless duman testi.
## Otomatik yuklenen (autoload) AudioDirector'i gercek proje ayarlariyla test eder.
## Calistirma (godot_run_headless ile):
##   godot_run_headless(project_path=<wt-ses>, scene="tools/audio_gen/audio_smoke.tscn", timeout_ms=120000)

class FakeCar extends PrototypeCar:
	var ers_active := true
	func _ready() -> void:
		pass

var _pass := 0
var _fail := 0
var _lines: Array[String] = []
# Test sahnesi ayni zamanda sahte "main" gibi davranir: otomatik mod izlemeyi dogrulamak icin
# main.gd'nin mevcut alan adlari (_phase, game_mode) burada taklit edilir.
var _phase := 0
var game_mode := ""


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		_lines.append("PASS  " + label + ("  [" + detail + "]" if detail != "" else ""))
	else:
		_fail += 1
		_lines.append("FAIL  " + label + ("  [" + detail + "]" if detail != "" else ""))
	print(_lines[-1])


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func _eq(a: float, b: float, eps: float = 0.08) -> bool:
	return absf(a - b) <= eps


func _ready() -> void:
	await get_tree().process_frame
	var ad := get_node_or_null("/root/AudioDirector")
	_check(ad != null, "AudioDirector autoload /root/AudioDirector yuklendi")
	if ad == null:
		print("SMOKE_RESULT pass=%d fail=%d" % [_pass, _fail])
		get_tree().quit(1)
		return
	_check(ad.process_mode == Node.PROCESS_MODE_ALWAYS, "AudioDirector process_mode = ALWAYS (duraklatmada calisir)")

	# --- 1) Bus yapisi ve seviyeler ------------------------------------------
	for spec in [["Music", -4.0], ["SFX", -1.0], ["Ambience", -6.0]]:
		var idx := AudioServer.get_bus_index(String(spec[0]))
		_check(idx >= 0, "Bus mevcut: " + String(spec[0]), "index=%d" % idx)
		if idx >= 0:
			_check(AudioServer.get_bus_send(idx) == "Master", "Bus Master'a bagli: " + String(spec[0]), AudioServer.get_bus_send(idx))
			_check(_eq(AudioServer.get_bus_volume_db(idx), float(spec[1]), 0.01), "Bus varsayilan seviyesi: " + String(spec[0]), "%.2f dB" % AudioServer.get_bus_volume_db(idx))

	# Settings.master_volume Master'a uygulanmis mi? (AudioDirector Master'a dokunmaz; Settings uygular)
	var settings := get_node_or_null("/root/Settings")
	if settings != null:
		var mv: float = float(settings.get("master_volume"))
		if mv <= 0.0001:
			_check(AudioServer.is_bus_mute(0), "Master ses seviyesi Settings.master_volume=0 ile uyumlu (sessiz)")
		else:
			_check(_eq(AudioServer.get_bus_volume_db(0), linear_to_db(clampf(mv, 0.0001, 1.0)), 0.05), "Master ses seviyesi Settings.master_volume ile uyumlu", "Settings=%.2f -> %.2f dB" % [mv, AudioServer.get_bus_volume_db(0)])

	# --- 2) Tum ses dosyalari yuklenebiliyor mu? ------------------------------
	var music_names := ["menu_theme", "race_theme", "time_attack_theme", "victory_sting"]
	for n in music_names:
		var name_str := String(n)
		var p: String = "res://assets/audio/music/" + name_str + ".ogg"
		_check(ResourceLoader.exists(p), "Muzik import edilmis: " + name_str + ".ogg")
		var s := load(p)
		_check(s is AudioStream, "Muzik AudioStream olarak yuklendi: " + name_str)
		if s is AudioStreamOggVorbis:
			var lengths := {"menu_theme": 62.609, "race_theme": 60.0, "time_attack_theme": 41.143, "victory_sting": 13.629}
			var expected_len: float = float(lengths[name_str])
			_check(absf((s as AudioStreamOggVorbis).get_length() - expected_len) < 0.12, "Muzik sure olcumu: " + name_str, "%.3f s (beklenen ~%.3f)" % [(s as AudioStream).get_length(), expected_len])
		else:
			_check(false, "Muzik OGG Vorbis olarak yuklendi: " + name_str)
	var sfx_names := ["ui_click", "ui_hover", "ui_confirm", "ui_back", "countdown_beep", "countdown_go", "lap_complete", "new_record", "boost_start", "ers_loop", "penalty", "medal_gold", "medal_silver", "medal_bronze", "rain_loop", "wind_speed_loop"]
	var sfx_ok := 0
	for n in sfx_names:
		var p: String = "res://assets/audio/sfx/" + String(n) + ".wav"
		if ResourceLoader.exists(p) and load(p) is AudioStreamWAV:
			sfx_ok += 1
	_check(sfx_ok == sfx_names.size(), "Tum SFX WAV dosyalari yuklendi", "%d/%d" % [sfx_ok, sfx_names.size()])

	# --- 3) Baslangic: menu muzigi kendiliginden caliyor ----------------------
	_check(ad.get("current_mode") == "menu" and ad.get("current_track") == "menu_theme", "Autoload _ready() menu modunu ve menu_theme'i baslatti", "mode=%s track=%s" % [ad.get("current_mode"), ad.get("current_track")])
	await _wait(1.5)
	var st: Dictionary = ad.get_debug_state()
	_check(bool(st["music_playing"]), "menu_theme caliyor (playing=true)")
	_check(float(st["music_position"]) > 0.4, "menu_theme konumu ilerliyor", "pos=%.3f s" % float(st["music_position"]))
	_check(_eq(float(st["music_volume_db"]), 0.0, 0.15), "menu_theme fade-in tamamlandi", "player=%.2f dB, Music bus=%.2f dB" % [float(st["music_volume_db"]), float(st["music_bus_db"])])

	# --- 3b) Otomatik sahne izleme (elle set_mode cagrilmadan once) --------------
	_check(not bool(st["manual_control"]), "Henuz elle set_mode cagrilmadi (otomatik izleme aktif)")
	_phase = 2  # main.gd Phase.COUNTDOWN
	await _wait(1.6)
	st = ad.get_debug_state()
	_check(st["mode"] == "race" and st["track"] == "race_theme" and bool(st["music_playing"]), "Otomatik izleme: _phase=2 (countdown) -> race_theme", "mode=%s track=%s" % [st["mode"], st["track"]])
	_check(not bool(st["manual_control"]), "Otomatik gecislerde manual_control kapali kaldi")
	game_mode = "time_attack"
	await _wait(1.6)
	st = ad.get_debug_state()
	_check(st["mode"] == "time_attack" and st["track"] == "time_attack_theme", "Otomatik izleme: game_mode='time_attack' -> time_attack_theme", "mode=%s track=%s" % [st["mode"], st["track"]])
	game_mode = "practice"
	await _wait(1.6)
	st = ad.get_debug_state()
	_check(st["mode"] == "practice" and st["track"] == "race_theme" and _eq(float(st["music_volume_db"]), -3.5, 0.2), "Otomatik izleme: game_mode='practice' -> race_theme (-3.5 dB)", "mode=%s track=%s vol=%.2f" % [st["mode"], st["track"], float(st["music_volume_db"])])
	_phase = 1  # main.gd Phase.CAR_SELECT -> menu
	game_mode = ""
	await _wait(1.6)
	st = ad.get_debug_state()
	_check(st["mode"] == "menu" and st["track"] == "menu_theme" and bool(st["music_playing"]), "Otomatik izleme: _phase=1 (showroom) -> menu_theme", "mode=%s track=%s" % [st["mode"], st["track"]])

	# --- 4) set_mode gecisleri --------------------------------------------------
	ad.play_sfx("ui_click")
	ad.set_mode("race")
	await _wait(1.25)
	st = ad.get_debug_state()
	_check(bool(st["manual_control"]), "Ilk set_mode() cagrisi otomatik izlemeyi devre disi birakti")
	_check(st["mode"] == "race" and st["track"] == "race_theme", "set_mode('race') -> race_theme", "mode=%s track=%s" % [st["mode"], st["track"]])
	_check(bool(st["music_playing"]) and _eq(float(st["music_volume_db"]), 0.0, 0.15), "race_theme caliyor ve fade tamam", "vol=%.2f dB pos=%.2f s" % [float(st["music_volume_db"]), float(st["music_position"])])

	ad.set_mode("time_attack")
	await _wait(1.05)
	st = ad.get_debug_state()
	_check(st["mode"] == "time_attack" and st["track"] == "time_attack_theme" and bool(st["music_playing"]), "set_mode('time_attack') -> time_attack_theme", "mode=%s track=%s pos=%.2f" % [st["mode"], st["track"], float(st["music_position"])])

	ad.set_mode("practice")
	await _wait(1.1)
	st = ad.get_debug_state()
	_check(st["mode"] == "practice" and st["track"] == "race_theme" and bool(st["music_playing"]), "set_mode('practice') -> race_theme (sakin varyant)", "mode=%s track=%s" % [st["mode"], st["track"]])
	_check(_eq(float(st["music_volume_db"]), -3.5, 0.2), "practice seviyesi -3.5 dB", "vol=%.2f dB" % float(st["music_volume_db"]))
	ad.set_mode("race")
	await _wait(1.15)
	st = ad.get_debug_state()
	_check(_eq(float(st["music_volume_db"]), 0.0, 0.25), "practice -> race ayni parcada kesilmeden seviye yukseldi", "vol=%.2f dB" % float(st["music_volume_db"]))

	# --- 5) SFX: gecerli / gecersiz isimler -------------------------------------
	var click_ok: bool = ad.play_sfx("ui_click", -1.0)
	_check(click_ok, "play_sfx('ui_click', -1.0) kabul edildi")
	_check(ad.play_sfx("ui_hover"), "play_sfx('ui_hover') kabul edildi")
	_check(ad.play_sfx("countdown_beep"), "play_sfx('countdown_beep') kabul edildi")
	await _wait(0.08)
	st = ad.get_debug_state()
	_check(int(st["sfx_active_voices"]) >= 1, "SFX havuzunda aktif ses var", "active_voices=%d / %d" % [int(st["sfx_active_voices"]), int(st["sfx_pool_size"])])
	_check(ad.play_sfx("olmayan_ses") == false, "Bilinmeyen SFX sessizce yoksayildi (false)")
	_check(ad.play_sfx("") == false, "Bos SFX adi sessizce yoksayildi (false)")
	_check(ad.play_sfx("../music/race_theme") == false, "Yol gecisi iceren SFX adi reddedildi (false)")
	_check(ad.play_sfx("ui_click.wav") == true, "'.wav' uzantili ad kabul edildi")
	for n in ["ui_confirm", "ui_back", "countdown_go", "lap_complete", "new_record", "boost_start", "penalty", "medal_gold", "medal_silver", "medal_bronze"]:
		var ok: bool = ad.play_sfx(n, -2.0)
		if not ok:
			_check(false, "play_sfx('" + n + "') caldi")
	_check(true, "Tum tek-atimlik SFX adlari play_sfx ile kabul edildi (ui_confirm, ui_back, countdown_go, lap_complete, new_record, boost_start, penalty, medal_gold/silver/bronze)")

	# --- 6) Duraklatma: muzik, SFX ve ambiyans devam eder ----------------------
	await _wait(0.3)
	var pos_before := float(ad.get_music_position())
	ad.set_weather("rain")
	await _wait(1.4)
	get_tree().paused = true
	await _wait(0.8)
	st = ad.get_debug_state()
	var pos_after := float(ad.get_music_position())
	_check(bool(st["paused"]), "Agac duraklatildi (get_tree().paused = true)")
	_check(bool(st["music_playing"]) and pos_after > pos_before + 0.5, "Duraklatmada muzik calismaya devam etti", "pos %.3f -> %.3f s" % [pos_before, pos_after])
	_check(ad.play_sfx("ui_click") == true, "Duraklatmada UI SFX calabildi (SFX havuzu ALWAYS)")
	_check(bool(st["loops"]["rain_loop"]["playing"]) and _eq(float(st["loops"]["rain_loop"]["volume_db"]), 0.0, 0.2), "Duraklatmada yagmur ambiyansi caliyor", "vol=%.2f dB" % float(st["loops"]["rain_loop"]["volume_db"]))
	get_tree().paused = false

	# --- 7) Hava durumu ---------------------------------------------------------
	ad.set_weather("rain")
	await _wait(1.5)
	st = ad.get_debug_state()
	_check(ad.is_loop_active("rain_loop") and bool(st["loops"]["rain_loop"]["playing"]), "set_weather('rain') -> rain_loop fade-in ile acildi", "vol=%.2f dB" % float(st["loops"]["rain_loop"]["volume_db"]))
	_check(st["weather"] == "rain", "Hava durumu 'rain'")
	ad.set_weather("dry")
	await _wait(1.9)
	st = ad.get_debug_state()
	_check(not ad.is_loop_active("rain_loop") and not bool(st["loops"]["rain_loop"]["playing"]), "set_weather('dry') -> rain_loop fade-out ile durdu", "vol=%.2f dB" % float(st["loops"]["rain_loop"]["volume_db"]))
	ad.set_weather("bilinmeyen")
	_check(not ad.is_loop_active("rain_loop") and ad.get_weather() == "dry", "Bilinmeyen hava durumu kuru kabul edildi")

	# --- 8) ERS / boost ve ruzgar donguleri ------------------------------------
	_check(ad.play_sfx("ers_loop") == true and ad.is_loop_active("ers_loop"), "play_sfx('ers_loop') donguyu baslatti")
	await _wait(0.6)
	st = ad.get_debug_state()
	_check(bool(st["loops"]["ers_loop"]["playing"]) and _eq(float(st["loops"]["ers_loop"]["volume_db"]), 0.0, 0.15), "ers_loop caliyor", "vol=%.2f dB" % float(st["loops"]["ers_loop"]["volume_db"]))
	ad.set_boost_active(false)
	await _wait(0.75)
	st = ad.get_debug_state()
	_check(not bool(st["loops"]["ers_loop"]["playing"]) and not ad.is_boost_active(), "set_boost_active(false) -> ers_loop fade ile durdu")
	ad.set_boost_active(true)
	await _wait(0.6)
	_check(ad.is_boost_active() and bool((ad.get_debug_state()["loops"]["ers_loop"] as Dictionary)["playing"]), "set_boost_active(true) -> ers_loop tekrar acildi")
	ad.set_mode("menu")
	await _wait(1.3)
	st = ad.get_debug_state()
	_check(st["mode"] == "menu" and st["track"] == "menu_theme" and bool(st["music_playing"]), "set_mode('menu') -> menu_theme ve surus donguleri kapatildi", "ers_playing=%s" % str(st["loops"]["ers_loop"]["playing"]))
	_check(not bool(st["loops"]["ers_loop"]["playing"]) and bool(st["loops"]["rain_loop"]["playing"]) == false, "menu moduna gecerken ERS durdu; yagmur kapali kaldi")
	ad.set_wind_active(true, 0.5)
	await _wait(1.4)
	st = ad.get_debug_state()
	_check(ad.is_loop_active("wind_speed_loop") and bool(st["loops"]["wind_speed_loop"]["playing"]) and _eq(float(st["loops"]["wind_speed_loop"]["volume_db"]), -6.02, 0.3), "set_wind_active(true, 0.5) -> wind_speed_loop acildi", "vol=%.2f dB" % float(st["loops"]["wind_speed_loop"]["volume_db"]))
	ad.set_wind_active(false)
	await _wait(1.2)
	_check(not ad.is_loop_active("wind_speed_loop") and not bool((ad.get_debug_state()["loops"]["wind_speed_loop"] as Dictionary)["playing"]), "set_wind_active(false) -> wind_speed_loop durdu")

	# --- 9) results: fanfar + otomatik donus ------------------------------------
	ad.set_mode("race")
	await _wait(0.4)
	ad.set_mode("results", "race")
	await _wait(0.7)
	st = ad.get_debug_state()
	_check(st["mode"] == "results" and st["track"] == "victory_sting" and bool(st["music_playing"]), "set_mode('results', 'race') -> victory_sting caliyor", "vol=%.2f dB" % float(st["music_volume_db"]))
	_check(bool(st["results_active"]) and st["results_return_mode"] == "race", "results aktif ve donus modu 'race'")
	_check(float(st["results_remaining"]) > 10.0, "Fanfar suresi kadar bekleme planlandi", "kalan=%.2f s" % float(st["results_remaining"]))
	# Testi hizlandirmak icin kalan sureyi kisalt (gercek oyunda tam fanfar suresi kullanilir).
	ad.set("_results_remaining", 0.35)
	await _wait(2.0)
	st = ad.get_debug_state()
	_check(st["mode"] == "race" and st["track"] == "race_theme" and bool(st["music_playing"]), "Fanfar sonrasi otomatik olarak 'race' moduna donuldu", "mode=%s track=%s vol=%.2f" % [st["mode"], st["track"], float(st["music_volume_db"])])
	_check(ad.play_music("time_attack_theme") == true, "play_music('time_attack_theme') dogrudan caldi")
	await _wait(1.3)
	st = ad.get_debug_state()
	_check(st["mode"] == "custom" and st["track"] == "time_attack_theme" and bool(st["music_playing"]), "play_music sonrasi parca time_attack_theme", "vol=%.2f dB" % float(st["music_volume_db"]))
	_check(ad.play_music("olmayan_parca") == false, "Bilinmeyen play_music adi false dondu")

	# --- 10) EngineAudio: profiller, sessizlik, ERS, pause ----------------------
	var ea := EngineAudio.new()
	ea.name = "EngineAudioTest"
	add_child(ea)
	await get_tree().process_frame
	var eb := AudioServer.get_bus_index("Engine")
	_check(eb >= 0, "EngineAudio kendi 'Engine' bus'ini olusturdu (Master altinda)", "index=%d send=%s" % [eb, AudioServer.get_bus_send(eb) if eb >= 0 else "-"])
	_check(ea.get_car_profile() in ["flyby_gtp", "apex_v10", "monza_lmh"], "EngineAudio varsayilan/otomatik profil gecerli", ea.get_car_profile())
	ea.set_car_profile("flyby_gtp")
	_check(ea.get_car_profile() == "flyby_gtp", "set_car_profile('flyby_gtp') -> notr V8")
	if eb >= 0:
		var eq0 := AudioServer.get_bus_effect(eb, 0) as AudioEffectEQ10
		_check(eq0 != null and _eq(eq0.get_band_gain_db(8), 0.0, 0.01) and not AudioServer.is_bus_effect_enabled(eb, 1), "V8 profili: EQ duz (0 dB), alcak geciren kapali")
	ea.set_car_profile("apex_v10")
	_check(ea.get_car_profile() == "apex_v10" and ea.get_car_profile_display().contains("V10"), "set_car_profile('apex_v10') -> V10 profili", ea.get_car_profile_display())
	if eb >= 0:
		var eq1 := AudioServer.get_bus_effect(eb, 0) as AudioEffectEQ10
		_check(eq1 != null and eq1.get_band_gain_db(8) > 3.0 and eq1.get_band_gain_db(7) > 2.0, "V10 profili: ust orta/parlak EQ guclendirildi", "4k=%.1f dB, 8k=%.1f dB, 16k=%.1f dB" % [eq1.get_band_gain_db(7), eq1.get_band_gain_db(8), eq1.get_band_gain_db(9)])
		_check(not AudioServer.is_bus_effect_enabled(eb, 1), "V10 profili: alcak geciren kapali (tam parlaklik)")
	ea.set_car_profile("flyby_hypercar_lmh")
	_check(ea.get_car_profile() == "monza_lmh", "Takma ad 'flyby_hypercar_lmh' -> monza_lmh profili")
	if eb >= 0:
		var eq2 := AudioServer.get_bus_effect(eb, 0) as AudioEffectEQ10
		var lp2 := AudioServer.get_bus_effect(eb, 1) as AudioEffectLowPassFilter
		_check(eq2 != null and eq2.get_band_gain_db(0) > 2.0 and eq2.get_band_gain_db(8) < -3.0, "LMH profili: bas guclendirildi, tiz kisildi", "31Hz=%.1f dB, 8k=%.1f dB" % [eq2.get_band_gain_db(0), eq2.get_band_gain_db(8)])
		_check(lp2 != null and AudioServer.is_bus_effect_enabled(eb, 1) and _eq(lp2.cutoff_hz, 5200.0, 1.0), "LMH profili: alcak geciren filtre etkin (5200 Hz)")

	# Menu / motor kapali sessizligi
	var layer_players: Array = ea.get("_layer_players")
	var all_muted := layer_players.size() == 4
	for p in layer_players:
		if (p as AudioStreamPlayer).volume_db > -79.0:
			all_muted = false
	_check(all_muted, "EngineAudio _ready sonrasi (menu, engine_active=false) tum katmanlar -80 dB")
	ea.set_engine_active(false)
	await _wait(0.2)
	all_muted = true
	for p in layer_players:
		if (p as AudioStreamPlayer).volume_db > -79.0:
			all_muted = false
	_check(all_muted, "set_engine_active(false) -> -80 dB sessizlik korunuyor")

	var fake := FakeCar.new()
	fake.rpm = 7400.0
	fake.redline_rpm = 8600.0
	fake.idle_rpm = 1100.0
	fake.throttle_input = 0.9
	fake.speed_ms = 52.0
	fake.controls_locked = false
	fake.gear = 4
	ea.use_auto_profile()  # acik profil kilidini kaldir: setup() araci otomatik tanisin
	ea.set_engine_active(true)
	ea.setup(fake)
	await _wait(0.7)
	var active_count := 0
	var max_vol := -80.0
	for p in layer_players:
		var ap := p as AudioStreamPlayer
		if ap.playing and ap.volume_db > -40.0:
			active_count += 1
			max_vol = maxf(max_vol, ap.volume_db)
	_check(active_count >= 1 and max_vol > -20.0, "Aktif motor: katmanlar caliyor ve seviye > -20 dB", "aktif=%d, max=%.1f dB, rpm=7400" % [active_count, max_vol])
	# Otomatik profil: redline 8600 + Settings ipucu yerine araç uzerinde car_id yok -> redline >= 8500 = apex_v10
	_check(ea.get_car_profile() == "apex_v10", "Otomatik profil: yuksek redline (8600) -> apex_v10", ea.get_car_profile())
	# Otomatik ERS: FakeCar.ers_active = true -> AudioDirector ers_loop
	await _wait(0.5)
	_check(ad.is_loop_active("ers_loop") and bool((ad.get_debug_state()["loops"]["ers_loop"] as Dictionary)["playing"]), "FakeCar.ers_active=true -> EngineAudio otomatik olarak ERS vinitisini acti")
	fake.ers_active = false
	await _wait(0.8)
	_check(not ad.is_loop_active("ers_loop"), "FakeCar.ers_active=false -> ERS vinitisi kapandi")
	ea.set_boost_active(true)
	await _wait(0.5)
	_check(ea.is_boost_active() and ad.is_boost_active(), "EngineAudio.set_boost_active(true) -> AudioDirector ers_loop caliyor")
	# Pause: motor sessiz, ERS durur, muzik devam eder
	await _wait(0.2)
	get_tree().paused = true
	await _wait(0.6)
	all_muted = true
	for p in layer_players:
		if (p as AudioStreamPlayer).volume_db > -79.0:
			all_muted = false
	var stp: Dictionary = ad.get_debug_state()
	_check(all_muted and not ea.is_boost_active(), "Duraklatmada EngineAudio tum katmanlari -80 dB ve ERS kapandi")
	_check(bool(stp["music_playing"]) and ad.is_music_playing(), "Duraklatmada AudioDirector muzigi hala caliyor")
	get_tree().paused = false
	await _wait(0.5)
	_check(ea.is_boost_active() and ad.is_boost_active(), "Duraklatma kalkinca motor + ERS geri geldi")
	ea.set_engine_active(false)
	await _wait(0.6)
	all_muted = true
	for p in layer_players:
		if (p as AudioStreamPlayer).volume_db > -79.0:
			all_muted = false
	_check(all_muted and not ad.is_boost_active(), "set_engine_active(false) -> motor ve ERS sessiz (eski davranis)")
	ea.queue_free()
	fake.free()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(AudioServer.get_bus_index("Engine") == -1, "EngineAudio silinince 'Engine' bus'i temizlendi")

	# --- 11) Bilinmeyen mod sessizce yoksayilir ---------------------------------
	var before_mode: String = ad.get_mode()
	ad.set_mode("olmayan_mod")
	_check(ad.get_mode() == before_mode, "Bilinmeyen set_mode mevcut modu bozmadi", ad.get_mode())

	print("SMOKE_RESULT pass=%d fail=%d" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)

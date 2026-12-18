extends Node
## Contract test for the DriverProfile autoload. Runs against a throwaway
## profile file so the player's real user://flyby_profile.cfg is never touched.

var _failures: Array[String] = []
var _unlocked_signals: Array[String] = []


func _ready() -> void:
	await get_tree().process_frame
	var profile := get_node_or_null("/root/DriverProfile")
	_check(profile != null, "DriverProfile autoload mevcut")
	if profile == null:
		_finish()
		return
	profile.profile_path = "user://flyby_profile_contract_test.cfg"
	profile.reset_profile(true)
	profile.achievement_unlocked.connect(_on_unlocked)

	# No events yet.
	_check(int(profile.get_summary()["unlocked"]) == 0, "başlangıçta başarım yok")
	_check(profile.totals["distance_km"] == 0.0, "başlangıç mesafesi 0")

	# Starting a drive unlocks first_drive and creates a car entry.
	profile.start_drive("flyby_gtp", "day", "dry")
	_check(profile.is_unlocked("first_drive"), "start_drive → first_drive")
	_check(int(profile.cars["flyby_gtp"]["drives"]) == 1, "araç sürüş sayısı 1")
	_check(profile.is_unlocked("first_drive"), "ilk sürüş açıldı")
	profile.unlock_achievement("first_drive", true)
	_check(_unlocked_signals.count("first_drive") == 1, "aynı başarım ikinci kez sinyal üretmez")

	# Ticking accumulates distance/time/top speed and unlocks speed + century.
	for i in 600:
		profile.tick(1.0, 305.0 if i == 10 else 120.0, 180.0)
	_check(absf(float(profile.totals["distance_km"]) - 108.0) < 0.01, "108 km mesafe birikti (%.2f)" % float(profile.totals["distance_km"]))
	_check(absf(float(profile.totals["drive_time_s"]) - 600.0) < 0.01, "600 s sürüş süresi")
	_check(float(profile.totals["top_speed_kmh"]) == 305.0, "maks hız 305")
	_check(profile.is_unlocked("speed_250") and profile.is_unlocked("speed_300"), "hız başarımları")
	_check(profile.is_unlocked("century"), "100 km başarımı")

	# Laps: invalid doesn't count; valid updates best and unlocks medals/conditions.
	profile.record_lap("flyby_gtp", 120.0, false)
	_check(int(profile.totals["laps_valid"]) == 0 and int(profile.totals["laps_invalid"]) == 1, "geçersiz tur sayacı")
	profile.record_lap("flyby_gtp", 98.5, true)
	_check(profile.is_unlocked("first_clean_lap") and profile.is_unlocked("sub_100"), "temiz tur + 1:40")
	_check(not profile.is_unlocked("sub_90"), "1:38.5 altın değil")
	_check(absf(float(profile.totals["best_lap"]) - 98.5) < 0.001, "genel en iyi tur 98.5")
	profile.record_lap("flyby_gtp", 88.2, true, "night", "rain")
	_check(profile.is_unlocked("sub_90") and profile.is_unlocked("night_rider") and profile.is_unlocked("rain_master"), "altın + gece + yağmur")
	_check(absf(float(profile.totals["best_lap"]) - 88.2) < 0.001, "en iyi tur güncellendi")
	_check(absf(float(profile.cars["flyby_gtp"]["best_lap"]) - 88.2) < 0.001, "araç bazlı en iyi tur")
	profile.record_lap("flyby_gtp", 95.0, true, "day", "dry")
	_check(absf(float(profile.totals["best_lap"]) - 88.2) < 0.001, "daha yavaş tur rekoru bozmaz")
	_check(int(profile.totals["laps_valid"]) == 3, "3 geçerli tur")

	# Pit, ERS, garage collector, race results.
	profile.record_pit_stop()
	_check(profile.is_unlocked("pit_crew") and int(profile.totals["pit_stops"]) == 1, "pit servisi")
	profile.record_ers_use()
	_check(profile.is_unlocked("ers_user") and int(profile.totals["ers_uses"]) == 1, "ERS başarımı")
	profile.start_drive("apex_v10", "day", "dry")
	_check(not profile.is_unlocked("collector"), "2 araçla koleksiyoncu açılmaz")
	profile.start_drive("monza_lmh", "day", "dry")
	_check(profile.is_unlocked("collector"), "3 araçla koleksiyoncu açılır")
	profile.record_race_finish(4, 5)
	_check(not profile.is_unlocked("podium") and int(profile.totals["races"]) == 1, "4. sıra podyum değil")
	profile.record_race_finish(2, 5)
	_check(profile.is_unlocked("podium") and not profile.is_unlocked("race_winner"), "2. sıra podyum")
	profile.record_race_finish(1, 5)
	_check(profile.is_unlocked("race_winner") and int(profile.totals["wins"]) == 1 and int(profile.totals["podiums"]) == 2, "zafer + istatistikler")
	_check(int(profile.get_summary()["total"]) == 14, "toplam 14 başarım tanımlı")
	_check(int(profile.get_summary()["unlocked"]) == 14, "14/14 başarım açıldı")

	# Persistence round-trip.
	profile.save_profile()
	var expected_unlocked := int(profile.get_summary()["unlocked"])
	var expected_distance := float(profile.totals["distance_km"])
	profile.totals = {}
	profile.cars = {}
	profile.achievements = {}
	profile.load_profile()
	_check(int(profile.get_summary()["unlocked"]) == expected_unlocked, "kayıt/yükleme başarımları korur")
	_check(absf(float(profile.totals["distance_km"]) - expected_distance) < 0.01, "kayıt/yükleme mesafeyi korur")
	_check(absf(float(profile.cars["flyby_gtp"]["best_lap"]) - 88.2) < 0.001, "kayıt/yükleme araç rekorunu korur")
	_check(profile.get_menu_summary_text().contains("BAŞARIM"), "menü özet satırı üretiliyor")

	profile.save_profile()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(profile.profile_path))
	print("PROFILE_TEST unlocked=%d total=14 distance=%.1f best=%.1f" % [expected_unlocked, expected_distance, float(profile.totals["best_lap"])])
	_finish()


func _on_unlocked(info: Dictionary) -> void:
	_unlocked_signals.append(String(info.get("id", "")))


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  PASS  " + label)
	else:
		_failures.append(label)
		print("  FAIL  " + label)


func _finish() -> void:
	if _failures.is_empty():
		print("PROFILE_TEST PASS")
		get_tree().quit(0)
	else:
		print("PROFILE_TEST FAIL: " + ", ".join(_failures))
		get_tree().quit(1)

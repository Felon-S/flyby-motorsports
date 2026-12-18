extends Node
## Headless acceptance probe for the Tur 3 gameplay modes (modlar):
## ERS energy model, Race mode (AI grid/laps/positions/results), Time Attack
## (sectors, live delta, medals, PB persistence, ghost record/replay) and the
## preserved practice / autotest hooks.
##
## Run: godot --headless --path . res://tests/modlar_probe.tscn
## Uses isolated temporary records/ghost files; real user records are untouched.

const ErsScript := preload("res://scripts/gameplay/ers_system.gd")
const TimeAttackScript := preload("res://scripts/gameplay/time_attack.gd")
const GhostScript := preload("res://scripts/gameplay/ghost_car.gd")

const TEST_RECORDS := "user://flyby_test_records_modlar.cfg"
const TEST_GHOST_PREFIX := "user://flyby_test_ghost_modlar_"

var _passed := 0
var _failed := 0
var _fails: Array[String] = []
var _notes: Array[String] = []
var m: Node
var _cleanup_paths: Array[String] = []


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		_fails.append(label)
		print("  FAIL  ", label)


func _note(text: String) -> void:
	_notes.append(text)
	print("  NOT   ", text)


func _remove_file(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _ready() -> void:
	_section("HAZIRLIK")
	_remove_file(TEST_RECORDS)
	_remove_file(TEST_GHOST_PREFIX + "modlar_unit.json")
	_remove_file(TEST_GHOST_PREFIX + "modlar_unit_b.json")
	_remove_file(TEST_GHOST_PREFIX + "modlar_window_test.json")
	var packed: PackedScene = load("res://scenes/main.tscn")
	m = packed.instantiate()
	add_child(m)
	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	# Redirect record writes to a throwaway file so the real user records are
	# never touched by synthetic test laps.
	m.records_path = TEST_RECORDS
	m.ghost_prefix = TEST_GHOST_PREFIX
	m.best_lap_time = -1.0
	m._menu.set_best_lap(-1.0)

	await _test_initial_menu()
	await _test_practice_flow_and_ers_integration()
	_test_ers_unit()
	_test_race_mode()
	await _test_ghost_car_unit()
	_test_time_attack_unit()
	await _test_time_attack_main_flow()

	# Cleanup throwaway files.
	_remove_file(TEST_RECORDS)
	_remove_file(TEST_GHOST_PREFIX + "modlar_unit.json")
	_remove_file(TEST_GHOST_PREFIX + "modlar_window_test.json")

	print("")
	print("MODLAR_TEST SUMMARY: passed=%d failed=%d" % [_passed, _failed])
	if not _fails.is_empty():
		print("MODLAR_TEST FAILS: ", ", ".join(_fails))
	for n in _notes:
		print("MODLAR_TEST NOTE: ", n)
	if _failed > 0:
		print("MODLAR_TEST FAIL")
		get_tree().quit(1)
	else:
		print("MODLAR_TEST PASS")
		get_tree().quit(0)


func _section(title: String) -> void:
	print("")
	print("== ", title, " ==")


# ---------------------------------------------------------------------------
func _test_initial_menu() -> void:
	_section("1. BASLANGIC / MENU")
	_check(m.game_mode == "practice", "menu baslangic modu practice")
	_check(m._phase == 0, "menu Phase.MENU")
	_check(not m.race_active, "menu race_active=false")
	_check(m.ers != null and is_equal_approx(float(m.ers.energy), 0.0), "menu ERS enerji = 0")
	_check(not bool(m.ers.active) and is_equal_approx(float(m.ers.boost_scale), 1.0), "menu ERS aktif degil, boost 1.0")
	_check(not bool(m.ers.ready_for_session), "menu ERS ready=false")
	_check(not m._hud.visible, "menu HUD gizli")
	_check(not m._ghost.visible and m._ghost.get_sample_count() == 0, "menu hayalet gizli ve bos")
	_check(not m.is_results_open(), "menu sonuc katmani kapali")
	_check(m.race_session == null and m.time_attack == null, "menu AI/TA oturumu yok")
	# InputMap action.
	_check(InputMap.has_action("ers_boost"), "InputMap ers_boost aksiyonu var")
	var has_shift := false
	if InputMap.has_action("ers_boost"):
		for ev in InputMap.action_get_events("ers_boost"):
			if ev is InputEventKey and (ev as InputEventKey).physical_keycode == KEY_SHIFT:
				has_shift = true
	_check(has_shift, "ers_boost fiziksel tusu SHIFT")
	# Touch ERS button layout.
	var buttons: Array = m._touch._top_buttons()
	var keys: Array = []
	var overlap := false
	var prev_end := -1.0
	var inside_1600 := true
	for item in buttons:
		var r: Rect2 = item["rect"]
		keys.append(String(item["key"]))
		if r.position.x < prev_end - 0.01:
			overlap = true
		prev_end = r.end.x
		if r.position.x < 0.0 or r.end.x > 1600.0:
			inside_1600 = false
	_check("ers" in keys, "dokunmatik ust cubukta ERS butonu var")
	_check(not overlap and inside_1600, "ust cubuk butonlari cakismiyor ve 1600 px icinde (624 px)")
	if buttons.size() > 0:
		var first: Rect2 = buttons[0]["rect"]
		var last: Rect2 = buttons[buttons.size() - 1]["rect"]
		_check(first.position.x > 352.0 and last.end.x < 1402.0, "ust cubuk sol lap paneli ve sag minimap ile cakismiyor (x %.0f..%.0f)" % [first.position.x, last.end.x])


func _test_practice_flow_and_ers_integration() -> void:
	_section("2. PRATIK AKISI + ERS ENTEGRASYONU")
	m._enter_car_select()
	_check(m._phase == 1 and m.game_mode == "practice", "pratik: CAR_SELECT modu practice")
	m._on_car_confirmed("flyby_gtp")
	_check(m._phase == 2 and m.game_mode == "practice", "pratik: onay -> COUNTDOWN practice")
	_check(m.race_session == null and m.time_attack == null, "pratik: AI/TA yok")
	_check(m.ers.ready_for_session and is_equal_approx(float(m.ers.energy), 60.0), "oturum basi ERS %60")
	_check(m._touch.ers_ready == false, "countdown sirasinda touch ERS hazir degil")
	await get_tree().physics_frame
	_check(m._phase == 2 or m._phase == 3, "countdown ilerliyor")
	# Skip the 3 s countdown deterministically.
	m.countdown_left = 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().physics_frame
	_check(m._phase == 3 and m.race_active, "countdown sonu -> RACE (practice)")
	var n_ai := 0
	for c in m.get_children():
		if String(c.name).begins_with("AiRacer"):
			n_ai += 1
	_check(n_ai == 0, "pratik modda AI araci yok")
	_check(m._touch.ers_ready, "RACE sirasinda touch ERS hazir")

	# --- Real input path: Shift action + throttle, ERS should deploy. ---
	var e0 := float(m.ers.energy)
	Input.action_press("throttle")
	Input.action_press("ers_boost")
	var saw_active := false
	var max_scale := 1.0
	var car_scale_ok := true
	var has_car_boost: bool = "boost_scale" in m._car
	for i in 60:
		await get_tree().physics_frame
		if bool(m.ers.active):
			saw_active = true
		max_scale = maxf(max_scale, float(m.ers.boost_scale))
		if has_car_boost and bool(m.ers.active):
			var cs := float(m._car.get("boost_scale"))
			if absf(cs - float(m.ers.boost_scale)) > 0.001:
				car_scale_ok = false
	_check(saw_active, "Shift+gaz ile ERS aktif oldu (gercek InputMap aksiyonu)")
	_check(float(m.ers.energy) < e0 - 1.0, "ERS enerjisi azaldi (%.1f -> %.1f)" % [e0, float(m.ers.energy)])
	_check(max_scale >= 1.22 and max_scale <= 1.30, "ERS boost_scale 1.22..1.30 araliginda (%.2f)" % max_scale)
	if has_car_boost:
		_check(car_scale_ok, "car.boost_scale her karede ERS moduluyle senkron")
		_check(absf(float(m._car.get("boost_scale")) - max_scale) < 0.001 or not bool(m.ers.active), "car.boost_scale aktif degerini aliyor")
	else:
		_note("Bu worktree'de car.gd boost_scale alani yok (araclar dalinda geliyor); main onu kosullu olarak yaziyor, ERS enerji/HUD calisiyor.")
		_check(is_equal_approx(float(m._car.get_meta("ers_boost_scale", 1.0)), max_scale), "ers_boost_scale meta degeri aktif boost ile ayni")
	Input.action_release("ers_boost")
	Input.action_release("throttle")
	for i in 6:
		await get_tree().physics_frame
	_check(not bool(m.ers.active) and is_equal_approx(float(m.ers.boost_scale), 1.0), "Shift birakilinca ERS durdu / boost 1.0")
	if has_car_boost:
		_check(is_equal_approx(float(m._car.get("boost_scale")), 1.0), "birakinca car.boost_scale 1.0")

	# --- Touch ERS toggle through the real button signal. ---
	var e_touch := float(m.ers.energy)
	m._touch._press_button("ers")
	_check(m._touch_ers_on, "dokunmatik ERS butonu (ers_requested) toggle acti")
	Input.action_press("throttle")
	var touch_active := false
	for i in 40:
		await get_tree().physics_frame
		if bool(m.ers.active):
			touch_active = true
	_check(touch_active, "dokunmatik toggle + gaz ile ERS aktif")
	_check(float(m.ers.energy) < e_touch - 0.5, "dokunmatik ERS enerji harcadi (%.1f -> %.1f)" % [e_touch, float(m.ers.energy)])
	m._touch._press_button("ers")
	Input.action_release("throttle")
	for i in 5:
		await get_tree().physics_frame
	_check(not m._touch_ers_on and not bool(m.ers.active), "dokunmatik ERS ikinci dokunusta kapandi")

	# --- Braking harvest in the live physics loop: set some forward speed. ---
	await _test_live_brake_harvest()
	# Back to menu for the next tests.
	m._enter_menu()
	await get_tree().process_frame
	_check(m.game_mode == "practice" and not m._hud.visible and is_equal_approx(float(m.ers.energy), 0.0), "menuye donus: ERS sifir, HUD gizli")


func _test_live_brake_harvest() -> void:
	# Put the car rolling fast along the straight and hold the brake: ERS must
	# recharge without any synthetic call to the ErsSystem.
	Input.action_release("ers_boost")
	Input.action_release("throttle")
	var settings := get_node_or_null("/root/Settings")
	m._enter_menu()
	if settings and "selected_car_id" in settings:
		settings.selected_car_id = "flyby_gtp"
	m._start_practice()
	m.countdown_left = 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().physics_frame
	if m._phase != 3:
		await get_tree().physics_frame
	# Launch with throttle on the straight for ~1 s, then brake hard.
	Input.action_press("throttle")
	for i in 150:
		await get_tree().physics_frame
	Input.action_release("throttle")
	m.ers.energy = 20.0
	var speed_before := float(m._car.speed_kmh)
	Input.action_press("brake")
	var e_min := float(m.ers.energy)
	var e_max := float(m.ers.energy)
	var saw_charging := false
	for i in 100:
		await get_tree().physics_frame
		e_min = minf(e_min, float(m.ers.energy))
		e_max = maxf(e_max, float(m.ers.energy))
		if bool(m.ers.charging):
			saw_charging = true
	Input.action_release("brake")
	_check(speed_before > 40.0, "fren hasadi oncesi arac hizlandi (%.1f km/h)" % speed_before)
	_check(saw_charging and e_max > float(e_min) + 1.0, "gercek fren sirasinda ERS sarj oldu (%.1f -> %.1f)" % [e_min, e_max])
	_check(is_equal_approx(float(m.ers.boost_scale), 1.0), "fren sirasinda boost 1.0")


func _test_ers_unit() -> void:
	_section("3. ERS BIRIM TESTLERI")
	var e = ErsScript.new()
	e.reset_for_menu()
	_check(is_equal_approx(float(e.energy), 0.0) and is_equal_approx(float(e.boost_scale), 1.0), "reset_for_menu: enerji 0, boost 1")
	e.reset_for_session("flyby_gtp")
	_check(is_equal_approx(float(e.energy), 60.0) and e.ready_for_session, "reset_for_session: enerji 60, hazir")
	_check(is_equal_approx(float(e.max_boost), 1.28), "flyby_gtp max_boost 1.28")
	e.update(0.5, 1.0, 0.0, 100.0, false)
	_check(not e.active and is_equal_approx(float(e.energy), 60.0), "driving=false: aktif degil, enerji degismez")
	e.holding = true
	e.update(0.5, 1.0, 0.0, 100.0, true)
	_check(e.active and is_equal_approx(float(e.boost_scale), 1.28), "tam gaz + hold: aktif, boost 1.28")
	_check(absf(float(e.energy) - 55.0) < 0.01, "0.5 sn deploy = -5 enerji (%.2f)" % float(e.energy))
	e.update(1.0, 1.0, 0.0, 100.0, true)
	_check(absf(float(e.energy) - 45.0) < 0.05 and e.active, "1 sn daha deploy = 45 enerji (%.2f)" % float(e.energy))
	e.holding = false
	e.update(1.0, 1.0, 0.0, 100.0, true)
	_check(not e.active and is_equal_approx(float(e.boost_scale), 1.0), "hold birakildi: aktif degil, boost 1.0")
	_check(absf(float(e.energy) - 45.0) < 0.08 and not e.charging, "tam gazda sarj YOK (%.2f)" % float(e.energy))
	var before_partial := float(e.energy)
	e.update(1.0, 0.5, 0.0, 100.0, true)
	_check(e.charging and float(e.energy) > before_partial + 1.0 and float(e.energy) < before_partial + 6.0, "kismi gazda yavas sarj (+%.2f/sn)" % (float(e.energy) - before_partial))
	e.update(1.0, 0.95, 0.0, 100.0, true)
	_check(not e.charging, "tam gaza yakin gazda (0.95) sarj yok")
	var before_brake := float(e.energy)
	e.update(1.0, 0.0, 1.0, 100.0, true)
	_check(e.charging and absf((float(e.energy) - before_brake) - 24.0) < 0.05, "tam frende 24%%/sn sarj (+%.2f)" % (float(e.energy) - before_brake))
	var before_slow := float(e.energy)
	e.update(1.0, 0.0, 1.0, 15.0, true)
	_check(is_equal_approx(float(e.energy), before_slow), "dusuk hizda (<30 km/h) fren sarj etmez")
	e.energy = 95.0
	e.update(1.0, 0.0, 1.0, 100.0, true)
	_check(is_equal_approx(float(e.energy), 100.0), "enerji 100'de sinirlanir")
	# Drain and depletion latch.
	e.reset_for_session("flyby_gtp")
	e.holding = true
	e.update(10.0, 1.0, 0.0, 160.0, true)
	_check(is_equal_approx(float(e.energy), 0.0) and not e.active and e.depleted, "10 sn deploy: enerji 0, aktif kapandi, depleted")
	_check(is_equal_approx(float(e.boost_scale), 1.0), "bosalmisken boost 1.0")
	e.update(1.0, 1.0, 0.0, 160.0, true)
	_check(is_equal_approx(float(e.energy), 0.0) and not e.active, "hold basili kaldikca bosalmis ERS sarj olmaz (latch)")
	e.holding = false
	e.update(0.1, 1.0, 0.0, 160.0, true)
	_check(not e.depleted, "hold birakilinca latch temizlenir")
	e.update(1.0, 0.0, 1.0, 100.0, true)
	_check(float(e.energy) > 20.0, "tekrar fren ile sarj mumkun (%.1f)" % float(e.energy))
	# Low throttle does not deploy.
	e.reset_for_session("flyby_gtp")
	e.holding = true
	e.update(1.0, 0.05, 0.0, 100.0, true)
	_check(not e.active and is_equal_approx(float(e.boost_scale), 1.0), "gaz <%10 iken deploy yok")
	# Per-car boost personality.
	var boosts := {}
	for cid in ["flyby_gtp", "apex_v10", "monza_lmh", "bilinmeyen_arac"]:
		e.reset_for_session(cid)
		e.holding = true
		e.update(0.1, 1.0, 0.0, 120.0, true)
		boosts[cid] = float(e.boost_scale)
		_check(float(e.boost_scale) >= 1.22 and float(e.boost_scale) <= 1.30, "arac boost degeri 1.22..1.30: %s -> %.2f" % [cid, float(e.boost_scale)])
	_check(absf(float(boosts["apex_v10"]) - 1.24) < 0.001 and absf(float(boosts["monza_lmh"]) - 1.30) < 0.001 and absf(float(boosts["flyby_gtp"]) - 1.28) < 0.001, "araca gore boost farki (gtp 1.28, apex 1.24, lmh 1.30)")
	_check(absf(float(boosts["bilinmeyen_arac"]) - 1.28) < 0.001, "bilinmeyen arac guvenli varsayilan 1.28")
	e.holding = true
	e.update(0.1, 1.0, 0.0, 120.0, true)
	e.stop_deploy()
	_check(not e.active and is_equal_approx(float(e.boost_scale), 1.0), "stop_deploy boost'u 1.0'a dondurur")


func _test_race_mode() -> void:
	_section("4. YARIS MODU")
	m._start_race_mode("flyby_gtp")
	_check(m.game_mode == "race", "game_mode = race")
	_check(m._phase == 2, "grid -> COUNTDOWN")
	_check(is_instance_valid(m.race_session), "RaceSession olustu")
	var rs = m.race_session
	_check(rs.get_ai_count() == 4, "4 AI rakip")
	var paint_ok := true
	var paint_tones := {}
	for ai in rs.ai_racers:
		var body_mesh := ai.get_node_or_null("Visual/BodyMesh") as MeshInstance3D
		if body_mesh == null or body_mesh.mesh == null:
			paint_ok = false
			continue
		var mat := body_mesh.get_active_material(0) as BaseMaterial3D
		if mat == null or mat.albedo_texture == null or mat.emission_enabled:
			paint_ok = false
			continue
		var c := mat.albedo_color
		if c.r > 1.0 or c.g > 1.0 or c.b > 1.0 or c.r < 0.0 or c.g < 0.0 or c.b < 0.0:
			paint_ok = false
		paint_tones["%0.2f_%0.2f_%0.2f" % [c.r, c.g, c.b]] = true
	_check(paint_ok, "AI gövde materyalleri: dokulu livery korunur, albedo <= 1.0, emission kapalı")
	_check(paint_tones.size() == 4, "4 AI aracının gövde tonu birbirinden farklı (%d ton)" % paint_tones.size())
	_check(m.ers.ready_for_session and is_equal_approx(float(m.ers.energy), 60.0), "yarista ERS %60 baslar")
	_check(rs.player_grid_index() == m._track_index, "oyuncu grid slotunda (indeks %d)" % m._track_index)
	_check(absf(m._car.global_position.distance_to(rs.player_grid_transform().origin)) < 0.6, "oyuncu araci grid transformunda")
	var all_ai_ahead := true
	for ai in rs.ai_racers:
		if ai.race_progress() <= rs.player_race_progress():
			all_ai_ahead = false
	_check(all_ai_ahead, "oyuncu P5: 4 AI gridde onde")
	m._update_race_live_state()
	_check(m.race_position == 5 and rs.get_player_position() == 5, "ilk pozisyon P5")
	var ref_lap: float = rs.reference_lap_estimate()
	_check(ref_lap > 80.0 and ref_lap < 125.0, "referans tur tahmini makul (%.2f sn)" % ref_lap)
	# Profile sanity: no zero/NaN speeds.
	var pv_ok: bool = rs.profile_v.size() == m._track.centerline.size()
	var vmin := 999.0
	var vmax := 0.0
	for v in rs.profile_v:
		if not is_finite(v) or v <= 1.0:
			pv_ok = false
		vmin = minf(vmin, v)
		vmax = maxf(vmax, v)
	_check(pv_ok, "hiz profili gecerli (vmin %.1f, vmax %.1f m/s)" % [vmin, vmax])

	# --- simulate the race far faster than real time ---
	# Before GO nothing moves.
	rs.tick(0.5)
	_check(rs.elapsed == 0.0, "begin() oncesi tick ilerlemez")
	m._begin_race()
	_check(m.race_active and rs.started, "yesil isik -> race_active, session basladi")
	rs.advance(0.05)
	_check(rs.elapsed > 0.0, "yaris saati isliyor")
	# Capture per-AI numbers after 25 s, 125 s and full distance.
	rs.advance(25.0)
	var moving_count := 0
	var finite_ok := true
	for ai in rs.ai_racers:
		if ai.speed > 15.0 and ai.total_distance > 20.0:
			moving_count += 1
		if not is_finite(ai.global_position.x) or not is_finite(ai.global_position.y) or not is_finite(ai.global_position.z) or not is_finite(ai.speed):
			finite_ok = false
	_check(moving_count == 4, "25 sn sonra 4 AI hizlanip pistte ilerledi")
	_check(finite_ok, "AI konum/hiz degerleri sonlu (NaN yok)")
	m._update_race_live_state()
	_check(m.race_position == 5, "oyuncu yerinde dururken P5 (gap ahead %.2f sn)" % float(m.race_gap_ahead))
	var grid_order: Array = []
	for ai in rs.ai_racers:
		grid_order.append(ai.id)
	var early_standings: Array = rs.get_standings()
	var early_ai_order: Array = []
	for e in early_standings:
		if not bool(e["is_player"]):
			early_ai_order.append(e["id"])
	_check(early_ai_order.size() == 4, "canli siralama 4 AI dondurur")
	rs.advance(100.0)
	var with_laps := 0
	for ai in rs.ai_racers:
		if ai.laps_completed >= 1:
			with_laps += 1
	_check(with_laps == 4, "125 sn sonra tum AI en az 1 tur tamamladi")
	rs.advance(520.0)
	var all_finished := true
	var finish_times: Array[float] = []
	for ai in rs.ai_racers:
		if not ai.finished:
			all_finished = false
		finish_times.append(ai.finish_time)
		print("    AI %-12s gridP%d  en_iyi_tur=%.3f  son_tur=%.3f  tur=%d  finish=%.3f sn" % [ai.driver_name, ai.race_position, ai.best_lap_time, ai.last_lap_time, ai.laps_completed, ai.finish_time])
	_check(all_finished, "tum AI 4 turu bitirdi (toplam simulasyon %.1f sn)" % rs.elapsed)
	var laps_ok := true
	var best_min := 999.0
	var best_max := 0.0
	var finish_ok := true
	for ai in rs.ai_racers:
		if ai.best_lap_time < 92.0 or ai.best_lap_time > 118.0:
			laps_ok = false
		best_min = minf(best_min, ai.best_lap_time)
		best_max = maxf(best_max, ai.best_lap_time)
		if ai.finish_time < 4.0 * 92.0 or ai.finish_time > 4.0 * 118.0:
			finish_ok = false
	_check(laps_ok, "AI en iyi tur sureleri ~1:35-1:55 araliginda (%.2f .. %.2f sn)" % [best_min, best_max])
	_check(finish_ok, "AI yaris bitirme sureleri 4 tur icin tutarli (%.1f .. %.1f sn)" % [finish_times.min(), finish_times.max()])
	_check(rs.position_changes >= 1, "yaris icinde siralama degisti / arac gecisi oldu (degisim=%d)" % rs.position_changes)
	var final_ai_order: Array = []
	for e in rs.get_standings():
		if not bool(e["is_player"]):
			final_ai_order.append(e["id"])
	var order_changed := final_ai_order != grid_order
	_check(order_changed, "AI sira dizilisi grid sirasindan farkli: grid=%s -> yaris=%s" % [str(grid_order), str(final_ai_order)])
	print("    ilk AI sirasi: ", early_ai_order, "  grid: ", grid_order, "  final: ", final_ai_order)

	# --- player finishes the race: synthetic but through _complete_lap ---
	_check(m.best_lap_time < 0.0, "test oncesi global rekor yok")
	var player_laps := [101.5, 100.2, 100.8, 101.1]
	for i in player_laps.size():
		m.current_lap_time = float(player_laps[i])
		m._complete_lap()
		if i < player_laps.size() - 1:
			_check(not m.is_results_open() and m.race_active, "tur %d sonrasi yaris suruyor" % (i + 1))
	_check(m.is_results_open(), "4. tur sonrasi sonuc ekrani acildi")
	_check(not m.race_active, "yaris bitince race_active=false")
	_check(m._results._mode == "race", "overlay modu race")
	_check(m.current_lap == 5, "oyuncu 4 tur tamamladi (current_lap=5)")
	_check(m.best_lap_time > 100.0 and m.best_lap_time < 100.5, "oyuncunun en iyi turu global kayda islendi (%.3f)" % m.best_lap_time)
	_check(rs.results.size() == 5, "sonuc tablosu 5 arac")
	var p_row: Dictionary = {}
	var sorted_ok := true
	for i in rs.results.size():
		if bool(rs.results[i]["is_player"]):
			p_row = rs.results[i]
		if int(rs.results[i]["pos"]) != i + 1:
			sorted_ok = false
		if i > 0 and float(rs.results[i]["time"]) < float(rs.results[i - 1]["time"]) - 0.0001:
			sorted_ok = false
	_check(sorted_ok, "sonuclar siraya ve bitis surelerine gore sirali")
	_check(not p_row.is_empty() and int(p_row["pos"]) == 5, "oyuncu (gec bitirdi) P5")
	_check(rs.player_finish_position == 5, "player_finish_position=5")
	for i in rs.results.size():
		var row: Dictionary = rs.results[i]
		print("    SONUC P%d %-12s %-16s toplam=%s fark=+%.3f en_iyi=%s%s" % [int(row["pos"]), String(row["name"]), String(row["team"]), TimeAttackScript.fmt_time(float(row["time"])), float(row["gap"]), TimeAttackScript.fmt_time(float(row["best_lap"])), " (tahmini)" if bool(row["projected"]) else ""])
	var wins_ok := true
	for row in rs.results:
		if bool(row["projected"]) and float(row["time"]) <= float(p_row["time"]):
			wins_ok = false
	_check(wins_ok, "oyuncu bitirdiginde AI'larin tamami ya bitmis ya da daha gec tahmini surede")
	_check(m._touch_ers_on == false and is_equal_approx(float(m.ers.boost_scale), 1.0), "bitis: ERS kapanmis, boost 1.0")
	_check(not m._touch.visible, "bitis: dokunmatik kontroller gizlendi")

	# --- retry via overlay signal ---
	var old_sid: int = int(rs.get_instance_id())
	m._results.retry_requested.emit()
	_check(not m.is_results_open(), "TEKRAR YARIS: overlay kapandi")
	_check(m.game_mode == "race" and m._phase == 2, "TEKRAR YARIS: yeni yaris COUNTDOWN")
	_check(is_instance_valid(m.race_session) and m.race_session.get_instance_id() != old_sid, "TEKRAR YARIS: yeni RaceSession")
	_check(m.race_session.get_ai_count() == 4 and m.current_lap == 1, "TEKRAR YARIS: 4 AI, tur 1")
	_check(is_equal_approx(float(m.ers.energy), 60.0) and m.ers.ready_for_session, "TEKRAR YARIS: ERS %60 reset")
	_check(m.race_session.get_player_position() == 5, "TEKRAR YARIS: oyuncu yine P5 gridde")
	var rs2 = m.race_session
	# Pause menu's "Yeniden Başlat" (_restart) must stay race-aware.
	m._restart()
	_check(m.game_mode == "race" and m._phase == 2 and is_instance_valid(m.race_session), "pause _restart yarista yeni yaris + COUNTDOWN")
	_check(m.race_session.get_instance_id() != rs2.get_instance_id() and m.race_session.get_ai_count() == 4, "pause _restart yeni RaceSession + 4 AI")
	rs2 = m.race_session
	m._begin_race()
	# Player finishes before the AI: fastest classification must be P1.
	for t_lap in [93.0, 92.4, 92.9, 92.1]:
		m.current_lap_time = float(t_lap)
		m._complete_lap()
	_check(m.is_results_open(), "erken bitis: sonuc ekrani acildi")
	_check(rs2.player_finish_position == 1, "oyuncu AI'lardan once bitirdi -> P1 (%.2f sn)" % rs2.player_finish_time)
	_check(rs2.results.size() == 5 and bool(rs2.results[0]["is_player"]), "sonuc tablosunun lideri oyuncu")
	var projected_count := 0
	for row in rs2.results:
		if bool(row["projected"]):
			projected_count += 1
			_check(float(row["time"]) > rs2.player_finish_time, "tahmini AI suresi oyuncudan gec: %s +%.3f" % [String(row["name"]), float(row["gap"])])
	_check(projected_count == 4, "oyuncu bitirdiginde 4 AI icin tahmini sure hesaplandi")
	print("    erken bitis: oyuncu=%.3f sn, P1; P2 %s +%.3f" % [rs2.player_finish_time, String(rs2.results[1]["name"]), float(rs2.results[1]["gap"])])

	# --- results -> menu ---
	m._results.menu_requested.emit()
	_check(not m.is_results_open() and m.game_mode == "practice" and m._phase == 0, "ANA MENU: overlay kapali, practice menude")
	_check(m.race_session == null and is_equal_approx(float(m.ers.energy), 0.0), "ANA MENU: yaris oturumu ve ERS temizlendi")
	await get_tree().process_frame
	var leftover_ai := 0
	for c in m.get_children():
		if String(c.name).begins_with("AiRacer"):
			leftover_ai += 1
	_check(leftover_ai == 0, "ANA MENU: AI dugumleri temizlendi")


func _test_ghost_car_unit() -> void:
	_section("5. HAYALET ARAC BIRIM TESTI")
	var ghost = GhostScript.new()
	add_child(ghost)
	await get_tree().process_frame
	_check(ghost.has_ghost() == false, "bos hayalet gorunmez")
	var samples: Array = []
	for k in 101:
		var t := float(k) * 0.1
		var q := Basis(Vector3.UP, t * 0.05).get_rotation_quaternion()
		samples.append([snappedf(t, 0.001), 0.0, 0.0, -200.0 * t, q.x, q.y, q.z, q.w, 1.0, 0.0, 0.0])
	ghost.set_samples(samples, 10.0)
	_check(ghost.has_ghost() and ghost.get_sample_count() == 101, "101 ornek yuklendi")
	_check(ghost.play_from(0.0) and ghost.visible, "play_from(0) gorunur")
	_check(ghost.global_position.distance_to(Vector3(0.0, 0.0, 0.0)) < 0.01, "t=0 konumu dogru")
	_check(ghost.play_from(5.05) and ghost.global_position.distance_to(Vector3(0.0, 0.0, -1010.0)) < 0.05, "t=5.05 enterpolasyonu dogru (z=%.2f)" % ghost.global_position.z)
	_check(ghost.play_from(10.0) and ghost.visible, "t=10 son ornek gorunur")
	_check(not ghost.play_from(12.0) and not ghost.visible, "tur bittikten sonra hayalet gizlenir")
	_check(ghost.play_from(1.0) and ghost.visible and ghost.global_position.distance_to(Vector3(0.0, 0.0, -200.0)) < 0.05, "play_from(1.0) geri sarar (yeni tur senkronu)")
	var meshes := ghost.find_children("*", "MeshInstance3D", true, false)
	var translucent_ok := meshes.size() >= 5
	for node in meshes:
		var mi := node as MeshInstance3D
		if mi == null or not (mi.material_override is StandardMaterial3D):
			translucent_ok = false
			continue
		var mat := mi.material_override as StandardMaterial3D
		if mat.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA or mat.albedo_color.a > 0.6 or mat.albedo_color.a < 0.15:
			translucent_ok = false
		if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			translucent_ok = false
	_check(translucent_ok, "hayalet modeli yari saydam (%d mesh, gölge yok)" % meshes.size())
	ghost.clear_ghost()
	_check(not ghost.visible and ghost.get_sample_count() == 0, "clear_ghost temizler")
	ghost.queue_free()


func _make_samples(count: int, lap_len: float, base_z: float = 0.0) -> Array:
	var arr: Array = []
	for k in range(count + 1):
		var t := minf(float(k) * (lap_len / float(count)), lap_len)
		var frac := t / lap_len
		var z := -(frac * 400.0) + base_z
		arr.append([snappedf(t, 0.001), 0.0, 0.0, snappedf(z, 0.01), 0.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0])
	return arr


func _test_time_attack_unit() -> void:
	_section("6. ZAMAN SALDIRISI BIRIM TESTLERI")
	var tas = TimeAttackScript.new()
	tas.configure("modlar_unit", TEST_RECORDS, 3, TEST_GHOST_PREFIX)
	_check(tas.best_lap_time < 0.0 and not tas.ghost_available and not tas.delta_available, "ilk seans: PB yok, hayalet yok, delta yok")
	_check(tas.laps_completed == 0 and tas.total_laps == 3 and not tas.finished, "3 turluk seans hazir")
	# Medal thresholds.
	_check(tas.medal_for(TimeAttackScript.GOLD_TIME - 0.1) == "ALTIN", "altin esigi (%.1f sn)" % TimeAttackScript.GOLD_TIME)
	_check(tas.medal_for(TimeAttackScript.GOLD_TIME + 0.1) == "GÜMÜŞ", "gumus esigi (%.1f sn)" % TimeAttackScript.SILVER_TIME)
	_check(tas.medal_for(TimeAttackScript.SILVER_TIME + 0.1) == "BRONZ", "bronz esigi (%.1f sn)" % TimeAttackScript.BRONZE_TIME)
	_check(tas.medal_for(TimeAttackScript.BRONZE_TIME + 0.1) == "", "bronz uzeri madalya yok")
	tas.update_delta(10.0, 0.1)
	_check(not tas.delta_available, "PB yokken delta hesaplanmaz")

	# ---- Lap 1: 100.0 sn, sectors 30 / 35 / 35 ----
	tas.begin_lap()
	tas.record_sample(0.0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.0)), 1.0, 0.0, 0.0)
	for k in range(1, 201):
		var t := float(k) * 0.5
		tas.record_sample(t, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -t * 4.0)), 1.0, 0.0, 0.0)
	_check(tas.recording_count() == 201, "0.5 sn araliklarla 201 ornek kaydedildi (%d)" % tas.recording_count())
	tas.on_sector(1, 30.0)
	tas.on_sector(2, 65.0)
	var samples1: Array = tas.take_lap_samples()
	_check(tas.recording_count() == 0, "take_lap_samples kayit tamponunu bosaltir")
	var res1: Dictionary = tas.complete_lap(100.0, samples1, true)
	_check(bool(res1["valid"]) and bool(res1["new_best"]), "tur 1 gecerli ve ilk PB")
	_check(not bool(res1["finished"]) and int(res1["laps_completed"]) == 1, "tur 1/3 tamamlandi")
	_check(absf(float(res1["sectors"][0]) - 30.0) < 0.001 and absf(float(res1["sectors"][1]) - 35.0) < 0.001 and absf(float(res1["sectors"][2]) - 35.0) < 0.001, "sektorler S1=30 S2=35 S3=35")
	_check(is_equal_approx(tas.best_lap_time, 100.0) and is_equal_approx(tas.session_best_lap, 100.0), "PB=100.0, seans en iyisi=100.0")
	_check(tas.ghost_available and is_equal_approx(tas.ghost_lap_time, 100.0) and tas.ghost_samples.size() == 201, "hayalet kaydi 201 ornekle olustu")
	_check(FileAccess.file_exists(TEST_GHOST_PREFIX + "modlar_unit.json"), "hayalet JSON dosyasi yazildi")
	_check(FileAccess.file_exists(TEST_RECORDS), "flyby_records cfg'ye time_attack bolumu yazildi")
	_check(res1["medal"] == "GÜMÜŞ", "100.0 sn -> GUMUS madalya")
	_check(tas.lap_sectors[0] < 0.0 and tas.recording_count() == 0, "yeni tur otomatik basladi (sektorler sifir)")

	# ---- Lap 2 live delta + faster lap 97.5 (29.5 / 34.0 / 34.0) ----
	tas.update_delta(30.0, 1.0 / 3.0)
	_check(tas.delta_available and absf(tas.delta) < 0.001, "S1 sinirinda 30.0 sn -> delta 0.000")
	var ref20: float = tas.reference_time_at(0.2)
	_check(absf(ref20 - 18.0) < 0.001, "PB sektor referansi %20'de 18.0 sn")
	tas.update_delta(26.0, 0.2)
	_check(absf(tas.delta - (26.0 - ref20)) < 0.001, "ilerleme %%20'de canli delta +8.000 (ref %.3f)" % ref20)
	var ref50: float = tas.reference_time_at(0.5)
	tas.update_delta(10.0, 0.5)
	_check(absf(tas.delta - (10.0 - ref50)) < 0.01 and tas.delta < 0.0, "ilerleme %%50'de delta negatif (yesil) = %.3f (ref %.3f)" % [float(tas.delta), ref50])
	var disp0: Dictionary = tas.sector_display(0)
	_check(not bool(disp0["done"]) and absf(float(disp0["best"]) - 30.0) < 0.001, "S1 tamamlanmadan PB sektor 30.0 gosterilir")
	tas.on_sector(1, 29.5)
	var disp1: Dictionary = tas.sector_display(0)
	_check(bool(disp1["done"]) and absf(float(disp1["time"]) - 29.5) < 0.001 and bool(disp1["is_best"]), "S1=29.5 tamamlandi ve yeni en iyi sektor")
	tas.on_sector(2, 63.5)
	var res2: Dictionary = tas.complete_lap(97.5, _make_samples(195, 97.5), true)
	_check(bool(res2["valid"]) and bool(res2["new_best"]), "tur 2 gecerli ve yeni PB")
	_check(bool(res2["had_pb"]) and absf(float(res2["delta"]) + 2.5) < 0.001, "delta PB'ye gore -2.500")
	_check(absf(float(res2["sectors"][0]) - 29.5) < 0.001 and absf(float(res2["sectors"][1]) - 34.0) < 0.001 and absf(float(res2["sectors"][2]) - 34.0) < 0.001, "tur 2 sektorleri 29.5 / 34.0 / 34.0")
	_check(is_equal_approx(tas.best_lap_time, 97.5) and is_equal_approx(tas.session_best_lap, 97.5), "PB 97.5'e indi")
	_check(tas.best_sectors[0] == 29.5 and tas.best_sectors[1] == 34.0 and tas.best_sectors[2] == 34.0, "kisisel en iyi sektorler guncellendi")
	_check(res2["medal"] == "GÜMÜŞ" and bool(res2["new_sector_best"][0]) and bool(res2["new_sector_best"][1]) and bool(res2["new_sector_best"][2]), "tum sektorler yeni rekor, madalya GUMUS")
	_check(tas.ghost_samples.size() == 196 and is_equal_approx(tas.ghost_lap_time, 97.5), "hayalet yeni PB ile guncellendi (196 ornek)")
	tas.update_delta(30.0, 1.0 / 3.0)
	_check(absf(tas.delta - (30.0 - 29.5)) < 0.001, "delta referansi yeni PB sektorlerine gore (S1'de +0.500)")

	# ---- Lap 3: slower 110.0, finishes the session ----
	tas.on_sector(1, 31.0)
	tas.on_sector(2, 70.0)
	var res3: Dictionary = tas.complete_lap(110.0, _make_samples(220, 110.0), true)
	_check(bool(res3["valid"]) and not bool(res3["new_best"]), "tur 3 gecerli ama PB degil")
	_check(is_equal_approx(float(res3["delta"]), 12.5) and res3["medal"] == "BRONZ", "delta +12.5, BRONZ madalya")
	_check(is_equal_approx(tas.best_lap_time, 97.5) and is_equal_approx(tas.session_best_lap, 97.5), "PB ve seans en iyisi 97.5 kaldi")
	_check(tas.best_sectors[0] == 29.5 and is_equal_approx(tas.ghost_lap_time, 97.5), "yavas tur en iyi sektorleri/hayaleti bozmadi")
	_check(bool(res3["finished"]) and tas.finished and tas.laps_completed == 3, "3 tur bitti -> seans tamam")
	_check(tas.recording_count() == 0, "biten seansta yeni kayit baslamaz")

	# ---- Invalid laps do not set records ----
	tas.reset_session()
	_check(tas.best_lap_time == 97.5 and tas.laps_completed == 0 and not tas.finished, "reset_session PB'yi korur, turlari sifirlar")
	tas.begin_lap()
	tas.on_sector(1, 30.0)
	# sector 2 deliberately missing
	var bad1: Dictionary = tas.complete_lap(90.0, _make_samples(90, 90.0), true)
	_check(not bool(bad1["valid"]) and not bool(bad1["new_best"]) and is_equal_approx(tas.best_lap_time, 97.5), "eksik sektor -> gecersiz tur, PB korunur")
	_check(int(bad1["laps_completed"]) == 1 and not bool(bad1["finished"]), "gecersiz tur seans tur sayacini ilerletir")
	tas.on_sector(1, 28.0)
	tas.on_sector(2, 60.0)
	var bad2: Dictionary = tas.complete_lap(95.0, _make_samples(95, 95.0), false)
	_check(not bool(bad2["valid"]) and is_equal_approx(tas.best_lap_time, 97.5), "bayrak gecersiz -> PB yazilmaz")
	_check(is_equal_approx(float(tas.best_sectors[0]), 29.5) and is_equal_approx(float(tas.best_sectors[1]), 34.0), "gecersiz turun sektorleri PB sektorlere yazilmaz")
	_check(tas.ghost_samples.size() == 196, "gecersiz tur hayaleti degistirmez")

	# ---- Persistence reload ----
	var tas_b = TimeAttackScript.new()
	tas_b.configure("modlar_unit", TEST_RECORDS, 3, TEST_GHOST_PREFIX)
	_check(is_equal_approx(tas_b.best_lap_time, 97.5), "yeni oturumda PB diskten yuklendi (97.5)")
	_check(is_equal_approx(float(tas_b.best_lap_sectors[0]), 29.5) and is_equal_approx(float(tas_b.best_lap_sectors[1]), 34.0) and is_equal_approx(float(tas_b.best_lap_sectors[2]), 34.0), "PB sektor splitleri diskten yuklendi")
	_check(is_equal_approx(float(tas_b.best_sectors[0]), 29.5) and is_equal_approx(float(tas_b.best_sectors[1]), 34.0) and is_equal_approx(float(tas_b.best_sectors[2]), 34.0), "kisisel en iyi sektorler diskten yuklendi")
	_check(tas_b.ghost_available and tas_b.ghost_samples.size() == 196 and is_equal_approx(tas_b.ghost_lap_time, 97.5), "hayalet diskten yuklendi (196 ornek, 97.5 sn)")
	_check(tas_b.delta_available, "yuklenen PB ile canli delta hazir")
	var cfg := ConfigFile.new()
	var load_err := cfg.load(TEST_RECORDS)
	_check(load_err == OK and cfg.has_section("time_attack") and cfg.has_section_key("time_attack", "modlar_unit_best_lap"), "cfg time_attack bolumu ve arac bazli anahtar mevcut")


func _test_time_attack_main_flow() -> void:
	_section("7. ZAMAN SALDIRISI ANA AKIS (main.gd)")
	# Start from a clean global record so this flow's 101.0 s lap is the first.
	m.best_lap_time = -1.0
	m._menu.set_best_lap(-1.0)
	m._start_time_attack("flyby_gtp")
	# Redirect this session to the throwaway storage/car id.
	m.time_attack.configure("modlar_window_test", TEST_RECORDS, 3, TEST_GHOST_PREFIX)
	m._sync_ghost_from_time_attack()
	_check(m.game_mode == "time_attack" and m._phase == 2, "game_mode=time_attack, COUNTDOWN")
	_check(is_instance_valid(m.time_attack) and not m.time_attack.ghost_available, "temiz test kaydi: hayalet verisi yok")
	_check(not m._ghost.visible and not m._ghost.has_ghost(), "hayalet gizli")
	_check(m.race_session == null, "zaman saldirisinda AI yok")
	_check(m.ers.ready_for_session and is_equal_approx(float(m.ers.energy), 60.0), "ERS oturum basi %60")
	m._begin_race()
	_check(m.race_active and not m._ta_timing_started, "yesil isik: sure saat henuz baslamadi (grid rollout)")
	_check(is_equal_approx(m.current_lap_time, 0.0), "rollout sirasinda tur saati 0")
	var n: int = m._track.centerline.size()
	var s1: int = int(n / 3)
	var s2: int = int((n * 2) / 3)

	# Start-line crossing: timer starts at zero.
	_place_index(n - 2, true)
	m._update_track_progress()
	_check(not m._ta_timing_started, "start cizgisi oncesi saat baslamadi")
	_place_index(1, false)
	m._update_track_progress()
	_check(m._ta_timing_started and is_equal_approx(m.current_lap_time, 0.0), "cizgi gecildi -> zaman turu basladi (saat 0)")
	_check(m.time_attack.recording_count() >= 1, "kayit basladi (ilk ornek t=0)")
	_check(m._track_index == 1, "arac start sonrasi indeks 1")

	# Lap 1: sectors at 31.0 and 66.0, lap 101.0; feed manual samples along the lap.
	_hop(s1 - 1, s1, 31.0)
	_check(absf(float(m.time_attack.lap_sectors[0]) - 31.0) < 0.001 and m._ta_sector_mark == 1, "S1 gecisi 31.0 sn kaydedildi")
	_feed_main_samples(n, 0.5, 100.0)
	_hop(s2 - 1, s2, 66.0)
	_check(absf(float(m.time_attack.lap_sectors[1]) - 66.0) < 0.001 and m._ta_sector_mark == 2, "S2 gecisi 66.0 sn kaydedildi")
	_hop(n - 2, 1, 101.0)
	_check(m.time_attack.laps_completed == 1 and absf(m.time_attack.last_lap_time - 101.0) < 0.005, "tur 1 tamamlandi (101.0 sn)")
	_check(absf(float(m.time_attack.last_sectors[0]) - 31.0) < 0.01 and absf(float(m.time_attack.last_sectors[1]) - 35.0) < 0.01 and absf(float(m.time_attack.last_sectors[2]) - 35.0) < 0.01, "tur 1 sektorleri 31 / 35 / 35")
	_check(m.time_attack.ghost_available and m.time_attack.ghost_lap_time > 100.9 and m._ghost.get_sample_count() > 100, "tur 1 -> hayalet kaydi olustu (%d ornek)" % m._ghost.get_sample_count())
	_check(FileAccess.file_exists(TEST_GHOST_PREFIX + "modlar_window_test.json"), "hayalet JSON dosyasi yazildi")
	_check(m.current_lap == 2 and m.current_lap_time == 0.0 and not m.is_results_open(), "tur 2 basladi, sonuc ekrani yok")
	_check(is_equal_approx(m.best_lap_time, 101.0), "global en iyi tur da 101.0'a guncellendi (test kaydi)")
	_check(m._ta_sector_mark == 0, "sektor isaretcisi yeni tur icin sifirlandi")

	# Ghost playback synced to current_lap_time, rewinds with the lap.
	m.current_lap_time = 2.0
	m._track_index = int(n * 0.02)
	m._update_ghost_playback()
	var expect_pose: Dictionary = m._ghost.sample_pose(2.0)
	_check(m._ghost.visible, "tur 2'de hayalet gorunur")
	if not expect_pose.is_empty():
		_check(m._ghost.global_position.distance_to(expect_pose["pos"]) < 0.05, "hayalet konumu tur saatine senkron (hata %.3f m)" % m._ghost.global_position.distance_to(expect_pose["pos"]))
	m._update_ghost_playback()
	_check(m._ghost.visible, "ayni saatte tekrar cagirma gorunurlugu korur")
	# Live delta through _process(0.0) at 20 % of the lap: PB 101.0 -> ref 18.6.
	m.current_lap_time = 19.0
	m._track_index = int(n * 0.2)
	m._process(0.0)
	_check(m.time_attack.delta_available and absf(float(m.time_attack.delta) - 0.4) < 0.03, "canli delta: %%20'de 19.0 sn -> ~+0.400 (%.3f)" % float(m.time_attack.delta))
	m.current_lap_time = 17.5
	m._process(0.0)
	_check(float(m.time_attack.delta) < 0.0, "PB'den hizli ilerleme -> negatif delta (yesil) %.3f" % float(m.time_attack.delta))

	# Live physics-loop recording.
	m.current_lap_time = 25.0
	var before_rec: int = m.time_attack.recording_count()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(m.time_attack.recording_count() > before_rec, "fizik dongusu tur sirasinda ornek kaydediyor (%d -> %d)" % [before_rec, m.time_attack.recording_count()])

	# Lap 2: faster 98.2 (29.8 / 32.7 / 35.7) -> new PB, delta negative, sector 1 purple.
	_hop(s1 - 1, s1, 29.8)
	var sd0: Dictionary = m.time_attack.sector_display(0)
	_check(bool(sd0["done"]) and absf(float(sd0["time"]) - 29.8) < 0.005 and bool(sd0["is_best"]), "S1 kutusu: 29.8 sn, yeni en iyi (mor)")
	_feed_main_samples(n, 0.5, 97.5)
	_hop(s2 - 1, s2, 62.5)
	_hop(n - 2, 1, 98.2)
	var ta = m.time_attack
	_check(ta.laps_completed == 2 and is_equal_approx(ta.best_lap_time, 98.2) and is_equal_approx(ta.session_best_lap, 98.2), "tur 2 yeni PB 98.2 sn")
	_check(ta.last_result.get("new_best", false) == true and absf(float(ta.last_result.get("delta", 0.0)) + 2.8) < 0.02, "tur 2 delta -2.800, yeni PB")
	_check(absf(float(ta.last_sectors[0]) - 29.8) < 0.01 and absf(float(ta.last_sectors[1]) - 32.7) < 0.01 and absf(float(ta.last_sectors[2]) - 35.7) < 0.01, "tur 2 sektorleri 29.8 / 32.7 / 35.7")
	_check(absf(m._ghost.get_ghost_duration() - 98.2) < 0.01, "hayalet yeni PB suresine (98.2) gecti")
	_check(is_finite(m._car.global_position.x) and m.current_lap == 3 and not m.is_results_open(), "tur 3 basladi, matematik sonlu")

	# Lap 3: invalid -> session finishes, overlay opens with best lap of the session.
	m.lap_invalid = true
	for k in 10:
		ta.record_sample(float(k) * 0.5, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -float(k) * 40.0)), 1.0, 0.0, 0.0)
	m.current_lap_time = 100.0
	m._complete_lap()
	_check(ta.finished and ta.laps_completed == 3, "3 tur bitti (son tur gecersiz)")
	_check(ta.last_result.get("valid", true) == false, "son tur gecersiz isaretlendi")
	_check(is_equal_approx(ta.best_lap_time, 98.2) and is_equal_approx(ta.session_best_lap, 98.2), "gecersiz son tur PB/seans en iyisini bozmadi")
	_check(m.is_results_open() and m._results._mode == "time_attack", "sonuc/odul ekrani acildi (time_attack)")
	_check(not m.race_active, "seans bitince race_active=false")
	_check(not m._ghost.visible, "bitiste hayalet gizlendi")
	var data: Dictionary = m._results._ta_data
	_check(absf(float(data.get("best_lap", -1.0)) - 98.2) < 0.01, "overlay en iyi tur = 98.2")
	_check(String(data.get("medal", "")) == ta.medal_for(98.2) and String(data.get("medal", "")) != "", "overlay madalyasi = %s" % String(data.get("medal", "")))
	_check(data.get("sectors", []).size() == 3 and absf(float(data["sectors"][0]) - 29.8) < 0.01, "overlay sektorleri seans en iyi turundan")
	_check(is_equal_approx(float(data.get("pb", -1.0)), 98.2) and bool(data.get("ghost", false)), "overlay PB ve hayalet bilgisi dogru")
	print("    TA sonuc: en_iyi=%.3f sn, madalya=%s, sektorler=%s, PB=%.3f" % [float(data.get("best_lap", -1.0)), String(data.get("medal", "")), str(data.get("sectors", [])), float(data.get("pb", -1.0))])

	# --- Retry via overlay signal with test car id (keeps user data untouched) ---
	var settings := get_node_or_null("/root/Settings")
	var old_car := "flyby_gtp"
	if settings and "selected_car_id" in settings:
		old_car = String(settings.selected_car_id)
		settings.selected_car_id = "modlar_window_test"
	m._results.retry_requested.emit()
	if settings and "selected_car_id" in settings:
		settings.selected_car_id = old_car
		if settings.has_method("save_settings"):
			settings.save_settings()
	_check(not m.is_results_open(), "TEKRAR DENE: overlay kapandi")
	_check(m.game_mode == "time_attack" and m._phase == 2, "TEKRAR DENE: yeni TA seansi COUNTDOWN")
	_check(is_instance_valid(m.time_attack) and m.time_attack.car_id == "modlar_window_test", "TEKRAR DENE: yeni TimeAttack modulu")
	_check(m.time_attack.laps_completed == 0 and is_equal_approx(m.time_attack.best_lap_time, 98.2), "TEKRAR DENE: PB diskten geri yuklendi (98.2)")
	_check(m.time_attack.ghost_available and m._ghost.get_sample_count() == m.time_attack.ghost_samples.size() and m._ghost.has_ghost(), "TEKRAR DENE: hayalet diskten yuklendi (%d ornek)" % m._ghost.get_sample_count())
	_check(not m.time_attack.delta_available or is_equal_approx(float(m.time_attack.delta), 0.0), "TEKRAR DENE: delta sifir")
	_check(is_equal_approx(float(m.ers.energy), 60.0) and not m._ghost.visible, "TEKRAR DENE: ERS %60, hayalet gizli")
	# Pause menu restart during a Time Attack run restarts the same car/session.
	if settings and "selected_car_id" in settings:
		settings.selected_car_id = "modlar_window_test"
	m._restart()
	if settings and "selected_car_id" in settings:
		settings.selected_car_id = old_car
		if settings.has_method("save_settings"):
			settings.save_settings()
	_check(m.game_mode == "time_attack" and m._phase == 2 and is_instance_valid(m.time_attack), "pause _restart TA: yeni zaman saldirisi COUNTDOWN")
	_check(m.time_attack.car_id == "modlar_window_test" and is_equal_approx(m.time_attack.best_lap_time, 98.2) and m.time_attack.ghost_available, "pause _restart TA: PB 98.2 ve hayalet korunur")
	_check(is_equal_approx(float(m.ers.energy), 60.0), "pause _restart TA: ERS %60")

	# --- Menu from overlay ---
	m._results.menu_requested.emit()
	_check(not m.is_results_open() and m.game_mode == "practice" and m._phase == 0, "ANA MENU: overlay kapandi, practice menude")
	_check(m.time_attack == null and not m._ghost.has_ghost() and not m._ghost.visible, "ANA MENU: TA ve hayalet temizlendi")
	_check(is_equal_approx(float(m.ers.energy), 0.0) and is_equal_approx(float(m.ers.boost_scale), 1.0) and not m._hud.visible, "ANA MENU: ERS sifir, HUD gizli")
	await get_tree().process_frame
	# Ghost cleared from memory; ghost file stays on disk as the PB record.
	_check(FileAccess.file_exists(TEST_GHOST_PREFIX + "modlar_window_test.json"), "hayalet dosyasi kalici")


func _place_index(idx: int, set_prev: bool) -> void:
	var n: int = m._track.centerline.size()
	var wrap := posmod(idx, n)
	m._car.place_at(m._track.transform_at_progress(wrap, 0.58))
	if set_prev:
		m._track_index = wrap


func _hop(prev_idx: int, next_idx: int, time_value: float = -1.0) -> void:
	_place_index(prev_idx, true)
	m._update_track_progress()
	_place_index(next_idx, false)
	if time_value >= 0.0:
		m.current_lap_time = time_value
	m._update_track_progress()


func _feed_main_samples(n: int, step: float, until_t: float, offset_t: float = 0.0) -> void:
	var t := step
	while t <= until_t + 0.0001:
		var frac := fposmod(t / maxf(until_t, 0.01), 1.0)
		var idx := clampi(int(frac * float(n)), 0, n - 1)
		m.time_attack.record_sample(t + offset_t, m._track.transform_at_progress(idx, 0.58), 1.0, 0.0, 0.0)
		t += step

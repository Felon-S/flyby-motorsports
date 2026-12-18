# Flyby Motorsports — Entegre Sürüm `af98f3f` Gerçek Pencere Final Doğrulaması

- Tarih: 2026-12-18 (Europe/Istanbul), QA Tur 2 / final doğrulama
- Worktree / dal: `default-workspace/wt-qa`, `gelistirme/qa`; commit `af98f3f` (`main` ile fast-forward birleşik)
- Amaç: Entegre son sürümü gerçek pencere 1600×900'de, üretim kodunu değiştirmeden, menü sinyalleri ve gerçek `main.tscn` akışlarıyla bağımsız doğrulamak: (a) yarış grid rollout hayalet tur regresyonu, (b) zaman saldırısı (`monza_lmh`), (c) TRELLIS kaput (hood) kamerası siyah ekran regresyonu, (d) AudioDirector mod geçişleri, (e) `Settings.time_of_day/weather` → RenderDirector/görünüm/FPS.
- Test aracı (test-only): [`tests/final_window_probe.gd`](../../tests/final_window_probe.gd) + [`tests/final_window_probe.tscn`](../../tests/final_window_probe.tscn). Komut: `godot_run_project(project_path=".../wt-qa", scene="tests/final_window_probe.tscn", port=9106)` (gerçek pencere, GL Compatibility/opengl3, VSync açık).
- İzolasyon: `DriverProfile.profile_path = "user://flyby_qa_final_profile.cfg"` + `reset_profile(true)`; `main.records_path = "user://flyby_qa_final_records.cfg"`; `ghost_prefix = "user://flyby_qa_final_ghost_"`; başlangıçta `Settings` bellekte `selected_car_id="flyby_gtp"`, `time_of_day="day"`, `weather="dry"`, `camera_mode=0` yapılır; `flyby_settings.cfg`/diğer kullanıcı dosyaları harici olarak yedeklenip koşu sonunda geri yüklenir, geçici `flyby_qa_final_*` dosyaları silinir. Test kullanıcı profiline/rekorlarına yazmaz.

## Durum

> **BEKLEMEDE — bu dosyanın ilk sürümü yazıldığında gerçek pencere sonda koşumu henüz yapılmamıştır.** Lead 2026-12-18 12:39:47'de `flyby-motorsports` (main) üzerinde final galeri ekran görüntüleri için gerçek pencere açtı (PID 8508, port 9130) ve QA'nın o sırada yeni gerçek pencere açmamasını istedi. Bu nedenle (a)–(e) için sonuçlar bu dosyaya ancak lead'in penceresi kapandıktan sonra işlenebilir. **Aşağıdaki bölüm "Beklenen kontroller / kabul kriterleri"dir; hiçbiri bu aşamada PASS/FAIL olarak işaretlenmemiştir.**

## Beklenen kontroller ve kabul kriterleri (koşum öncesi plan)

### (a) Menüden gerçek sinyalle YARIŞ + grid rollout
- `m._menu.race_requested.emit("apex_v10")` (MainMenu sinyali; `main._ready` içinde `_start_race_mode`'a bağlı).
- Beklenen: `game_mode=="race"`, `_phase==COUNTDOWN`, `RaceSession` + 4 AI, oyuncu P5 gridde, `apex_v10` profili + TRELLIS görsel (`legacy=false`), HUD görünür, AudioDirector `race_theme`/`race`/çalıyor.
- Countdown (~3.0 s) sonrası `Phase.RACE`, `race_active==true`; tam gaz verilir; ilk start çizgisi geçişi algılandığı anda:
  - `_race_grid_crossed == true`
  - `current_lap == 1`
  - `last_lap_time == -1.0`
  - `lap_invalid == false`
  - `race_active == true`, araç hareketli (hız > 20 km/h)
- Bu, commit `5225b61` grid rollout hayalet tur/hatalı "tur geçersiz" regresyonunun gerçek pencere kanıtıdır.

### (b) Menüden `time_attack_requested.emit("monza_lmh")`
- `_to_menu()` ile menüye dönülür, `AudioDirector` `menu_theme` doğrulanır.
- `m._menu.time_attack_requested.emit("monza_lmh")` → `game_mode=="time_attack"`, `TimeAttack` oturumu var, `race_session == null` (AI yok), `monza_lmh` profili + TRELLIS görsel, HUD görünür, `_phase==COUNTDOWN`, `total_laps==3`, AudioDirector `mode=="time_attack"`, `current_track=="time_attack_theme"`, `music_playing==true`.
- Yeşil ışıkta `_ta_timing_started == false` ve süre 0 (grid rollout TA süresine dahil değil). Start çizgisi geçilince `_ta_timing_started == true`, `current_lap==1`, `last_lap_time==-1`, `lap_invalid==false`, `current_lap_time` 0'dan başlayıp ~0.8 s içinde ilerler, araç >30 km/h, HUD görünür, müzik `time_attack_theme` kalır.

### (c) Hood kamera (mode 1) — `apex_v10` ve `monza_lmh`
- Sürüş sırasında gerçek `m._cycle_camera()` (KAMERA) çağrısı ile 0→1; `camera_mode==1` ve `_chase.camera_mode==1`.
- `RenderingServer.frame_post_draw` sonrası viewport görüntüsü alınır (1600×900), `docs/qa/screenshots/qa_final_hood_apex_v10.png` ve `qa_final_hood_monza_lmh.png` kaydedilir.
- Ekran istatistikleri: örneklenen piksellerin ortalama RGB'si ve ortalama parlaklığı (luma) **> 20/255** olmalı (siyah ekran regresyonu yok).
- Kamera dünyadaki yüksekliği `camera_y` ~ **2.18 m** bandında (TRELLIS için `hood_eye.y=1.56` + araç kök y ~0.62–0.66; kabul bandı 1.9–2.5 m) ve araç `legacy_model=false` olmalı. `chase_camera.gd` düzeltmesi `c85`/`c8b6550` sonrası beklenen: apex_v10 ~2.21 m, monza_lmh ~2.18 m.

### (d) AudioDirector mod geçişleri
- Menü başlangıç: `mode=="menu"`, `track=="menu_theme"`, `music_playing==true`.
- `race_requested.emit("apex_v10")` sonrası: `mode=="race"`, `track=="race_theme"`, `music_playing==true`.
- Menüye dönüş: `menu_theme`; `time_attack_requested.emit("monza_lmh")` sonrası: `mode=="time_attack"`, `track=="time_attack_theme"`, `music_playing==true`; sürüşte korunur.
- Sonuç akışı: TA oturumunda 3 tur tamamlanmış sonuç sözlüğü üretilip gerçek `main._finish_time_attack(res)` çağrılır → `m.is_results_open()==true`, `race_active==false`; AudioDirector `mode=="results"`, `track=="victory_sting"`, `music_playing==true`, `results_active==true`, `results_return_mode=="time_attack"`; sonuç ekran görüntüsü kaydedilir.
- Menüye dönüş: `menu_theme` geri gelir.

### (e) `Settings.time_of_day/weather` → RenderDirector, pozlama, FPS
- Koşullar: `day/dry`, `sunset/dry`, `night/dry`, `day/rain`, `night/rain` (rain ek olarak gece+yağmur ile birlikte de test edilir).
- Her geçişte `Settings.time_of_day`/`weather` set edilir (setter `changed` sinyali yayar), 0.9 s beklenir; `RenderDirector.get_visual_state()` (`time_of_day`, `weather`, `apply_count`, `rain_visible`, `rain_amount`, `sun_shadow`, `tonemap`, `glow_enabled`, `fog_density`, `sun_energy`, `ambient_energy`) + `_env.tonemap_exposure` + sky shader `exposure` kaydedilir.
- `apply_count` her değişimde artmalı; `rain_visible==(weather=="rain")`, yağmurda `rain_amount>0` (q2'de 760); gündüz/gün batımı/gece ekran görüntüleri birbirinden ölçülebilir farklı (ortalama RGB farkı > 2–5/255); ekran görüntüleri siyah değil (>10/255). AudioDirector `weather=="rain"` olmalı.
- Her koşul için 0.9 s oturma sonrası **2.0 s** kısa FPS örneklemi: ortalama/min FPS, p05 FPS, p95 kare ms, ortalama/maks draw, ortalama üçgen, statik bellek (MiB) not edilir. Ekran görüntüleri: `docs/qa/screenshots/qa_final_vis_<tod>_<weather>.png`.
- Bu bölüm performans matrisi değildir; yalnız görsel presetlerin çalıştığını ve kısa süreli FPS/pozlama etkisini not eder.

## Sonuçlar (koşum sonrası doldurulacak)

| Kontrol | Beklenen | Gözlenen | Sonuç |
| --- | --- | --- | --- |
| (a) YARIŞ sinyali + grid rollout | yukarıdaki 4 koşul | — | **KOŞULMADI (beklemede)** |
| (b) TA `monza_lmh` | mode/track/HUD/süre | — | **KOŞULMADI (beklemede)** |
| (c) Hood `apex_v10` / `monza_lmh` | parlaklık >20/255, y ~2.18 | — | **KOŞULMADI (beklemede)** |
| (d) Audio mod geçişleri | menu→race→time_attack→results/victory_sting→menu | — | **KOŞULMADI (beklemede)** |
| (e) RenderDirector presetleri | 5 koşul + görünüm/FPS | — | **KOŞULMADI (beklemede)** |

Ham çıktı hedefleri (koşumdan sonra oluşacak): `docs/qa/raw_tur2/final_window_probe.txt`, `docs/qa/raw_tur2/final_window_probe.json`, `docs/qa/screenshots/qa_final_*.png`.

## Bu dosyanın kapsamadığı / bağımsız kanıtlar
- Headless doğrulamalar (`qa_probe` PASS, `modlar_probe` 243/0, `qa_araclar_probe` PASS, `qa_araclar_sahne_probe` PASS, `test_driver_profile` PASS, `autotest_wrapper` PASS-ama-zayıf, `track_audit` A–D geçerli) ve `lap_driver` 60 Hz hızlandırılmış PASS (118.742 s) için [`docs/ajan-raporu-qa.md`](../ajan-raporu-qa.md) §6.
- 9/9 gerçek pencere performans after ölçümü için [`docs/qa/PERF_AFTER.md`](PERF_AFTER.md).
- Pist A–D güncel sayıları için [`docs/qa/TRACK_BULGULARI.md`](TRACK_BULGULARI.md) §7.

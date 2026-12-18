# Flyby Motorsports — Entegre Sürüm `af98f3f` Gerçek Pencere Final Doğrulaması

- Tarih: 2026-12-18 (Europe/Istanbul), QA Tur 2 / final doğrulama
- Worktree / dal: `default-workspace/wt-qa`, `gelistirme/qa`; commit `af98f3f` (`main` ile fast-forward birleşik)
- Amaç: Entegre son sürümü gerçek pencere 1600×900'de, üretim kodunu değiştirmeden, menü sinyalleri ve gerçek `main.tscn` akışlarıyla bağımsız doğrulamak: (a) yarış grid rollout hayalet tur regresyonu, (b) zaman saldırısı (`monza_lmh`), (c) TRELLIS kaput (hood) kamerası siyah ekran regresyonu, (d) AudioDirector mod geçişleri, (e) `Settings.time_of_day/weather` → RenderDirector/görünüm/FPS.
- Test aracı (test-only): [`tests/final_window_probe.gd`](../../tests/final_window_probe.gd) + [`tests/final_window_probe.tscn`](../../tests/final_window_probe.tscn). Komut: `godot_run_project(project_path=".../wt-qa", scene="tests/final_window_probe.tscn", port=9106)` (gerçek pencere, GL Compatibility/opengl3, VSync açık).
- **SONUÇ: 64 PASS / 0 FAIL — `FINAL_WINDOW PASS`** (ikinci koşum, 12:48:00–12:48:34; exit 0). Ham log: [`raw_tur2/final_window_probe.txt`](raw_tur2/final_window_probe.txt) (118 satır, tam), [`raw_tur2/final_window_probe.json`](raw_tur2/final_window_probe.json). Ekran görüntüleri: [`docs/qa/screenshots/qa_final_*.png`](screenshots/) (11 PNG, hepsi 1600×900).

## 1. Ortam ve koşum geçmişi

| Öğe | Değer |
| --- | --- |
| Motor / sürücü | Godot 4.7.2-stable, GL Compatibility, `opengl3`, DisplayServer Windows |
| GPU | NVIDIA GeForce RTX 5060 Laptop GPU (sürücü 621.24), OpenGL API 3.3.0 |
| Pencere / ekran | Gerçek pencere **1600×900**, ekran 1920×1200, viewport 1600×900, VSync=`1` |
| Kalite ayarı | **2** (persisted `Settings.quality=2`); test başında selected_car `flyby_gtp`, tod `day`, weather `dry`, camera `0` (bellekte) |
| `main.tscn` yükleme | 953 ms (fg. 1. gerçek pencere, soğuk shader derlemeleri dahil) |
| Arka plan | Chrome yok; lead'in main penceresi kapandıktan sonra (12:45:45 kontrolü: Godot oyun süreci 0) yalnız bu sonda penceresi açıldı |
| Koşum 2 | 12:48:00–12:48:34 (34 sn), `FINAL_WINDOW SUMMARY passed=64 failed=0 leftover_temp=0`, `FINAL_WINDOW PASS` |

**İlk koşum ve sonda düzeltmeleri (şeffaflık):** İlk koşum 12:45:53–12:46:36'da **62 PASS / 2 FAIL** verdi. İki FAIL'in ikisi de ürün değil, test-only sondanın kendi mantık hatalarıydı:
1. İlk `(e)` iterasyonu zaten aktif olan `day/dry` durumunu istiyordu; `Settings` setter'ları değer aynıyken `changed` yaymaz, bu yüzden `apply_count` 5→5 kaldı. Sonda ilk durum için "zaten aktif (no-op)" beklentisiyle düzeltildi; sonraki gerçek değişimlerde `apply_count` 5→6→7→9→10 arttı.
2. İlk sonda gün batımını yalnız ortalama RGB skalası farkı (>2) ile ölçüyordu; gündüz RGB 78.21, gün batımı 77.12 (fark −1.09) çıktı. Görüntü aslında belirgin turuncuydu; sonda artık R/G/B kanallarını ayrı ölçüp renk uzaklığı kullanıyor: gündüz (R63.81/G79.62/B91.25, R−B=−27.44) vs gün batımı (R99.92/G74.74/B56.73, R−B=+43.19), **renk uzaklığı 75.51/255**. Ürün hatası değildi.
Ayrıca aynı sonda kusurları ikinci koşum öncesi düzeltildi: `fps_p05/p95` birim hatası (ms→FPS), `AudioDirector` loop anahtarları (`rain_loop`/`wind_speed_loop`) ve final log satırının TXT'yi truncate etmesi. Ayrıntılı kayıt: [`raw_tur2/final_window_probe_ilk_kosum_notu.txt`](raw_tur2/final_window_probe_ilk_kosum_notu.txt). İkinci koşumda ürün davranışı değişmedi; tüm ölçümler aşağıda ikinci koşumdandır.

### İzolasyon ve temizlik
- `DriverProfile.profile_path = "user://flyby_qa_final_profile.cfg"` + `reset_profile(true)`; `main.records_path = "user://flyby_qa_final_records.cfg"`; `ghost_prefix = "user://flyby_qa_final_ghost_"`.
- Çıkışta: `profile restored path=user://flyby_profile.cfg temp_exists=false`; `flyby_qa_final_profile.cfg`, `flyby_qa_final_records.cfg`, `flyby_qa_final_ghost_{monza_lmh,apex_v10,flyby_gtp}.json` hepsi `exists=false`; `leftover_temp=0`.
- Sondanın `_apply_requested_car`/`_cycle_camera` çağrıları `user://flyby_settings.cfg`'yi yazdı (camera=1, selected_car=monza_lmh). Koşu sonrası yedekten geri yüklendi; hash yedekle birebir aynı: `quality=2, day, dry, camera=0, selected_car=flyby_gtp`. `flyby_final_preview_profile.cfg` (lead'in 12:44:59 main pencere yazımı) korundu.
- **Ek temizlik notu:** Daha önceki 9/9 `perf_probe_after` koşuları profil izolasyonu yapmamıştı; `main._start_session()` gerçek profile yazdığı için `user://flyby_profile.cfg` (448 B, 12:38:11) oluşmuştu (başlangıçta kullanıcıda yoktu). Bu dosya final testleri sonrası silindi; final sonda izolasyonu sayesinde ona hiç dokunmadı. `qa_lap_driver_live.txt` QA `lap_driver_ts2` koşusuyla güncellendi (test artefaktı). `wt-qa/project.godot` enjeksiyonu ve `autoload/` commit öncesi temizlendi.

## 2. (a) Menüden gerçek sinyalle YARIŞ + grid rollout — PASS

- `m._menu.race_requested.emit("apex_v10")` → `game_mode="race"`, `_phase=2` (COUNTDOWN), `RaceSession` oluştu, **AI=4**, `race_position=5` (P5 grid), `car_id=apex_v10`, görsel `apex_v10`, **`legacy_model=false`** (TRELLIS), HUD görünür, AudioDirector `race_theme`/`race`/çalıyor. Grid indeksi **2861**.
- Countdown sonu (yeşil): `_phase=3`, `race_active=true`, `_race_grid_crossed=false`, `current_lap=1`, `last_lap_time=-1.0`, `lap_invalid=false`, hız 0.2 km/h.
- Tam gaz (%100) sonrası ilk start çizgisi geçişi, yeşilden **4090 ms** sonra algılandı: önceki örnek `track_index=2896` (`grid_crossed=false`, hız 119.1 km/h, tur süresi 4.083 s) → geçiş örneği `track_index=0`, hız **119.5 km/h**, `current_lap_time=4.100 s`.

| Ölçüt | Beklenen | Gözlenen | Sonuç |
| --- | --- | --- | --- |
| `_race_grid_crossed` | true | **true** | PASS |
| `current_lap` | 1 (hayalet tur yok) | **1** | PASS |
| `last_lap_time` | −1.0 | **−1.0** | PASS |
| `lap_invalid` | false | **false** (`message=""`) | PASS |
| `race_active` / hız | true / >20 km/h | **true / 119.5 km/h** | PASS |

- Yorum: `5225b61` grid rollout düzeltmesi gerçek pencerede, gerçek menü sinyali ve gerçek `main.gd` tur denetimiyle çalışıyor; grid arkasından kalkış "hayalet tur" veya hatalı "tur geçersiz" üretmedi. Yarış görseli `qa_final_race_apex_v10_chase.png` (ort. RGB 85.24, luma 83.77) sağlıklı.

## 3. (b) `time_attack_requested.emit("monza_lmh")` — PASS

- Menüye dönüşte AudioDirector `menu_theme`/`menu`/çalıyor doğrulandı.
- Sinyal sonrası: **`game_mode="time_attack"`**, `TimeAttack` oturumu geçerli, `race_session == null` (AI yok), `car_id="monza_lmh"`, görsel `monza_lmh`, **`legacy_model=false`** (TRELLIS), `hud_visible=true`, `_phase=2` COUNTDOWN, `total_laps=3`, `ta_timing_started=false`; AudioDirector **`time_attack_theme`/`time_attack`/`music_playing=true`**.
- Yeşil ışıkta: `race_active=true`, `_ta_timing_started=false`, `current_lap_time=0.000`, `current_lap=1`, grid idx **2889**.
- Tam gaz sonrası start çizgisi, yeşilden **1733 ms** sonra geçildi: önceki `idx=2896` (`timing_started=false`, hız 66.2 km/h, `current_lap_time=1.717` gösteriyor ama TA saati değil) → geçiş `idx=0`, hız **66.9 km/h**, `ta_timing_started=true`, `current_lap_time=0.000`, `_ta_timing_started` ile saat sıfırlandı, mesaj **`ZAMAN TURU BAŞLADI`**, `current_lap=1`, `last_lap_time=-1.0`, `lap_invalid=false`.
- 0.817 s sonra sürüş sırasında: `race_active=true`, **`current_lap_time=0.817 s`** (ilerliyor), hız **98.3 km/h**, `track_index=9`, `current_lap=1`, `hud_visible=true`, `lap_invalid=false`, `time_attack` hâlâ `time_attack_theme`/`time_attack`/çalıyor (pozisyon 5.466 s). TA oturumu, HUD (SIRALAMA - ZAMAN SALDIRISI, TUR 1/3, canlı delta) ve ses çalışıyor; grid rollout TA süresine dahil edilmiyor.

## 4. (c) Hood kamera (mode 1) — TRELLIS `apex_v10` ve `monza_lmh` — PASS

Sürüş sırasında gerçek `m._cycle_camera()` (KAMERA) çağrısıyla mode 0→1 geçildi; `camera_mode==1` ve `_chase.camera_mode==1`. Görüntüler `RenderingServer.frame_post_draw` sonrası 1600×900 viewport'tan alındı; parlaklık 57,600 örneklenen pikselden hesaplandı (eşik **>20/255**).

| Araç | Hız | `legacy_model` | Kamera y (araç kök y) | Görüntü ort. RGB | Ort. luma | Min/Maks luma | Koyu piksel oranı (luma<8) | Sonuç |
| --- | ---: | --- | --- | ---: | ---: | --- | ---: | --- |
| `apex_v10` | 141.5 km/h | false | **2.216 m** (0.647) | **89.09** | 84.70 | 0.0 / 255.0 | 0.029 | **PASS** |
| `monza_lmh` | 119.7 km/h | false | **2.186 m** (0.615) | **84.45** | 80.87 | 0.51 / 255.0 | 0.028 | **PASS** |

- Görsel inceleme: [`qa_final_hood_apex_v10.png`](screenshots/qa_final_hood_apex_v10.png) ve [`qa_final_hood_monza_lmh.png`](screenshots/qa_final_hood_monza_lmh.png) — asfalt, gökyüzü, tribün/tabelalar, yarış çizgisi, rakipler ve HUD net görünüyor; siyah ekran yok. Ekranda `KAMERA: KAPUT` mesajı görülüyor (monza_lmh Time Attack'ta ayrıca SIRALAMA HUD'u).
- Yorum: `c8b6550` (TRELLIS araçlarda kaput kamerası siyah ekran yerine tavan/roof cam) düzeltmesi iki TRELLIS araçta da doğrulandı; eski `y≈0.57` iç-kamera konumu yerine `y≈2.18–2.22 m` kullanılıyor ve ekran aydınlık.

## 5. (d) AudioDirector mod geçişleri — PASS

| Aşama | `mode` | `current_track` | `music_playing` | Ek |
| --- | --- | --- | --- | --- |
| Menü başlangıç | `menu` | **`menu_theme`** | **true** (poz. 4.074 s) | — |
| `race_requested.emit("apex_v10")` sonrası | `race` | **`race_theme`** | **true** (poz. 0.063 s) | — |
| `_to_menu()` (yarıştan sonra) | `menu` | **`menu_theme`** | **true** (poz. 0.521 s) | — |
| `time_attack_requested.emit("monza_lmh")` sonrası | `time_attack` | **`time_attack_theme`** | **true** (poz. 0.033 s) | — |
| TA sürüşü sırasında | `time_attack` | **`time_attack_theme`** | **true** (poz. 5.466 s) | 5.485 s'e kadar kesintisiz |
| Sonuç akışı (`_finish_time_attack(res)`) | **`results`** | **`victory_sting`** | **true** (poz. 0.711 s) | `results_active=true`, `results_return_mode="time_attack"` |
| Sonuçtan menüye dönüş | `menu` | **`menu_theme`** | **true** (poz. 0.509 s) | `results_active=false` |

- Sonuç akışı gerçek `main._finish_time_attack(res)` üzerinden tetiklendi: `is_results_open()=true`, `race_active=false`, `game_mode="time_attack"`. Sonuç görseli [`qa_final_results_time_attack.png`](screenshots/qa_final_results_time_attack.png) — "ZAMAN SALDIRISI SONUCU" katmanı açık, `TEKRAR DENE` / `ANA MENÜ` butonları görünür. Not: Bu koşuda 3 tur sonucu bilinçli olarak geçersiz (`valid=false`) enjekte edildiğinden katman "GEÇERLİ TUR YOK / YOK" gösterir; bu yalnız sonuç katmanı + `victory_sting` geçişini test eder. Geçerli turlarla madalya/sektör dolduran gerçek sonuç akışı `modlar_probe`'da (GÜMÜŞ 98.200 s) doğrulandı. Sonuç ekranı koyu bir modal olduğu için ort. RGB 18.20 / luma 17.40'tır; hood parlaklık eşiği yalnız (c) görüntüleri içindir, sonuç ekranı görsel olarak doğrulandı.
- Ek gözlem: sürüş sırasında `wind_speed_loop` çalıyor (`wind_loop_playing=true`, ör. yarış ve TA başlarında), parked/visual testte durduğunda false; bu beklenen davranıştır.

## 6. (e) `Settings.time_of_day/weather` → RenderDirector, pozlama, ekran, kısa FPS — PASS

`monza_lmh` yarışı (gerçek zaman saldırısı değil, `race_requested.emit("monza_lmh")` ile yarış; 4 AI gridde, oyuncu Park halinde, chase kamera, kalite 2). Her preset `Settings.time_of_day`/`weather` setter'ları ile canlı uygulandı, 0.9 s beklendi, 2.0 s (122 kare) FPS örneklendi. Tümü kısa gözlem amaçlıdır; 9 hücreli resmi performans matrisi değildir.

### 6.1 RenderDirector durumu, pozlama ve ekran ölçümü

| İstenen | `apply_count` | `sun_energy` | `ambient_energy` | `fog_density` | `tonemap_exposure` | `sky_exposure` | `rain_visible` / `rain_amount` | Audio weather / `rain_loop` | Görüntü ort. RGB (R/G/B) | Luma | Koyu piksel oranı |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- | --- | --- | ---: | ---: |
| `day/dry` | 5 (zaten aktif; no-op) | 1.42 | 0.66 | 0.00052 | 0.96 | 0.955 | false / 360 | dry / false | **78.23** (63.81/79.62/91.25) | 77.10 | 0.071 |
| `sunset/dry` | **6** (5→6) | 1.70 | 0.78 | 0.00080 | 1.00 | 0.95 | false / 360 | dry / false | **77.13** (99.92/74.74/56.73) | 78.80 | 0.385 |
| `night/dry` | **7** (6→7) | 0.95 | 0.86 | 0.00130 | 1.08 | 1.0 | false / 360 | dry / false | **32.17** (22.19/28.13/46.18) | 28.17 | 0.535 |
| `day/rain` | **9** (7→9; +2) | 0.54 | 0.59 | 0.00280 | 0.912 | 1.0 | **true / 760** | **rain / true** | **55.23** (41.16/52.91/71.61) | 51.76 | 0.377 |
| `night/rain` | **10** (9→10) | 0.36 | 0.90 | 0.00320 | 1.1232 | 1.0 | **true / 760** | **rain / true** | **31.50** (20.75/28.76/44.99) | 28.23 | 0.555 |

- `RenderDirector.get_visual_state()` her durumda istenen `time_of_day`/`weather` ile birebir eşleşti; `tonemap=3` (ACES), `sun_shadow=true` (kalite 2), `glow_enabled=false` (motor glow'u tasarımca kapalı, bloom post shader'da).
- `apply_count`: ilk `day/dry` zaten aktif olduğu için değişmedi (5); `sunset` +1, `night` +1, `day/rain` +2 (hem time_of_day hem weather değişti, iki `changed` sinyali), `night/rain` +1. **Settings.changed → RenderDirector anında yeniden uyguluyor.**
- **Görünüm farkları:** Gün batımı gündüzden renk olarak çok farklı — kanal uzaklığı **75.51** (mavi gündüz → turuncu/kızıl gökyüzü, R−B −27.44 → +43.19, koyu piksel oranı 0.071→0.385, güneş ufukta); parlaklık ortalaması benzer (luma 77.10→78.80). Gece gündüze göre çok daha koyu — RGB 78.23→32.17, luma −48.93, renk uzaklığı **138.18**, yıldızlar/ay/gökyüzü lacivert, farlar açık. Yağmurda `day/rain`: parlaklık 78.23→55.23, R−B −27.44→−30.02, yağmur damlaları ve ıslak asfalt yansımaları görünür; gece yağmurda 31.50 ile gece kuru 32.17 benzer, yağmur damlaları koyu gökyüzünde seçilir. Tüm ekran görüntüleri siyah değil (>10/255); metin/UI okunur.
- Görsel örnekler: [`qa_final_vis_day_dry.png`](screenshots/qa_final_vis_day_dry.png), [`qa_final_vis_sunset_dry.png`](screenshots/qa_final_vis_sunset_dry.png), [`qa_final_vis_night_dry.png`](screenshots/qa_final_vis_night_dry.png), [`qa_final_vis_day_rain.png`](screenshots/qa_final_vis_day_rain.png), [`qa_final_vis_night_rain.png`](screenshots/qa_final_vis_night_rain.png) — tarayıcıda görsel olarak da kontrol edildi (gündüz mavi gökyüzü; gün batımı turuncu; gece ay/yıldız/far; yağmur damlaları + ıslak zemin).
- **Pozlama değerleri:** `tonemap_exposure` gündüz 0.96, gün batımı 1.00, gece 1.08, gündüz yağmur 0.912, gece yağmur 1.1232; `sun_energy` 1.42→1.70 (sunset)→0.95 (night)→0.54 (day/rain)→0.36 (night/rain); `ambient_energy` 0.66 / 0.78 / 0.86 / 0.59 / 0.903; `fog_density` 0.00052→0.00320 (yağmurda ~5.4× gündüz kuru). Gündüz yağmurda güneş enerjisi düşük + yoğun sis ile ekran kararır; gece yağmurda ambient hafif yükselir (0.90) ama güneş 0.36'ya düşer; ekran parlaklığı bu ayarlarla tutarlıdır.
- **Yağmur sesi:** `Settings.weather="rain"` → `AudioDirector.set_weather("rain")` (`audio_weather="rain"`), `rain_loop_playing=true` (her iki yağmur koşusunda); kuru koşullarda `rain_loop_playing=false`. `wind_loop_playing` bu parked visual testte false (yukarıda sürüşte true gözlendi).

### 6.2 Kısa FPS / çizim örneği (2.0 s, 122 kare; kalite 2, monza_lmh yarışı, parked + 4 AI)

| Koşul | FPS ort | FPS min | FPS p05 | FPS p95 | Kare ort ms | p95 kare ms | Maks kare ms | Draw ort/maks | Üçgen ort | Statik MiB |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- | ---: | ---: |
| `day/dry` | 60.68 | 58.37 | 59.04 | 61.18 | 16.479 | 16.939 | 17.132 | 730.2 / 738 | 1,514,722 | 123.54 |
| `sunset/dry` | 60.69 | 58.21 | 59.01 | 61.24 | 16.476 | 16.945 | 17.178 | 925.4 / 936 | 1,759,186 | 123.57 |
| `night/dry` | 60.66 | 57.31 | 58.75 | 61.17 | 16.486 | 17.021 | 17.450 | 774.5 / 777 | 1,336,071 | 123.65 |
| `day/rain` | 60.67 | 57.31 | 59.04 | 61.18 | 16.482 | 16.938 | 17.450 | 697.0 / 697 | 1,114,290 | 126.27 |
| `night/rain` | 60.67 | 51.21 | 58.79 | 61.27 | 16.483 | 17.010 | **19.527** | 758.0 / 758 | 1,177,002 | 126.27 |

- Tüm presetlerde ortalama ~**60.7 FPS** (VSync tavanı; 2 s'lik kısa pencerede hafif üstü), p05 58.75–59.04, p95 kare 16.94–17.02 ms. **Night/rain**'de tek bir 19.527 ms'lik kare minimum anlık FPS'yi **51.21**'e düşürdü; ortalama ve p95 etkilenmedi. Day/rain ve night/rain'de statik bellek +2.7 MiB (123.5–123.65 → 126.27 MiB; yağmur partikül/loop kaynakları yüklenirken).
- Bu tablo **PERF_AFTER 9 hücreli matris ile aynı koşul değildir**: burada kalite 2, `monza_lmh` (TRELLIS), 4 AI araçla yarış oturumu ve farklı an vardır; draw 697–925 / üçgen 1.11–1.76M bu nedenle matristeki q2 düz (542 draw / 926k) ve q2 menü (572 / 1.01M) değerlerinden yüksektir. Kısa testte bile RTX 5060'ta ortalama 60.7 FPS korunmuştur; ancak tek karelik 19.527 ms gece+yağmur sıçraması ve yüksek draw yükü, VSync kapalı headroom ve düşük güçlü GPU testi ihtiyacını destekler.
- `draw` gün batımında 730→925 artıyor (gökyüzü/güneş ışığı/gölge görünürlüğü değişimiyle); night 774, rain 697–758. Bu, kalite 2'de görsel presetlerin çizim yükünü de değiştirdiğini gösterir; resmi matriste ölçülmemiştir.

## 7. Ekran görüntüleri (hepsi 1600×900, `docs/qa/screenshots/`)

| Dosya | İçerik | Boyut |
| --- | --- | ---: |
| [`qa_final_menu.png`](screenshots/qa_final_menu.png) | Ana menü (başlangıç) | 1.55 MB |
| [`qa_final_race_apex_v10_chase.png`](screenshots/qa_final_race_apex_v10_chase.png) | (a) apex_v10 yarış, grid geçişi sonrası takip kamerası | 1.95 MB |
| [`qa_final_hood_apex_v10.png`](screenshots/qa_final_hood_apex_v10.png) | (c) apex_v10 KAPUT kamerası, 141.5 km/h | 1.91 MB |
| [`qa_final_time_attack_monza_lmh.png`](screenshots/qa_final_time_attack_monza_lmh.png) | (b) monza_lmh Time Attack, 98 km/h, "ZAMAN TURU BAŞLADI" | 1.89 MB |
| [`qa_final_hood_monza_lmh.png`](screenshots/qa_final_hood_monza_lmh.png) | (c) monza_lmh KAPUT kamerası, 119 km/h | 1.89 MB |
| [`qa_final_results_time_attack.png`](screenshots/qa_final_results_time_attack.png) | (d) Time Attack sonuç katmanı (geçersiz turlar; ses geçişi için tetik) | 0.69 MB |
| [`qa_final_vis_day_dry.png`](screenshots/qa_final_vis_day_dry.png) | (e) day/dry, kalite 2 | 1.98 MB |
| [`qa_final_vis_sunset_dry.png`](screenshots/qa_final_vis_sunset_dry.png) | (e) sunset/dry | 1.54 MB |
| [`qa_final_vis_night_dry.png`](screenshots/qa_final_vis_night_dry.png) | (e) night/dry | 1.47 MB |
| [`qa_final_vis_day_rain.png`](screenshots/qa_final_vis_day_rain.png) | (e) day/rain | 1.70 MB |
| [`qa_final_vis_night_rain.png`](screenshots/qa_final_vis_night_rain.png) | (e) night/rain | 1.55 MB |

## 8. Kalan kırmızılar / yapılmayanlar (bu sonda kapsamında)

- **(a)–(e) ürün davranışı: hepsi PASS** (64/0). Grid rollout hayalet turu yok; TA `monza_lmh` çalışıyor; iki TRELLIS araçta hood kamerası aydınlık ve y≈2.18–2.22 m; AudioDirector menü→yarış→sıralama→sonuç/victory_sting→menü geçişleri doğru; 5 görsel preset RenderDirector'ı güncelliyor ve ekran/pozlama değişiyor.
- **İlk koşumun 2 FAIL'i** ürün hatası değil sonda mantık hatasıydı; düzeltilip yeniden koşuldu ve şeffaflık için ayrıntılı not edildi (§1, `raw_tur2/final_window_probe_ilk_kosum_notu.txt`).
- **Yeni kritik ürün hatası bulunmadı**; ancak gözlemler: (i) gece+yağmur kısa örnekte tek 19.527 ms kare (min 51.21 FPS) ve yüksek draw (697–925) — resmi matriste gece/yağmur yok, VSync kapalı headroom hâlâ ölçülmedi; (ii) `day/rain` ve `night/rain` statik belleği +2.7 MiB artırdı; (iii) sonuç ekranı koyu (ort. RGB 18.2) fakat okunur, sorun değil.
- **Yapılmayanlar:** bağımsız 120 Hz gerçek pencere tam tur (bu turda yalnız 60 Hz hızlandırılmış headless PASS alındı; lead'in 120 Hz 118.653 s ölçümü var), VSync kapalı headroom, koşu başına VRAM, gece/yağmur ayrıntılı performans matrisi, gerçek oyuncu girdisiyle (fare/tıklama) menü butonu tıklaması (sinyal emit ile gerçek bağlantı test edildi), gerçek 3 turluk TA bitişi (sonuç akışı sentetik geçersiz turlarla tetiklendi; geçerli tur madalya/sektör doldurma `modlar_probe`'da doğrulandı).
- Üretim dosyalarına dokunulmadı (`scripts/**`, `project.godot` main'den geldiği gibi; QA enjeksiyonu `autoload/` temizlendi). `git push` yok.

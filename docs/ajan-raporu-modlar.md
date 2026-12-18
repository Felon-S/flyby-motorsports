# Modlar Ajanı Raporu — YARIŞ, SIRALAMA (Zaman Saldırısı), ERS, Hayalet

Dal: `gelistirme/modlar` · Worktree: `default-workspace/wt-modlar` · İlk commit: `5a603df`
Kapsam: oynanış modları, ERS, mod-farkında HUD, dokunmatik ERS butonu, sonuç/ödül ekranı, başsız testler, gerçek pencere doğrulaması.
Dokunulmayan sahiplikler: `scripts/vehicle/car.gd`, `scripts/vehicle/tire_model.gd`, `scripts/vehicle/car_visual.gd`, `car_catalog.gd`, `scripts/audio/*`, `scripts/ui/main_menu.gd`, `car_select_menu.gd`, `pause_menu.gd`, `ui_theme.gd`, `scripts/track/*`, `scripts/fx/*`, `scripts/render/*`, `scripts/settings.gd`, `scripts/input_setup.gd`, README.

## 1. Ne yapıldı

### 1.1 YARIŞ modu (5 araçlık grid, 4 tur)
- `scripts/gameplay/race_session.gd` + `scripts/gameplay/ai_racer.gd` (yeni).
- `_start_race_mode(car_id: String = "")`: seçili/verilen araç uygulanır → `game_mode = "race"` → 4 AI + oyuncu gridde. Oyuncu **P5**'ten başlar (grid: P1..P4 AI, 12/18/24/30/36 örnek geride, ±1.55 m çapraz dizilim).
- AI sürücüler kinematik spline takipçisi: ortak hız profili (viraj eğriliğinden yanal ivme limiti → geriye frenleme geçişi → ileri hızlanma geçişi), viraj yarıçapına göre yavaşlama, yarış temposu (`pace`), reaksiyon gecikmesi, hafif sürücü hataları, şerit dalgalanması, **öndeki aracı geçmek için şerit değiştirme + kutulanınca hız eşitleme**, yandan gelen araca direksiyon kırma yasağı.
- Sürücüler: `S. YILMAZ #7 VELOCE RACING` (bordo/kırmızı, grid P1, yarış temposu 0.945), `D. RICCI #12 CORSA NERA` (koyu royal mavi, P2, 0.918), `K. ANDERSEN #21 NORDIC MOTOR` (zümrüt yeşili, P3, 0.972), `T. OKADA #44 KATANA GP` (altın, P4, 0.995). Grid sırası yarış temposuyla ters kurgulandı: hızlı araçlar arkadan gelip geçiş yapar.
- Görsel: `CarVisual` (aynı GLB model) + **orijinal dokulu livery korunarak hafif koyu takım boyası tinti** (her araç için ayrı `BaseMaterial3D` kopyası; albedo kanalları ≤ 1.0, emission kapalı, parlak neon görünüm yok); jantlar hıza göre döner, ön jantlar viraj/şerit değişimine göre döner. Minimap/sonuç ekip renkleri ayrı, koyu zeminde okunaklı UI tonlarıdır.
- Canlı sıralama (P1..P5), tur sayacı (`TUR 2/4`), öndeki/arkadaki fark (mesafe / hız tahmini), en iyi/son tur, tur süresi. `RaceSession.on_player_lap()` her oyuncu turunda çağrılır; 4. turda `_finish_race()`.
- Sonuç ekranı (`scripts/ui/results_overlay.gd`, `MenuLayer` üstünde): sıra, sürücü, takım, toplam süre/fark, en iyi tur; oyuncu satırı vurgulu; bitirmemiş AI'lar için `*` tahmini süre; **TEKRAR YARIŞ** (aynı araçla yeni grid + countdown) ve **ANA MENÜ** butonları (fare/dokunma/Enter/Esc).
- Pit, lastik aşınması, ters yön/kaçış alanı kuralları yarışta da çalışır; yarış turları geçersizlikten etkilenmez, yalnızca en iyi tur kaydı geçerli turlardan alınır.

### 1.2 SIRALAMA / Zaman Saldırısı (3 turluk solo seans)
- `scripts/gameplay/time_attack.gd` + `scripts/gameplay/ghost_car.gd` (yeni).
- `_start_time_attack(car_id: String = "")`: `game_mode = "time_attack"`, AI yok. Sayaç **ilk start çizgisi geçişinde 0'dan başlar** (grid rollout süreye yazılmaz); her tur start çizgisinde biter/yenisi başlar.
- Sektörler: pist merkez çizgisi indeksinin 1/3 ve 2/3 sınırları (Monza 5793 m, 2897 örnek → ≈1931 m ve ≈3862 m). S1/S2 kesişimleri fizik adımında yakalanır, S3 = tur − (S1+S2). Eksik sektörlü, ters yönlü, pist dışı veya respawn'lı tur **geçersiz** sayılır; geçersiz turlar seans tur sayacını ilerletir ama PB/sektör/hayalet kaydını değiştirmez.
- Canlı delta: o anki tur süresi − PB turun aynı pist kesrindeki referans süresi (PB sektör splitleri içinde doğrusal enterpolasyon). Negatif = yeşil, pozitif = kırmızı, geçersiz turda `--.---`. Sektör kutusu tamamlanınca tur içi split gösterilir; PB sektörünün altına/eşit olursa mor "en iyi" vurgusu, tamamlanmamışsa PB hedefi soluk mor.
- Madalyalar (`time_attack.gd` sabitleri): **Altın < 1:36.000 (96 s)**, **Gümüş < 1:46.000 (106 s)**, **Bronz < 1:58.000 (118 s)**. AI kalibrasyonu: en hızlı AI yarış turu 1:40.2, en yavaşı 1:47.8; Altın AI temposunun üstünü, Gümüş AI temposunu, Bronz rahat bir turu hedefler.
- Kişisel en iyi: araç bazlı PB tur, PB splitleri ve sektör başına kariyer PB'leri `user://flyby_records.cfg` içinde `[time_attack]` bölümünde `<car_id>_best_lap`, `_pb_s1..3`, `_best_s1..3` anahtarlarıyla saklanır (mevcut `[records] best_lap` korunur; `_save_records` artık cfg'yi yükleyip-güncelleyip-yazar, TA bölümünü silmez).
- Hayalet: geçerli her tur 20 Hz'de `[t, x, y, z, qx, qy, qz, qw, gaz, fren, direksiyon]` örnekleriyle kaydedilir; yeni PB'de `user://flyby_ghost_<car_id>.json` (version 1, lap_time, sectors, samples) atomik olmayan basit tam yazma ile güncellenir. Sonraki turlarda/oturumlarda `GhostCar` aynı `CarVisual` modelini yarı saydam parlak camgöbeği (`TRANSPARENCY_ALPHA`, alpha 0.34, gölgesiz) hologram olarak tur saatine senkron oynatır; tur yeniden başlayınca saat 0'dan oynatılır, PB turu bitince gizlenir. İlk geçerli tur PB ve hayaleti oluşturur.
- 3 tur sonunda ödül ekranı: madalya halkası + en iyi tur, altın/gümüş/bronz hedef basamakları (ulaşılanlar işaretli), seans en iyi sektörleri + kariyer PB sektörleri, kişisel en iyi tur, son tur (geçersizse kırmızı etiket), **TEKRAR DENE** (aynı araçla yeni 3 turluk seans; PB + hayalet diskten yüklenir) ve **ANA MENÜ**.

### 1.3 ERS / Overtake boost
- `scripts/gameplay/ers_system.gd` (yeni, saf mantık): enerji 0–100; oturum başı **%60**, menüde **0**; aktifken **10 %/sn** tüketim; `boost_scale` aktifken araç profiline göre **1.28** (flyby_gtp), **1.24** (apex_v10), **1.30** (monza_lmh), **1.26** (vortex_gt3), **1.29** (aurora_lmh), bilinmeyen araçta 1.28 — hepsi 1.22–1.30 aralığında; pasifken 1.0. (Araçlar ajanının `_update_engine` içindeki `maxf(boost_scale, 0)` tork çarpanıyla sözleşme teyit edildi.)
- Şarj: fren basıncı ≥ 0.08 ve hız > 30 km/saat → `24 × fren %/sn`; kısmi gaz/coasting (gaz < 0.82) ve hız > 45 km/saat → `5.5 × (1 − gaz/0.82) %/sn`; **tam gazda şarj yok**; aktifken şarj yok; 100'de sınırlı. Gaz < 0.10 iken deploy yok. Enerji 0 olunca aktiflik kapanır ve **bırakılana kadar kilitlenir** (depleted latch).
- Kontroller: klavye **Shift** (`ers_boost` InputMap aksiyonu `main._ready()` içinde runtime eklenir; `InputSetup` autoload'una dokunulmadı) — basılı tutma; dokunmatik üst çubukta yeni **ERS** butonu (`touch_controls.gd`, mevcut pill stili; altında ince enerji çubuğu; `ers_requested(active: bool)` sinyali, toggle) — ikisinden biri basılı/toggle iken deploy.
- `main.gd` her fizik karesinde `_update_ers(delta)` ile enerjiyi günceller, `"boost_scale" in _car` ise `car.set("boost_scale", değer)` yazar; alan yoksa çalışmaya devam eder ve `ers_boost_scale` meta değerini yazar.
- Ses: aktifliğe giriş kenarında `/root/AudioDirector` varsa `play_sfx("boost")` (opsiyonel), `_audio.set_boost(..)` varsa çağrılır. Görsel: HUD ERS paneli aktifken turuncu nabız çerçevesi + "BOOST ×1.28", touch butonu turuncu ışıklı stil, enerji çubuğu.
- ERS yalnızca gerçek sürüşte (RACE fazı, race_active, duraklatılmamış) çalışır; menüde/countdown'da/bitişte aktif değildir ve menüde enerji sıfırdır. Duraklatınca fizik durduğu için enerji değişmez; menüye dönüşte sıfırlanır.

### 1.4 HUD ve dokunmatik kontroller
- `scripts/ui/hud.gd`: tüm modlarda ortak sol üst tur paneli + lastik paneli + sağ üst minimap + alt cluster/kokpit + **yeni ERS paneli** (minimap altında; enerji, yüzde, durum, SHIFT ipucu).
  - **Yarış**: başlık `YARIŞ`, büyük `P5/5` (P1 altın, P2–3 turuncu), sağda `TUR 2/4`, altta `ÖNDEKİ +1.234` / `ARKADAKİ +0.567` (lider için `LİDER`, son için `SON`); panel 30 px uzar, lastik paneli aşağı kayar.
  - **Zaman Saldırısı**: başlık `SIRALAMA · ZAMAN SALDIRISI`, `TUR 1/3`, üst-orta şerit (y=72..166): `CANLI DELTA ±s.xxx` (yeşil/kırmızı), hedef madalya (`HEDEF ALTIN < 1:36.000`, kazanılınca `ALTIN KAZANILDI`), S1/S2/S3 kutuları (tur içi split / PB hedefi, mor = en iyi), geçersiz tur rozeti.
  - **Minimap**: AI rakipleri takım renklerinde dolu noktalar (siyah halka + beyaz çerçeve), hayalet camgöbeği içi boş halka + merkez noktası; oyuncu turuncu üçgen en üstte.
  - Kokpit kamerası: yeni paneller üst bölgede (lap paneli bitişi ≈334 px, TA şeridi 72–166 px, ERS 208–266 px), kokpit gösterge paneli alt bölgede (üst kenar ≈674 px) — çakışma yok; direksiyon pedi (sol alt) ile pedallar (sağ alt) arasındaki merkez küme yerleşimi değiştirilmedi.
  - Sonuç ekranı açıkken HUD çizilmez (`is_results_open()`), pit seçim tıklamaları kapanır.
- `scripts/ui/touch_controls.gd`: üst çubuk `II · KAMERA · SIFIRLA · R·GERİ · TC · ABS · ERS` (624 px, 1600 px'te x=487..1113; sol lap paneli 352 ve sağ minimap 1402 ile çakışmaz). ERS butonu pasifken soluk camgöbeği, hazırken camgöbeği, aktifken turuncu ışıklı pill + canlı enerji çubuğu. `reset_inputs()` akışı ve diğer buton sinyalleri değişmedi.

### 1.5 Ana akış / entegrasyon kancaları (`scripts/main.gd`)
- Yeni durum: `game_mode` (`"practice"` / `"race"` / `"time_attack"`), `race_session`, `time_attack`, `ers`, `race_position`, `race_gap_ahead/behind`, `records_path`, `ghost_prefix`.
- **Menü sinyalleri** (opsiyonel `has_signal` korumalı): `race_requested(car_id: String)` → `_start_race_mode(car_id: String = "")`; `time_attack_requested(car_id: String)` → `_start_time_attack(car_id: String = "")`. Sinyal henüz yoksa (bu worktree'nin menüsü) bağlanmaz, kod çalışır. Arayüz dalındaki tek zorunlu `String` argümanlı sinyallerle uyumlu; lead birleştirmesinde ek değişiklik gerekmez.
- **Pause "Yeniden Başlat"** `_restart()` artık mod-farkında: yarış → yeni grid + countdown; sıralama → yeni 3 turluk seans (PB/hayalet diskten); pratik → eski davranış.
- `_enter_menu()` / `_enter_car_select()`: AI düğümleri ve RaceSession/TimeAttack temizlenir, hayalet boşaltılır, sonuç ekranı kapanır, ERS sıfırlanır, `game_mode = "practice"`.
- `car.boost_scale`: `_apply_ers_to_car()` her fizik karesinde yazar (`"boost_scale" in _car`). Araçlar dalı birleşince ERS torku otomatik devreye girer; alan yokken sessizce çalışır.
- `AudioDirector.play_sfx("boost")` (autoload varsa) ve `_audio.set_boost(bool)` (metot varsa) opsiyonel geri bildirim kancaları.
- Kayıtlar: `records_path` varsayılanı `user://flyby_records.cfg`; `[records] best_lap` + `car_id` korunarak yazılır; TA verisi aynı dosyanın `[time_attack]` bölümünde araç bazlı tutulur. Hayalet `ghost_prefix + car_id + ".json"` (varsayılan `user://flyby_ghost_<car_id>.json`).
- `_release_all_actions()` artık `ers_boost`'u da bırakır.
- `--autotest` / `--shot` yolları pratik modda çalışmaya devam eder; autotest'te AI/TA oluşmaz.

## 2. Yeni / değişen dosyalar

| Dosya | Durum | Satır | Not |
| --- | --- | --- | --- |
| `scripts/gameplay/ers_system.gd` | yeni | 146 | Saf ERS enerji modeli |
| `scripts/gameplay/ai_racer.gd` | yeni | 274 | Kinematik AI rakip + görsel/renk |
| `scripts/gameplay/race_session.gd` | yeni | 433 | Hız profili, grid, sıralama, sonuç |
| `scripts/gameplay/time_attack.gd` | yeni | 413 | Sektör, delta, madalya, PB, hayalet kaydı |
| `scripts/gameplay/ghost_car.gd` | yeni | 118 | Hayalet görsel + enterpolasyon |
| `scripts/ui/results_overlay.gd` | yeni | 449 | Yarış / TA sonuç ekranı |
| `scripts/ui/hud.gd` | değişti | 891 | Mod-farkında paneller, TA şeridi, ERS, minimap blipleri |
| `scripts/ui/touch_controls.gd` | değişti | 493 | ERS butonu + sinyal + enerji çubuğu |
| `scripts/main.gd` | değişti | 1475 | Mod akışı, ERS, hayalet, kayıt yolu, sonuç kancaları |
| `tests/modlar_probe.gd` / `.tscn` | yeni | 844 | Başsız kabul testi |
| `tests/modlar_window_client.py` | yeni | 70 | Gerçek pencere QA için kendi TCP istemcisi (port 9117/9119) |
| `docs/screenshots/modlar_*.png` | yeni | — | Gerçek pencere ekran görüntüleri |
| `docs/ajan-raporu-modlar.md` | yeni | — | Bu rapor |

## 3. Test sonuçları (başsız, `godot_run_headless`)

### 3.1 `tests/modlar_probe.tscn` — **241 PASS / 0 FAIL**
Komut: `godot_run_headless(project_path=wt-modlar, scene="tests/modlar_probe.tscn", timeout_ms=120000)` · `exit_code=0` · `MODLAR_TEST PASS`.
Kapsam (7 bölüm):
1. **Başlangıç/menü (15)**: `game_mode=practice`, ERS 0, `ers_boost` InputMap + fiziksel SHIFT, dokunmatik üst çubukta ERS, buton çakışması yok (x 487..1113), hayalet/sonuç kapalı.
2. **Pratik akışı + ERS entegrasyonu (25)**: `_enter_car_select` → `_on_car_confirmed` → countdown → RACE; AI yok; Shift+gaz ile 60→55.1 enerji, `boost_scale` 1.28; bırakınca 1.0; dokunmatik toggle 55.1→51.8; gerçek fren simülasyonunda hız 42.5 km/h iken enerji 20.0→30.8; menüye dönüşte ERS 0.
3. **ERS birim (29)**: başlangıç %60, 0.5 sn deploy −5, 1 sn −10, tam gazda şarj yok, kısmi gazda +2.15/sn, tam frende +24/sn, <30 km/h'te şarj yok, 100 tavanı, 10 sn deploy'da 0 + depleted latch, bırakınca tekrar şarj, gaz <%10 deploy yok, araç başına 1.28/1.24/1.30/1.28, `stop_deploy`.
4. **Yarış (≈105)**: 4 AI, AI gövde materyalleri dokulu + albedo ≤ 1.0 + emission kapalı, 4 farklı gövde tonu; oyuncu P5 grid, profilde NaN yok; 25 sn'de 4 AI hareketli; 115 sn'de tüm AI ≥1 tur; tüm AI 4 turu bitirdi; sıralama 61 kez değişti; grid sırası `[veloce,corsa,nordic,katana]` → finiş `[katana,nordic,veloce,corsa]`; oyuncu geç bitirince P5, erken bitirince P1 + 4 tahmini süre; TEKRAR YARIŞ ve ANA MENÜ sinyalleri; pause `_restart` yarışta yeni RaceSession + 4 AI + COUNTDOWN; AI düğümleri temizlendi.
   - AI ölçümleri (baseline fizik, deterministik tohum 20261218): `T. OKADA` en iyi **1:40.200**, finiş **6:48.800**; `K. ANDERSEN` **1:42.533**, **6:56.483**; `S. YILMAZ` **1:44.983**, **7:06.733**; `D. RICCI` **1:47.800**, **7:17.467**. Referans tur tahmini 93.47 sn.
5. **Hayalet birim (11)**: 101 örnek; `play_from(0/5.05/10)` doğru konum/enterpolasyon; süre sonunda gizleme; `play_from(1.0)` geri sarma; 5 mesh yarı saydam (`TRANSPARENCY_ALPHA`, alpha 0.34) ve gölgesiz; `clear_ghost`.
6. **Zaman Saldırısı birim (≈50)**: eşikler 96/106/118; PB yokken delta yok; 1. tur 100.0 sn sektör 30/35/35 → PB/hayalet(201 örnek)/JSON/cfg; 2. tur 97.5 (29.5/34/34) → yeni PB, delta −2.5, kariyer sektörleri; delta %20'de +8.000, %50'de −37.500; 3. tur 110.0 → BRONZ, PB 97.5 korunur, seans biter; eksik sektör/bayrak geçersiz → PB/sektör/hayalet değişmez; yeni modül diskten PB 97.5 + 196 örnek hayaleti yükler.
7. **Zaman Saldırısı ana akış (≈45)**: `_start_time_attack` → COUNTDOWN; çizgi öncesi saat 0; çizgi geçişi → saat 0, kayıt; S1 31.0, S2 66.0, tur 101.0 → PB + hayalet 201 örnek + JSON + global rekor; 2. turda hayalet `current_lap_time=2.0` ile senkron (hata 0.000 m); `_process` ile canlı delta +0.413 / −1.087; fizik döngüsü kaydı 0→1; 2. tur 98.2 (29.8/32.7/35.7) → PB, delta −2.8, S1 mor; 3. tur geçersiz → seans biter, ödül ekranı `GÜMÜŞ` 98.2 / sektörler / PB / hayalet doğru; TEKRAR DENE → PB 98.2 + hayalet 146 örnek diskten; pause `_restart` TA'da yeni seans + PB/hayalet korunur + ERS %60; ANA MENÜ → temizlik.

### 3.2 Mevcut testler
- `tests/qa_probe.tscn`: **QA_PROBE PASS** (2898 yerleşim, 0 hatalı temas, 34/34 kaçış çizgisi, `QA_LANDING OK`).
- `-- --autotest` yolu: `godot_run_headless` CLI kullanıcı argümanı iletmediğinden aynı `main` yöntemleriyle (`_start_session()`, `_begin_race()`, `_autotest=true`) geçici bir koşucuyla doğrulandı: **AUTOTEST PASS** — max hız 127.6 km/h, vitesler `[1, 2, 3]`, max temas 4/4, mesafe 169.9 m, tur süresi 12.00 s, max yan 9.17 g (mevcut lastik modeli artefaktı baseline'dan), aşınma %2. (Gerçek `-- --autotest` çağrısı lead tarafından CLI'dan ayrıca koşturulabilir.)

## 4. Gerçek pencere doğrulaması (kendi worktree örneği, 1600×900)

Koordinasyon notu gereği QA ölçümü sırasında (09:02 öncesi) açık pencerem kapatıldı; kalan çekimler 09:02 sonrası kendi TCP istemcimle (port 9117/9119, `ProjectSettings.globalize_path("res://")` = `.../wt-modlar/`) yapıldı.

| Ekran görüntüsü | İçerik / ölçüm |
| --- | --- |
| `docs/screenshots/modlar_yaris_grid.png` | YARIŞ countdown 3; HUD: `YARIŞ`, `P5 /5`, `TUR 1/4`, `ÖNDEKİ +0.480`, ERS %60 `HAZIR`; 4 AI gridde (koyu dokulu livery + hafif takım tinti: bordo, royal mavi, zümrüt, altın; turuncu aksanlar); dokunmatik üst çubukta ERS; 1600×900. |
| `docs/screenshots/modlar_yaris_mid.png` | YARIŞ sürüş ortası: oyuncu 161 km/saat, 3 AI rakip çok yakında (biri sağ ön çamurluk hizasında, ikisi ~10 m önde); HUD `P5/5`, `TUR 1/4`, `ÖNDEKİ +0.016`, ERS aktif turuncu (`BOOST ×1.28`, %59, `BOOST AKTİF`), üst çubukta ERS butonu turuncu; minimap'te rakip noktaları; 1600×900. (Yakınlık için oyuncu QA eval ile AI çiftinin 4 örnek arkasına yerleştirilip hız verildi, ardından oyun duraklatılıp kare alındı.) |
| `docs/screenshots/modlar_yaris_sonuc.png` | YARIŞ sonuç ekranı: `YARIŞ SONUCU`, `MONZA · 4 TUR · 5 ARAÇ`, `SEN · P4 · SIRALAMA TAMAMLANDI`; P1 T. OKADA 6:49.475, P2 K. ANDERSEN +6.467, P3 S. YILMAZ +17.567, P4 SEN +23.383 (turuncu vurgulu), P5 D. RICCI +28.336* `TAHMİNİ`; `TEKRAR YARIŞ` + `ANA MENÜ`; 1600×900. |
| `docs/screenshots/modlar_siralama_hayalet.png` | Zaman Saldırısı tur 2/3: `CANLI DELTA +0.350` (kırmızı), `HEDEF ALTIN < 1:36.000`, S1 `0:30.600` mor çerçeveli (yeni en iyi sektör), S2/S3 `0:35.000` PB hedefi; camgöbeği yarı saydam hayalet araç 16.8 m önde; ERS aktif %59; hız 176 km/saat; minimap'te camgöbeği halka + turuncu oyuncu; 1600×900. |
| `docs/screenshots/modlar_siralama_yesil.png` | Zaman Saldırısı yeşil delta: `CANLI DELTA -0.388` yeşil, S1 `0:30.600` mor, S2/S3 PB; ERS `HAZIR` %60 (pasif camgöbeği); hız 174 km/saat; hayalet PB'nin önünde olduğu için kadraj gerisinde (görünmez); 1600×900. |
| `docs/screenshots/modlar_ers_aktif.png` | Pratik sürüşte ERS aktif: üst çubukta turuncu ışıklı `ERS` butonu + enerji çubuğu; sağ panel `ERS BOOST ×1.28 %54 BOOST AKTİF` turuncu nabız çerçevesi; hız 86 km/saat, vites 2; HUD pratik düzeni (EN İYİ/SON TUR boş) korunmuş; 1600×900. |
| `docs/screenshots/modlar_kokpit_hud.png` | Kokpit kamerası + ERS aktif (%54, 87 km/saat, vites 2): lap/tire panelleri sol üst, minimap + ERS sağ üst, kokpit göstergeleri alt bölgede; direksiyon pedi (sol) ve fren/gaz pedalları (sağ) ile çakışma yok; 1600×900. |

**Gerçek giriş / etkileşim doğrulaması (gerçek pencere):**
- ERS: `Input.action_press("throttle")` + `Input.action_press("ers_boost")` (Shift aksiyonu) ile gerçek InputMap aksiyonu üzerinden aktifleşti; ekran görüntüsünde enerji 60→%59 (0.1 sn) / pratikte %54; bırakılınca pasif. Gerçek `InputEventMouseButton` (down+up) sonuç ekranındaki `ANA MENÜ` butonuna (1138, 728) gönderildi → `results_open=false, mode=practice, phase=0 (MENU), menu_visible=true, hud_visible=false`. Sonuç ekranı `TEKRAR YARIŞ`/`TEKRAR DENE` ve pit/klavye yolları başsız probe'da overlay sinyalleriyle doğrulandı.
- QA ölçüm penceresi (09:02 öncesi) nedeniyle 08:53–09:02 arasında pencerem kapalıydı; 09:02 sonrası kendi örneğim 09:07–09:10 arasında çalıştırıldı ve `godot_stop_project` ile kapatıldı. Paylaşılan köprü portu başka ajanların örnekleriyle çakıştığı için tüm eval/görüntü işlemleri kendi TCP istemcimle (`tests/modlar_window_client.py`, port 9129/9121/9123) yapıldı; dönen `res://` yolu `.../default-workspace/wt-modlar/` doğrulandı.
- Gerçek pencere QA çekimleri sırasında kayıt/hayalet yolları `user://flyby_winqa_*` geçici dosyalarına yönlendirildi; çekimler sonrası bu dosyalar ve yanlışlıkla gerçek `user://flyby_records.cfg` / `flyby_ghost_flyby_gtp.json` dosyalarına yazılan QA verisi silinerek kullanıcı kaydı temiz duruma getirildi (`flyby_settings.cfg` kullanıcı ayarları korundu; QA'nın `qa_lap_driver_live.txt` dosyasına dokunulmadı).

## 5. Bilinen kırmızılar / riskler / entegrasyon notları

- **ERS tork etkisi bu worktree'de ölçülemedi**: baseline `scripts/vehicle/car.gd` içinde `boost_scale` alanı yok; araçlar ajanı `gelistirme/araclar` dalında `df33247` ile ekledi (`var boost_scale := 1.0`; `_update_engine` içinde `var torque := _engine_torque_at(rpm) * throttle * maxf(boost_scale, 0.0)`, motor freni etkilenmez; `apply_car_config` başında 1.0'a çekilir, main her fizik karesinde tekrar yazar). Sözleşme kodu okunarak doğrulandı; `main.gd` alanı `"boost_scale" in _car` korumasıyla her fizik karesinde yazıyor. Enerji modeli, HUD, dokunmatik/klavye ve meta değeri bu worktree'de doğrulandı. Entegrasyondan sonra `modlar_probe` içindeki `car.boost_scale` kontrolleri otomatik çalışacak; fiziksel ivme farkı ayrıca ölçülmeli (aynı düzlükte ERS'li/ERS'siz 0–X km/s karşılaştırması).
- **AI kalibrasyonu baseline fizik için yapıldı**: AI'nın kendi hız profili araç fiziğinden bağımsızdır; `race_session.gd` içindeki tek sabit `AI_BASE_SPEED_FACTOR := 1.17` tüm AI turlarını birlikte ölçekler (şu an 1:40.2–1:47.8). Araçlar dalı birleşip oyuncu 1:35–1:55 bandına oturunca bu sabit ve `time_attack.gd` madalya eşikleri (96/106/118 sn) yeniden kalibre edilmeli; `modlar_probe` AI tur aralığı iddiası `[92, 118]` sn'dir.
- **AI'lar fizik gövdesi değil**: oyuncu ile AI arasında sert çarpışma yoktur; AI öndeki araç için şerit değiştirir, kutulanınca hız eşitler, yandan gelen araca kırmaz. Oyuncu ısrarla AI'nın içine sürerse görsel örtüşme olabilir; fizik stabilitesi bu sayede bozulmaz (gereksinim "en azından şerit ofsetleri" karşılanıyor).
- **Zaman Saldırısı süre başlangıcı**: ilk tur süresi start çizgisinden başlar (rollout hariç); 3 turluk seans sonunda ödül ekranı gelir. Geçersiz turlar da seans tur sayacını tüketir (3 tur → sonuç). Pit yolu TA'da gerekmez; pit kodu pratik/yarışta aynen çalışır; TA'da pit yoluna girilirse pit bannerı üst-orta TA şeridiyle üst üste binebilir (nadir durum).
- **Sektör sınırları** merkez çizgisi indeksinin tam 1/3 ve 2/3'ü alınarak yaklaşıklandı (gerçek Monza sektör noktaları değil).
- **Ses kancaları opsiyonel**: `AudioDirector` ve `_audio.set_boost` bu worktree'de yok; entegrasyonda varsa çağrılır. Sesi lead/ses ajanı ile birlikte doğrulamak gerekir.
- **Menü girişleri bu worktree'de yok**: arayüz dalındaki `race_requested(car_id: String)` / `time_attack_requested(car_id: String)` sinyalleri `has_signal` korumalı bağlanıyor; bu worktree'de modlara `_start_race_mode` / `_start_time_attack` doğrudan çağrılarak ve overlay sinyalleriyle girildi. Lead birleştirmesinde menü butonlarından gerçek tıklama akışı test edilmeli.
- **Test izolasyonu**: `modlar_probe` kayıt/hayalet yazımlarını geçici `user://flyby_test_*` yollarına yönlendirir ve çıkışta siler; gerçek `flyby_records.cfg` / `flyby_ghost_flyby_gtp.json` test tarafından değiştirilmez. Gerçek pencere QA çekimleri de `user://flyby_winqa_*` geçici yolları kullandı.
- Enjekte edilen `autoload/mcp_interaction_server.gd*` ve `project.godot` autoload satırı commit edilmedi; tur sonunda temizlendi.
- Son doğrulama temiz ağaçta (autoload yok, `project.godot` baseline) tekrar koşuldu (09:11): `MODLAR_TEST SUMMARY: passed=241 failed=0` / `MODLAR_TEST PASS`, `QA_PROBE PASS`. Çalışma ağacı temiz; kod commit'leri `5a603df`, `db6192a`, `1078254`; rapor/ekran görüntüleri/QA istemcisi `42291da` ve takip eden belge commit'i.

## 6. Yapılmayanlar
- `git push` yapılmadı (talimat gereği yok).
- README / sürüm notları güncellenmedi (lead günceller).
- Tam gerçek-zamanlı 4 turluk yarış insan/otomatik sürücüyle baştan sona gerçek pencerede sürülmedi; yarış akışı başsız deterministik simülasyon + gerçek pencerede countdown/grid, sürüş ortası, sonuç ekranı ve overlay buton testleriyle doğrulandı.
- Fiziksel ERS ivme kazanımı (boost_scale tork etkisi) araçlar dalı bu worktree'de olmadığı için ölçülmedi; entegrasyon sonrası doğrulanmalı.

---

## 7. Lead entegrasyon güncellemesi (final main)

- `gelistirme/modlar` tüm commit'leri (`6574951` dahil) `main`'e birleştirildi; `scripts/vehicle/car.gd` araçlar dalından geldi, `boost_scale` artık gerçek: `modlar_probe` 243 PASS / 0 FAIL (önceden "bu worktree'de boost_scale yok" notu vardı; artık `car.boost_scale her karede ERS moduluyle senkron` kontrolleri geçiyor).
- **AI kalibrasyonu:** Phantom lineer sönümleme düzeltilip araçlar 279–331 km/h sınıfına çıkınca `AI_BASE_SPEED_FACTOR` 1.17 → **1.14** yapıldı. Probe çıktısı: AI en iyi turlar **102.067 / 104.850 / 106.817 / 109.433 s** (1:42.1–1:49.4), 4 turluk finişler **416.267–444.850 s** (6:56.3–7:24.9), 61 sıra değişimi. Probe'daki "ilk tur" kontrolü 115 s → 125 s güncellendi (en yavaş AI'ın grid çıkışlı ilk turu ~116 s).
- **Kritik gerçek-pencere hatası bulundu ve düzeltildi:** YARIŞ gridinde oyuncu start çizgisinin gerisinde (indeks 2861) başladığı için ilk çizgi geçişi `_left_start_area=true` ile hayalet bir tur tamamlıyor, yarış hemen `TUR 2/4` ve "TUR GEÇERSİZ" gösteriyordu. `_race_grid_crossed` bayrağı eklendi: ilk geçiş yalnızca tur 1'i başlatır, süre silinmez. Gerçek pencerede APEX ile doğrulandı: çizgi öncesi `lap=1, last_lap=-1`; çizgi geçildikten sonra `grid_crossed=true, lap=1, last_lap=-1, lap_invalid=false, msg=""`, HUD `TUR 1/4 · P5/5`.
- **Ses kancaları:** `main.gd` artık `AudioDirector.set_mode("menu"/"practice"/"race"/"time_attack"/"results")`, `play_sfx("countdown_beep"/"countdown_go"/"lap_complete"/"new_record"/"penalty"/"boost_start")`, `set_boost_active`, `set_weather`, `set_wind_active`, `_audio.set_car_profile(car_id)` çağrılarını yapıyor. Gerçek pencerede YARIŞ `race_theme`, SIRALAMA `time_attack_theme`, menü `menu_theme`, LMH pratiği `race_theme` (-3.5 dB) ve `engine_profile=monza_lmh` doğrulandı; yağmurda `rain_loop` aktif.
- **Kamera:** TRELLIS araçlarda eski kaput kamerası gövde içinde siyah ekran veriyordu; roof-cam eklendi (`apex_v10` ve `monza_lmh` ile gerçek pencerede doğrulandı) ve showroom kadrajı büyük modeller için genişletildi.
- **Profil:** `DriverProfile` yalnızca normal pencereli oyunda kayıt tutar (headless testler ve autotest hariç); YARIŞ/SIRALAMA/ERS/pit olaylarına bağlandı. Gerçek pencerede profil önizlemesinde "İLK KONTAK" bildirimi görüldü.

# Flyby Motorsports — v2.0 "Next-Gen Grid"

Android için geliştirilmiş, fizik odaklı GT prototip yarış simülasyonu.
Godot 4.7.2 (GL Compatibility) ile çalışır; 1:1 ölçekli 5.79 km Monza pisti,
**beş sürülebilir araç**, **Yarış / Sıralama / Pratik** modları, ERS güç takviyesi,
hayalet tur, gün batımı–gece–yağmur atmosferleri, prosedürel PBR dokular,
özgün soundtrack ve 14 başarımlı sürücü profili içerir.

![Flyby Motorsports v2.0](screenshot.png)

## Galeri (gerçek oyun penceresi, 1600×900)

| Showroom — FLYBY Hypercar LMH | Yağmurlu yarış — Vortex GT3 ile 154 km/s |
| --- | --- |
| ![Showroom LMH](docs/screenshots/final_showroom_lmh.png) | ![Yağmurda yarış](docs/screenshots/final_rain_drive.png) |
| **Gece yarışı — Aurora LMH ile 162 km/s** | **Sıralama / Zaman Saldırısı — LMH, canlı delta ve ERS** |
| ![Gece yarışı](docs/screenshots/final_night_drive.png) | ![Zaman saldırısı](docs/screenshots/final_time_attack.png) |

Diğer tüm kareler: APEX, Aurora, Vortex ve GTP showroom görünümleri, roof-cam, gün batımı, gece/yağmur presetleri ve VFX kanıtları `docs/screenshots/final_*.png` ve `gorsel_*.png` altındadır.

## v2.0 "Next-Gen Grid" yenilikleri

- **Görsel motor:** `RenderDirector` ile prosedürel gökyüzü (güneş, ay, yıldızlar, bulutlar),
  ACES ton eşleme, gölge bütçesi ve anında değişen **Gündüz / Gün Batımı / Gece** ile
  **Kuru / Yağmurlu** ön ayarları. Tam ekran `PostFX` shader'ı (hız bulanıklığı, kromatik
  kenar, yağmur damlaları, seçici bloom, filmik kontrast, vinyet, hafif gren).
- **Dokular ve pist:** Prosedürel PBR doku seti (asfalt, çim, beton, kerb, çakıl, karbon,
  metal, lastik; albedo + normal + ORM ve ıslak asfalt varyantı), zenginleştirilmiş
  Monza materyalleri. `TrackDressing`: reklam panoları, LED şeritler, dalgalanan bayraklar,
  MultiMesh seyirci, dağ silüeti, yarış balonu, start/finish vurguları.
- **Araç VFX:** Lastik dumanı, pist dışı toz/çakıl, yüksek hız hava çizgileri, egzoz alevi,
  gece fren disk parlaması, farlar/stop lambaları, yağmurda lastik spreyi.
- **TRELLIS.2 araçları:** Microsoft TRELLIS.2-4B ile üretilen dört yeni konsept —
  APEX V10 GT3, FLYBY Hypercar LMH (v2 siyah-altın), Vortex GT3 ve Aurora LMH —
  mobilize edilmiş, tekerleri ayrılmış ve oyuna entegre edilmiş modeller.
- **Yeni modlar:** 4 AI rakipli 4 turluk **YARIŞ**, sektör/delta/madalya/hayalet içeren
  3 turluk **SIRALAMA / ZAMAN SALDIRISI**, geliştirilmiş serbest **PRATİK**.
- **ERS / Overtake:** Fren ve kısmi gazla şarj olan, `Shift` veya dokunmatik **ERS**
  düğmesiyle 1.24–1.30× tork sağlayan enerji sistemi.
- **Fizik düzeltmesi ve yeniden kalibrasyon:** Gizli lineer sönümleme tavanı kaldırıldı;
  GTP artık ~303 km/h, LMH ~323 km/h, Aurora ~331 km/h yapıyor. Araç başına motor tork
  eğrisi, vites oranları, AWD tork dağılımı, süspansiyon, fren ve lastik profili.
- **Ses:** Özgün 4 parçalık soundtrack, 16 SFX/ambiyans dosyası, `AudioDirector` autoload'u
  ve araç bazlı motor karakteri (V8 / V10 / LMH hibrit tınıları).
- **Arayüz:** Yeniden tasarlanan ana menü, 360° showroom, ayarlar çekmecesi, yarış kontrolü
  duraklatma ekranı, mod-farkında HUD (sektörler, canlı delta, pozisyon, ERS, AI/hayalet
  minimap işaretleri) ve sonuç/ödül ekranları.
- **Sürücü profili:** 14 başarım, kalıcı istatistikler ve animasyonlu başarım bildirimleri.
- **Test altyapısı:** Otomatik temiz tur sürücüsü, araç sözleşme/ivme probu, mod kabul probu,
  performans probu ve statik pist denetimi.

## Araçlar

| Araç | Sınıf / Çekiş | Motor | Güç / Ağırlık | 0–100 km/s | 0–200 km/s | Ölçülen son hız | Model |
| --- | --- | --- | --- | ---: | ---: | ---: | --- |
| **Midnight Velocity GT-P** | LM-GT Prototip · RWD | 4.0L V8, 6 ileri otomatik | 570 BG / 1000 kg | 2.80 s | 7.39 s | 303.4 km/h | Meshy (CC BY 4.0) |
| **APEX V10 GT3** | FIA GT3 · RWD | 5.2L atmosferik V10, 8800 d/d | 560 BG / 1245 kg | 3.22 s | 9.38 s | 278.9 km/h | TRELLIS.2 |
| **FLYBY Hypercar LMH** | Le Mans Hypercar · Hibrit AWD (%42 ön) | Çift turbo V8 + elektrik, 7 ileri | 690 BG / 1030 kg | 2.59 s | 6.56 s | 323.2 km/h | TRELLIS.2 |
| **Vortex GT3** | FIA GT3 · RWD | 4.0L çift turbo V8, 6 ileri | 620 BG / 1300 kg | 2.95 s | 8.83 s | 279.0 km/h | TRELLIS.2 |
| **Aurora LMH** | Le Mans Hypercar · Hibrit AWD (%45 ön) | Hibrit V8, 7 ileri | 720 BG / 1040 kg | 2.82 s | 6.66 s | 330.7 km/h | TRELLIS.2 |

> Ölçümler düz zemin, 120 Hz fizik, sabit 46–52 s gaz koşusuyla başsız `qa_araclar_probe` testinden alınmıştır; gerçek sürüşte lastik kayması, vites süreleri ve yol eğimiyle farklılık gösterebilir.

## Oyun modları

| Mod | İçerik |
| --- | --- |
| **PRATİK** | Showroom'dan araç seçimi, sınırsız serbest sürüş, pit lastiği servisi, en iyi tur kaydı. |
| **YARIŞ** | 5 araçlık grid (oyuncu P5), 4 kinematik spline AI rakibi, 4 tur, canlı P1–P5 sıralaması, öndeki/arkadaki fark, lastik aşınması, sonuç tablosu ve Tekrar Yarış / Ana Menü. AI en iyi turları ~1:42–1:49, yarış süreleri ~6:56–7:25 (kalibrasyon sabiti `race_session.gd: AI_BASE_SPEED_FACTOR = 1.14`). |
| **SIRALAMA / ZAMAN SALDIRISI** | 3 turluk solo seans. Sayaç ilk start çizgisi geçişinde başlar. S1/S2/S3 sektörleri, canlı delta (yeşil/kırmızı), hedef madalya, araç bazlı kişisel en iyi ve sektör kaydı, 20 Hz hayalet kaydı/oynatma. Madalyalar: **Altın < 1:36.000**, **Gümüş < 1:46.000**, **Bronz < 1:58.000**. |
| **ERS / Overtake** | Oturum başında %60 enerji; aktifken %10/sn tüketim, tam gazda tork ×1.24–1.30. Tam frende +%24/sn (>30 km/s), kısmi gazda yavaş şarj; tam gazda şarj yok. Enerji bitince kilitlenir, frenle yeniden dolar. |

Kayıt dosyaları: ayarlar `user://flyby_settings.cfg`, tur rekorları `user://flyby_records.cfg`,
hayaletler `user://flyby_ghost_<car_id>.json`, sürücü profili `user://flyby_profile.cfg`.

## Dokunmatik ve masaüstü kontroller

| Eylem | Dokunmatik / fare | Klavye (masaüstü test) |
| --- | --- | --- |
| Gaz / Fren | Sağdaki analog **GAZ** ve **FREN** pedalları (sürükleme) | — (mobil öncelikli; prob/test için `Input.action_press("throttle"/"brake")`) |
| Direksiyon | Soldaki analog **DİREKSİYON** pedi (sürükleme) | — |
| ERS / Overtake | Üst çubuktaki **ERS** düğmesi (dokunmatik aç/kapa) | **Shift** basılı tut |
| Geri vites (R) | Üst çubuk: **R · GERİ** | — |
| Çekiş Kontrolü / ABS | Üst çubuk: **TC** / **ABS** | — |
| Kamera (takip / tavan-kaput / kokpit) | Üst çubuk: **KAMERA** | — |
| Piste dön (Sıfırla) | Üst çubuk: **SIFIRLA** | — |
| Duraklat / Geri | Üst çubuk: **II** veya Android **Geri** tuşu | — |
| Menüler | Dokunma / fare; Ayarlar'da çekmeceyi **ESC** kapatır | — |
| Pit lastiği | Pit box'ta hamur kartına dokun → **SERVİSİ BAŞLAT**; 3.5 s servis, 60 km/s pit limitörü | — |

> TRELLIS.2 araçlarında (APEX, LMH, Vortex, Aurora) "KAPUT" kamerası, gövde içinde kalmaması için tavan üstü roof-cam olarak çalışır; legacy GT-P orijinal kaput kamerasını kullanır.

## Görünüm ve ayarlar

- **Zaman dilimi:** GÜNDÜZ · GÜN BATIMI · GECE (prosedürel gökyüzü, güneş/ay, yıldızlar, bulutlar, floresanlar, farlar, fren diskleri).
- **Hava:** KURU · YAĞMURLU (yağmur parçacıkları ve lens damlaları, ıslak asfalt parlaklığı, lastik spreyi, yağmur ambiyansı). Hava ve saat görsel/işitsel atmosferi değiştirir; kuru zemin fizik profili tüm havalarda aynı kalır.
- **Grafik kalitesi:** DÜŞÜK (3D ölçek %78, MSAA kapalı, hafif efektler) · ORTA (MSAA 2×, ölçek %100) · YÜKSEK (MSAA 4×, tam parçacık/gölge bütçesi).
- **Diğer:** Kamera sarsıntısı, başlangıç lastiği (Yumuşak/Orta/Sert), ana ses düzeyi, seçili araç.
- Ayarlar ana menüdeki hızlı GÖRÜNÜM seçicileri ve **AYARLAR** çekmecesinden anında uygulanır.

## Ses ve müzik

- **Soundtrack (özgün, CC0, numpy/scipy sentezi):** `menu_theme.ogg` "Midnight Grid" (D minör, 92 BPM, 62.6 s loop), `race_theme.ogg` "Full Throttle Grid" (E minör, 128 BPM, 60.0 s loop), `time_attack_theme.ogg` "Clockwork Apex" (C minör, 140 BPM, 41.1 s loop), `victory_sting.ogg` "Chequered Flag" (D majör fanfar, 13.6 s).
- **SFX / ambiyans:** 13 tek atımlık efekt + `ers_loop`, `rain_loop`, `wind_speed_loop` döngüleri (16 dosya).
- **AudioDirector autoload:** Moda göre müzik/track geçişleri (menü, pratik, yarış, sıralama, sonuç), SFX havuzu, hava durumu ve ERS/rüzgar döngüleri; duraklatmada müzik devam eder.
- **Motor sesi:** Mevcut CC BY 4.0 V8 kayıtları `EngineAudio` içinde araç profiline göre işlenir: GT-P nötr V8; APEX V10 daha parlak, yüksek perde + EQ; LMH daha kalın, alçak perde + turbo vinitisi + ERS elektrik sesi. Gerçek V10/LMH kaydı değildir; kayıtların türetilmiş prosesidir.

## Sürücü profili ve başarımlar

`DriverProfile` autoload'u mesafe, sürüş süresi, geçerli/geçersiz tur, en iyi tur, maksimum hız, pit servisi, yarış/podyum/zafer, ERS kullanımı ve araç bazlı istatistikleri kalıcı olarak saklar. 14 başarım: İlk Kontak, Temiz Tur, 1:40 Kulübü, Monza Ustası (<1:30), 250 KM/S, 300 KM/S Kulübü, 100 KM, Gece Sürücüsü, Yağmur Ustası, Pit Ekibi, Garaj Koleksiyoncusu (3 araç), Hibrit Güç, Podyum, Zafer. Bildirimler ekranın sağ üstünde animasyonlu kartlarla gösterilir; HUD/menü düzenini bozmaz.

## Test ve ekran görüntüsü modları

```bash
# Fizik otomatik testi (hız, vites, süspansiyon, lastik)
godot --headless --path . -- --autotest

# Yeni nesil testler
godot --headless --path . res://tests/qa_probe.tscn          # yol/yüzey/tam tur teker teması
godot --headless --path . res://tests/qa_araclar_probe.tscn   # 5 araç profili, tork dağılımı, ivme/son hız
godot --headless --path . res://tests/modlar_probe.tscn       # YARIŞ / SIRALAMA / ERS / hayalet / pause
godot --headless --path . res://tests/test_driver_profile.tscn # profil ve 14 başarım sözleşmesi
godot --path . res://tests/lap_driver.tscn                    # gerçek fizikle otomatik temiz tur (120 Hz, ~146 s)
godot --path . res://tests/perf_probe.tscn                    # kalite 0/1/2 performans matrisi (gerçek pencere)
```

Son doğrulama özeti (ayrıntılar `docs/qa/`):

| Test | Sonuç |
| --- | --- |
| `tests/qa_probe.tscn` | **PASS** — 2.898 araç yerleşimi, 11.592 teker teması; 0 hatalı yüzey, 0 temassız teker; kaçış yolu çakışması 0 |
| `tests/modlar_probe.tscn` | **243 PASS / 0 FAIL** — Pratik+ERS, YARIŞ (4 AI, sıralama, sonuç, tekrar), SIRALAMA (sektör/delta/madalya/hayalet), pause/restart |
| `tests/qa_araclar_probe.tscn` | **PASS** — 5 araç profili + görsel + AWD tork dağılımı + ivme/son hız; APEX tekerlek dönüşü/direksiyon testleri |
| `tests/test_driver_profile.tscn` | **PASS** — 14/14 başarım, kayıt/yükleme, tekrar/tetikleme kuralları |
| `tests/lap_driver.tscn` | **PASS** — gerçek 120 Hz fizikle temiz tur: 118.653 s, maks 278.5 km/h, 0 ihlal, 0 duvar teması (önceki sürüm 146.361 s / 172.9 km/h tavan) |
| `tests/autotest_wrapper.tscn` | AUTOTEST PASS (eski zayıf test; aracı duvara/çime sürüp 0 km/h ile bitirebiliyor — asıl regresyon kapısı `lap_driver`) |
| `tests/final_window_probe.tscn` (gerçek pencere) | **64 PASS / 0 FAIL** — menü sinyaliyle YARIŞ grid rollout (hayalet tur yok), SIRALAMA `monza_lmh`, iki TRELLIS araçta hood kamera parlaklığı (RGB 89.09 / 84.45), tüm `AudioDirector` geçişleri, 5 RenderDirector presetleri (`docs/qa/FINAL_DOGRULAMA.md`) |

```bash
# Ekran görüntüsü modları (res://screenshot.png veya --out=<dosya>)
godot --path . -- --shot              # yarış / takip kamerası
godot --path . -- --shot --menu       # ana menü
godot --path . -- --shot --car-select # showroom
godot --path . -- --shot --t1         # Monza 1. viraj
godot --path . -- --shot --pit        # pit box
godot --path . -- --shot --cockpit    # kokpit
godot --path . -- --shot --touch      # mobil dokunmatik HUD
```

## Android APK

`export_presets.cfg` içinde hazır bir **Android** ön ayarı vardır (arm64-v8a, imzalı debug APK, `com.flyby.motorsports`). Godot 4 dışa aktarma şablonları ve Android SDK build-tools kuruluysa:

```bash
./build_apk.sh                                    # debug APK -> build/FlybyMotorsports.apk
./build_apk.sh build/FlybyMotorsports.apk --export-release
```

Elle:

```bash
godot --headless --path . --export-debug "Android" build/FlybyMotorsports.apk
```

APK'yı cihaza kurmak için: `adb install -r build/FlybyMotorsports.apk`.

> **Durum:** Bu turda gerçek Android APK derlemesi ve fiziksel cihaz testi yapılmadı (Godot ihracat şablonları/Android SDK ortamı bu oturumda doğrulanmadı). Tüm gerçek pencere ölçümleri Windows + GL Compatibility + NVIDIA RTX 5060 üzerinde alındı; mobil performans bütçesi için kalite 0/1/2 profilleri ve düşük segment ayarları hazırdır.

## Proje yapısı

```
scenes/                 main.tscn, car.tscn
scripts/main.gd         yarış yönetmeni: modlar, tur/pit, kamera, ses/profil köprüleri
scripts/gameplay/       race_session, ai_racer, time_attack, ghost_car, ers_system, driver_profile
scripts/render/         render_director (gökyüzü/ışık/atmosfer), post_fx (tam ekran shader)
scripts/shaders/        sky, post_process, flag, led_strip
scripts/fx/             skid_marks, vehicle_fx (duman/toz/sprey/alev/far/disk)
scripts/track/          track.gd (Monza, materyaller), track_dressing.gd (pano/bayrak/seyirci)
scripts/vehicle/        car.gd (fizik), car_profiles.gd (5 profil), car_catalog.gd, car_visual.gd, tire_model.gd
scripts/ui/             main_menu, car_select_menu, pause_menu, hud, touch_controls, results_overlay, ui_theme, ui_fx
scripts/audio/          audio_director.gd (autoload), engine_audio.gd
scripts/camera/         chase_camera.gd (takip/roof-cam/kokpit, menü ve showroom kameraları)
assets/textures/        prosedürel PBR dokular, marka atlası, parçacık dokuları
assets/models/trellis/  TRELLIS.2 araç GLB + WebP dokular + meta (apex_v10, monza_lmh, vortex_gt3, aurora_lmh)
assets/audio/           engine (mevcut CC BY kayıtlar), music (özgün CC0), sfx (özgün CC0)
tools/                  gen_textures.py, gen_branding.py, gen_audio (audio_gen), trellis işleme araçları
tests/                  qa_probe, qa_araclar_probe, modlar_probe, test_driver_profile, lap_driver, perf_probe, ...
docs/                   sürüm/karar/plan, ajan raporları, QA ölçümleri, ekran görüntüleri
```

## Kaggle / TRELLIS.2 araç üretimi

- **Model:** Microsoft TRELLIS.2-4B, Kaggle T4 (`seekout/flyby-trellis-tur3` kernel'i, `seekout/flyby-tur3-refs` referans veri kümesi), 512 pipeline, `decimation_target=300000`, `texture_size=2048`, WebP dokular.
- **Referanslar:** Pollinations ile üretilmiş özgün, markasız AI konsept görselleri (siyah-altın LMH, kırmızı-beyaz Vortex GT3, mavi-gümüş Aurora LMH, beyaz-turkuaz APEX V10 GT3).
- **İşleme hattı (`tools/trellis/process_vehicle.py`):** Tek parça ~285–296k üçgenli ham GLB → gövde ~60k + dört teker × 4000 üçgen (toplam ~76k), tekerlerin ayrılması ve kendi merkezlerine taşınması, çamurluk sınırı temizliği, gerçek ölçek (4.4–4.9 m boy), -Z ileri yönelim, 2048² WebP dokuların korunması. Her araç için `*.meta.json` içinde teker merkezleri/yarıçapları ve gövde ölçüleri vardır.
- **Lisans/atıf:** TRELLIS.2 çıktıları bu proje için `seekout` Kaggle hesabında üretilmiştir; referans görseller AI ile üretilmiş özgün konseptlerdir. Ayrıntılar `docs/ajan-raporu-araclar.md` ve `tools/trellis/README.md`.

## Lisanslar ve atıflar

- **Araç modeli (Midnight Velocity):** "Midnight Velocity" — [Meshy](https://www.meshy.ai/s/yh45Se) üzerinde `ademwolf12345` tarafından, **CC BY 4.0**. Model Flyby Motorsports için GLB'ye dönüştürülüp gövde/tekerlek olarak ayrıldı ve doku/UV düzenlendi.
- **Yeni araç modelleri (APEX V10 GT3, FLYBY Hypercar LMH, Vortex GT3, Aurora LMH):** Bu proje için Microsoft **TRELLIS.2-4B** ile üretildi; referanslar AI konsept görselleridir. Üçüncü taraf marka/logosu içermez.
- **Pist kiti modelleri:** Grab3D "Cozy Race Track Kit" (Kenney tasarımı) — **CC0**. Tribün, pit garajı, başlangıç portalı, lastik bariyeri ve tel örgü.
- **Yazı tipleri:** Titillium Web ve Rajdhani — **SIL Open Font License 1.1**.
- **Motor sesi:** "2008 BMW M3 E92 S65 Exhaust Sound Recordings (Raw WAV Files)" — Nate Lee, **CC BY 4.0** (https://archive.org/details/2008-bmw-m3-e92-s65-exhaust-sound-recordings). Loop'lara ayrılmış, yüksek geçiren filtre/RMS normalleştirme/perde sabitleme uygulanmış ve OGG Vorbis'e kodlanmıştır. Yeni V10/LMH profilleri bu kayıtların perde/EQ/lowpass işlemleriyle türetilmiş prosesleridir.
- **Lastik kayma sesi:** "Car Tire Squeal / Skid Loop" — audible-edge (Tom Haigh), qubodup tarafından loop'lanmış, **CC BY 3.0** (https://opengameart.org/content/car-tire-squeal-skid-loop). Kazanç ayarı ve OGG Vorbis kodlaması yapılmıştır. Ayrıntılı lisans metni `assets/audio/engine/LICENSE.txt` içindedir.
- **Yeni soundtrack ve SFX (v2.0):** "Midnight Grid", "Full Throttle Grid", "Clockwork Apex", "Chequered Flag" ve 16 SFX/ambiyans dosyası — Flyby Motorsports için kodla sentezlenmiştir, **CC0 1.0** (`assets/audio/music/LICENSE.txt`, `assets/audio/sfx/LICENSE.txt`).
- **Prosedürel dokular, pano grafikleri, UI ikonları ve araç VFX dokuları:** Bu proje için kodla üretilmiştir (`tools/gen_textures.py`, `tools/gen_branding.py`, `scripts/ui/ui_fx.gd`); proje lisansı kapsamında serbestçe kullanılabilir.
- **Oyun motoru:** [Godot Engine](https://godotengine.org) — MIT.

> Meshy modeli CC BY 4.0 olduğu için yeniden dağıtımda yukarıdaki atıf korunmalıdır. Mevcut V8 ve lastik kayıtlarının CC BY atıfları da korunmuştur.

## Bilinen sınırlar

- Android APK derlemesi/fiziksel cihaz testi bu turda yapılmadı; performans ölçümleri masaüstü GL Compatibility ile sınırlıdır.
- AI rakipleri kinematik spline sürücüleridir (fizik gövdesi değildir); oyuncu ısrarla içlerine sürerse görsel örtüşme olabilir, oyun fizigi bozulmaz.
- Yeni müzik/SFX teknik olarak (tepe/RMS/loop süreklilik/örnekleme) doğrulandı ancak öznel dinleme yapılmadı.
- TRELLIS.2 modelleri gerçek zamanlı mobil için 76k üçgene indirgenmiştir; yakın plan incelemede tekerlek çevresi sadeleştirme izleri görülebilir.
- Ayrıntılı turbo/şanzıman hasarı, çoklu pist, çevrimiçi çok oyunculu mod ve mağaza/APK yayınlama kapsam dışıdır.

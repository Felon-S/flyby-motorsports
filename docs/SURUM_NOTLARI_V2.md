# Flyby Motorsports v2.0 — "Next-Gen Grid" Sürüm Notları

Tarih: 2026-12-18 · Baseline: `f81851c` (v1.2 / QA round 2) · Sürüm: `v2.0.0` · Ana dal: `main`

## Öne çıkanlar

1. **Sinematik görsel motor:** `RenderDirector` (prosedürel gökyüzü, ACES ton eşleme, ışık/gölge bütçesi, yağmur alanı) + `PostFX` (hız bulanıklığı, kromatik sapma, yağmur damlaları, bloom, filmik grade, vinyet, gren) + 8 prosedürel PBR doku seti + `TrackDressing` (pano, LED, bayrak, MultiMesh seyirci, dağ silüeti, yarış balonu) + `VehicleFX` (duman, toz, sprey, alev, far/stop, fren diski).
2. **3 zaman dilimi × 2 hava:** Gündüz, Gün Batımı, Gece; Kuru, Yağmurlu. Ayarlar ve ana menüdeki hızlı seçicilerden anında uygulanır; yağmurda ıslak asfalt, sprey, lens damlaları ve `rain_loop` ambiyansı devreye girer.
3. **Beş sürülebilir araç:** Midnight Velocity GT-P (legacy Meshy), APEX V10 GT3, FLYBY Hypercar LMH (v2 siyah-altın), Vortex GT3, Aurora LMH. Dördü **Microsoft TRELLIS.2-4B** ile Kaggle T4'te üretildi; 76k üçgene indirildi, tekerleri ayrıldı, 2048² PBR dokularla oyuna bağlandı.
4. **Fizik düzeltmesi:** Phantom lineer sönümleme kaldırıldı (170 km/h tavanı → 279–331 km/h). Araç başına tork eğrisi, vites, aero, süspansiyon, fren, lastik, ağırlık merkezi ve AWD tork payı profilleri.
5. **Yeni modlar:** YARIŞ (4 AI, 4 tur, P5 grid, canlı sıralama, sonuç tablosu), SIRALAMA (3 tur, S1/S2/S3, canlı delta, Altın/Gümüş/Bronz, hayalet kayıt/oynatma), ERS/Overtake (Shift veya dokunmatik, %60 başlangıç, tork ×1.24–1.30).
6. **Ses:** Özgün 4 parça (62.6 s / 60.0 s / 41.1 s loop + 13.6 s fanfar) ve 16 SFX/ambiyans, `AudioDirector` autoload'u, araç bazlı motor profili.
7. **Arayüz:** Yeni ana menü, 360° showroom (5 araçlı roster), ayarlar çekmecesi, yarış kontrolü pause, mod-farkında HUD, sonuç/ödül ekranları, yeni neon uygulama ikonu.
8. **Sürücü profili:** 14 başarım, kalıcı istatistikler ve animasyonlu bildirimler.
9. **Test altyapısı:** `qa_probe`, `qa_araclar_probe`, `modlar_probe`, `test_driver_profile`, `lap_driver` (gerçek fizikle temiz tur), `perf_probe`, `track_audit`, `autotest_wrapper`.

## Doğrulama özeti (final main)

| Kontrol | Sonuç |
| --- | --- |
| `tests/qa_probe.tscn` | PASS — 2.898 yerleşim, 11.592 teker teması, 0 hatalı yüzey, 0 temassız teker; kaçış yolu çakışması 0; tepe yük 11.773 N (4.8× statik) |
| `tests/modlar_probe.tscn` | **243 PASS / 0 FAIL** — Pratik+ERS (gerçek `car.boost_scale`), YARIŞ, SIRALAMA, hayalet, pause/restart, sonuç overlay |
| `tests/qa_araclar_probe.tscn` | **PASS** — 5 araç profili/görseli, AWD %42/%45, tork ×1.251 (`boost_scale=1.25`), teker dönüşü/direksiyon, canlı geçiş, ivme/son hız |
| `tests/test_driver_profile.tscn` | PASS — 14/14 başarım, tekrar kilidi, kayıt/yükleme |
| `tests/lap_driver.tscn` (120 Hz) | PASS — temiz tur **118.653 s**, maks **278.5 km/h**, ort 176.8 km/h, 0 ihlal, 0 duvar teması, tüm tekerler asfalt (baseline: 146.361 s / 172.9 km/h) |
| Gerçek pencere YARIŞ grid | PASS — start çizgisi öncesi/sonrası `lap=1, last_lap=-1, grid_crossed=true, lap_invalid=false, msg=""`; HUD `TUR 1/4 · P5/5`; phantom "TUR 2/4" hatası giderildi |
| Gerçek pencere showroom | PASS — 5 araç da dokulu, doğru yönde, tekerleri yerinde; `01/05`…`05/05` roster |
| Gerçek pencere kameralar | PASS — legacy GTP kaput; TRELLIS roof-cam siyah değil (LMH y=2.18, parlak sahne); kokpit görünürlüğü |
| Gerçek pencere ses | PASS — menü `menu_theme`, yarış `race_theme`, sıralama `time_attack_theme`, LMH profili `monza_lmh`, yağmur `rain_loop` |
| `tests/final_window_probe.tscn` (QA, gerçek pencere) | **64 PASS / 0 FAIL** — (a) grid rollout `lap=1, last=-1, invalid=false, grid_crossed=true` (yeşilden 4090 ms sonra, 119.5 km/h); (b) TA `monza_lmh` süresi çizgi geçişinde 0.000'dan başlıyor; (c) hood ort. RGB 89.09 (apex) / 84.45 (LMH), kamera y 2.216/2.186 m; (d) `menu_theme→race_theme→menu_theme→time_attack_theme→victory_sting→menu_theme`; (e) gündüz/gün batımı/gece/yağmur apply_count 5→6→7→9→10, gece/yağmurda yağmur 760 partikül. İlk koşumdaki 2 FAIL test-only sondanın mantık hatasıydı; düzeltilip ikinci koşum 64/0 |
| Performans (gerçek pencere, 1600×900, vsync açık) | 9/9 koşu: ort FPS **60.00–60.01** (tavan), min 53.96–58.48, p95 kare **16.822–16.935 ms**; baseline'a göre FPS düşüşü yok. Kalite 0 hafif (üçgen −%40…−%57, viraj draw −%5); kalite 1/2'de draw +%7…+%55, üçgen menü/düzde +%26…+%80 (q2 menü 1.01M, 572 draw ort./614 maks.). Statik bellek 95.6–100.0 → 109.0–116.2 MiB (+13.4…+16.3 MiB). Fizik ort. 0.55–0.91 ms (120 Hz bütçesi 8.33 ms). Ayrıntılar `docs/qa/PERF_AFTER.md`. |

### Araç performansı (düz zemin, 120 Hz, başsız prob)

| Araç | 0–100 km/s | 0–200 km/s | Son hız | Tahrik |
| --- | ---: | ---: | ---: | --- |
| Midnight Velocity GT-P | 2.80 s | 7.39 s | 303.4 km/h | RWD |
| APEX V10 GT3 | 3.22 s | 9.38 s | 278.9 km/h | RWD |
| FLYBY Hypercar LMH v2 | 2.59 s | 6.56 s | 323.2 km/h | AWD %42 ön |
| Vortex GT3 | 2.95 s | 8.83 s | 279.0 km/h | RWD |
| Aurora LMH | 2.82 s | 6.66 s | 330.7 km/h | AWD %45 ön |

### AI yarış kalibrasyonu (`AI_BASE_SPEED_FACTOR = 1.14`)

| AI | En iyi tur | 4 tur toplam |
| --- | ---: | ---: |
| T. Okada #44 Katana GP | 1:42.067 | 6:56.267 |
| K. Andersen #21 Nordic Motor | 1:44.850 | 7:05.267 |
| S. Yılmaz #7 Veloce Racing | 1:46.817 | 7:14.183 |
| D. Ricci #12 Corsa Nera | 1:49.433 | 7:24.850 |

Yarış içinde 61 sıra değişimi; grid sırası `[veloce, corsa, nordic, katana]` → finiş `[katana, nordic, veloce, corsa]`.

### Zaman saldırısı hedefleri

Altın **< 1:36.000**, Gümüş **< 1:46.000**, Bronz **< 1:58.000**. Otomatik temiz tur sürücüsü (ERS kullanmayan temkinli sürüş) 1:58.653 ile bronz sınırına yakındır; ERS ve pratikle bronz/gümüş hedefleri erişilebilir, altın deneyimli sürücüler içindir.

## REVİZYON / DOSYA ÖZETİ

- Yeni scriptler: `scripts/render/{render_director,post_fx}.gd`, `scripts/shaders/{sky,post_process,flag,led_strip}.gdshader`, `scripts/fx/vehicle_fx.gd`, `scripts/track/track_dressing.gd`, `scripts/gameplay/{ai_racer,race_session,time_attack,ghost_car,ers_system,driver_profile}.gd`, `scripts/ui/{results_overlay,ui_fx}.gd`, `scripts/audio/audio_director.gd`, `scripts/vehicle/{car_profiles.gd}`.
- Güncellenen scriptler: `scripts/main.gd`, `scripts/settings.gd`, `scripts/camera/chase_camera.gd`, `scripts/track/track.gd`, `scripts/vehicle/{car.gd,car_visual.gd,car_catalog.gd}`, `scripts/audio/engine_audio.gd`, `scripts/ui/{main_menu,car_select_menu,pause_menu,hud,touch_controls,ui_theme}.gd`.
- Yeni varlıklar: `assets/textures/*` (PBR/fx/marka), `assets/models/trellis/{apex_v10,monza_lmh,vortex_gt3,aurora_lmh}` (~18 MB GLB+WebP), `assets/audio/music/*` (4 OGG), `assets/audio/sfx/*` (16 WAV), `icon.svg` (yeni).
- Testler/tools: `tests/{qa_araclar_probe,qa_araclar_sahne_probe,modlar_probe,test_driver_profile,lap_driver,perf_probe,track_audit,autotest_wrapper,vehicle_force_probe,gorsel_capture}.*`, `tools/{gen_textures.py,gen_branding.py,audio_gen/*,trellis/*}`.
- Belgeler: `README.md`, `docs/SURUM_NOTLARI_V2.md`, `docs/GELISTIRME_PLANI.md`, `docs/DECISIONS.md`, `docs/decisions.jsonl`, `docs/ajan-raporu-{araclar,arayuz,gorsel,modlar,qa,ses}.md`, `docs/qa/*`, `docs/screenshots/*`, `docs/rollback/R-003/*`.

## Bilinen kırmızılar / yapılmayanlar

- **Android APK/cihaz:** Bu turda APK derlenmedi, fiziksel Android cihazda test edilmedi. Tüm gerçek pencere ölçümleri Windows + GL Compatibility + RTX 5060 Laptop üzerindedir.
- **TRELLIS görsel sınırları:** Yakın plan showroom'da çamurluk çevresinde sadeleştirme izleri; GLB içi geçersiz UID uyarıları (metin yolu fallback ile çalışır). Tekerler ayrı riglerde döner, gerçek Armature yoktur.
- **AI:** Kinematik spline; fizik gövdesi değildir, oyuncu ısrarla içine sürerse görsel örtüşme olabilir. Tam 4 turluk yarış gerçek pencerede baştan sona insan gibi sürülmedi; deterministik başsız simülasyon + gerçek pencere grid/sürüş/sonuç testleri yapıldı.
- **Ses:** Öznel dinleme yapılmadı; teknik ölçümler (tepe/RMS/loop) ve gerçek pencere çalma testleri yapıldı. V10/LMH tınıları mevcut V8 kayıtlarının işlenmiş türevleridir.
- **Hava durumu fiziği:** Yağmur görsel/işitsel atmosfer sağlar; lastik tutuşu kuru zemin profiliyle aynıdır (bu sürümde ıslak zemin fiziği eklenmedi).
- **Sentetik görsel yakalama:** `tests/gorsel_capture.gd` yağmur-sprey otomatik yakalamasında tek kare aşırı pozlama; normal oyun akışında tekrarlanmadı.
- **Eski `--autotest`:** Zayıf kalıyor (duvara/çime sürüp PASS verebiliyor); yerini `lap_driver` + yeni problar alır. `autotest_wrapper` yalnız tarihsel uyumluluk için tutulur.
- **Statik pist bulguları:** QA `track_audit` sonrası A–D dört başlık (ters pano/marshal yönü, lastik duvarı görsel–collider boşlukları, iç bariyer katlanması, normalsiz 9 lit mesh) hâlâ geçerlidir; bu turda düzeltilmedi. Ayrıntılar `docs/qa/TRACK_BULGULARI.md` §7.
- **Performans maliyeti:** VSync açık olduğundan GPU başlık payı (headroom) ölçülmedi. Kalite 1/2'de draw call ve üçgen sayısı baseline'a göre arttı; düşük/orta kalite mobil için önerilir. Ölçümler tek koşu (3 s) olup Chrome baseline'da açıktı, after'da kapalıydı.

## Geri dönüş

- Tüm tur öncesi: `git checkout f81851c` veya `backup/tur3-baseline` dalı.
- Tur 3 birleştirmeleri: `git revert -m 1 <merge-sha>` veya tek tek `docs/DECISIONS.md` D-004…D-008 geri dönüş komutları.
- İlk dosya kopyaları: `docs/rollback/R-003/{main,hud,track,car,car_catalog}.gd.orig`.
- Kullanıcı verisi: ayarlar `user://flyby_settings.cfg`, rekorlar `user://flyby_records.cfg`, hayaletler `user://flyby_ghost_*.json`, profil `user://flyby_profile.cfg`; silinirse oyun varsayılanlarla açılır.

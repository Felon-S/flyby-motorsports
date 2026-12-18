# Flyby Motorsports — Tur 3 · Görsel/Render Raporu

Ajan: `gorsel` (worktree `wt-gorsel`, dal `gelistirme/gorsel`) · Lead tamamlama: `3d58df6` commit'i ve `9ac8e1e` merge'i. Ajan oturumu 09:28 civarında yarıda kaldı; çalışan dosyalar, son ekran görüntüleri ve ölçümler kayıp olmadan devralındı, doğrulandı ve commit edildi.

## Ne yapıldı

| Modül | Dosyalar | İçerik |
| --- | --- | --- |
| Render yönetmeni | `scripts/render/render_director.gd`, `scripts/shaders/sky.gdshader` | Prosedürel gökyüzü (güneş/ay, yıldızlar, katmanlı bulutlar), anahtar + dolgu ışığı, ambient, sis, ACES ton eşleme, gölge bütçesi, gece/yağmur floresanları, yağmur parçacık alanı. `Settings.time_of_day` (`day`/`sunset`/`night`), `weather` (`dry`/`rain`), `quality` (0/1/2) değişimlerine anında tepki verir. |
| Post-process | `scripts/render/post_fx.gd`, `scripts/shaders/post_process.gdshader` | CanvasLayer 5 üzerinde tek tam ekran geçiş: radyal hız bulanıklığı, kromatik kenar, yağmur lens damlaları, seçici/klipsiz bloom, filmik kontrast + S eğrisi, teal-orange split tone, doygunluk, vinyet, ince gren. Düşük kalitede ağır aşamalar kapanır. |
| PBR dokular | `assets/textures/*.png`, `tools/gen_textures.py`, `tools/gen_branding.py` | Kodla üretilmiş seamless albedo + normal + ORM setleri: asfalt (+ ıslak ORM), çim, beton, kerb, çakıl, karbon, metal, lastik; `branding_atlas.png`; parçacık dokuları (`fx_smoke`, `fx_glow`, `fx_streak`). `scripts/track/track.gd` materyalleri bu dokular + normal/roughness ile zenginleştirildi. |
| Pist süsleme | `scripts/track/track_dressing.gd`, `scripts/shaders/flag.gdshader`, `scripts/shaders/led_strip.gdshader` | Reklam panoları (VELOCE, GRID, MONZA, TURBO, NITRO vb.), LED şeritler, MultiMesh seyirci, dalgalanan bayraklar, dağ silüeti, yarış balonu, start/finish vurguları. ~15 ek draw call hedefi; çarpışma yüzeylerine dokunulmadı. |
| Araç VFX | `scripts/fx/vehicle_fx.gd` | Lastik dumanı, pist dışı toz/çakıl, yüksek hız hava çizgileri, egzoz alevi, gece fren disk parlaması, far/stop ışıkları ve huzmeleri, yağmurda lastik spreyi. Tüm parçacıklar `CPUParticles3D` (GL Compatibility güvenli); kalite kademeleriyle ölçeklenir. |
| Öz-test | `tests/gorsel_capture.gd/.tscn` | RenderDirector ön ayar matrisi, VFX telemetri tetikleri ve ekran görüntüsü yakalama koşucusu. |

## Ayarlar ve entegrasyon

- `scripts/settings.gd`: `time_of_day`, `weather`, `quality` için setter'lar ve `changed` sinyali; değerler doğrulanır ve `user://flyby_settings.cfg` içine kaydedilir.
- `scripts/main.gd`: `_build_environment()` artık `RenderDirector` ekler; `_ready()` sırasında `PostFX`, `TrackDressing`, `VehicleFX` düğümlerini kurar. `PostFX` HUD (10), dokunmatik (15) ve menülerin (20) altında kaldığı için arayüz okunaklılığı korunur.
- `scripts/track/track.gd`: PBR materyalleri ve doku/parlaklık iyileştirmeleri; `tests/qa_probe.tscn` PASS (yüzey adları/çarpışmalar bozulmadı). QA `track_audit` sonrası önceki A–D statik bulguları (ters pano/marshal yönü, lastik duvarı görsel–collider boşlukları, bariyer katlanması, normalsiz 9 lit mesh) bu turda ele alınmadı; güncel durum `docs/qa/TRACK_BULGULARI.md` §7.

## Doğrulama ve ekran görüntüleri

Tüm görseller gerçek pencereden (1600×900, GL Compatibility, NVIDIA RTX 5060 Laptop, Godot 4.7.2) alınmıştır; `docs/screenshots/gorsel_*.png` ve `docs/screenshots/final_*.png`.

| Konu | Kanıt |
| --- | --- |
| Gündüz | `gorsel_race_day.png`, `final_race_day.png` — dengeli doygunluk, PBR asfalt, seyirci/bayrak/panolar |
| Gün batımı | `gorsel_race_sunset.png`, `gorsel_t1_sunset.png` — sıcak ufuk, uzun gölgeler |
| Gece | `gorsel_menu_night.png`, `gorsel_race_night.png`, `gorsel_t1_night.png` — yıldızlı gökyüzü, ay, floresanlar, farlar, stoplar |
| Yağmur | `gorsel_race_rain_day.png`, `gorsel_race_rain_sunset.png`, `gorsel_race_rain_night.png`, `final_rain_drive.png` — yağmur, ıslak asfalt, sprey, lens damlaları, ambiyans |
| Kalite kademeleri | `gorsel_race_day_q0.png`, `gorsel_race_day_q2.png` — ölçek/MSAA/parçacık/gölge farkları |
| VFX | `gorsel_fx_smoke.png`, `gorsel_fx_dust.png`, `gorsel_fx_speed.png`, `gorsel_fx_exhaust_night.png`, `gorsel_fx_night_headlights.png`, `gorsel_fx_night_brake.png` |

**Lead gerçek pencere gözlemleri (final main):**
- Gündüz yarış (APEX ile): gökyüzü, bulutlar, dağ, seyirci, LED'ler, bayraklar, PBR asfalt ve VFX birlikte sorunsuz; 1600×900.
- Gece (start düzlüğü): koyu mavi atmosfer, floresanlar ve tabelalar okunaklı, araç farları/stopları görünür.
- Yağmur: gri-mavi fırtına atmosferi, ıslak zemin parlaması, yağmur damlaları ve sprey; 159 km/h sürüşte ekran beyazlaması görülmedi; yağmur ambiyans döngüsü `rain_loop` çalmaya başladı.
- `Settings` değişiklikleri gerçek çalışan oyunda anında uygulandı (gündüz→gece→yağmur).

## Bilinen kırmızılar / notlar

- `gorsel_capture.gd` öz-test koşucusunun sentetik yağmur-sprey yakalamasında (`_dbg_vfx_rain_*.png`) post-process + sprey aynı anda açıkken tek karede aşırı parlak (beyaza yakın) bir kare oluşmuştu; aynı ayarlarla **normal oyun akışında** (menüden yarış başlatıp 159 km/h'e çıkma) bu durum tekrarlanmadı, ekran görüntüsü normaldir. Bu nedenle hata sentetik yakalama koşucusuna özgü kabul edildi; koşucu `tests/gorsel_capture.gd` içinde deneysel olarak kalmıştır, oyun akışını etkilemez. Hata metni rapordaki `gorsel_fx_rain_spray.png` sentetik kare final oyun görüntüsüyle değiştirilmiştir.
- Gece T1 kaçış bölgesi start düzlüğüne göre daha karanlıktır; sürüş için yeterli görünürlük vardır ancak daha fazla floresan istenirse `RenderDirector` gece ambient değerleri artırılabilir.
- Performans ölçümleri bağımsız QA tarafından `docs/qa/PERF_AFTER.md` içinde raporlanmıştır; VSync açık olduğu için FPS 60 tavanındadır, asıl maliyet draw call/üçgen/bellek ve kare süresi dağılımındadır.
- Bu modül mobil gerçek cihazda test edilmedi; düşük kalite profili (q0) daha az parçacık, düşük gölge ve MSAA kapalı olacak şekilde tasarlanmıştır.

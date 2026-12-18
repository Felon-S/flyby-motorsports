# Flyby Motorsports — Karar Kaydı (Tur 3 / v2.0)

## D-003 — Otonom "Next-Gen Grid" turu
Karar: 6 saatlik turda (08:22–14:22) görsel yenileme, TRELLIS.2 araçları, yeni modlar (Yarış, Sıralama, ERS), ses/arayüz, profil ve optimizasyon paralel worktree ajanlarıyla yürütülür; çıktı `main` + `v2.0.0` etiketiyle GitHub'a gönderilir. Kullanıcı 12:07'de ek süre verdi.
Gerekçe: Kullanıcı "kendini agentlere bağla, çalış, dokuları iyi yap, kaliteyi artır, bir sürü şey ekle, her şeyi optimize et, harika dursun, Kaggle/TRELLIS.2 kullan, GitHub'da istediğin gibi yap, en son cihazımı kapat" dedi.
Geri dönüş: `git checkout f81851c` / `backup/tur3-baseline` dalı; ilk kopyalar `docs/rollback/R-003/*.orig`.

## D-004 — TRELLIS.2 araç hattı
Karar: Kaggle `seekout/flyby-trellis-tur3` (T4) üzerinde TRELLIS.2-4B ile siyah-altın LMH v2, Vortex GT3 ve Aurora LMH üretilir; dördüncü araç APEX V10 GT3 önceki tur çıktısından alınır. Tek parça ~285–296k üçgenli ham mesh'ler gövde ~60k + 4×4k teker olacak şekilde Blender ile kesilir, gerçek ölçeğe getirilir ve `CarVisual`/`CarProfiles` ile oyuna bağlanır.
Gerekçe: Kullanıcı açıkça "TRELLIS 2 kullan" dedi; mevcut LMH çıktısı görsel olarak zayıftı, ayrıca oyunda yalnız GTP sürülebiliyordu ve "bir sürü şey ekle" istendi.
Geri dönüş: `git revert c204b12` / `assets/models/trellis/{monza_lmh,vortex_gt3,aurora_lmh}` kaldır; `car_catalog.gd` önceki kilitli haline döner.

## D-005 — Fizik: phantom lineer sönümleme ve çoklu profil
Karar: `PrototypeCar._ready()` içinde `linear_damp_mode = DAMP_MODE_REPLACE`, `linear_damp = 0.0`; araç başına `CarProfiles` (kütle, tork eğrisi, vites, aero, süspansiyon, lastik, AWD payı) uygulanır. QA'nın 170 km/h tavanı bulgusu üzerine aero drag tek direnç yapılır; AI hızı yeni fiziğe göre 1.14'e kalibre edilir.
Gerekçe: Godot proje varsayılanı + eski 0.02 sönümleme 170 km/h'te ~5.6 kN geri çekme üretiyordu; 5./6. vites kullanılamıyordu.
Geri dönüş: `git show f81851c:scripts/vehicle/car.gd` geri yüklenir; AI sabiti eski 1.17'ye alınır.

## D-006 — Yeni modlar, ERS ve grid rollout düzeltmesi
Karar: YARIŞ (4 kinematik AI, 4 tur, sonuç overlay), SIRALAMA (3 tur, sektör/delta/madalya/hayalet), ERS (Shift + dokunmatik toggle, `boost_scale` 1.24–1.30) eklenir. YARIŞ gridinde oyuncu start çizgisinin gerisinde başladığı için ilk çizgi geçişi `_race_grid_crossed` ile "tur 1 başlangıcı" sayılır; hayalet tur tamamlanmaz.
Gerekçe: Gerçek pencere testinde grid çıkışı `TUR 2/4` ve hatalı "TUR GEÇERSİZ" üretiyordu; modlar ve ERS kullanıcının "bir sürü şey ekle" isteğinin çekirdeği.
Geri dönüş: `git revert 5225b61` (grid fix) veya `gelistirme/modlar` dalını geri al; eski pratik akışı korunur.

## D-007 — Görsel ön ayarlar ve sentetik test istisnası
Karar: `Settings.time_of_day` (day/sunset/night) ve `weather` (dry/rain) görsel+işitsel atmosferi değiştirir; kuru zemin fizik profili değiştirilmez. `RenderDirector`/`PostFX`/`TrackDressing`/`VehicleFX` main tarafından eklenir (yeni autoload yok). Görsel ajanın sentetik yağmur-sprey yakalama koşucusundaki tek kare aşırı pozlama, normal oyun akışında tekrarlanmadığı için oyun hatası sayılmaz; koşucu deneysel kalır.
Gerekçe: Kullanıcı "dokuları iyi yap, kaliteyi artır, harika dursun, her şeyi optimize et" dedi; GL Compatibility mobil hedefli olduğundan ağır efektler kalite kademeleriyle kısılır.
Geri dönüş: `git revert 3d58df6` / `9ac8e1e`; eski `_build_environment` ve temel materyaller kalır.

## D-008 — Profil, ses ve bellek
Karar: `DriverProfile` (14 başarım, kalıcı istatistik, kendi CanvasLayer bildirimleri) ve `AudioDirector` autoload'ları eklenir; `AudioDirector` mod/track/SFX/hava/ERS/rüzgar yönetimini yapar, `DriverProfile` yalnızca gerçek pencerede ve test dışı oturumlarda kayıt tutar. Tüm yeni müzik/SFX kodla sentezlenir (CC0).
Gerekçe: Kalıcı ilerleme ve tam ses deneyimi kullanıcının "harika dursun" beklentisini güçlendirir; testlerin kullanıcı profilini kirletmemesi gerekir.
Geri dönüş: `git revert b1c4cbb` / `38435ae`; autoload satırları ve dosyalar kaldırılır.

## D-009 — Yayın ve cihaz kapatma
Karar: Tüm dallar `main`'de birleştirilir, `v2.0.0` etiketi atılır, GitHub'a push edilir ve Chrome'da depo sayfasında doğrulanır. Kullanıcının açık isteğiyle ("en son cihazımı kapat") iş bitiminde cihaz zamanlanmış kapanma komutuyla kapatılır.
Geri dönüş: Push öncesi `backup/tur3-baseline` dalı ve `f81851c` mevcuttur; kapatma `shutdown /a` ile iptal edilebilir.

# Flyby Motorsports — Tur 3 Geliştirme Planı (otonom 6 saat)

Başlangıç: 2026-12-18 08:22 (Europe/Istanbul) · Hedef bitiş: 14:22 · Baseline commit: `f81851c` (`baseline-tur3-f81851c`, `backup/tur3-baseline`)

## Hedef oyun

- **Tür:** Fizik tabanlı GT prototip yarış simülasyonu (Godot 4.7.2, GL Compatibility, 1600×900 yatay, Android hedefli).
- **Mevcut durum (baseline):** 1 pist (Monza 5.79 km, 2897 örnek), 1 sürülebilir araç (Midnight Velocity GT-P), 2 kilitli katalog aracı, serbest antrenman + pit + showroom. `tests/qa_probe.tscn` PASS (3 şerit, 11.592 teker teması); gerçek pencere draw call 111 / obje 513 / bellek ~100 MB; görsel dil düz ve soluk (tek renkli asfalt/çim, düz gökyüzü, düşük kontrast, post-process yok).
- **Tur 3 hedefi:** "Next-Gen Grid" sürümü — çok daha zengin ve sinematik görsel dil, gelişmiş dokular/atmosfer, birden çok sürülebilir araç (Kaggle TRELLIS.2 ile üretilen/iyileştirilen modeller dahil), yeni oyun modları (Yarış + Sıralama/Zaman Saldırısı), ERS/boost, hayalet tur, yeni ses/müzik katmanı, mobil için optimizasyon ve otomatik testler.
- **Kabul çıtası:** Her özellik üç katman: (1) sözleşme/otomatik test, (2) gerçek giriş/gerçek sahne bağlantısı, (3) gerçek pencereden ekran görüntüsü + sayısal ölçüm (FPS/draw call/tur süresi vb.). Görülmeyen değişiklik "bitti" sayılmaz.
- **Platform / lisans:** Yalnızca kodla üretilmiş veya lisansı yazılı varlıklar; yeni üretilen TRELLIS.2 araçları bu proje için Kaggle hesabı `seekout` üzerinde üretilir. Mevcut CC BY / CC0 / OFL atıfları README'de korunur.

## Kaynaklar ve sınırlar

| Kaynak | Durum |
| --- | --- |
| Donanım | AMD Ryzen 5 240 (6C/12T), 23.3 GB RAM, RTX 5060 Laptop 8 GB (Chrome ~3 GB VRAM kullanıyor), C: 7.4 GB boş |
| Godot | 4.7.2 `C:\Tools\Godot\4.7.2\godot.exe`; yalnızca `godot_*` araçlarıyla başlatılır; tur sonunda enjekte autoload silinir |
| Kaggle | CLI 2.2.5, kullanıcı `seekout` OAuth geçerli; T4 GPU; çalışan eski kernel yok |
| Yardımcı araçlar | Python 3.12 (numpy, PIL, trimesh, pymeshlab, scipy, cv2, torch), Blender 4.5.17 (`C:\Tools\Blender\blender-4.5.17-windows-x64\blender.exe`), Node, git + GCM (push yetkisi önceki turda doğrulandı) |
| Git | `origin` = https://github.com/Felon-S/flyby-motorsports ; `main` = f81851c ; çalışma dalları `gelistirme/*`, her ajan kendi worktree'sinde |

## Ekip ve dosya sahipliği (çakışmasız worktree'ler)

| Ajan | Worktree / dal | Sahiplik | Teslim |
| --- | --- | --- | --- |
| lead | `flyby-motorsports` / `main` | Entegrasyon, `scripts/main.gd`, nihai doğrulama, GitHub, README | sürüm + push |
| gorsel | `wt-visual` / `gelistirme/gorsel` | `scripts/render/*`, `scripts/fx/*`, `scripts/shaders/*`, `assets/textures/*`, `scripts/track/track_dressing.gd`, `track.gd` (materyal/pist düzeltmeleri), `main.gd:_build_environment` | görsel motor + pist süsleme |
| araclar | `wt-vehicles` / `gelistirme/araclar` | Kaggle TRELLIS.2 üretimi, `assets/models/trellis/*`, `scripts/vehicle/*`, araç GLB işleme araçları (`tools/`), `car_catalog` | 2 yeni sürülebilir araç + profil |
| modlar | `wt-gameplay` / `gelistirme/modlar` | Yeni `scripts/gameplay/*`, `scripts/vehicle/car.gd` (ERS vb.), `scripts/ui/hud.gd`, `scripts/ui/touch_controls.gd`, `scripts/main.gd` (oturum/yarış mantığı) | Yarış (AI), Sıralama/Zaman Saldırısı, hayalet, ERS |
| arayuz | `wt-ui` / `gelistirme/arayuz` | `scripts/ui/main_menu.gd`, `car_select_menu.gd`, `pause_menu.gd`, `ui_theme.gd`, `assets/ui/*` | premium menü/showroom/ayarlar |
| ses | `wt-audio` / `gelistirme/ses` | `scripts/audio/*` (yeni müzik/SFX yönetmeni), `assets/audio/music/*`, `assets/audio/sfx/*`, `tools/audio_gen/*` | özgün soundtrack + SFX |
| qa | `wt-qa` / `gelistirme/qa` | `tests/*` yeni testler/sürücü, `docs/qa/*`, ölçüm raporu; `track.gd` düzenlemez (bulgu raporlar) | otomatik tur sürücüsü, performans ölçümü |

> Her ajan yalnızca kendi worktree'sinde çalışır; `main` çalışma ağacına ve diğer worktree'lere yazmaz. Commit'ler kendi dalına atılır. Lead çakışmaları çözer, testleri tekrar çalıştırır.

## Kilometre taşları ve kabul kriterleri

### M1 — Keşif ve TEMEL (08:22–08:55)
- Baseline etiketleri, geri alma kopyaları, plan; Kaggle durumu; mevcut ekran görüntüsü.
- **Doğrulama:** `qa_probe` PASS; baseline menü görüntüsü; worktree'ler açıldı.

### M2 — TRELLIS.2 araç üretimi (08:55–10:15, Kaggle arka planda)
- Yeni/iyileştirilmiş araç referansları (aydınlık stüdyo, net siluet); Kaggle T4'te TRELLIS.2-4B ile en az 2 yeni araç (FLYBY LMH v2 siyah-altın; + bonus Hyper/GT sınıfı), 2048 doku; GLB indirilir, doğrulanır, önizleme alınır.
- **Doğrulama:** kernel COMPLETE, GLB `trimesh` yüklemesi, üçgen/doku sayısı, dört açı önizleme.

### M3 — Görsel devrim (08:55–11:30)
- Yeni gökyüzü/atmosfer (gündüz, altın saat, gece, yağmur), ton eşleme + renk düzenleme + bloom/glow (destekleniyorsa) + vinyet/hız bulanıklığı; PBR yol/çim/kerb/gravel dokuları; lastik dumanı, kıvılcım, egzoz alevi, yağmur damlaları, ıslak zemin parlaklığı; LED branda/panolar, bayraklar, seyirci, ışıklandırma; menü/showroom sinematik ışık.
- **Doğrulama:** gerçek pencere ekran görüntüleri (menü, yarış, gece, yağmur, showroom), FPS/draw call ölçümü; kalite ayarı düşük/orta/yüksek farkı.

### M4 — Yeni araçlar (09:30–12:00)
- APEX V10 GT3 + LMH v2 (ve varsa bonus) gerçek ölçek, mobil LOD (≤ ~80k üçgen), tekerlek rigi, ayrı fizik profili (RWD V10 vs AWD hibrit), showroom seçimi ve katalog kilidi açık; Midnight Velocity korunur.
- **Doğrulama:** birim test (katalog/profil), gerçek sürüşte ivme/vites/tutunç ölçümü, showroom ekran görüntüsü; geri dönüş: eski katalog.

### M5 — Oyun modları ve oynanış (09:30–12:30)
- Etkin **YARIŞ**: 4+ AI rakip, sıralama, tur sayacı, bitiş sonuç ekranı; **SIRALAMA / ZAMAN SALDIRISI**: sektör süreleri, canlı delta, altın/gümüş/bronz hedefler, hayalet araç; **ERS/NITRO**: fren/kısa gaz ile şarj, dokunmatik + klavye butonu; HUD ve dokunmatik kontroller yeni göstergelerle.
- **Doğrulama:** başsız otomatik senaryolar (yarış başlar/biter, sıralama değişir; hayalet kaydı oynar; ERS şarj/deşarj olur), gerçek girişle mod seçimi ekran görüntüsü.

### M6 — Ses ve arayüz (09:30–12:30)
- Özgün sentez soundtrack (menü + yarış), UI sesleri, yeni araç motor profili; premium menü: canlı arka plan, animasyonlu seçim, yeni mod kartları, ayarlar (hava durumu/saat, kalite, ses), yeniden tasarlanmış showroom.
- **Doğrulama:** ses dosyaları süre/RMS ölçümü, gerçek pencere görüntüleri, tuşla gezinme testi.

### M7 — Entegrasyon, optimizasyon, QA (12:00–13:45)
- Lead dalları birleştirir; çakışmalar çözülür; tüm testler + yeni otomatik sürüşçü ile temiz tur; performans ölçümü ve optimizasyonlar (draw call, gölge, parçacık, LOD); README, sürüm notları, ekran görüntüleri, devir/tuzaklar.
- **Doğrulama:** `qa_probe` PASS, yeni testler PASS, autotest PASS, gerçek pencere menü/yarış/sıralama/gece/showroom görüntüleri + FPS; `git status` temiz, autoload yok.

### M8 — GitHub ve kapanış (13:45–14:20)
- `main` güncel, tag `v2.0.0`, push, Chrome'da GitHub üzerinden doğrulama; son rapor; cihazı kapatma (kullanıcı isteği).

## Açık iş listesi (öncelik · tahmini süre · sahip)

- [ ] **P0 · 0,4 sa · gorsel:** Temel render yönetmeni (sky/atmosphere/tonemap/post FX) + kalite kademeleri.
- [ ] **P0 · 0,6 sa · gorsel:** Prosedürel PBR doku seti (asfalt, çim, beton, kerb, karbon) ve pist materyallerine bağlama.
- [ ] **P0 · 0,7 sa · gorsel:** Pist süsleme: reklam panoları, bayraklar, seyirci, LED/ışık, ağaç iyileştirme, gündüz/gece/yağmur.
- [ ] **P0 · 0,4 sa · gorsel:** Araç VFX: lastik dumanı, toz, kıvılcım, egzoz alevi, hız çizgileri.
- [ ] **P0 · 0,5 sa · araclar:** Kaggle TRELLIS.2 ile iyileştirilmiş LMH v2 + bonus araç üretimi (referans + kernel + indirme).
- [ ] **P0 · 1,2 sa · araclar:** TRELLIS GLB işleme: ölçek, LOD (≤~80k), tekerlek ayrıştırma/rigleme, Godot'a aktarım.
- [ ] **P0 · 0,7 sa · araclar:** Çoklu araç: APEX V10 GT3 + LMH v2 sürülebilir, ayrı fizik profilleri, katalog/showroom entegrasyonu.
- [ ] **P0 · 1,2 sa · modlar:** Sıralama/Zaman Saldırısı modu: sektörler, canlı delta, hedefler, en iyi tur kaydı, hayalet araç.
- [ ] **P0 · 1,5 sa · modlar:** Yarış modu: AI rakipler, grid, pozisyon, turlar, sonuç ekranı.
- [ ] **P1 · 0,6 sa · modlar:** ERS/Nitro: enerji toplama/harcama, dokunmatik buton, HUD enerji çubuğu, motor sesi.
- [ ] **P1 · 0,5 sa · modlar:** HUD yeni göstergeler (sektör, delta, pozisyon, ERS, tur listesi), cockpit uyumu.
- [ ] **P0 · 0,8 sa · arayuz:** Ana menü/Showroom/Pause/Ayarlar görsel yenileme; YARIŞ ve SIRALAMA aktif; hava/saat seçimi.
- [ ] **P0 · 0,8 sa · ses:** Özgün menü/yarış müziği ve UI/boost SFX; ses yönetmeni; motor tonları.
- [ ] **P0 · 0,8 sa · qa:** Otomatik temiz tur sürücüsü, mod/sektör/hayalet/ERS testleri, performans bütçe ölçümü.
- [ ] **P1 · 0,5 sa · qa/gorsel:** Kalan statik pist bulguları (tabela yönü, lastik duvarı, bariyer katlanması, normaller).
- [ ] **P0 · 1,3 sa · lead:** Dalları birleştir, çakışmaları çöz, üç katman doğrula, optimize et, belgeler.
- [ ] **P0 · 0,4 sa · lead:** README/sürüm notları/karar & devir kaydı, GitHub push + Chrome doğrulaması, cihazı kapat.

## Kalan tahmini süre

- Tur başlangıcı: **6,00 saat** (08:22–14:22).
- 08:32 itibarıyla: keşif tamamlandı (~0,17 sa), kalan **~5,83 sa**. İlk üç iş: (1) worktree+plan 0,15 sa, (2) gorsel çekirdek 0,4 sa, (3) Kaggle TRELLIS başlatma 0,3 sa.

## Gerçekleşen / sapma (tur içinde güncellenir)

- 08:22–08:32 — Kullanıcı hedefi onayladı: Flyby Motorsports; otonom 6 saat, Kaggle/TRELLIS.2 kullanımı serbest, GitHub "istediğin gibi". Chrome'da Felon-S hesabı ve depo doğrulandı; `flymootr` adında depo yok.
- 08:30 — Baseline `qa_probe` PASS (2898 yerleşim / 0 hatalı temas); gerçek pencere menü görüntüsü alındı (111 draw call, 513 obje). Godot autoload enjeksiyonu temizlendi.

## Tur 3 sonuçları (12:40 itibarıyla)

### Tamamlananlar

- [x] **M1 Keşif/baseline:** `baseline-tur3-f81851c` etiketi, `backup/tur3-baseline`, `docs/rollback/R-003/*.orig`, plan/karar kaydı; 6 ajan worktree'si (`wt-gorsel`, `wt-araclar`, `wt-modlar`, `wt-arayuz`, `wt-ses`, `wt-qa`) + lead (`wt-lead`).
- [x] **M2 TRELLIS.2 üretimi:** `seekout/flyby-trellis-tur3` T4 kernel COMPLETE; `flyby_lmh_v2`, `vortex_gt3`, `aurora_lmh` üretildi ve indirildi. Dört TRELLIS aracı (APEX V10 GT3 + üç yeni) 76k üçgene indirildi, tekerleri ayrıldı, 2048² WebP dokular korundu.
- [x] **M3 Görsel devrim:** `RenderDirector`, gökyüzü shader'ı, ACES ton eşleme, `PostFX` (hız bulanıklığı/kromatik/yağmur damlası/bloom/grade), 8 PBR doku seti, `TrackDressing` (pano, LED, bayrak, seyirci, dağ, balon), `VehicleFX` (duman, toz, sprey, alev, far, stop, disk). Gündüz / gün batımı / gece / yağmur presetleri gerçek pencerede görüldü.
- [x] **M4 Yeni araçlar:** 5 sürülebilir araç — Midnight Velocity GT-P (legacy), APEX V10 GT3, FLYBY Hypercar LMH (v2 siyah-altın), Vortex GT3, Aurora LMH. `CarProfiles` ile araç başına fizik; phantom lineer sönümleme düzeltildi (170 km/h tavanı → 279–331 km/h). Showroom kadrajı ve TRELLIS roof-cam eklendi.
- [x] **M5 Modlar/oynanış:** YARIŞ (4 AI, 4 tur, P5 grid, canlı sıralama, sonuç overlay), SIRALAMA (3 tur, S1/S2/S3, canlı delta, Altın/Gümüş/Bronz, hayalet kayıt/oynatma), ERS (Shift + dokunmatik, %60 başlangıç, tork ×1.24–1.30), mod-farkında HUD, dokunmatik ERS. **Grid rollout hayalet tur hatası** (`TUR 2/4` + hatalı "tur geçersiz") bulundu ve düzeltildi; AI hızı yeni fiziğe göre 1.14'e kalibre edildi (~1:42–1:49 turlar).
- [x] **M6 Ses/arayüz:** 4 özgün parça + 16 SFX/ambiyans (CC0), `AudioDirector` autoload, araç bazlı `EngineAudio` profilleri; ana menü/showroom/pause/ayarlar yenilendi, YARIŞ ve SIRALAMA aktif, hızlı saat/hava seçicileri, 5 araçlı roster.
- [x] **Profil/başarımlar (lead):** `DriverProfile` autoload, 14 başarım, kalıcı istatistikler, animasyonlu bildirim kartı; yeni neon uygulama ikonu.
- [x] **Testler:** `qa_probe` PASS; `modlar_probe` 243 PASS / 0 FAIL; `qa_araclar_probe` PASS (5 araç); `test_driver_profile` PASS; `lap_driver` 120 Hz PASS 118.653 s (0 ihlal, maks 278.5 km/h); gerçek pencere YARIŞ grid fix, roof-cam, showroom 5 araç doğrulandı.
- [x] **GitHub:** tüm dallar `main`'de birleştirildi (merge commit'leri); `v2.0.0` etiketi, push ve Chrome doğrulaması kapanışta yapıldı.
- [x] **QA final (bağımsız):** `qa_probe` PASS, `modlar_probe` 243/0, `qa_araclar_probe` PASS, `qa_araclar_sahne_probe` PASS (5 araç 4/4 temas), `test_driver_profile` 34/34, `autotest_wrapper` zayıf PASS, `lap_driver` TIME_SCALE=2 headless PASS 118.742 s (0 ihlal, official_valid), `perf_probe_after` 9/9, `final_window_probe` **64 PASS / 0 FAIL**; perf: FPS 60.00–60.01 tavan, draw +%7…+55 (q1/q2), üçgen q0 −%40…−57 / q2 +%20…+80, bellek +13.4…+16.3 MiB, fizik 0.55–0.91 ms. `track_audit`: A–D hâlâ geçerli.

### Hâlâ kırmızı olanlar / yapılmayanlar

- Android APK derlemesi ve fiziksel cihaz testi yapılmadı (export şablonları/Android SDK doğrulanmadı).
- TRELLIS modellerinde yakın plan çamurluk çevresi sadeleştirme izleri ve GLB içi geçersiz UID uyarıları (yükleme metin yoluyla sorunsuz) devam ediyor.
- Sentetik `gorsel_capture.gd` yağmur-sprey yakalamasında tek karede aşırı pozlama görülmüştü; normal oyun akışında (final main, 159 km/h yağmur sürüşü) tekrarlanmadı. Sentetik koşucu deneysel olarak bırakıldı.
- Eski `--autotest` zayıf (aracı çime sürüp 0 km/h ile PASS verebiliyor); asıl kapı `lap_driver` + yeni problar.
- AI rakipleri kinematik spline (fizik gövdesi değil); ses öznel dinleme yapılmadı; ölçümler masaüstü GL Compatibility (RTX 5060), mobil cihaz ölçümü değil.
- Önceki turlardan kalan düşük öncelikli statik pist bulguları (A: ters tabela/marshal yönü, B: lastik duvarı görsel–collider boşlukları, C: bariyer katlanması, D: normalsiz 9 lit mesh) bu turda düzeltilmedi; QA `track_audit` ile dördü de aynen doğrulandı (`docs/qa/TRACK_BULGULARI.md` §7).

### Süre kullanımı

- Planlanan: 6,00 saat (08:22–14:22). Kullanıcı 12:07'de ek süre verdi ("4 saat var, istersen ekstra devam et").
- Gerçekleşen aktif çalışma: 08:22–09:30 ajan turu (~1,1 sa), 09:30–12:03 sistem kesintisi (ajanlar yarıda kaldı; dosyalar korundu), 12:03–12:40 devralma + entegrasyon + doğrulama + belge (~0,6 sa). Kapanış 14:00 öncesi hedeflendi.
- Sapma: Ajan oturumları 09:30 civarında `UNKNOWN` ile kesildi; araç ve görsel ajanların commit edilmemiş çıktıları kayıp olmadan devralındı (TRELLIS çıktıları `flyby-work/trellis3` ve `wt-araclar` içinde hazırdı).

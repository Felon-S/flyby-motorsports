# Arayüz Ajanı Raporu — Flyby Motorsports v2.0 "Next-Gen Grid"

Dal: `gelistirme/arayuz` · Worktree: `default-workspace/wt-arayuz` · Kod commit'leri: `a1f4f1d` (v2.0 menüler) + `d91dcd5` (cilalama ve ilk açık araca düşme düzeltmesi) + bu rapor/ekran görüntülerini içeren dokümantasyon commit'i
Kapsam: `scripts/ui/main_menu.gd`, `scripts/ui/car_select_menu.gd`, `scripts/ui/pause_menu.gd`, `scripts/ui/ui_theme.gd`, yeni `scripts/ui/ui_fx.gd`. HUD, touch kontrolleri, `main.gd`, `settings.gd`, `project.godot`, `vehicle/*`, `track/*`, `audio/*` değiştirilmedi.

## 1. Ne yapıldı

### Ana menü (`main_menu.gd`)
- **Üç mod da aktif ve tıklanabilir**: PRATİK (mevcut showroom + antrenman akışı), YARIŞ (AI rakipler), SIRALAMA (zaman saldırısı / hot lap). Her mod premium, özel çizilmiş `ModeCard` bileşeni: ikon karosu, başlık, alt başlık, kısa açıklama/rozet, turuncu/turkuaz vurgu, hover/focus parlaması ve kayan ok.
  - PRATİK: "SERBEST ANTRENMAN · GARAJ & PİST · SINIRSIZ TUR" — dolgun turuncu birincil CTA.
  - YARIŞ: "AI RAKİPLERE KARŞI · 5 ARAÇ · 4 TUR" + `YENİ` rozeti.
  - SIRALAMA: "ZAMAN SALDIRISI · HOT LAP · SEKTÖRLER · HAYALET · MADALYA" + `YENİ` rozeti, turkuaz vurgu.
  - AYARLAR (GÖRÜNÜM · KAMERA · SES) ve ÇIKIŞ kompakt hayalet satırlar; hepsi klavye odağı + Enter/Space ile çalışır.
- **Yeni sinyaller**: `race_requested(car_id: String)`, `time_attack_requested(car_id: String)`. Butonlar Settings.selected_car_id açıksa onu, kilitli/geçersizse katalogdaki ilk açık aracı yayar (bu dalda `flyby_gtp`). `practice_requested` ve `quit_requested` aynen korundu.
  - Not: GDScript 4.7 sinyal parametrelerinde varsayılan değere izin vermediği için (`Signal parameters cannot have a default value`) sinyaller tek `String` parametreli tanımlandı; modlar ajanının `_start_race_mode(car_id: String = "")` / `_start_time_attack(car_id: String = "")` imzalarıyla doğrudan uyumludur (`_menu.race_requested.connect(_start_race_mode)`).
- **Canlı, sinematik arka plan**: Mevcut 3D garaj/pist ve `_chase.set_menu_mode` korunarak üzerine tek geçişli okunabilirlik gradyanı, ince telemetri ızgarası, yavaş aşağı akan turuncu tarama çizgisi (scanline), köşe nişangâhı ve çapraz marka çizgileri eklendi (`UIFX.Backdrop`, 2D çizim; shader yok, düğüm eklenmiyor).
- **Giriş animasyonu**: Marka satırı → başlık → slogan → PRATİK → YARIŞ → SIRALAMA → AYARLAR → ÇIKIŞ → garaj kartı sırayla 26 px sağdan kayarak ve solarak girer (staggered Tween); menüye her dönüşte yeniden oynar.
- **Tipografi hiyerarşisi**: Rajdhani Bold dev "FLYBY" (96–150 px, gölgeli), geniş aralıklı turuncu "MOTORSPORTS", turuncu çizgi + harf aralıklı slogan, sol üstte prosedürel amblem + harf aralıklı "FLYBY MOTORSPORTS" + sol üstte `v2.0 · NEXT-GEN GRID` sürüm rozeti (`VERSION_LABEL` sabiti).
- **Modern garaj kartı (sağ alt)**: Seçili araç adı, sınıfı ve spec satırı artık `CarCatalog.get_cars()` üzerinden dinamik okunur (`Settings.selected_car_id`; kilitliyse ilk açık araç; katalog yoksa gömülü yedek). Araç accent rengi kart kenarlığına, sınıf etiketine ve spec rengine yansır. Kilitli araç spec'lerindeki "YAKINDA" kelimesi `FlybyUI.clean_specs()` ile temizlenir. En iyi tur, lastik seçimi (YUMUŞAK/ORTA/SERT, `Settings.starting_compound`, `save_settings()`) korunur; satır başlıklarında özel çizilmiş lastik/koşul ikonları, seçili lastikte renkli çerçeve + harf (S/M/H) vardır.
- **Pist koşulları (canlı)**: "SAAT" (GÜNDÜZ / GÜN BATIMI / GECE) ve "HAVA" (KURU / YAĞMURLU) segment düğmeleri. Seçim `Settings.time_of_day` / `Settings.weather` alanlarına yazılır (alan varsa) ve her durumda `Settings.save_settings()` çağrılır; alanlar yoksa menü içi yedek durumla UI yine çalışır. Durum özeti "GECE · YAĞMURLU" gibi sağ üstte gösterilir. Ayarlar çekmecesindeki seçimlerle çift yönlü senkronizedir.
- **Ayarlar çekmecesi**: Sağ tarafta cam panel; `GÖRÜNÜM` (ZAMAN DİLİMİ, HAVA DURUMU, GRAFİK KALİTESİ, KAMERA SARSINTISI), `KAMERA` (TAKİP/KAPUT/KOKPİT), `SES` (ANA SES kaydırıcısı) bölümleri; `KAPAT` ve birincil `TAMAM`. Kalite/kamera/ses/shake/lastik davranışları korundu. Seçili segmentlerde `font_focus_color` koyu kalır (önceki odak düzeltmesi); genel temada `font_focus_color` beyaz, birincil CTA'da koyu korunur. `ui_cancel` (ESC/Geri) çekmeceyi kapatır; `is_settings_open()`, `close_settings()` API'leri korunur.

### Showroom (`car_select_menu.gd`)
- **Yeni sinyal `car_previewed(car_id: String)`**: Seçim her değiştiğinde (ok butonları, klavye sol/sağ, katalog kartı) seçili açık/kilitli aracın id'siyle yayılır; `main.gd._on_car_previewed` → `_apply_car_config` zinciri mevcut haliyle bağlanır. `car_confirmed`, `back_requested`, `orbit_dragged`, `set_best_lap`, `show_selector`, `hide_selector` korunur.
- **Katalogdan tamamen dinamik üretim**: Alt şeritteki araç kartları `CarCatalog.get_cars()` içindeki her araç için `UIFX.CarCard` olarak üretilir (3 sabit kart yok). Yeni araç eklendiğinde/açıldığında `show_selector()` katalog imzasını karşılaştırıp roster'ı yeniden kurar. Kart içeriği: sınıf etiketi, ada göre `HAZIR` (yeşil) / `YAKINDA` (sarı) durum rozeti, Rajdhani araç adı, "güç · ağırlık · şanzıman" spec satırı, aracın accent rengi (sol kenar çubuğu, seçili kartta accent dolgu + çerçeve + ışıma, hover'da parlama). Kart adı fontu araç sayısına göre 22/20/18 px'e uyarlanır, uzun adlar `…` ile kısaltılır.
- **Gezinme**: 3D aracın iki yanında cam dairesel `‹` / `›` ok butonları (klavye odağı + hover turuncu dolgu), sol/sağ yön tuşları (`_input`, yazı tipleriyle çakışmaz, döngüsel), katalog kartı tıklamaları. Sürükleyerek 360° yörünge (`_gui_input`; dokunmatik + fare, `orbit_dragged`) aynen korundu. Alt bilgi satırında "SÜRÜKLE · 360° İNCELE", "‹ › İLE GEZİN", "KATALOG 01 / 03" göstergeleri.
- **Sinematik sunum**: Sağ üstte cam devre/tur rozeti; sol üstte amblemli geri butonu ("ANA MENÜ" tam sığar) ve büyük "SHOWROOM" başlığı; 3D aracın arkasında seçili araca göre değişen dev hayalet model kodu ("GT-P" / "GT3" / "LMH"), accent çizgi ve telemetri çentikleri; alt sol çapraz accent süsleri.
- **Spec kartı**: Durum çipi (`HAZIR` yeşil / `YAKINDA` sarı), katalog sırası `01 / 03`, accent renkli sınıf etiketi, 34 px araç adı (satır kaydırma), " · " ayraçlı spec satırı, açıklama; `PERFORMANS PROFİLİ` için 14 segmentli, seçimde kaydırmalı/gecikmeli dolan ve sayıyı 0'dan hedefe sayan `UIFX.StatBar` çubukları (accent renk + sağa doğru ısınan ton). Lastik seçimi (S/M/H, `Settings.starting_compound`) ve altta sabit birincil CTA korunur: açık araçta "PİSTE ÇIK", kilitli araçta kilit ikonu + "YAKINDA EKLENECEK" (devre dışı, onaylanamaz; kilitli araçta odak seçili karta geçer, devre dışı butonda odak halkası çizilmez).
- **Klavye**: Sol/sağ araç değiştirir, ESC/`ui_cancel` geri döner; ok butonları, geri, CTA ve kartlar Tab/ok tuşlarıyla odaklanabilir.

### Pause (`pause_menu.gd`)
- "RACE CONTROL // PİT DUVARI" kimliğiyle yeniden tasarlandı: karartma + ince telemetri ızgarası/tarama çizgisi arka planı, ortada cam "DURAKLATILDI" kartı (turuncu duraklatma ikon karosu, dev Rajdhani başlık, "MONZA · 5.79 KM · OTURUM BEKLEMEDE" alt satırı).
- Tek sütunlu, hizalı tuş kapaklı (DİREKSİYON, ÜST BAR, PİT, II / GERİ) "HIZLI KONTROLLER" paneli; her ipucu tek satır.
- Eylemler aynı `ModeCard` diliyle: DEVAM ET (birincil turuncu, play ikonu), YENİDEN BAŞLAT (hayalet, turkuaz restart ikonu), ANA MENÜ (hayalet, ev ikonu). `open()` yumuşak açılış animasyonu (karartma + kart ölçek/opaklık) ve DEVAM ET odağı verir; `close()` temizler. `resume_requested`, `restart_requested`, `menu_requested` korunur.

### Tema ve efekt altyapısı (`ui_theme.gd`, yeni `ui_fx.gd`)
- `ui_theme.gd`: Mevcut tüm renk sabitleri, font erişimcileri, `button_style()` geometrisi (HUD/touch'ın kullandığı 22/12 px iç boşluk, 6 px köşe) ve `card_style()`, `make_theme()`, `primary_button_style()`, `heading()`, `text_label()`, `make_button()` imzaları korunarak genişletildi. Yeni: `glass_style()` (cam kart: tintli kenarlık, accent yan çubuk, gölge), `pill_style()`, `segment_style()` (aktif/pasif segment + accent gölge), `tracked()` (harf aralıklı `FontVariation` önbelleği), `fit_text()` (üç nokta kırpma), `clean_specs()`, renk yardımcıları (`with_alpha`, `mix_color`, `brighten`). `make_theme()` yalnız menülerce kullanılır; HUD kendi çizimini yapar ve `Cyan/Dim/Green/Yellow` gibi sabitleri değişmedi.
- **Prosedürel vektör glifler** (`FlybyUI.draw_icon`, `FlybyUI.draw_emblem`): direksiyon, damalı bayrak, kronometre, sürgüler, oynat, duraklat, yeniden başlat, ev, güç, damla/nokta, onay, kilit, güneş, gün batımı, ay, yağmur, lastik, ileri/geri ok; ayrıca chamfer'lı altıgen "F" marka amblemi. Bitmap/SVG import bağımlılığı yoktur; her çözünürlükte net kalır. Bu nedenle yeni çalışma zamanı PNG/SVG varlığı ve `.import` dosyası eklenmedi (bkz. Bilinen eksikler).
- **`ui_fx.gd`** (`preload` ile yüklenir, editör sınıf önbelleğine bağımlı değildir): `Glyph`, `Backdrop`, `ModeCard`, `ArrowButton`, `CarCard`, `StatBar` özel çizimli bileşenleri + `make_backdrop()`. Tümü hafif 2D ilkel çizimler kullanır; her karede düğüm üretmez.

## 2. API sözleşmesi

| Sınıf | Korunan | Yeni / not |
| --- | --- | --- |
| `MainMenu` | `practice_requested`, `quit_requested`, `set_best_lap(t)`, `show_menu()`, `hide_menu()`, `is_settings_open()`, `close_settings()`, `COMPOUNDS`, `best_lap`, `_gradient_tex()` | `race_requested(car_id: String)`, `time_attack_requested(car_id: String)`, `VERSION_LABEL` |
| `CarSelectMenu` | `car_confirmed(String)`, `back_requested`, `orbit_dragged(float)`, `set_best_lap(t)`, `show_selector()`, `hide_selector()` | `car_previewed(String)` |
| `PauseMenu` | `resume_requested`, `restart_requested`, `menu_requested`, `open()`, `close()` | — |
| `FlybyUI` | Tüm renk sabitleri, `display/body/semibold/numerals`, `button_style`, `card_style`, `make_theme`, `primary_button_style`, `heading`, `text_label`, `make_button` | `glass_style`, `pill_style`, `segment_style`, `tracked`, `fit_text`, `clean_specs`, `with_alpha`, `mix_color`, `brighten`, `draw_icon`, `draw_emblem`, yeni renk sabitleri (`ACCENT_HOT`, `GOLD`, `SILVER`, `BRONZE`, `BG_DEEP`, `GLASS`, `GLASS_HI`, `STROKE_SOFT`, `INK`) |

## 3. Settings entegrasyonu

- Okunan/yazılan alanlar: `Settings.time_of_day` (`"day" | "sunset" | "night"`), `Settings.weather` (`"dry" | "rain"`), `Settings.selected_car_id`, `Settings.starting_compound`, `Settings.quality`, `Settings.shake`, `Settings.camera_mode`, `Settings.master_volume`. Yazma sonrası her zaman `Settings.save_settings()` ve (kalite için) `Settings.apply_quality()`, (ses için) `Settings.apply_audio_volume()` çağrılır.
- Koruma: `if "time_of_day" in Settings:` / `if "weather" in Settings:`; alan yoksa `_time_of_day_fallback` / `_weather_fallback` üzerinden UI çalışır.
- **Görsel dal Settings'iyle entegrasyon probe'u (headless)**: `wt-gorsel/scripts/settings.gd` geçici olarak worktree'de test edildi ve geri alındı (commit edilmedi). Sonuçlar: alanlar mevcutken `_set_time_of_day("sunset")` → `Settings.time_of_day == "sunset"`, `changed` sinyali tetiklendi; `_set_weather("rain")` → `"rain"`; ayarlar çekmecesinden `GECE` seçimi → `Settings.time_of_day == "night"`, ana menü hızlı seçicisi `GECE` aktif; geçersiz değerler (`bogus`/`snow`) yok sayıldı; yeni menü örneği `GECE · KURU` durumunu Settings'ten geri okudu; varsayılanlar (`day`/`dry`) geri yüklendi. `scripts/settings.gd` worktree'de değişmeden bırakıldı.

## 4. Dosyalar

| Dosya | Rol | Satır |
| --- | --- | --- |
| `scripts/ui/main_menu.gd` | Ana menü + ayarlar çekmecesi | 1240 |
| `scripts/ui/car_select_menu.gd` | Showroom / araç seçimi | 966 |
| `scripts/ui/pause_menu.gd` | Duraklatma katmanı | 322 |
| `scripts/ui/ui_theme.gd` | Palet, fontlar, stil kutuları, vektör glifler | 556 |
| `scripts/ui/ui_fx.gd` (yeni) | Özel çizimli UI bileşenleri ve arka plan | 574 |
| `docs/screenshots/arayuz_*.png` | Gerçek pencere kanıtları (çalışma zamanı varlığı değil) | — |
| `docs/ajan-raporu-arayuz.md` | Bu rapor | — |

## 5. Doğrulama ölçümleri

### Headless sözleşme testi (`_scratch/ui_smoke.tscn`, worktree'de geçici)
- **72 / 72 PASS**, çıkış kodu 0. Kapsam: 3 menünün sinyalleri ve buton yayımları, `race:flyby_gtp` / `time:flyby_gtp` argümanları, kilitli araçta ilk açık araca düşme, ayarlar çekmecesi aç/kapa, hızlı seçici ↔ ayarlar çift yönlü senkron, geçersiz değer koruması, lastik seçimi, `set_best_lap` biçimi (`1:24.532`), garaj kartının katalogdan dinamik güncellenmesi (APEX V10 GT3, "YAKINDA" temizliği), showroom katalogdan 3 kart üretimi, ileri/geri sarma, `car_previewed` (`["apex_v10"]`), kilitli araçta CTA devre dışı + onay engeli, `car_confirmed` (`["flyby_gtp"]`), sentetik sürükleme ile `orbit_dragged` (`-0.4`), pause `open/close` + üç sinyal, HUD palet sabitleri ve `button_style()` geometrisinin değişmediği, birincil CTA `font_focus_color` koyu.
- Not: Headless çıkışta görülen RID/CanvasItem sızıntı uyarıları testin `queue_free` sonrası son kareyi beklemeden çıkmasından kaynaklanır; oyun içi hata değildir.

### Gerçek pencere (1600×900, GL Compatibility, RTX 5060 Laptop, godot_run_project port 9113)

| Ölçüm | Sonuç |
| --- | --- |
| Kimlik doğrulaması | `ProjectSettings.globalize_path("res://")` → `.../wt-arayuz/`; `VERSION_LABEL` → `v2.0 · NEXT-GEN GRID`; süreç PID 26328 (F1) |
| Ana menü FPS (1600×900, 1.6 sn sonra) | **60.0 FPS** (`Engine.get_frames_per_second()`) |
| Ana menü draw call | 378 (F1 ölçüm anı; aynı oturumun önceki ölçümünde 203; 3B kamera açısı ve 2B çizim durumuna göre değişken) |
| Ana menü düğüm / nesne | 1031 düğüm, 1798 nesne |
| Showroom FPS / draw call | **60.0 FPS**, 169 draw call |
| Pause kartı | 620×541 px, (470, 159) merkezli, 1600×900 içinde tam sığar |
| 1280×720 pencere | Görüntü 1280×720; mantıksal UI 1600×900 (canvas_items stretch) — düzen aynı, taşma/kesik yok (görsel incelendi) |
| 1920×1080 pencere | Görüntü 1920×1080; mantıksal UI 1600×900 — metinler keskin, taşma yok (görsel incelendi) |
| Pencere geri yükleme | 1600×900 → görüntü 1600×900 |
| Menü giriş animasyonu | `position.x` taban değerleri tüm öğelerde 0 (F1: `[0.0, 0.0, 0.0]`); tekrar çağrıda kayma yok |

### Etkileşim ve sinyal kanıtları (gerçek pencere)
- **Gerçek sentetik fare tıklaması (YARIŞ kartı merkezine)**: `race_requested` → `race:flyby_gtp` yayıldı; `phase` menüde kaldı (bu dalın `main.gd`'si yalnız `practice_requested`/`quit_requested` bağlıyor). `SIRALAMA` butonu → `time:flyby_gtp`. `quit_requested` → `main.gd`'de bağlı (`get_connections().size() > 0`), çıkış testi oyunu kapatmamak için tetiklenmedi.
- **Hızlı koşul seçicileri**: `GECE` + `YAĞMURLU` → durum `"GECE · YAĞMURLU"`, yansıtılan durum `["night","rain"]`; ayarlar çekmecesi açıldığında `GECE` (turuncu) ve `YAĞMURLU` (turkuaz) aktif stillerde; ayarlar çekmecesinden `GÜNDÜZ` + `KURU` seçilince ana menü durumu `"GÜNDÜZ · KURU"` ve hızlı butonlar aktif. Aktif segmentte `font_focus_color = (0.05, 0.032, 0.02, 1.0)` (koyu).
- **Showroom ilk durum**: seçili indeks 0, 3 katalog aracı, 3 roster kartı, durum `HAZIR`, CTA `PİSTE ÇIK` (etkin), araç `MIDNIGHT VELOCITY GT-P`.
- **Gerçek sentetik fare tıklaması (`›` sonraki ok butonu)**: indeks 0 → 1; `APEX V10 GT3`, durum `YAKINDA`, CTA devre dışı `YAKINDA EKLENECEK`, sayaç `02 / 03`, hayalet kod `GT3`, kart accent kenarlığı `#3ccaf1`; performans çubukları `hız 83`, `yol tutuş 87` (ilerleme 1.0). `car_previewed` → `["apex_v10"]`.
- **Kilitli araca onay denemesi**: `car_confirmed` yayılmadı (`[]`).
- **`›` butonuyla LMH**: indeks 2, `FLYBY HYPERCAR LMH`, `03 / 03`, CTA devre dışı.
- **Klavye**: LMH'den Sağ ok → indeks 0 (başa sarma); GT-P'den Sol ok → indeks 2. Önceki ok butonu: 2 → 1 → 0; roster kartı tıklaması: `[1, "APEX V10 GT3"]`; `car_previewed` dizisi `["apex_v10","monza_lmh","flyby_gtp","monza_lmh","apex_v10","flyby_gtp","apex_v10"]`. Seçim sonunda roster durumu `[true, false, false]`.
- **Yörünge sürükleme**: sentetik fare hareketi (50 px) → `orbit_dragged = -0.4` (headless smoke) ve gerçek motorda 40 px → `[-0.32]`; `main.gd` → `_chase.add_orbit_yaw` bağlı.
- **`set_best_lap(84.532)`**: showroom ve ana menü etiketi `1:24.532`; geri butonu → `phase 0`, ana menü görünür, showroom gizli.
- **Dinamik garaj kartı**: headless testte `Settings.selected_car_id = "apex_v10"` → garaj `APEX V10 GT3`, sınıf `FIA GT3 · RWD`, spec `540 BG · 1245 KG` ("YAKINDA" temiz); gerçek pencere ekran görüntüsü `arayuz_ana_menu_apex_garaj.png` aynı kartı turkuaz accent ile gösterir.
- **Onay akışı (GT-P)**: showroom'da `PİSTE ÇIK` → `car_confirmed ["flyby_gtp"]`, `Settings.selected_car_id = "flyby_gtp"`, `phase = 2` (COUNTDOWN), showroom ve ana menü gizli, HUD görünür; 3.4 sn sonra `phase = 3` (RACE), `race_active = true`.
- **Pause**: `paused = true`, `pause.visible = true`, başlık `DURAKLATILDI`, butonlar `DEVAM ET / YENİDEN BAŞLAT / ANA MENÜ`. `DEVAM ET` → `paused = false`, pause gizli, sinyal `["resume"]`. Yeniden duraklat + `YENİDEN BAŞLAT` → `paused = false`, pause gizli, `phase = 2`, sinyaller `["resume","restart"]`. Yeniden duraklat + `ANA MENÜ` → `paused = false`, pause gizli, `phase = 0`, ana menü görünür, sinyaller `["resume","restart","menu"]`.
- **Görsel Settings entegrasyon probe'u (headless, geçici overlay)**: `FIELDS_PRESENT true true`; `_set_time_of_day("sunset")` → `sunset`, `changed` sayacı arttı; `_set_weather("rain")` → `rain`; ayarlar UI'ından `GECE`+`KURU` → `Settings.time_of_day = "night"`, `Settings.weather = "dry"`, hızlı butonlar senkron; `"bogus"`/`"snow"` yok sayıldı; yeni menü örneği `GECE · KURU` durumunu Settings'ten okudu; `day`/`dry` geri yüklendi.

## 6. Ekran görüntüleri (`docs/screenshots/`)

Tümü gerçek pencereden `get_viewport().get_texture().get_image().save_png(...)` ile alındı ve tek tek görsel olarak incelendi (taşma, üst üste binme, kesilen yazı, düşük kontrast kontrolü).

| Dosya | Çözünürlük | İçerik |
| --- | --- | --- |
| `arayuz_ana_menu.png` | 1600×900 | Ana menü: amblem + `v2.0 · NEXT-GEN GRID`, dev FLYBY, PRATİK/YARIŞ/SIRALAMA mod kartları (YENİ rozetleri), AYARLAR/ÇIKIŞ, canlı 3B araç, dinamik garaj kartı (GT-P), lastik ve koşul seçicileri |
| `arayuz_ana_menu_1280x720.png` | 1280×720 | Aynı düzen 1280×720 pencerede (canvas_items stretch; metinler okunaklı, kesik yok; hover duruşu görünür) |
| `arayuz_ana_menu_1920x1080.png` | 1920×1080 | Aynı düzen 1920×1080 pencerede (keskin ölçekleme, taşma yok) |
| `arayuz_ayarlar.png` | 1600×900 | Ayarlar çekmecesi (varsayılan): GÖRÜNÜM (zaman, hava, kalite, sarsıntı), KAMERA, SES, TAMAM |
| `arayuz_ayarlar_kosullar.png` | 1600×900 | Ayarlar çekmecesinde `GECE` (turuncu) + `YAĞMURLU` (turkuaz) seçili; hızlı seçiciden senkron |
| `arayuz_showroom.png` | 1600×900 | Showroom: GT-P seçili, `HAZIR`, hayalet `GT-P`, 3 performans çubuğu, lastik seçici, CTA, 3 dinamik katalog kartı |
| `arayuz_showroom_apex.png` | 1600×900 | Showroom: `APEX V10 GT3` seçili, `YAKINDA`, turkuaz accent, kilitli CTA, hayalet `GT3`, `02 / 03`; `›` okunda gerçek fare hover'ı (turuncu dolgu) |
| `arayuz_showroom_lmh.png` | 1600×900 | Showroom: `FLYBY HYPERCAR LMH` seçili, `YAKINDA`, altın accent, hayalet `LMH`, `03 / 03` |
| `arayuz_ana_menu_apex_garaj.png` | 1600×900 | `Settings.selected_car_id = "apex_v10"` iken ana menü garaj kartı: `APEX V10 GT3`, `FIA GT3 · RWD`, `540 BG · 1245 KG`, turkuaz accent |
| `arayuz_pause.png` | 1600×900 | Pause: "RACE CONTROL // PİT DUVARI", `DURAKLATILDI`, tek sütun hızlı kontroller, `DEVAM ET` (odakta) / `YENİDEN BAŞLAT` / `ANA MENÜ`; arkada duraklatılmış oyun HUD'u |

Not: `arayuz_ana_menu_apex_garaj.png` gerçek pencerede Settings geçici olarak değiştirilerek alındı; kullanıcı akışında bu durum showroom'da yeni araç onaylandığında oluşur. `arayuz_ayarlar_kosullar.png` bu dalda 3B ortamı değiştirmez (Settings alanları görsel dalda); yalnızca UI seçim durumunu kanıtlar.

## 7. Bilinen eksikler / entegrasyon notları
- **3D model değişimi**: `car_previewed` yayılıyor ve `main.gd` bunu `_apply_car_config`'e bağlıyor; ancak bu dalın baseline `PrototypeCar` sınıfında `apply_car_config` metodunun kendisi yok (araçlar ajanı ekliyor). Bu yüzden bu worktree'de APEX/LMH seçildiğinde kart, istatistik, accent ve hayalet tipografi değişiyor; 3D model GT-P olarak kalıyor. Entegrasyonda araçlar dalındaki `apply_car_config` + katalog kilidi ile otomatik çalışır.
- **Katalog kilitleri**: Bu dalda katalog dosyasına dokunulmadı; yalnızca `flyby_gtp` açık. Kilitli APEX V10 GT3 / FLYBY HYPERCAR LMH kartları "YAKINDA" durumuyla gezilebilir, onaylanamaz. `wt-araclar` katalogu açtığında kartlar, `HAZIR` rozeti, "PİSTE ÇIK" CTA'sı ve accent renkleri otomatik güncellenir (ek kod gerekmez).
- **Zaman/hava**: Bu dalda `Settings.time_of_day` / `Settings.weather` alanları henüz yok; seçiciler yedek durumla çalışıyor ve `Settings.save_settings()` çağırıyor. Görsel dalın `Settings` alanları + `RenderDirector`'ü birleştiğinde seçim anında `changed` sinyaliyle 3B ortamı değiştirir (headless entegrasyon probe'u ile doğrulandı); bu dalda alınan "koşullar" ekran görüntüleri yalnızca UI seçim durumunu gösterir, 3B sahne gündüz/kuru kalır.
- **Showroom'da aracın sol kenarı**: 3B yörünge kamerası (`scripts/camera/chase_camera.gd`, benim sahipliğimde değil) aracı hafif sol kenara taşırıyor; kart/ok yerleşimi bunu kısmen dengeliyor ancak kamera merkezlemesi değiştirilmedi. Entegrasyonda kamera ajanıyla `_update_car_select` bakış ofseti (right_offset) azaltılırsa araç daha ortada durur.
- **DriverProfile özeti**: Lead'in ekleyeceği `/root/DriverProfile.get_menu_summary_text()` alt satırı isteğe bağlıydı; bu sürümde eklenmedi (bilinmeyen metin uzunluğunun alt satır düzenini bozmaması için).
- **Çalışma zamanı PNG/SVG varlığı yok**: İkon ve amblem ihtiyacı prosedürel vektör çizimle karşılandı; bu nedenle import edilecek yeni çalışma zamanı görseli yoktur. `docs/screenshots/` altındaki PNG'ler yalnızca kanıt/rapor görselleridir, oyun tarafından yüklenmez.
- **Ekran görüntüsü yolu**: `docs/screenshots/arayuz_*.png` bu worktree içinde üretildi. Eşzamanlı ajanlar nedeniyle `godot_command` başka örneklere yönlenebildiği için son doğrulamalar doğrudan kendi örneğimin 9113 portundaki etkileşim sunucusuna bağlanılarak ve `ProjectSettings.globalize_path("res://")` / `VERSION_LABEL` kimlik kontrolüyle alındı.

## 8. Geri alma
- Arayüz değişiklikleri tek commit'te geri alınabilir: `git revert <final-commit>` veya `git checkout edff1f9 -- scripts/ui && git clean` (yalnızca `scripts/ui/ui_fx.gd` ve bu rapor/ekran görüntüleri için dikkatli).
- Baseline `scripts/ui` kopyaları: commit `edff1f9` (dallanma noktası). HUD/touch/main/settings/project.godot bu dalda değiştirilmedi.

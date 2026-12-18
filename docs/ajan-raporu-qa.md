# Flyby Motorsports — QA Tur 3, Ajan Raporu (İlk Teslim)

- **Tur 2 güncellemesi (2026-12-18):** Bu dosyanın §1–§5'i ilk teslim (baseline `edff1f9` / `f81851c`) kaydıdır. Entegre son sürüm `af98f3f` bağımsız doğrulaması, performans after ölçümleri (9/9), güncel PASS/FAIL tablosu ve kalan kırmızılar **§6'da**dır. Ayrıntılı performans: [`docs/qa/PERF_AFTER.md`](qa/PERF_AFTER.md); gerçek pencere final doğrulaması: [`docs/qa/FINAL_DOGRULAMA.md`](qa/FINAL_DOGRULAMA.md); güncel pist denetimi: [`docs/qa/TRACK_BULGULARI.md`](qa/TRACK_BULGULARI.md) §7.

- Ajan: **qa** (QA / Performans), lead koordinasyonu
- Tarih: 2026-12-18, Europe/Istanbul (ilk teslim ~09:05; hedef 11:30'un oldukça öncesi)
- Çalışma alanı: `C:\Users\mertc\OneDrive\Belgeler\deepseek-harness\default-workspace\wt-qa` (gerçek git worktree; ilk mesajdaki `deepseek-harness\wt-qa` yalnızca `.godot` içeren boş kopyaydı, oraya yazılmadı)
- Dal: `gelistirme/qa` · Baseline: `edff1f9` (`main` = `f81851c` + Tur 3 planı) · **İlk teslim: bu raporu içeren yerel HEAD commit'i** (push yok; hash `git log -1` ile alınır)
- **Üretim dosyaları değiştirilmedi** (`scripts/**`, `project.godot`, mevcut `tests/qa_probe.gd` aynı). `git push` yapılmadı. `godot_run_project` enjeksiyonu (`McpInteractionServer` autoload satırı + `autoload/mcp_interaction_server.gd`) commit öncesi geri alındı.

## Özet

| Konu | Sonuç |
| --- | --- |
| Mevcut `qa_probe.tscn` bağımsız koşum | **QA_PROBE PASS** (exit 0; 2.898 yerleşim / 0 hatalı temas / 0 temassız teker; 34/34 kaçış asfaltı; tepe yük 11.773 N = 4.8× statik) |
| `--autotest` mantığı başsız | Sarmalayıcı ile **AUTOTEST PASS** (exit 0) — ancak testin zayıflığı kanıtlandı: araç pist dışına çıkıp 0 km/h ile duruyor, tur tamamlanmıyor, yine PASS |
| Otomatik temiz tur sürücüsü | **120 Hz gerçek zaman/gerçek pencere: PASS** — tur **146.361 s**, maks 172.9 km/h, ort 143.2 km/h, maks yanal 1.79 g, `lap_invalid` hiç yok, 0 duvar teması, 4/4 teker her karede asfalt (70.256 örnek), pit yok |
| Hızlandırılmış doğrulama | 60 Hz (`time_scale=2`, headless): **PASS** 146.421 s / 73.22 s duvar; 30 Hz (`time_scale=4`, headless): **PASS** 149.630 s / 37.41 s duvar |
| Performans baseline (gerçek pencere, 1600×900) | 9/9 koşul tamam (kalite 0/1/2 × menü / yarış düzü / Parabolica virajı); tümü VSync ile ~60 FPS ort., min 41.60–58.93, p05 58.56–59.50; draw 173–443, üçgen 445k–617k, statik bellek 95.6–100.0 MiB, fizik ort. 0.49–1.08 ms |
| Statik pist bulguları (A–D) | **Dördü de doğrulandı** (ölçüm + satır no + öneri patch): A 12/12 sponsor ters yön; B 24 görsel / 12 collider, 12 görselsiz, collider aralığı 4.24–8.16 m; C 9 katlanmış duvar segmenti (T1/Roggia); D 9 lit mesh'te normal verisi yok |
| HUD/touch/main taraması | 10 kanıtlı küçük bulgu (ölü kod, hamur çubuğu tutarsızlığı, respawn'da pit sayacı, düşük FPS'te tur sayacı vb.) — hiçbiri üretimde değiştirilmedi |
| Kritik fizik bulgusu | Araç lineer sönümleme nedeniyle ~170–173 km/h'te tavan yapıyor (`linear_damp=0.02` + varsayılan 0.1 = 0.12 s⁻¹; 47 m/s'te ~5.6 kN frenleme). Ölçüm −4.38 m/s² vs hesap −4.39 m/s². Lead'e iletildi; araçlar ajanı düzeltiyor |
| Yeni mod kabul senaryoları | Yarış (AI/pozisyon/sonuç), Sıralama (sektör/delta/madalya/hayalet), ERS için **R/Q/E senaryoları** tasarlandı; baseline'da kod olmadığı için **uygulamalı test edilemedi** |
| Commit | Yerel commit atıldı (bu raporu içeren HEAD; 23 dosya; yalnız `tests/`, `docs/qa/`, `docs/ajan-raporu-qa.md`); push yok |

---

## 1. Ne yapıldı

### 1.1 Yeni test altyapısı (üretim kodu değişmeden)
| Dosya | İşlev |
| --- | --- |
| [`tests/lap_driver.gd`](../../tests/lap_driver.gd) + [`tests/lap_driver.tscn`](../../tests/lap_driver.tscn) | Gerçek `main.tscn` + `PrototypeCar` ile pure-pursuit direksiyon ve eğrilik tabanlı hız profili (geriye doğru frenleme geçişi dahil). `Input.action_press` ile gaz/fren/direksiyon; `main.gd` tur yönetmeni gerçek kurallarıyla çalışır. 2 sn'de bir fizik telemetrisi, `LAP_RESULT` özeti, `max_lat_g`, yanal sapma, temas/yüzey/ihlal sayıları basar; `user://qa_lap_driver_live.txt`'e yazar; `user://flyby_records.cfg`'yi yedekleyip geri yükler. Varsayılan `TIME_SCALE=1.0` (120 Hz, gerçek zaman); hızlı mod için 2.0/4.0. |
| [`tests/perf_probe.gd`](../../tests/perf_probe.gd) + [`tests/perf_probe.tscn`](../../tests/perf_probe.tscn) | Gerçek pencerede (veya headless smoke) performans ölçümü. **Resumable**: her çağrıda eksik bir (kalite, an) koşulunu ölçüp `docs/qa/perf_baseline.json`'a ekler; `PERF ALL DONE`'a kadar tekrar çağrılır. `Performance.TIME_FPS`, `TIME_PHYSICS_PROCESS`, `TIME_PROCESS`, `RENDER_TOTAL_DRAW_CALLS_IN_FRAME`, `RENDER_TOTAL_OBJECTS_IN_FRAME`, `RENDER_TOTAL_PRIMITIVES_IN_FRAME`, `MEMORY_STATIC`, `OBJECT_COUNT`, `OBJECT_NODE_COUNT` ve duvar-saati kare sürelerini toplar. `RaceTrack` izole kurulum ve `main.tscn` kurulum sürelerini ölçer. |
| [`tests/track_audit.gd`](../../tests/track_audit.gd) + [`tests/track_audit.tscn`](../../tests/track_audit.tscn) | Salt-okunur statik denetim ölçümü: sponsor/marshal yüz yönü, lastik duvarı görsel/collider sayımı ve aralıkları, bariyer offset katlanması, her mesh'in normal bayrağı. |
| [`tests/autotest_wrapper.gd`](../../tests/autotest_wrapper.gd) + [`tests/autotest_wrapper.tscn`](../../tests/autotest_wrapper.tscn) | `godot_run_headless` kullanıcı argümanı geçirmediği için `main.tscn`'i normal kurar, `main.gd`'nin `--autotest` dalının yaptığı alan/metot çağrılarını yapar; üretim `_process_autotest`/`_finish_autotest` aynen çalışır. |
| [`tests/vehicle_force_probe.gd`](../../tests/vehicle_force_probe.gd) + [`tests/vehicle_force_probe.tscn`](../../tests/vehicle_force_probe.tscn) | Teşhis: düz çizgide tam gazda motor torku, tekerlek yükü, itiş ve yavaşlama ölçümü; lineer sönümleme tavanını kanıtlar (kapı değil, teşhis aracı). |

### 1.2 Raporlar / kanıtlar (`docs/qa/`)
- [`docs/qa/QA_PROBE_BASELINE.txt`](qa/QA_PROBE_BASELINE.txt) — qa_probe komutu ve tam çıktı.
- [`docs/qa/AUTOTEST_WRAPPER_BASELINE.txt`](qa/AUTOTEST_WRAPPER_BASELINE.txt) — autotest sarmalayıcı tam çıktısı + zayıflık kanıtı.
- [`docs/qa/LAP_DRIVER.md`](qa/LAP_DRIVER.md) — sürücü tasarımı, komutlar, 120/60/30 Hz sonuçları, telemetri, sınırlar; ham loglar [`LAP_DRIVER_120HZ_RAW.txt`](qa/LAP_DRIVER_120HZ_RAW.txt), [`LAP_DRIVER_TS2_RAW.txt`](qa/LAP_DRIVER_TS2_RAW.txt), [`LAP_DRIVER_TS4_RAW.txt`](qa/LAP_DRIVER_TS4_RAW.txt).
- [`docs/qa/PERF_BASELINE.md`](qa/PERF_BASELINE.md) — koşullar, tanımlar, açılış süreleri, 9 koşul tablosu, yorum; ham [`perf_baseline.json`](qa/perf_baseline.json), [`perf_baseline_raw.txt`](qa/perf_baseline_raw.txt), [`_perf_live.txt`](qa/_perf_live.txt).
- [`docs/qa/TRACK_BULGULARI.md`](qa/TRACK_BULGULARI.md) — A–D bulguları, ölçümler, satır numaraları, somut patch önerileri + hud/touch/main küçük hata taraması.
- [`docs/qa/KABUL_SENARYOLARI.md`](qa/KABUL_SENARYOLARI.md) — Yarış (R-01..R-08), Sıralama/TA (Q-01..Q-09), ERS (E-01..E-08) ve entegrasyon sonrası regresyon kapıları.
- Bu rapor: [`docs/ajan-raporu-qa.md`](ajan-raporu-qa.md).

### 1.3 Süreç / koordinasyon
- Lead'in çalışma yolu düzeltmesi doğrulandı; tüm işlemler `default-workspace/wt-qa` üzerinde yapıldı.
- Lead'e erken ara rapor (lineer sönümleme tavanı, 30 Hz ilk temiz tur) ve gerçek pencere rezervasyonu talebi iletildi; lead 08:52–09:00 arası pencereyi ayırdı; perf 9/9 ve 120 Hz tur bu pencerede tamamlandı.
- `godot_run_headless` tool wrapper'ının 130 s'de kestiği ölçüldü (timeout_ms=200000 verilse de); bu nedenle 120 Hz tur gerçek pencerede `godot_run_project` ile koşuldu (146.37 s duvar).
- Paylaşılan `user://` (tüm worktree'ler aynı `app_userdata/Flyby Motorsports` klasörünü kullanıyor) nedeniyle testlerde kayıt dosyası yedekleme/geri yükleme yapıldı; `lap_driver` sonrası `flyby_records.cfg` oluşmadığı doğrulandı.

---

## 2. Doğrulama ölçümleri

### 2.1 `qa_probe.tscn` — bağımsız koşum (PASS)
- Komut: `godot_run_headless(project_path=wt-qa, scene="tests/qa_probe.tscn", timeout_ms=180000)` → **exit_code 0**, son satır `QA_PROBE PASS`.
- `QA_TRACK`: asfalt üst yüzey offset −4.0/−2.5/0/+2.5/+4.0 için 2894/2897/2897/2893/2896; `escape_over_road_count=0`; `t1_center_bad=0`; `escape_own_rows_top=34/34`.
- `QA_MASK car_collision_mask=5 boards_layer=4 collide=true`.
- `QA_LINE placements=2898 bad_wheel_contacts=0 no_contact=0` (3 şerit, step 3; 11.592 teker teması).
- `QA_LANDING frames_air=35 landed_frame=35 max_wheel_load_N=11773.0 static_avg_N=2453.0 peak_ratio=4.8` → OK.
- Not: aynı çıktıda 8 adet `none@offset` örneği var (qa_probe bunları hata saymıyor; mevcut davranış değiştirilmedi). Ayrıntı `QA_PROBE_BASELINE.txt`.

### 2.2 `--autotest` mantığı — başsız sarmalayıcı (PASS ama zayıf)
- Komut: `godot_run_headless(project_path=wt-qa, scene="tests/autotest_wrapper.tscn", timeout_ms=45000)` → **exit_code 0**, `AUTOTEST PASS`.
- Özet: `max_hız=127.6 km/h max_rpm=7568 min_rpm=1100 vitesler=[1,2,3] max_temas=4/4 mesafe=170.1 m tur_süresi=12.00 s yan=9.17 g aşınma=2%`.
- **Zayıflık kanıtı:** t=8.5'te x=10.6 m (pist yarı genişliği 5.8 m → pist dışı), t=9.0'da hız 57.3→17.6 km/h, t=10.5'te 0.2 km/h, son konum `(13.4, 0.4, −153.5)`; `current_lap` hâlâ 1 (tur tamamlanmadı). Test yine PASS. `yan=9.17 g`, `car.gd:336`'daki ±90 m/s² clamp'inin tavana vurması (gerçek viraj tutuşu değil). Neden: `main.gd:925-932` kontrolleri yalnızca maksimum hız/maksimum temas/vites sayısı/maksimum mesafe/sonlu matematik/`current_lap_time > 5` bakıyor; duvar, pist dışı, `lap_invalid`, tur tamamlama kontrolü yok. Ayrıntı ve öneri: `TRACK_BULGULARI.md` §6.1, `AUTOTEST_WRAPPER_BASELINE.txt`.

### 2.3 Otomatik temiz tur sürücüsü — 120 Hz AUTHORITATIVE (PASS)
- Komut: `godot_run_project(project_path=wt-qa, scene="tests/lap_driver.tscn", port=9106)` — gerçek pencere 1600×900, GL Compatibility, `time_scale=1.0`, `mean_physics_delta=0.008333` (120 Hz), 17,564 fizik adımı, `sim_time=146.37 s`, `wall_time=146.37 s`.
- Sonuç: **`LAP_RESULT status=PASS reason=lap_completed lap_time=146.361 s official_valid=true`**; `max_speed=172.9 km/h`, `avg_speed=143.2 km/h`, `max_lat_g=1.79`, `max_long_g=1.09`, `max_lateral_offset=4.54 m`.
- İhlaller: `invalid_seen=false` (lap_invalid hiç true olmadı), `wall_contact_ticks=0`, `wheel_off_surface_ticks=0`, `all_wheels_off_ticks=0`, `partial_contact_ticks=0`, `min_contacts=4`, `surface_counts={ "asphalt": 70256 }`, `in_pit_lane=false`, `pit_stops=0`.
- `main.gd` yönetmeni: `current_lap=2`, `last_lap_time=146.361`, `best_lap_time=146.361`, mesaj `YENİ TUR REKORU`.
- Hızlandırılmış: 60 Hz (`time_scale=2`, headless, 73.22 s duvar): PASS 146.421 s; 30 Hz (`time_scale=4`, headless, 37.41 s duvar): PASS 149.630 s. `time_scale` bu projede fizik dt'sini ölçeklediği için (dt 1/60, 1/30) hızlandırılmış koşumlar birebir 120 Hz değildir; ayrıntı `LAP_DRIVER.md`.
- **Neden 120 Hz tur ~146 s (beklenen 100–130 s değil):** lineer sönümleme tavanı (aşağıda 2.6). Bu haliyle 5.793 km Monza'da 120 Hz gerçek zamanlı tur 130 s altına inemez.

### 2.4 Performans baseline — gerçek pencere 1600×900 (9/9)
Koşullar: Godot 4.7.2, GL Compatibility/opengl3, NVIDIA RTX 5060 Laptop GPU, Ryzen 5 240 12 thread, Windows; VSync açık (tüm koşullarda `vsync_mode=1`); Chrome 11 süreç ~1.116 GB working set açık; ölçümler 08:52–08:57 arasında lead'in ayırdığı pencerede. Her koşul 0.6 s ısınma + 3.0 s örnekleme (180–181 kare). Ayrıntılı tanımlar `PERF_BASELINE.md`.

| Kalite | An | FPS min | FPS ort | FPS p95 | FPS p05 | p95 kare ms | Draw ort/maks | Üçgen ort | Statik MiB | Fizik ms ort/p95 |
| ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 0 | menü | 58.02 | 60.00 | 60.67 | 59.34 | 16.852 | 371.4 / 404 | 579,231 | 95.62 | 0.528 / 0.618 |
| 0 | yarış düzü | 41.60 | 59.85 | 61.19 | 58.56 | 17.073 | 437.9 / 460 | 474,657 | 99.86 | 0.712 / 1.289 |
| 0 | yarış virajı (Parabolica) | 53.78 | 60.00 | 60.50 | 59.48 | 16.813 | 173.0 / 173 | 445,451 | 99.63 | 1.081 / 1.820 |
| 1 | menü | 58.17 | 60.00 | 60.81 | 59.33 | 16.855 | 376.6 / 409 | 616,967 | 95.70 | 0.605 / 0.640 |
| 1 | yarış düzü | 57.91 | 60.01 | 61.06 | 59.00 | 16.949 | 442.8 / 461 | 511,993 | 99.95 | 0.711 / 0.812 |
| 1 | yarış virajı (Parabolica) | 58.76 | 60.00 | 60.49 | 59.50 | 16.806 | 173.0 / 173 | 445,451 | 99.71 | 0.492 / 0.549 |
| 2 | menü | 56.89 | 60.00 | 61.39 | 58.80 | 17.006 | 369.4 / 404 | 611,050 | 95.77 | 0.992 / 1.144 |
| 2 | yarış düzü | 58.93 | 60.00 | 60.64 | 59.36 | 16.845 | 442.6 / 461 | 516,008 | 100.02 | 0.610 / 1.311 |
| 2 | yarış virajı (Parabolica) | 57.90 | 60.00 | 61.47 | 58.79 | 17.010 | 176.0 / 176 | 502,475 | 99.78 | 1.044 / 1.085 |

- Açılış/kurulum: yalnız `RaceTrack` **629.1 ms**; `main.tscn` q0 213.6+637.9+551.7 ms, q1 171.1+675.0+88.2 ms, q2 298.8+1341.2+133.1 ms (yükleme + instantiate/add_child + ilk kare).
- Nesne sayısı 3,642–3,832; düğüm 1,013–1,021; monitör FPS ort. 58.41–60.13. Tüm koşullar VSync 60 FPS tavanında; **headroom (VSync kapalı) ölçülmedi**.
- En yüksek draw yükü kalite 1 yarış düzü: 442.8 ort. / 461 maks. En düşük virajda 173. Kalite 0/1/2 arasında FPS farkı yok (tavan); üçgen farkı menüde 579k/617k/611k.
- Raw: `perf_baseline.json` (9/9, `complete:true`), `perf_baseline_raw.txt`, `_perf_live.txt`.

### 2.5 Statik pist denetimi — dört bulgu da doğrulandı
Komut: `godot_run_headless(project_path=wt-qa, scene="tests/track_audit.tscn", timeout_ms=45000)` → exit_code 0.
- **(A) Ters tabelalar:** 12/12 sponsor board `dot(okunabilir yüz, tangent) = +1.000` (ör. FLYBY (153.3, 4.2, −1244.4), yüz (0.71,0,−0.71), tangent (0.71,0.01,−0.71)); 8/8 marshal kulübesi `dot_forward=1.000`; `Label3D.double_sided` varsayılanı `true` → yaklaşan araç aynalanmış yazı görür. Kod: `track.gd:1816-1818, 2054-2070, 2090`. Öneri: `_yaw_facing_oncoming_traffic` + `double_sided=false`.
- **(B) Lastik duvarı:** `EscapeTireWall` visuals=24, colliders=12 (%50); 12 görselin (odd sıralar) kendi collider'ı yok; görsel aralık min 2.114 / ort 2.986 / maks 4.079 m; collider aralığı min 4.24 / maks 8.159 m, yarıçap 0.44 m (çap 0.88 m) → 3.4–7.3 m boşluk. En kötü görsel `(−15.98, 0.80, −842.37)`; en yakın collider 4.079 m. Kod: `track.gd:878-915` (`if count % 2 == 0`). Öneri: her yığına silindir + ardışık kutu segmentleri.
- **(C) Bariyer katlanması:** 9 katlanmış segment (sol 3: idx 917–919, Roggia; sağ 6: idx 387–388 T1 ve idx 926–929 Roggia); 62 örnekte iç offset yarıçapı < 15.8 m; en dar `_radius_at` 12.73 m (idx 394, (22.2,0.2,−777.6)). Örnek: mid idx 918 (661.1, 9.6, −1474.0) `seg_dot=−0.116`; idx 387 (10.2,0.2,−771.0) `seg_dot=−0.122`. Kod: `track.gd:602-646`. Öneri: offset polyline loop-erasure/chord bridge.
- **(D) Normalsiz yüzeyler:** `has_normal_flag=false, normals=0` olan lit mesh'ler: RoadMesh (17,382 vertex), RunoffMesh (34,212), GravelTraps (4,080), RettifiloEscapeRoadMesh (528), EscapeOuterApronMesh (528), GreenRunoffIslandMesh (312), RoggiaEscapeApronMesh (240), PitLane (3,000), Paddock (3,030) — 9 mesh. `EdgeLines` normali aşağı ama unshaded; `KerbsMesh`/`Terrain`/`StartLine`/`PitBox*` normali var. Kodda eksik `generate_normals()` satırları `TRACK_BULGULARI.md` §4 tablosunda. Öneri: ilgili commit'lerden önce `generate_normals()`.

### 2.6 Lineer sönümleme tavanı (teşhis; lead'e iletildi, araçlar düzeltiyor)
- `tests/vehicle_force_probe.tscn` 120 Hz: vites geçişi sırasında motor torku 0 iken v=114.6 km/h (31.8 m/s) yavaşlama **−4.38 m/s²**; hesap aero drag 570 N + lineer sönüm 0.12·31.8·1000≈3,816 N = 4,386 N → −4.39 m/s² (birebir).
- Toplam sönüm: `car.gd:166 linear_damp=0.02` + Godot varsayılan `physics/3d/default_linear_damp=0.1` = 0.12 s⁻¹. 47 m/s'te ~5.6 kN geri çekme; 170.5 km/h'te itiş ~7.7 kN − drag ~1.27 kN − sönüm ~5.68 kN ≈ 0 (yuvarlanma/aktarma ile). Araç 5./6. vitese hiç geçemiyor; 0→170 km/h ~18 s.
- Etki: baseline tur süresi 146.36 s; 100–130 s hedefi bu sönümleme ile imkânsız (170 km/h sabit hızda bile 122.3 s). Lead bulguyu araçlar ajanına iletti; merge sonrası `lap_driver` süresi kısalacak — ikinci turda yeni süre ölçülmeli, regresyon kapısı süreye değil geçerlilik/ihlalsizliğe bağlanmalı.

### 2.7 HUD / touch / main küçük bulguları (özet; tam kanıt `TRACK_BULGULARI.md` §6)
1. `main.gd:865-947` autotest zayıflığı (yukarıda 2.2).
2. `hud.gd:23-24` lastik hamuru grip/ömür çubukları `TireModel` ile tutarsız (grip `[1.0,0.78,0.58]` vs gerçek normalize `[1.0,0.893,0.813]`; ömür `[0.44,0.72,1.0]` vs gerçek `[0.374,0.58,1.0]`).
3. `hud.gd:147` `_compact=true` sabit → non-compact dalla ölü kod.
4. `touch_controls.gd:12,294` kullanılmayan `auto_requested` sinyali / `auto` butonu yok.
5. `main.gd:780-790,817-839` `_respawn` → `_clear_pit` `pit_stops`'u sıfırlıyor (ileride sonuç/istatistik için veri kaybı; HUD göstermiyor).
6. `main.gd:581` tur süresi `_process(delta)` ile; FPS <~10'da fizik `max_physics_steps_per_frame=12` sınırına takılınca tur süresi simülasyondan sapar (mobil adalet).
7. `main.gd:642-664` `_save_records` testlerde kullanıcı rekorunu ezebilir (lap_driver yedek/geri yükleme yapıyor; opsiyonel QA bayrağı önerildi).
8. `main.gd:850-853` `_load_records` sonlu/pozitif doğrulama yok.
9. `touch_controls.gd:300` vs `:382` `half` yarıçapı 2 px farklı (çok düşük, kozmetik).
10. `main.gd:405-420` TC/ABS yeni seansta varsayılana dönmüyor (tasarım notu).

---

## 3. Hâlâ kırmızı olanlar (nedeniyle)

1. **Statik pist bulguları A–D:** Kodda düzeltme yapılmadı (QA'nın görevi rapor etmek; `track.gd` görsel ajanı/lead'in sahipliğinde). Dördü de ölçümle doğrulandı; öneri patch'leri `TRACK_BULGULARI.md`'de. Görsel ajanı uyguladıktan sonra `track_audit` ile tekrar ölçülmeli.
2. **Lineer sönümleme / düşük son hız:** Bu worktree'nin baseline'ında hâlâ mevcut (`car.gd` üretim dosyası; QA dokunmadı). Araçlar ajanının düzeltmesi merge edilince çözülecek; o zamana kadar tur süresi 146 s ve 5./6. vites kullanılamıyor. Lead bilgilendirildi.
3. **`--autotest` zayıflığı:** Üretim `main.gd` değiştirilmediği için hâlâ duvara çarpmayı/pist dışını PASS sayıyor (kanıt yukarıda). Yeni `lap_driver` regresyon kapısı olarak devrede; `main.gd` düzeltmesi lead'in kararı.
4. **Yeni modlar (Yarış/AI, Sıralama/hayalet, ERS):** Baseline'da kod yok; yalnız kabul senaryoları tasarlandı (`KABUL_SENARYOLARI.md`). **Test edilmedi, PASS denemez.** Lead merge ettikten sonra ikinci turda uygulamalı test edilecek.
5. **Performans headroom'u ölçülemedi:** VSync açık olduğu için tüm koşullar 60 FPS tavanında; gerçek GPU başlık payı ve olası regresyon eşiği için VSync kapalı ek koşu gerekli. Gece/yağmur performansı baseline'da olmadığı için ölçülmedi.
6. **Paylaşılan kaynak kısıtı:** `user://` tüm ajanlarca ortak; `user://flyby_records.cfg` / `flyby_settings.cfg` / loglar başka ajanlarca değiştirilebilir. Chrome arka planda ~1.1 GB working set ile açıktı; başka ajanların headless işleri CPU yarışı yapmış olabilir. Ölçümler bu koşullarda alındı; after ölçümünde aynı koşullar not edilmeli.
7. **`qa_probe` çıktısındaki 8 `none@offset` örneği:** Mevcut probe yalnız belirli yüzeyleri hata sayıyor; bu boşluklar (muhtemelen gantry/çizgi üstü örnekler) değiştirilmedi, bilgi olarak kaydedildi. `qa_probe` PASS kararı etkilenmedi.

---

## 4. Yapılmayanlar

- Üretim dosyalarında hiçbir düzeltme (track, car, main, hud, touch, project.godot) yapılmadı; `git push` yok.
- Yeni modlar için çalıştırılabilir test betikleri yazılmadı (kod baseline'da yok; ikinci turda entegrasyon sonrası `tests/` altında yazılacak).
- Entegrasyon sonrası `git merge main`, after performans tablosu (`PERF_AFTER.md`), yeni mod testleri ve nihai karşılaştırma ikinci tura bırakıldı (lead `send_message` ile çağıracak).
- VSync kapalı headroom, gece/yağmur, Android cihaz/export, ses/müzik ölçümü, çoklu araç performansı yapılmadı (Tur 3 ilk teslim kapsamı dışı / baseline'da yok).
- `--autotest`'in gerçek CLI bayrağıyla (`-- --autotest`) bağımsız koşumu `godot_run_headless` argüman geçirmediği için yapılamadı; aynı mantık sarmalayıcı ile başsız koşturuldu (dürüstlük notu). Önceki tur raporundaki gerçek CLI sonucu (AUTOTEST PASS, 127.6 km/h) ile tutarlıdır.

---

## 5. İkinci tur planı (lead entegrasyon sonrası)

1. `wt-qa` worktree'sinde `git merge main` (veya lead'in verdiği entegrasyon commit'i); çakışmalarda yalnız QA dosyaları (`tests/lap_driver*`, `tests/perf_probe*`, `tests/track_audit*`, `tests/autotest_wrapper*`, `docs/qa/*`) korunur.
2. `qa_probe`, `track_audit`, `lap_driver` (önce hızlı 60 Hz, sonra 120 Hz gerçek pencere/headless — lineer sönümleme düzeltmesiyle 120 Hz tur 130 s altına inerse `godot_run_headless` yeterli olabilir), `autotest_wrapper` çalıştırılır.
3. `perf_probe` yeni oturumla (`OUT_JSON = docs/qa/perf_after.json`, `SESSION = after-<commit>`) 9 koşu tamamlanır; `docs/qa/PERF_AFTER.md` baseline ile hücre hücre karşılaştırılır (FPS, p05, draw, üçgen, bellek, fizik; regresyonlar net yazılır).
4. `KABUL_SENARYOLARI.md` §0 keşfi yapılıp R/Q/E senaryoları `tests/modes_acceptance.gd/.tscn` olarak uygulanır; kritik hatalar lead'e bildirilir; test-only düzeltmeler QA worktree'sinde kalır, üretim dosyalarına dokunulmaz.
5. Sonuçlar `docs/qa/MODLAR_SONUC.md`, `docs/ajan-raporu-qa.md` güncellemesi ve yerel commit ile teslim edilir; push yapılmaz.

---

## 6. Tur 2 — Entegre son sürüm bağımsız doğrulaması (`af98f3f`)

### 6.1 Kapsam, merge ve ortam
- Başlangıç: `wt-qa` dal `gelistirme/qa`, `c8b6550`, çalışma ağacı temiz (yalnız bu QA worktree'si kullanıldı; ana çalışma ağacına ve diğer `wt-*` klasörlerine yazılmadı, `git push` yok).
- `git -C wt-qa merge --no-edit main`: **fast-forward c8b6550 → af98f3f**, çakışma yok, 68 dosya değişti (+2223/−151; TRELLIS LMH/GT3/Aurora modelleri, güncel görsel katman, testler, docs/screenshots). Üretim dosyaları (`scripts/**`, `project.godot`) main'den olduğu gibi geldi; QA bu turda üretim dosyası değiştirmedi.
- **Import önbelleği:** `wt-qa/.godot/imported` merge sonrası 78 eski artefakt içeriyordu; yeni TRELLIS GLB/doku/ses/FX kaynakları yoktu. İlk `qa_probe` bu nedenle yüzlerce `Failed loading resource` ve TRELLIS için `legacy fallback` verdi. `wt-qa`'daki 100 `.import` dosyasının tamamının `flyby-motorsports` (af98f3f) ile SHA-256 aynı olduğu doğrulandı; ana çalışma ağacının `.godot/imported` klasöründen eksik **141 dosya (59.1 MB)** yalnız `wt-qa/.godot/imported` içine kopyalandı (gitignore'lu türetilmiş önbellek). Sonrasında tüm testler temiz kaynak yüklemeyle koştu. Kopyalanan `.scn` dosyalarında stderr'e `invalid UID ... using text path instead` uyarıları düşer (TRELLIS webp alt kaynakları); yükleme metin yoluyla başarılıdır, `qa_araclar_probe` 5 aracı da `legacy=false` doğruladı. **Yeni worktree'de test/ölçüm öncesi import şarttır.**
- Tüm headless koşular `godot_run_headless(project_path=wt-qa, ...)` ile; gerçek pencere ölçümleri `godot_run_project(project_path=wt-qa, ..., port=9106)` ile yapıldı. Gerçek pencere brute kuvvetle değil, godot_* araçlarıyla açıldı.

### 6.2 Başsız (headless) doğrulama tablosu

| Test | Komut (scene) | Süre / timeout | Exit | Sonuç | Ham çıktı |
| --- | --- | --- | ---: | --- | --- |
| `qa_probe` | `tests/qa_probe.tscn` | timeout 180000, ~20 sn | 0 | **PASS** — placements 2898, bad_wheel_contacts 0, no_contact 0, 34/34 escape, landing peak 13,290 N (4.35×) | [`raw_tur2/qa_probe_stdout.txt`](qa/raw_tur2/qa_probe_stdout.txt) |
| `modlar_probe` | `tests/modlar_probe.tscn` | timeout 180000 | 0 | **PASS — 243 PASS / 0 FAIL** (`MODLAR_TEST SUMMARY: passed=243 failed=0`); ERS, yarış/AI 4 tur, hayalet, TA, practice akışları | [`raw_tur2/modlar_probe_stdout.txt`](qa/raw_tur2/modlar_probe_stdout.txt) |
| `qa_araclar_probe` | `tests/qa_araclar_probe.tscn` | timeout 180000 | 0 | **PASS** — 5 araç sözleşme + TRELLIS görsel + 0-100/son hız (aşağıda) | [`raw_tur2/qa_araclar_probe_stdout.txt`](qa/raw_tur2/qa_araclar_probe_stdout.txt) |
| `qa_araclar_sahne_probe` (main'den yeni) | `tests/qa_araclar_sahne_probe.tscn` | timeout 120000 | 0 | **PASS** — 5 araç gerçek Monza'da 4/4 temas, hız 93.6–112.1 km/h (3 sn), rig_err 0.0000 m, legacy yalnız flyby_gtp | [`raw_tur2/qa_araclar_sahne_probe_stdout.txt`](qa/raw_tur2/qa_araclar_sahne_probe_stdout.txt) |
| `test_driver_profile` | `tests/test_driver_profile.tscn` | timeout 90000 | 0 | **PASS** — 34 PASS / 0 FAIL; 14/14 başarım, kayıt/yükleme, özet satırı | [`raw_tur2/test_driver_profile_stdout.txt`](qa/raw_tur2/test_driver_profile_stdout.txt) |
| `autotest_wrapper` | `tests/autotest_wrapper.tscn` | timeout 60000 | 0 | **AUTOTEST PASS ama test zayıf** — araç pist dışına çıkıp 0 km/h duruyor, tur tamamlanmıyor, yine PASS (aşağıda) | [`raw_tur2/autotest_wrapper_stdout.txt`](qa/raw_tur2/autotest_wrapper_stdout.txt) |
| `track_audit` | `tests/track_audit.tscn` | timeout 60000 | 0 | Tamamlandı — **A–D dördü de hâlâ geçerli**, sayılar baseline ile aynı | [`raw_tur2/track_audit_stdout.txt`](qa/raw_tur2/track_audit_stdout.txt) |
| `lap_driver` hızlı | `tests/lap_driver_ts2.tscn` (kopya: TIME_SCALE=2.0) | timeout 125000, duvar 59.38 sn | 0 | **PASS** — 118.742 s oyun içi, `official_valid=true`, 60 Hz hızlandırılmış (aşağıda) | [`raw_tur2/LAP_DRIVER_TS2_RAW.txt`](qa/raw_tur2/LAP_DRIVER_TS2_RAW.txt) |
| `perf_probe_after` | `tests/perf_probe_after.tscn`, **gerçek pencere** | 9 çağrı × ~12 sn; 12:35:05–12:38:12 | 0 (her çağrı) | **9/9 koşu tamam** (`complete:true`) | [`perf_after.json`](qa/perf_after.json), [`perf_after_raw.txt`](qa/perf_after_raw.txt), [`_perf_after_live.txt`](qa/_perf_after_live.txt) |
| `final_window_probe` | `tests/final_window_probe.tscn`, **gerçek pencere** | 12:48:00–12:48:34 (~34 sn) | 0 | **64 PASS / 0 FAIL** — (a) grid rollout, (b) TA monza_lmh, (c) hood iki araç, (d) AudioDirector, (e) 5 görsel preset; `FINAL_WINDOW PASS` | [`raw_tur2/final_window_probe.txt`](qa/raw_tur2/final_window_probe.txt), [`raw_tur2/final_window_probe.json`](qa/raw_tur2/final_window_probe.json), [`FINAL_DOGRULAMA.md`](qa/FINAL_DOGRULAMA.md), 11 PNG `qa/screenshots/qa_final_*.png` |

#### `qa_araclar_probe` — 5 araç (tamamı yeni fizik, `bad=false`)
| Araç | 0-100 km/h | 0-200 km/h | Son hız (zirve) | Vites | Görsel | Not |
| --- | ---: | ---: | ---: | ---: | --- | --- |
| `flyby_gtp` | 2.80 s | 7.39 s | 303.4 km/h @46 s | 6 | legacy model, 4 rig, tex 2048² | 1000 kg, RWD |
| `apex_v10` | 3.22 s | 9.38 s | 278.9 km/h @46 s | 6 | TRELLIS (`legacy=false`), 4 rig | 1245 kg, RWD |
| `monza_lmh` | 2.59 s | 6.56 s | 323.2 km/h @44 s | 7 | TRELLIS | 1030 kg, AWD %42 ön |
| `vortex_gt3` | 2.95 s | 8.83 s | 279.0 km/h @40 s | 6 | TRELLIS | 1300 kg, RWD |
| `aurora_lmh` | 2.82 s | 6.66 s | 330.7 km/h @52 s | 7 | TRELLIS | 1040 kg, AWD %45 ön |
- Ölçümler lead'in verdiği referanslarla birebir: GTP 2.80/303.4; APEX 3.22/278.9; LMH 2.59/323.2; Vortex 2.95/279.0; Aurora 2.82/330.7. Tork bölünmesi apex 0.000, monza 0.420, vortex 0.000, aurora 0.450 (beklenenle aynı); ERS boost_scale 1.24–1.30 aralığı `modlar_probe`'da doğrulandı.

#### `modlar_probe` — 243 PASS / 0 FAIL (öne çıkanlar)
- Bölüm 1 menü: 15 PASS (ERS menüde 0/boost 1.0, HUD/hayalet/sonuç kapalı, Shift `ers_boost` InputMap, dokunmatik üst çubuk 624 px ≤1600, paneller çakışmıyor).
- Bölüm 2 pratik + ERS entegrasyonu: gerçek Shift + gaz ile ERS aktif, enerji 60→55.1→51.8; frenle hasat 20→33; `boost_scale` 1.28 ve her kare senkron.
- Bölüm 3 ERS birim: tüketim/hasat/latch/100 sınırı/araç bazlı boost farkı (gtp 1.28, apex 1.24, lmh 1.30; bilinmeyen 1.28).
- Bölüm 4 yarış: 4 AI, P5 grid, AI en iyi turlar **102.07–109.43 s**, 4 tur bitiş 416.27–444.85 s (toplam simülasyon 645.0 s), 61 sıra değişimi, sonuç tablosu 5 araç sıralı; erken bitişte tahmini AI süreleri; TEKRAR/restart/ana menü temizliği. **AI 1.14 kalibrasyonu ve grid rollout fix'i bu koşuda doğrulandı.**
- Bölüm 5–7 hayalet + zaman saldırısı: 201 örnek, sektör/delta/madalya (altın 96, gümüş 106, bronz 118), PB/hayalet diskten yükleme, `time_attack` ana akışı (start çizgisi öncesi saat başlamaz; çizgi geçilince t=0; 3 tur; geçersiz son tur PB'yi bozmaz; sonuç GÜMÜŞ; tekrar dene; restart; menü temizliği).
- Not: `modlar_probe`'u doğrudan koştuktan sonra tam çıktıyı dosyaya almak için test-only `_tee` kopyası (`tests/_qa_raw_modlar.gd/.tscn`, geçici, commit edilmedi) aynı probe'u tekrar koşturdu; sonuç yine **243/0** ve 274 satırlık stdout [`raw_tur2/modlar_probe_stdout.txt`](qa/raw_tur2/modlar_probe_stdout.txt) içine Godot tarafından yazıldı.

#### `lap_driver` — 60 Hz hızlandırılmış bağımsız koşu (headless)
- Komut: `godot_run_headless(project_path=wt-qa, scene="tests/lap_driver_ts2.tscn", timeout_ms=125000)`. `tests/lap_driver_ts2.gd`, `lap_driver.gd`'nin yalnız `TIME_SCALE := 2.0` yapılmış QA kopyasıdır (üretim değil); orijinal `lap_driver.gd` `TIME_SCALE=1.0` olarak kalmıştır. Çıktı: [`raw_tur2/LAP_DRIVER_TS2_RAW.txt`](qa/raw_tur2/LAP_DRIVER_TS2_RAW.txt).
- **`LAP_RESULT status=PASS reason=lap_completed lap_time=118.742 s official_valid=true max_speed=278.5 km/h avg_speed=176.7 km/h max_lat_g=3.08 max_long_g=1.19 max_lateral_offset=5.16 m mean_lateral_offset=-0.40 m`**
- `invalid_seen=false`; `wall_contact_ticks=0`; `wheel_off_surface_ticks=0`; `all_wheels_off_ticks=0`; `partial_contact_ticks=0`; `min_contacts=4`; `surface_counts={ "asphalt": 28423, "kerb": 81 }` (toplam 28,504 = 7,126 adım × 4 teker); `current_lap=2`, `last_lap_time=118.742`, `best_lap_time=118.742`, mesaj `YENİ TUR REKORU`; `in_pit_lane=false`, `pit_stops=0`.
- `physics_ticks=7126`, `mean_physics_delta=0.016667` (60 Hz), `sim_time=118.77 s`, `wall_time=59.38 s`, `time_scale=2.00`. **Bu 120 Hz gerçek zaman koşumu değildir**; `Engine.time_scale > 1` fizik dt'sini ölçekler. Lead'in main üzerindeki 120 Hz tam tur ölçümü **118.653 s PASS** (0 ihlal, max 278.5 km/h) ile tutarlıdır. Bağımsız 120 Hz gerçek pencere koşusu, lead'in penceresi kapandıktan sonra ayrıca denenmek üzere planlandı (bu raporun sonundaki durum notuna bakın).
- Baseline'daki lineer sönümleme tavanı (146.361 s, 172.9 km/h) **çözülmüş**: yeni fizikle tur 27.6 s kısaldı, 6. vites ve 278.5 km/h görüldü; sürücü kerb kullanımına izin verdi (81 kerb teması, 0 pist dışı). Sürücü hâlâ eski `A_LAT_BASE=13.5` profiliyle koştuğu için bu süre aracın gerçek limiti değil, güvenli tur süresidir.

#### `autotest_wrapper` — PASS ama zayıf (durum değişmedi)
- `max_hız=157.2 km/h max_rpm=7576 min_rpm=1100 vitesler=[1,2,3] max_temas=4/4 mesafe=234.5 m tur_süresi=12.00 s yan=9.17 g aşınma=2%`; son satır `AUTOTEST PASS`, exit 0. Baseline'a göre maks hız 127.6→157.2 km/h, mesafe 170.1→234.5 m.
- Zayıflık kanıtı: t=8.5'te x=13.1 m (pist yarı genişliği 5.8 m → pist dışı), t=9.0'da 106.9→34.3 km/h, t=11.0'da 0 km/h ve konum (9.8, 0.5, −218.3); `current_lap` 1'de kalıyor, tur tamamlanmıyor, test yine PASS. `yan=9.17 g` ±90 m/s² clamp'inden. Yeni modların ve yeni fiziğin asıl regresyon kapısı `lap_driver` + `modlar_probe`'dur; `--autotest` tek başına kullanılmamalıdır (öneri `TRACK_BULGULARI.md` §6.1'de).

#### `qa_probe` — PASS
- `QA_TRACK` counts baseline ile aynı: asfalt@−4.0/−2.5/0/+2.5/+4.0 = 2894/2897/2897/2893/2896; none 3/4/1; `escape_over_road_count=0`; `t1_center_bad=[]`; `escape_own_rows_top=34/34`.
- `QA_LINE placements=2898 bad_wheel_contacts=0 no_contact=0`; `QA_LANDING frames_air=31 max_wheel_load_N=13290.0 static_avg_N=3053.0 peak_ratio=4.35` (baseline 35 / 11773 / 2453 / 4.8). Son satır `QA_PROBE PASS`.

#### `track_audit` — A–D güncel durum (ayrıntı `TRACK_BULGULARI.md` §7)
- **A ters tabelalar:** hâlâ geçerli — 12/12 sponsor `dot=+1.0`, 8/8 marshal `dot=+1.0`, `Label3D.double_sided=true`.
- **B çarpışmasız lastik duvarı:** hâlâ geçerli — 24 görsel / 12 collider (%50); 12 görselin collider'ı yok; görsel aralık 2.114–4.079 m, collider aralık 4.24–8.159 m (r=0.44 m); en kötü offset 4.079 m @(−15.98, 0.8, −842.37).
- **C katlanmış iç bariyer:** hâlâ geçerli — 9 katlanmış segment (sol 3: 917–919; sağ 6: 387–388, 926–929), 62 cusp örneği, en dar merkez yarıçapı 12.73 m (idx 394).
- **D normalsiz lit mesh'ler:** hâlâ geçerli — 9 mesh: RoadMesh (17,382), RunoffMesh (34,212), GravelTraps (4,080), RettifiloEscapeRoadMesh (528), EscapeOuterApronMesh (528), GreenRunoffIslandMesh (312), RoggiaEscapeApronMesh (240), PitLane (3,000), Paddock (3,030); hepsinde `has_normal_flag=false, normals=0`.
- Görsel ajanı `track.gd` değiştirmiş olmasına rağmen bu dört bulgu sayılarıyla aynen duruyor; QA üretim dosyasına dokunmadı.

### 6.3 Gerçek pencere performans after — 9/9 (`af98f3f`)
- Ayrıntılı rapor: [`docs/qa/PERF_AFTER.md`](qa/PERF_AFTER.md). Ölçüm: 2026-12-18 12:35:05–12:38:12, gerçek pencere 1600×900, VSync açık, GL Compatibility/opengl3, Godot 4.7.2, RTX 5060 Laptop (8151 MiB, sürücü 621.24), Ryzen 5 240, **Chrome kapalı** (baseline'da 11 süreç ~1.116 GB açıktı — after lehine fark).
- Araç: [`tests/perf_probe_after.gd`](../../tests/perf_probe_after.gd)/[`.tscn`](../../tests/perf_probe_after.tscn), oturum `after-af98f3f-20261218`, `flyby_gtp`, 0.6 sn ısınma + 3.0 sn, 180–181 kare/hücre. Baseline dosyaları korundu (`baseline_snapshot/` + hash doğrulandı).

| Kalite | An | FPS min b→a | FPS ort b→a | FPS p05 b→a | p95 kare ms b→a | Draw ort/maks b→a | Üçgen ort b→a | Statik MiB b→a | Fizik ms ort/p95 b→a |
| ---: | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0 | menü | 58.02→53.96 | 60.00→60.01 | 59.34→59.26 | 16.852→16.875 | 371.4/404→435.2/468 | 579,231→347,321 | 95.62→109.01 | 0.528/0.618→0.757/1.812 |
| 0 | yarış düzü | 41.60→55.89 | 59.85→60.00 | 58.56→59.43 | 17.073→16.826 | 437.9/460→441.1/457 | 474,657→278,049 | 99.86→116.19 | 0.712/1.289→0.799/1.322 |
| 0 | Parabolica | 53.78→57.08 | 60.00→60.00 | 59.48→59.23 | 16.813→16.883 | 173.0/173→164.0/164 | 445,451→193,117 | 99.63→114.97 | 1.081/1.820→0.735/0.929 |
| 1 | menü | 58.17→58.48 | 60.00→60.00 | 59.33→59.41 | 16.855→16.822 | 376.6/409→501.1/533 | 616,967→776,797 | 95.70→109.19 | 0.605/0.640→0.648/0.790 |
| 1 | yarış düzü | 57.91→58.18 | 60.01→60.00 | 59.00→59.05 | 16.949→16.935 | 442.8/461→494.6/519 | 511,993→669,111 | 99.95→115.68 | 0.711/0.812→0.661/0.739 |
| 1 | Parabolica | 58.76→56.63 | 60.00→60.00 | 59.50→59.17 | 16.806→16.900 | 173.0/173→185.0/185 | 445,451→449,529 | 99.71→115.16 | 0.492/0.549→0.628/0.656 |
| 2 | menü | 56.89→57.59 | 60.00→60.00 | 58.80→59.29 | 17.006→16.857 | 369.4/404→572.2/614 | 611,050→1,010,179 | 95.77→109.39 | 0.992/1.144→0.908/1.532 |
| 2 | yarış düzü | 58.93→58.17 | 60.00→60.00 | 59.36→59.20 | 16.845→16.874 | 442.6/461→542.3/567 | 516,008→925,986 | 100.02→115.88 | 0.610/1.311→0.635/0.670 |
| 2 | Parabolica | 57.90→58.42 | 60.00→60.00 | 58.79→59.39 | 17.010→16.836 | 176.0/176→209.0/209 | 502,475→603,429 | 99.78→115.37 | 1.044/1.085→0.547/0.690 |

**Performans yorumu (dürüst):**
- **FPS düşüşü yok** (VSync 60 tavanı; ortalama 60.00–60.01, p95 kare 16.82–16.94 ms, en uzun kare 18.53 ms; baseline'da 24.04 ms'lik q0 düz sıçraması yok). Ancak **headroom (VSync kapalı) ölçülmedi**; after'ın Chrome'suz alınması FPS lehine bir farktır.
- **Draw regresyonu (kalite 1/2):** q1 menü +%33.1 (501 ort./533 maks.), q1 düz +%11.7 (495/519); q2 menü +%54.9 (572/614 — yeni tepe), q2 düz +%22.5 (542/567), q2 Parabolica +%18.8 (209); q1 Parabolica +%6.9 (185). q0 düz +%0.7 (441/457), q0 menü +%17.2 (435/468), q0 Parabolica −%5.2 (164).
- **Üçgen:** q0 belirgin hafifledi (−%40.0 menü, −%41.4 düz, −%56.6 viraj). q1/q2 ağırlaştı: q1 menü +%25.9 (777k), q1 düz +%30.7 (669k), q1 viraj +%0.9 (450k); q2 menü +%65.3 (**1.01M**), q2 düz +%79.5 (**926k**), q2 viraj +%20.1 (603k).
- **Statik bellek:** 9/9 hücrede **+13.39…+16.33 MiB** (95.6–100.0 → 109.0–116.2 MiB); artış kalite 0'da da var. Düğüm 1013–1021→1129–1138.8; nesne 3,642–3,832→4,102–4,318 (menü q2 771→1992). Sızıntı kanıtı değil, kalıcı taban artışı.
- **Fizik:** ort. 0.547–0.908 ms, p95 0.656–1.812 ms; 8.33 ms bütçesinin çok altında, regresyon yok. q0 menü p95 1.812 (baseline 0.618) tek örnek anomali gibi, tekrarlanmalı.
- **Metodoloji uyarısı:** yeni fizikle düz anında araç %80 gaz + 0.8 sn sonunda 110.8 km/h yerine **127.7–128.4 km/h**'e ulaşıyor; düz hücresinde kamera aynı pist noktasında değil (q0 düz üçgen düşüşü kısmen bundan olabilir). Menü ve Parabolica sabit konumdur. Ayrıca q0 düz dışındaki tüm after hücreleri q1/q2'de kaynak artışını net gösteriyor.

### 6.4 Gerçek pencere ek regresyon testleri (a–e) — **KOŞULDU: 64 PASS / 0 FAIL**
- Test-only sonda: [`tests/final_window_probe.gd`](../../tests/final_window_probe.gd) + [`tests/final_window_probe.tscn`](../../tests/final_window_probe.tscn), gerçek pencere 1600×900 (`godot_run_project(project_path=wt-qa, scene="tests/final_window_probe.tscn", port=9106)`), kalite 2, VSync açık, GL Compatibility/opengl3, RTX 5060 Laptop. Lead main penceresini kapatıp "açık Godot sürecim yok" dedikten sonra (12:45:45 kontrolü: Godot süreç 0) koşuldu. Ayrıntı, tablolar ve 11 ekran görüntüsü: [`docs/qa/FINAL_DOGRULAMA.md`](qa/FINAL_DOGRULAMA.md); ham log: [`raw_tur2/final_window_probe.txt`](qa/raw_tur2/final_window_probe.txt) (118 satır), [`raw_tur2/final_window_probe.json`](qa/raw_tur2/final_window_probe.json).
- **İlk koşum (12:45:53–12:46:36): 62 PASS / 2 FAIL** — ikisi de ürün değil sonda mantık hatasıydı: (1) zaten aktif `day/dry` için `Settings.changed` beklenmesi (`apply_count` 5→5; setter aynı değerde sinyal yaymaz), (2) gün batımı farkının yalnız ortalama RGB skalasıyla ölçülmesi (day 78.21 vs sunset 77.12; oysa renk uzaklığı 75.51). Sonda düzeltildi (no-op beklentisi, R/G/B ayrı + renk uzaklığı metriği, fps_p05/p95 birim düzeltmesi, `rain_loop` loop anahtarı, log TXT kapanış sırası) ve **ikinci koşum 12:48:00–12:48:34: `FINAL_WINDOW SUMMARY passed=64 failed=0 leftover_temp=0` / `FINAL_WINDOW PASS`**. Ürün davranışı iki koşumda da çalışıyordu; ilk koşum notu [`raw_tur2/final_window_probe_ilk_kosum_notu.txt`](qa/raw_tur2/final_window_probe_ilk_kosum_notu.txt).
- **(a) YARIŞ grid rollout — PASS:** `race_requested.emit("apex_v10")` → `game_mode="race"`, 4 AI, P5, `apex_v10` TRELLIS (`legacy=false`), HUD açık, ses `race_theme`/`race`/çalıyor; yeşil ışıkta grid idx 2861, `grid_crossed=false`, `current_lap=1`, `last_lap_time=-1`, `lap_invalid=false`. %100 gazla ilk start geçişi yeşilden **4090 ms** sonra: önceki idx 2896 → idx 0, hız 119.1→**119.5 km/h**, `current_lap_time=4.100 s`; **`current_lap==1`, `last_lap_time==-1.0`, `lap_invalid==false`, `_race_grid_crossed==true`**. Hayalet tur/hatalı geçersiz tur yok.
- **(b) TA `monza_lmh` — PASS:** sinyal sonrası `game_mode=="time_attack"`, TimeAttack oturumu (3 tur), `race_session==null`, `monza_lmh` TRELLIS (`legacy=false`), HUD açık, COUNTDOWN; AudioDirector **`time_attack_theme`/`time_attack`/çalıyor**. Yeşilde `_ta_timing_started=false`, süre 0.000. Start çizgisi yeşilden **1733 ms** sonra (idx 2896→0, hız 66.9 km/h): `_ta_timing_started=true`, `current_lap_time=0.000`, mesaj `ZAMAN TURU BAŞLADI`, `current_lap=1`, `last_lap_time=-1`, `lap_invalid=false`. 0.817 s sonra sürüşte: **süre 0.817 s**, hız **98.3 km/h**, idx 9, HUD açık, `lap_invalid=false`, müzik hâlâ `time_attack_theme` (poz. 5.466 s).
- **(c) Hood kamera (mode 1) — PASS:** sürüşte gerçek `m._cycle_camera()` (KAMERA) çağrısı; `camera_mode==1`, `_chase.camera_mode==1`. **apex_v10:** kamera y **2.216 m** (araç kök y 0.647), hız 141.5 km/h, `legacy=false`; 1600×900 görüntü ort. RGB **89.09**, luma 84.70, koyu piksel oranı 0.029 (>20 eşiği kolayca geçildi). **monza_lmh:** kamera y **2.186 m** (kök y 0.615), hız 119.7 km/h, `legacy=false`; ort. RGB **84.45**, luma 80.87, koyu oran 0.028. Görseller [`qa_final_hood_apex_v10.png`](qa/screenshots/qa_final_hood_apex_v10.png), [`qa_final_hood_monza_lmh.png`](qa/screenshots/qa_final_hood_monza_lmh.png) incelendi: yol/gökyüzü/tribün/HUD net, siyah ekran yok; `KAMERA: KAPUT` mesajı görünür.
- **(d) AudioDirector — PASS:** menü `menu/menu_theme/true` → yarış `race/race_theme/true` → menü `menu/menu_theme/true` → TA `time_attack/time_attack_theme/true` → TA sürüşü `time_attack/time_attack_theme/true` → sonuç **`results/victory_sting/true`**, `results_active=true`, `results_return_mode="time_attack"` → menü `menu/menu_theme/true`. Sonuç akışı gerçek `main._finish_time_attack(res)` ile tetiklendi: `is_results_open()=true`, `race_active=false`; sonuç görseli [`qa_final_results_time_attack.png`](qa/screenshots/qa_final_results_time_attack.png) "ZAMAN SALDIRISI SONUCU" katmanını gösterir (enjekte turlar geçersiz olduğu için "GEÇERLİ TUR YOK"; geçerli tur madalya/sektör doldurma `modlar_probe`'da GÜMÜŞ 98.200 s ile doğrulanmıştı).
- **(e) RenderDirector presetleri — PASS (5/5):** `Settings.time_of_day/weather` setter'ları, 0.9 s bekleme, 2.0 s (122 kare) FPS örneği; kalite 2, `monza_lmh` yarışı (4 AI grid, parked).
  - `day/dry`: `apply_count=5` (zaten aktif; no-op), `sun_energy=1.42`, ambient 0.66, fog 0.00052, `tonemap_exposure=0.96`; görüntü RGB **78.23** (R63.81/G79.62/B91.25), luma 77.10.
  - `sunset/dry`: `apply_count=6`, sun 1.70, ambient 0.78, fog 0.00080, exposure 1.00; RGB **77.13** (R99.92/G74.74/B56.73), luma 78.80; gündüze renk uzaklığı **75.51**, R−B −27.44→+43.19 (turuncu gün batımı).
  - `night/dry`: `apply_count=7`, sun 0.95, ambient 0.86, fog 0.00130, exposure 1.08; RGB **32.17** (R22.19/G28.13/B46.18), luma 28.17; renk uzaklığı **138.18** (ay/yıldız/farlar).
  - `day/rain`: `apply_count=9` (7→9, tod+weather iki changed), sun 0.54, ambient 0.59, fog 0.00280, exposure 0.912; `rain_visible=true`, `rain_amount=760`; audio weather `rain`, **`rain_loop_playing=true`**; RGB **55.23**, luma 51.76 (damlalar + ıslak asfalt).
  - `night/rain`: `apply_count=10`, sun 0.36, ambient 0.903, fog 0.00320, exposure 1.1232; rain true/760, audio rain + rain loop true; RGB **31.50**, luma 28.23.
  - **Kısa FPS:** tüm presetlerde ort. **60.66–60.69 FPS** (VSync tavanı), min **58.37 / 58.21 / 57.31 / 57.31 / 51.21**, p05 58.75–59.04, p95 kare 16.938–17.021 ms, maks kare 17.13–17.45 ms (night/rain'de tek kare **19.527 ms** → min 51.21). Draw ort. 730.2 / 925.4 / 774.5 / 697.0 / 758.0 (maks 738/936/777/697/758), üçgen 1.51M / 1.76M / 1.34M / 1.11M / 1.18M, statik bellek 123.54 / 123.57 / 123.65 / **126.27** / **126.27 MiB** (yağmur +2.7 MiB). Bu kısa test kalite 2 `monza_lmh` yarışı olduğundan PERF_AFTER matristeki q2 `flyby_gtp` düz (542 draw/926k) ile aynı koşul değildir; draw yükü ve gece/yağmur tek-kare sıçraması ayrıca not edildi.
- **Temizlik:** `DriverProfile` yolu izole edildi, çıkışta `user://flyby_profile.cfg`'ye geri döndü; `flyby_qa_final_*` dosyaları yok (`leftover_temp=0`); `flyby_settings.cfg` yedekten geri yüklendi (hash aynı). Perf probe'un 12:38'de oluşturduğu `user://flyby_profile.cfg` (başlangıçta yoktu) silindi; final sonda izole olduğu için ona dokunmadı. `project.godot` enjeksiyonu/`autoload/` temizlendi.

### 6.5 Hâlâ kırmızı olanlar / açık riskler (Tur 2 sonu)
1. **Statik pist A–D:** Dördü de hâlâ geçerli (yukarıda sayılarla). Üretim düzeltmesi main'de yok; QA dokunmadı.
2. **`--autotest` zayıflığı:** Hâlâ pist dışına çıkıp 0 km/h dururken PASS veriyor. Regresyon kapısı olarak kullanılmamalı.
3. **Performans kaynak regresyonları:** q1/q2 draw call (+%7…+55) ve üçgen (+%20…+80, q1 Parabolica hariç), tüm hücrelerde +13–16 MiB statik bellek; q2 menü 1.01M üçgen / 614 draw, q2 düz 926k üçgen / 567 draw. FPS VSync tavanında 60'ta kaldı; **headroom ölçülmedi**, düşük güçlü GPU riski açık.
4. **q0 menü fizik p95 1.812 ms** (baseline 0.618) — mutlak küçük ama tekrarlanmalı; q1 Parabolica FPS min 56.63 vs 58.76 ve q2 düz min 58.17 vs 58.93 tek kare dalgalanmaları.
5. **Bağımsız 120 Hz gerçek zaman tam tur:** Bu turda yalnız 60 Hz hızlandırılmış headless PASS (118.742 s) alındı; lead'in 120 Hz main ölçümü (118.653 s PASS, 0 ihlal, max 278.5 km/h) ile uyumlu. Bağımsız 120 Hz gerçek pencere koşusu **yapılmadı** (lead'in penceresi kapandıktan sonra öncelik (a)–(e) sondasına verildi); bu bir eksiklik olarak kayıtlıdır. Sürücü 60 Hz'de 0 ihlal/0 duvar teması/4-4 temas/asfalt+kerb 28,504 örnek verdi; yeni fizikte 146.36 s → 118.74 s.
6. **Gerçek pencere (a)–(e):** **KOŞULDU — 64 PASS / 0 FAIL** (12:48:00–12:48:34). Ayrıntı §6.4 ve [`FINAL_DOGRULAMA.md`](qa/FINAL_DOGRULAMA.md); 11 ekran görüntüsü `docs/qa/screenshots/qa_final_*.png`. İlk koşumun 62/2 sonucu sonda mantık hatasıydı, düzeltilip yeniden koşuldu ve şeffaflık için not edildi. Gece/yağmurda tek kare 19.527 ms (kısa örnekte min 51.21 FPS) ve yüksek draw (697–936) gözlendi; bu ayrı bir perf matrisi değil.
7. **R/Q/E kabul senaryoları (`KABUL_SENARYOLARI.md`):** Ayrı bir `tests/modes_acceptance.gd` yazılmadı; kapsam `modlar_probe` (243 PASS) + gerçek pencere sonda ile karşılandı. R/Q/E'nin tamamı birebir aynı adlarla raporlanmadı — yapılmayanlar listesinde.
8. **Import önbelleği kırılganlığı:** Yeni worktree'de import yapılmazsa TRELLIS/audio/texture fallback oluşur; CI/QA'da `--headless --import` veya eşleşen önbellek şart.
9. **Ortam farkı:** Baseline Chrome açık, after Chrome kapalı; perf sonuçları bu farkla birlikte okunmalı. VRAM, VSync kapalı headroom ve gece/yağmur 9 hücreli performans matrisi ölçülmedi; gece/yağmur yalnız kısa sonda (§6.4e) ile not edildi.

### 6.6 Tur 2'de yapılmayanlar
- Üretim dosyalarında hiçbir değişiklik yapılmadı; `git push` yok. Ana çalışma ağacına/diğer worktree'lere yazılmadı.
- VSync kapalı headroom, koşu başına VRAM/GPU sıcaklık izleme, 3+ tekrarlı istatistik, gece/yağmur 9 hücreli matris, Android/export testi yapılmadı.
- `tests/modes_acceptance.gd` yazılmadı (modlar_probe + final pencere sonda kapsamı).
- Bağımsız 120 Hz gerçek pencere turu yapılmadı (60 Hz hızlandırılmış headless PASS + lead'in 120 Hz 118.653 s ölçümü var). (a)–(e) gerçek pencere sonda koşumu yapıldı: 64 PASS / 0 FAIL.
- `--autotest` üretim kodundaki zayıflık giderilmedi (main/lead kararı); yalnız kanıt güncellendi.

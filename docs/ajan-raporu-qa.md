# Flyby Motorsports — QA Tur 3, Ajan Raporu (İlk Teslim)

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

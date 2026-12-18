# Flyby Motorsports — Performans Baseline (Tur 3, QA)

- Ölçüm tarihi: 2026-12-18 08:52–08:57 (Europe/Istanbul; makine saati UTC+3)
- Worktree / dal: `default-workspace/wt-qa`, `gelistirme/qa`; baseline commit `edff1f9` (`main` = `f81851c` + plan)
- Motor: Godot 4.7.2-stable, **GL Compatibility / opengl3**, DisplayServer Windows
- Donanım: AMD Ryzen 5 240 (12 mantıksal işlemci), NVIDIA GeForce RTX 5060 Laptop GPU, 23.3 GB RAM
- Gerçek pencere: **1600×900**, viewport 1600×900, VSync açık (`display/window/vsync/vsync_mode=1`, ölçümlerde `vsync_mode=1`)
- Ölçüm aracı: [`tests/perf_probe.tscn`](../../tests/perf_probe.tscn) (`tests/perf_probe.gd`), `godot_run_project(project_path=wt-qa, scene="tests/perf_probe.tscn", port=9106)` ile gerçek pencerede. Üretim kodu değiştirilmedi.

> **Not (enjeksiyon):** `godot_run_project` bu worktree'nin `project.godot` dosyasına `McpInteractionServer` autoload'unu enjekte eder. Ölçümlerde bu autoload aktifti (kök düğüme +1 Node). Commit öncesi enjeksiyon ve autoload dosyası temizlenir; sayılar bu 1 düğümlük farkı içerir. Headless modda GPU monitorleri sahte (draw call = 0) olduğu için bu rapordaki tablo yalnızca gerçek pencere ölçümleridir.

## Koşullar

- Chrome arka planda açık: 11 süreç, toplam çalışma seti ~1.116 GB (perf sırasında ölçüldü). GPU VRAM kullanımı ayrıca ölçülmedi.
- Ölçümler sırasında lead diğer ajanların gerçek pencere açmamasını istedi; pencere 08:52–08:57 arasında büyük ölçüde bize ayrılmıştı. Arka planda başka ajanların kısa headless Godot işleri olabildi (CPU yarışı).
- Her koşu tek koşul ölçüp çıkar (resumable probe); her koşulda `scenes/main.tscn` **sıfırdan** kurulur. `Settings.quality` main instantiate edilmeden önce set edilir; böylece kaliteye bağlı ağaç/tribün sayısı gerçekçi olur. Ölçüm sonunda kullanıcı ayarı geri yüklenir.
- Her koşul: 0.6 sn ısınma + **3.0 sn örnekleme** (min 90 kare; fiilen 180–181 kare).
- Anlar: `menu` (ana menü, 1.5 sn oturduktan sonra), `race_straight` (yarışta ana düzlükte idx 70'ten %80 gazla hızlanırken; ölçüm sonu ~110.8–111.0 km/h), `race_corner_parabolica` (yarışta Parabolica merkez çizgisinde idx 2435, duran araç + takip kamerası; viraj görünümü).
- Gece/yağmur yok (baseline'da hava durumu sistemi yok).

### Tanımlar
- `fps.avg` = kare sayısı / geçen duvar süresi; `fps.min` = minimum anlık `1/dt`; `fps.p95` / `fps.p05` = kare başına anlık `1/dt` değerlerinin 95. / 5. yüzdeliği (p95 yüksek uç, p05 düşük uç). `p95_kare` = duvar saati kare sürelerinin 95. yüzdeliği (ms).
- `monitör FPS` = `Performance.get_monitor(Performance.TIME_FPS)` ortalama/min.
- `draw`, `nesne`, `üçgen` = `RENDER_TOTAL_DRAW_CALLS_IN_FRAME`, `RENDER_TOTAL_OBJECTS_IN_FRAME`, `RENDER_TOTAL_PRIMITIVES_IN_FRAME` (ortalama; draw ayrıca maks).
- `statik bellek` = `Performance.MEMORY_STATIC` (MiB, 1 MiB = 1.048.576 B); `obj` = `OBJECT_COUNT`; `düğüm` = `OBJECT_NODE_COUNT`.
- `fizik ms` = `Performance.TIME_PHYSICS_PROCESS × 1000` (ortalama / p95); `süreç ms` = `Performance.TIME_PROCESS × 1000` (VSync beklemesini de içerir, CPU maliyeti göstergesi değil).
- `proc` = kare işleme (process) süresi monitor ortalaması.

## 1. Açılış / sahne kurulum süreleri

| Ölçüm | Süre |
| --- | ---: |
| Yalnız `RaceTrack` (izole, GLB ön yüklemeleri dahil ilk kurulum) | **629.1 ms** |
| `main.tscn` kalite 0: sahne yükleme + instantiate/add_child + ilk kare | 213.6 + 637.9 + 551.7 ms |
| `main.tscn` kalite 1: sahne yükleme + instantiate/add_child + ilk kare | 171.1 + 675.0 + 88.2 ms |
| `main.tscn` kalite 2: sahne yükleme + instantiate/add_child + ilk kare | 298.8 + 1341.2 + 133.1 ms |

Notlar: `scene_load_ms` ilk çağrıda 213.6 ms (kaynak önbelleği soğuk), sonraki çağrılarda 171–299 ms. `instantiate_add_child_ms` track + araç GLB + UI + ışıkların tamamını kapsar; kalite 2'de 1341.2 ms'lik değer arka plan CPU yarışı/yükleme dalgalanması olabilir (aynı iş q1'de 675 ms). Track-only ölçümü ilk çağrıda alındı; GLB ön yüklemeleri nedeniyle sıcak tekrarında daha düşük olabilir.

## 2. Gerçek pencere sonuçları (1600×900, VSync açık, GL Compatibility)

| Kalite | An | Kare | FPS min | FPS ort | FPS p95 | FPS p05 | p95 kare ms | Monitör FPS ort / min | Draw ort / maks | Nesne ort | Üçgen ort | Statik bellek MiB | Obj count | Düğüm | Fizik ms ort / p95 |
| ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| 0 | menü | 181 | 58.02 | 60.00 | 60.67 | 59.34 | 16.852 | 60.00 / 60.0 | 371.4 / 404 | 773.4 | 579,231 | 95.62 | 3,642 | 1,013 | 0.528 / 0.618 |
| 0 | yarış düzü | 180 | 41.60 | 59.85 | 61.19 | 58.56 | 17.073 | 58.70 / 51.0 | 437.9 / 460 | 1,018.1 | 474,657 | 99.86 | 3,822 | 1,013 | 0.712 / 1.289 |
| 0 | yarış viraj (Parabolica) | 181 | 53.78 | 60.00 | 60.50 | 59.48 | 16.813 | 59.25 / 52.0 | 173.0 / 173 | 752.0 | 445,451 | 99.63 | 3,765 | 1,013 | 1.081 / 1.820 |
| 1 | menü | 181 | 58.17 | 60.00 | 60.81 | 59.33 | 16.855 | 60.00 / 60.0 | 376.6 / 409 | 778.6 | 616,967 | 95.70 | 3,649 | 1,018 | 0.605 / 0.640 |
| 1 | yarış düzü | 181 | 57.91 | 60.01 | 61.06 | 59.00 | 16.949 | 59.29 / 56.0 | 442.8 / 461 | 1,023.0 | 511,993 | 99.95 | 3,829 | 1,018 | 0.711 / 0.812 |
| 1 | yarış viraj (Parabolica) | 181 | 58.76 | 60.00 | 60.49 | 59.50 | 16.806 | 59.28 / 50.0 | 173.0 / 173 | 752.0 | 445,451 | 99.71 | 3,772 | 1,018 | 0.492 / 0.549 |
| 2 | menü | 181 | 56.89 | 60.00 | 61.39 | 58.80 | 17.006 | 59.67 / 59.0 | 369.4 / 404 | 771.4 | 611,050 | 95.77 | 3,652 | 1,021 | 0.992 / 1.144 |
| 2 | yarış düzü | 181 | 58.93 | 60.00 | 60.64 | 59.36 | 16.845 | 58.41 / 44.0 | 442.6 / 461 | 1,022.8 | 516,008 | 100.02 | 3,832 | 1,021 | 0.610 / 1.311 |
| 2 | yarış viraj (Parabolica) | 181 | 57.90 | 60.00 | 61.47 | 58.79 | 17.010 | 60.13 / 60.0 | 176.0 / 176 | 755.0 | 502,475 | 99.78 | 3,775 | 1,021 | 1.044 / 1.085 |

`proc` (process ms ortalaması): 16.238 / 16.868 / 16.249 / 16.364 / 16.160 / 16.101 / 18.805 / 16.084 / 15.980 ms (sırasıyla tablo satırları). Hepsi ~16.7 ms VSync periyoduna yakın; CPU yükü göstergesi olarak kullanılmamalı.

### Yorum
- **VSync açık olduğu için tüm koşullarda ortalama 60.0 FPS'e kilitli** (16.67 ms kare bütçesi). Minimum anlık değerler tek karelik dalgalanmalar: en düşük 41.60 FPS (kalite 0, yarış düzü, 24 ms'lik kare); p05 değerleri 58.56–59.50 FPS, p95 kare süreleri 16.81–17.07 ms. Yani ölçülen tüm koşullar 60 FPS bütçesinin içinde; ancak **VSync kapalı ölçüm yapılmadığı için gerçek GPU başlık payı (headroom) bilinmiyor** — 60 FPS tavanı testi maskeliyor.
- Draw call en yüksek kalite 1 yarış düzünde: ortalama **442.8**, maks **461**; en düşük viraj anında 173. Kalite 0/1/2 arasında draw call farkı küçük (düz yolda 437.9 / 442.8 / 442.6); kalite farkı esas olarak üçgen sayısı (menüde 579k / 617k / 611k; kalite 2'de ağaç/tribün eklenince viraj 502k'ya çıkıyor) ve fizik süresinde görülüyor.
- Üçgen yükü 445k–617k aralığında; statik bellek 95.6–100.0 MiB; nesne sayısı 3,642–3,832; düğüm 1,013–1,021 (kalite 2'de +8 düğüm).
- Fizik süresi ortalaması 0.49–1.08 ms, p95 maksimum 1.82 ms (kalite 0 viraj); 120 Hz fizik bütçesi 8.33 ms'nin çok altında.
- Ölçüm koşulu kısıtı: Chrome (~1.1 GB working set) açıkken alındı; başka ajanların headless işleri arka planda CPU tüketmiş olabilir. Aynı koşullar after ölçümünde tekrarlanmalı; Chrome süreç sayısı ve arka plan işleri not edilmeli.

## 3. Başsız (headless) smoke notu — FPS için kullanılmaz

`tests/perf_probe.tscn` başsız da çalışır (çıkış 0, ~35 sn) fakat dummy renderer nedeniyle `draw_calls=0`, `objects=0`, `gpu=""` gelir; FPS (~145) VSync'siz headless döngü hızıdır ve oyun performansı değildir. Başsız çıktı yalnızca betik sağlığı için kullanıldı; baseline JSON yalnızca gerçek pencere verisini içerir.

## 4. Ham veri ve tekrar üretme

- Ham agregalar: [`docs/qa/perf_baseline.json`](perf_baseline.json) (9/9 koşul, `complete: true`), canlı log: [`docs/qa/_perf_live.txt`](_perf_live.txt), özet: [`docs/qa/perf_baseline_raw.txt`](perf_baseline_raw.txt).
- Tekrar üretmek için: `docs/qa/perf_baseline.json` silinip `tests/perf_probe.tscn` gerçek pencerede (`godot_run_project`) `PERF ALL DONE` yazana kadar çağrılır. Probe resumable'dır; her çağrı bir eksik koşulu ölçer.
- After (entegrasyon sonrası) karşılaştırma için aynı 9 hücre, aynı pencere/VSync ve aynı anlar kullanılmalı; VSync tavanı nedeniyle regresyon önce p05/min, p95 kare, draw call, üçgen ve fizik ms'de aranmalı. Mümkünse after ölçümünde VSync kapatılmış (headroom) ek bir koşu da alınmalı.
